"""The series "7 000 raw at a base against 5 000" (reports/64_map_builder.md).

python tools/mapgen/stock_series.py branch            -> branch maps2-stock: HEAD plus the parts of the series, nothing in the folder changes
    then: bash /d/RTS-2026/scripts/ci/check.sh maps2-stock mapwar        (20 jobs, both stores in one run, one platform)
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

TWO = ['fords', 'wasteland', 'rift', 'sandring', 'snowcrest', 'taiga']      # every kind of drive once, seeds 1 2 3
FOUR = ['whiteridge', 'dryriver', 'gullies', 'deepwood']                    # seeds 1 2
SMALL = 5000


def parts():
    out = []
    for names, games in ((TWO, 3), (FOUR, 2)):
        for n in names:
            out += [f'{n}={games}', f'{n}={games}@{SMALL}']
    return out


def git(*a, inp=None, env=None):
    return subprocess.run(['git', *a], check=True, input=inp, stdout=subprocess.PIPE, env=env).stdout.decode().strip()


def branch():
    with tempfile.TemporaryDirectory(dir='D:/Temp') as tmp:
        env = dict(os.environ, GIT_INDEX_FILE=f'{tmp}/index')
        git('read-tree', 'HEAD', env=env)
        run = subprocess.run(['git', 'show', 'HEAD:auto/run.ps1'], check=True, stdout=subprocess.PIPE).stdout
        head = b'$groups=switch($Kind){'
        assert run.count(head) == 1, 'auto/run.ps1 is written another way now'
        run = run.replace(head, head + b"'check_mapwar'{@(" + ','.join(f"'{p}'" for p in parts()).encode() + b')} ')
        sha = git('hash-object', '-w', '--stdin', inp=run)
        git('update-index', '--cacheinfo', f'100644,{sha},auto/run.ps1', env=env)
        commit = git('commit-tree', git('write-tree', env=env), '-p', 'HEAD', '-m', 'Серия: запас 7 000 против 5 000 (ТЗ 64)')
        git('update-ref', 'refs/heads/maps2-stock', commit)
    print('maps2-stock', commit[:8], len(parts()), 'jobs')


def seconds(t):
    m, s = t.split(':')
    return int(m) * 60 + int(s)


def table(file):
    games = [json.loads(m) for m in re.findall(r'WAR (\{.*\})', open(file, encoding='utf8', errors='replace').read())]
    arms = defaultdict(list)
    for g in games:
        arms['5 000' if abs(g['home'] - SMALL) < 5 else '7 000'].append(g)
    clock = lambda v: f'{int(v) // 60}:{int(v) % 60:02d}'
    print('| Запас | Партий | Ничьих | Победы, середина | База выбрана на 90 %, середина | Первый Форпост, середина | Форпостов за партию |')
    print('|---|---:|---:|---:|---:|---:|---:|')
    for name in sorted(arms, reverse=True):
        q = arms[name]
        won = [seconds(g['time']) for g in q if g['winner'] >= 0]
        dry = [g['dry'] for g in q if g['dry'] > 0]
        post = [g['outpost_at'] for g in q if g['outpost_at'] > 0]
        mid = lambda v: clock(statistics.median(v)) if v else '—'
        print(f"| {name} | {len(q)} | {len(q) - len(won)} | {mid(won)} | {mid(dry)} ({len(dry)} из {len(q)}) | {mid(post)} | {statistics.mean(g['outposts'] for g in q):.1f} |")
    # the same map and seed on both sides: whose game became shorter
    pair = defaultdict(dict)
    for name, q in arms.items():
        for g in q:
            pair[g['map'], g['seed']][name] = g
    both = [p for p in pair.values() if len(p) == 2]
    gap = [seconds(p['5 000']['time']) - seconds(p['7 000']['time']) for p in both]
    if gap:
        print(f'\nПары карта + зерно: {len(gap)}. С запасом 5 000 короче {sum(v < 0 for v in gap)}, длиннее {sum(v > 0 for v in gap)}, разница в середине {statistics.median(gap):+.0f} с.')


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf8')
    branch() if sys.argv[1:] == ['branch'] else table(sys.argv[2])
