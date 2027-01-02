# Matches of separate bot files on the tournament arena (rts/tournament/arbiter.py play), on a runner or at home.
# ci/arena.json says what to play: {"a","b","pairs","seed0","map","set","rules","injob","journals"}; bots in arena_bots/.
#   plan        the matrix for GitHub          bake        the cache of the one map
#   play <n>    the matches of job n           summary     results/ -> summary.json and summary.txt
#   measure <match folder>...                  the same numbers of matches played elsewhere
import json, os, re, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
OUT = HERE / 'results'
PER_JOB = 3          # pairs in a job: six matches
LIMIT = 2400         # seconds of one match: past that it hangs
MARKS = (180, 300, 420, 600)


def config():
    f = HERE / 'ci' / 'arena.json'
    return json.loads(f.read_text(encoding='utf-8')) if f.is_file() else None


def jobs(cfg):
    """[(seed, seat of bot A)] cut into jobs: a seed is played twice, the sides change seats."""
    seeds = range(cfg['seed0'], cfg['seed0'] + cfg['pairs'])
    return [[(s, seat) for s in seeds[i:i + PER_JOB] for seat in (0, 1)] for i in range(0, len(seeds), PER_JOB)]


def plan():
    cfg = config()
    rows = [{'job': i} for i in range(len(jobs(cfg)))] if cfg else []
    assert len(rows) <= 256, 'GitHub takes at most 256 jobs in one matrix: at most 768 pairs'
    print('run=' + ('true' if rows else 'false'))
    print('matrix=' + json.dumps({'include': rows or [{'job': -1}]}))
    print('parallel=' + str(min(cfg['parallel'], 12) if cfg else 1))
    print('journals=' + ('true' if cfg and cfg.get('journals') else 'false'))


def bake():
    sys.path.insert(0, str(HERE / 'ci'))
    import run_checks
    land = config()['map']
    text, seconds, late = run_checks.engine(['--script', 'res://ci/bake.gd', '--', land], 'bake', 900, {'RTS_MAP': land})
    print(f'bake {land}: {"ok" if "END bake" in text and not late else "NOT BAKED"}, {seconds} s')
    for x in run_checks.errors_of(text)[:4]: print('  ', x)


# ---------- the numbers of one match ----------
def measure(folder):
    """Out of result.json, the journal of the replay and the records of the sides. Lists are by seat."""
    folder = Path(folder)
    res = json.loads((folder / 'result.json').read_text(encoding='utf-8-sig'))
    m = {'winner_seat': res['winner'], 'seconds': res['seconds'], 'end': res['end'], 't2': [None, None], 't2tank': [None, None],
         'marks': [[], []], 'built': [0, 0], 'built2': [0, 0], 'lost': [0, 0], 'dmg': [0.0, 0.0], 'dmg2': [0.0, 0.0],
         'errors': res['errors'], 'slow_turns': res['turns_thinking'], 'timeouts': [0, 0], 'crashes': [0, 0], 'first_error': '',
         'orders': res['orders'], 'accepted': res['accepted']}
    tanks, side_of, alive, mark = {}, {}, {}, 0
    shot = re.compile(r'№(\d+) −([\d.]+)')
    kits = res['tanks']          # arena.gd: id -> [hull, gun, tier]; the journal has no kit of a newborn tank

    def hit(source, amount):
        if source in tanks:
            s = side_of[source]
            m['dmg'][s] += amount
            if tanks[source]: m['dmg2'][s] += amount

    for raw in (folder / 'match.журнал.txt').read_text(encoding='utf-8').splitlines():
        p = raw.split(' | ')
        if len(p) < 2 or not p[0].startswith('t='): continue
        t, kind = float(p[0][2:]), p[1]
        q = dict(x.split('=', 1) for x in p[2:] if '=' in x)
        while mark < len(MARKS) and t >= MARKS[mark]:
            for s in (0, 1): m['marks'][s].append(sum(1 for v in alive.values() if v == s))
            mark += 1
        if kind == 'появился':
            s = int(q['сторона'])
            side_of[q['№']] = s
            if q['№'] in kits:
                two = kits[q['№']][2] >= 2
                tanks[q['№']] = two
                alive[q['№']] = s
                m['built'][s] += 1
                m['built2'][s] += two
                if two and m['t2tank'][s] is None: m['t2tank'][s] = int(t)
        elif kind == 'погиб':
            if q.get('№') in alive: m['lost'][alive.pop(q['№'])] += 1
        elif kind == 'деньги':
            s = int(q['сторона'])
            if int(q['тир']) >= 2 and m['t2'][s] is None: m['t2'][s] = int(t)
        elif kind == 'выстрел':
            for target, amount in shot.findall(q.get('исход', '')):
                if side_of.get(target) != side_of.get(q.get('№')): hit(q.get('№'), float(amount))
        elif kind == 'урон':
            if side_of.get(q.get('по')) != side_of.get(q.get('от')): hit(q.get('от'), float(q.get('за_секунду', 0)))
    for s in (0, 1):
        record = folder / f'side{s}' / 'record.jsonl'
        if not record.is_file(): continue
        with open(record, encoding='utf-8') as f:
            for raw in f:
                if '"error"' not in raw: continue
                row = json.loads(raw)
                why = row.get('error')
                if not why: continue
                m['timeouts'][s] += 'превышено время' in why
                m['crashes'][s] += 'запущен заново' in why
                if not m['first_error']: m['first_error'] = f'seat {s}, {int(row.get("time", 0))} s: {why[:160]}'
    return m


