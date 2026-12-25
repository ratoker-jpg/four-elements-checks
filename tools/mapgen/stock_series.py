"""How much raw should lie at a base: series of bots with several stores on the same maps and seeds (reports/64_map_builder.md).

python tools/mapgen/stock_series.py branch four       -> branch maps2-stock: HEAD plus the parts of the series, nothing in the folder changes
    two    maps for two, 7 000 against 5 000, 18 games each        four   maps for four, 7 000, 6 000 and 5 000, 16 games each
    then: bash /d/RTS-2026/scripts/ci/check.sh maps2-stock mapwar        (all stores in one run, one platform)
python tools/mapgen/stock_series.py table <journal>   -> the comparison, from the lines "WAR {...}" of the jobs
"""
import json
import os
import re
import statistics
import subprocess
import sys
import tempfile
from collections import defaultdict

TWO = ['fords', 'wasteland', 'rift', 'sandring', 'snowcrest', 'taiga']      # every kind of drive once
FOUR = ['whiteridge', 'dryriver', 'gullies', 'deepwood']
OWN = 7000                                                                  # what the maps have, nothing is said to the test
SERIES = {'two': (TWO, 3, (OWN, 5000)), 'four': (FOUR, 4, (OWN, 6000, 5000))}      # maps, seeds 1.., stores


def parts(which):
    names, games, stores = SERIES[which]
    return [f'{n}={games}' + (f'@{s}' if s != OWN else '') for n in names for s in stores]


def git(*a, inp=None, env=None):
    return subprocess.run(['git', *a], check=True, input=inp, stdout=subprocess.PIPE, env=env).stdout.decode().strip()


def branch(which):
    with tempfile.TemporaryDirectory(dir='D:/Temp') as tmp:
        env = dict(os.environ, GIT_INDEX_FILE=f'{tmp}/index')
        git('read-tree', 'HEAD', env=env)
        run = subprocess.run(['git', 'show', 'HEAD:auto/run.ps1'], check=True, stdout=subprocess.PIPE).stdout
        head = b'$groups=switch($Kind){'
        assert run.count(head) == 1, 'auto/run.ps1 is written another way now'
        run = run.replace(head, head + b"'check_mapwar'{@(" + ','.join(f"'{p}'" for p in parts(which)).encode() + b')} ')
        sha = git('hash-object', '-w', '--stdin', inp=run)
        git('update-index', '--cacheinfo', f'100644,{sha},auto/run.ps1', env=env)
        commit = git('commit-tree', git('write-tree', env=env), '-p', 'HEAD', '-m', f'Серия: запас у базы, {which} (ТЗ 64)')
        git('update-ref', 'refs/heads/maps2-stock', commit)
    print('maps2-stock', commit[:8], len(parts(which)), 'jobs')


def seconds(t):
    m, s = t.split(':')
    return int(m) * 60 + int(s)


def table(file):
    games = [json.loads(m) for m in re.findall(r'WAR (\{.*\})', open(file, encoding='utf8', errors='replace').read())]
    arms = defaultdict(list)
    for g in games:
        arms[round(g['home'] / 500) * 500].append(g)      # a map's own 7 000 comes out as 6 840 or 7 040
    big = lambda v: f'{v:,}'.replace(',', ' ')
    clock = lambda v: f'{int(v) // 60}:{int(v) % 60:02d}'
    print('| Запас | Партий | Ничьих | Победы, середина | База выбрана на 90 %, середина | Первый Форпост, середина | Форпостов за партию |')
    print('|---|---:|---:|---:|---:|---:|---:|')
    for name in sorted(arms, reverse=True):
        q = arms[name]
        won = [seconds(g['time']) for g in q if g['winner'] >= 0]
        dry = [g['dry'] for g in q if g['dry'] > 0]
        post = [g['outpost_at'] for g in q if g['outpost_at'] > 0]
        mid = lambda v: clock(statistics.median(v)) if v else '—'
        print(f"| {big(name)} | {len(q)} | {len(q) - len(won)} | {mid(won)} | {mid(dry)} ({len(dry)} из {len(q)}) | {mid(post)} | {statistics.mean(g['outposts'] for g in q):.1f} |")
    # the same map and seed with the largest store and with a smaller one: whose game became shorter, who no longer ends it
    pair = defaultdict(dict)
    for name, q in arms.items():
        for g in q:
            pair[g['map'], g['seed']][name] = g
    top = max(arms, default=0)
    for name in sorted(arms, reverse=True)[1:]:
        both = [(p[top], p[name]) for p in pair.values() if top in p and name in p]
        if not both: continue
        gap = [seconds(b['time']) - seconds(a['time']) for a, b in both]
        print(f"\n{big(name)} против {big(top)}, пар {len(both)}: короче {sum(v < 0 for v in gap)}, длиннее {sum(v > 0 for v in gap)}, разница в середине {statistics.median(gap):+.0f} с; "
              f"стало ничьей {sum(a['winner'] >= 0 > b['winner'] for a, b in both)}, перестало {sum(b['winner'] >= 0 > a['winner'] for a, b in both)}.")


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf8')
    branch(sys.argv[2]) if sys.argv[1] == 'branch' else table(sys.argv[2])