def by_bot(m, seat):
    """The same, lists turned from [seat 0, seat 1] into [bot A, bot B]."""
    q = {k: (v[::-1] if seat and isinstance(v, list) else v) for k, v in m.items() if k != 'winner_seat'}
    w = m['winner_seat']
    q['winner'] = 'draw' if w < 0 else 'A' if w == seat else 'B'
    q['share2'] = [round(100 * q['dmg2'][i] / q['dmg'][i]) if q['dmg'][i] else 0 for i in (0, 1)]
    q['dmg'], q['dmg2'] = [round(x) for x in q['dmg']], [round(x) for x in q['dmg2']]
    return q


# ---------- playing ----------
def lay(into, over):
    for k, v in over.items():
        if isinstance(v, dict) and isinstance(into.get(k), dict): lay(into[k], v)
        else: into[k] = v


def numbers(cfg):
    """The numbers of the series go over rts/tournament/overlay.json, which the arena lays over the rules (RTS_RULES).
    A key the rules do not have is refused by the game: the match fails with its words."""
    over = dict(cfg.get('rules') or {})
    for dotted, value in (cfg.get('set') or {}).items():
        at = over
        *path, last = dotted.split('.')
        for k in path: at = at.setdefault(k, {})
        at[last] = value
    f = HERE / 'rts' / 'tournament' / 'overlay.json'
    base = json.loads(f.read_text(encoding='utf-8'))
    lay(base, over)
    f.write_text(json.dumps(base, indent=1), encoding='utf-8')


def bot(cfg, which):
    name = cfg[which]
    if name in ('easy', 'medium', 'hard'): return name
    if name == 'broken': return str(HERE / 'ci' / 'arena_broken.py')
    return str(HERE / 'arena_bots' / name / 'bot.py')


def one(cfg, seed, seat):
    folder = OUT / 'matches' / f'{seed}-{seat}'
    folder.mkdir(parents=True, exist_ok=True)
    sides = [bot(cfg, 'a'), bot(cfg, 'b')]
    if seat: sides.reverse()
    env = dict(os.environ, RTS_MAP=cfg['map'], RTS_GODOT=os.environ['GODOT'], PYTHONIOENCODING='utf-8')
    env.pop('RTS_FACTIONS', None)
    args = [sys.executable, str(HERE / 'rts' / 'tournament' / 'arbiter.py'), 'play', *sides, str(seed), str(folder)]
    began = time.time()
    proc = subprocess.Popen(args, env=env, cwd=HERE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace')
    try:
        said = proc.communicate(timeout=LIMIT)[0]
        fail = '' if proc.returncode == 0 else f'code {proc.returncode}'
    except subprocess.TimeoutExpired:
        if os.name == 'nt': subprocess.run(['taskkill', '/T', '/F', '/PID', str(proc.pid)], capture_output=True)
        else: proc.kill()
        said, fail = proc.communicate()[0], f'hung, stopped after {LIMIT} s'
    q = {'seed': seed, 'seat_a': seat, 'wall': round(time.time() - began)}
    if not fail:
        try:
            q.update(by_bot(measure(folder), seat))
        except (OSError, ValueError, KeyError) as e:
            fail = f'not measured: {type(e).__name__} {e}'
    if fail:
        log = folder / 'engine.log'
        text = log.read_text(encoding='utf-8', errors='replace') if log.is_file() else ''
        words = [x for x in text.splitlines() if re.search(r'SCRIPT ERROR|ERROR:|^END |^BAD ', x)] or said.splitlines()[-5:]
        q['fail'] = f'{fail}: ' + ' / '.join(words[:3])[:300]
    print(line(q), flush=True)
    return q


def play(n):
    cfg = config()
    numbers(cfg)
    with ThreadPoolExecutor(cfg['injob']) as pool:
        done = list(pool.map(lambda x: one(cfg, *x), jobs(cfg)[n]))
    OUT.mkdir(exist_ok=True)
    (OUT / f'job-{n}.json').write_text(json.dumps(done, ensure_ascii=False), encoding='utf-8')


# ---------- the table ----------
def clock(t):
    return '-' if t is None else '%d:%02d' % (t // 60, t % 60)


def line(q):
    head = f'seed {q["seed"]} A@{q["seat_a"]}'
    if q.get('fail'): return f'{head} FAILED {q["fail"]}'
    pair = lambda k, f=str: '/'.join(f(x) for x in q[k])
    marks = ' '.join(f'{a}/{b}' for a, b in zip(*q['marks']))
    return (f'{head} win {q["winner"]:4} {clock(q["seconds"])} | T2 {pair("t2", clock)} | tank2 {pair("t2tank", clock)} | '
            f'dmg2 {pair("share2")}% | tanks 3,5,7,10m {marks} | err {pair("errors")} | {q["wall"]} s')


def average(values):
    have = [v for v in values if v is not None]
    return (sum(have) / len(have), len(have)) if have else (None, 0)


def summary():
    cfg = config()
    done = sorted((q for f in OUT.rglob('job-*.json') for q in json.loads(f.read_text(encoding='utf-8'))), key=lambda q: (q['seed'], q['seat_a']))
    want = 2 * cfg['pairs']
    good = [q for q in done if not q.get('fail')]
    wins = {w: sum(q['winner'] == w for q in good) for w in ('A', 'B', 'draw')}
    total = {'matches': len(done), 'wanted': want, 'failed': len(done) - len(good), 'wins': wins}
    lines = [f'A = {cfg["a"]}, B = {cfg["b"]}, map {cfg["map"]}, seeds {cfg["seed0"]}..{cfg["seed0"] + cfg["pairs"] - 1}, sides swapped'
             + (f', numbers {json.dumps({**(cfg.get("rules") or {}), **(cfg.get("set") or {})})[:200]}' if cfg.get('set') or cfg.get('rules') else ''),
             f'matches {len(done)} of {want}, failed {total["failed"]}; wins A {wins["A"]}, B {wins["B"]}, draws {wins["draw"]}']
    if good:
        seats = {s: sum(q['winner'] != 'draw' and (q['seat_a'] if q['winner'] == 'A' else 1 - q['seat_a']) == s for q in good) for s in (0, 1)}
        total['seat_wins'] = [seats[0], seats[1]]
        length, _ = average([q['seconds'] for q in good])
        total['seconds'] = round(length)
        lines.append(f'wins by seat 0/1: {seats[0]}/{seats[1]}; average length {clock(int(length))}')
        for i, who in enumerate('AB'):
            t2, n2 = average([q['t2'][i] for q in good])
            tank, nt = average([q['t2tank'][i] for q in good])
            marks = []
            for k in range(len(MARKS)):
                v, _ = average([q['marks'][i][k] if k < len(q['marks'][i]) else None for q in good])
                marks.append('-' if v is None else f'{v:.1f}')
            share = round(100 * sum(q['dmg2'][i] for q in good) / max(1, sum(q['dmg'][i] for q in good)))
            sums = {k: sum(q[k][i] for q in good) for k in ('errors', 'timeouts', 'crashes', 'slow_turns')}
            total[who] = {'t2': t2 and round(t2), 't2_matches': n2, 't2tank': tank and round(tank), 't2tank_matches': nt,
                          'share2': share, 'tanks_at_3_5_7_10': marks, **sums}
            lines.append(f'{who}: T2 {clock(t2 and int(t2))} in {n2}, first T2 tank {clock(tank and int(tank))} in {nt}, T2 damage {share}%, '
                         f'tanks at 3/5/7/10 min {" ".join(marks)}')
            lines.append(f'{who}: turns with error {sums["errors"]}, over time limit {sums["timeouts"]}, restarts {sums["crashes"]}, '
                         f'turns spent thinking {sums["slow_turns"]}')
        first = next((q for q in good if q['first_error']), None)
        if first: lines.append(f'first bot error, seed {first["seed"]} A@{first["seat_a"]}: {first["first_error"]}')
    lines.append('')
    room = 56 - len(lines)
    rows = done if len(done) <= room else [q for q in done if q.get('fail')][:room]
    lines += [line(q) for q in rows]
    if len(done) > room: lines.append(f'({len(done)} matches, each one is in summary.json)')
    if len(done) < want: lines.append(f'--- matches without a result: {want - len(done)}')
    ok = len(done) == want and len(good) == want
    broken = sum(sum(q['errors']) for q in good)
    lines.append('RESULT ' + ('green' if ok else 'RED') + (f', BUT bot turns with error: {broken}' if broken else ''))
    (HERE / 'summary.json').write_text('{"config": %s,\n"total": %s,\n"matches": [\n%s\n]}\n' % (
        json.dumps(cfg, ensure_ascii=False), json.dumps(total, ensure_ascii=False),
        ',\n'.join(json.dumps(q, ensure_ascii=False) for q in done)), encoding='utf-8')
    text = '\n'.join(lines)
    print(text)
    (HERE / 'summary.txt').write_text(text + '\n', encoding='utf-8')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8', line_buffering=True)
    what, rest = sys.argv[1], sys.argv[2:]
    if what == 'plan': plan()
    elif what == 'bake': bake()
    elif what == 'play': play(int(rest[0]))
    elif what == 'summary': sys.exit(summary())
    elif what == 'measure':
        for d in rest: print(json.dumps(measure(d), ensure_ascii=False))
    else: sys.exit(f'unknown: {what}')
