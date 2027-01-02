# Headless checks and bot matches on a runner; the same rules of PASS / BAD as auto/run.ps1 on the PC.
#   plan <set>                 the matrix for GitHub          import           the engine's import of the files
#   importkey                  what the import depends on
#   bake                       the map cache, once            run <kind> <part>
#   game <left> <right> <seed> [map]                          summary          one table out of results/
#   series <seeds> [map]       medium against medium, seeds 1..n, one after another (SERIES_JOBS=n: n at once), then summary
#   RTS_RULES=file.json        numbers laid over rts/rules.json (balance/README.md); in a set: ...,rules:<name of rts/balance/*.json>
import hashlib, json, os, re, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
ENGINE = os.environ.get('GODOT', 'godot')
OUT = HERE / 'results'
TMP = Path(os.environ.get('RUNNER_TEMP') or tempfile.gettempdir()) / 'rts'

# what no runner can tell; it is left to the PC and said in every summary
PC_ONLY_CHECKS = {'check_arena': 'its violator bots are not on the white list of the public snapshot',
                  'check_turret': 'needs the new model of the turret, which is not on the white list of the public snapshot',
                  'check_perk_parts': 'needs the real shapes of the vehicles',
                  'check_builder': 'needs the model of our own builder, which is not on the white list of the public snapshot',
                  'check_harvester': 'needs the model of our own harvester, which is not on the white list either',
                  'check_relief': 'a tool: it compares with an older land_map.gd given by hand (RTS_OLD_RELIEF)'}
PC_ONLY_LINES = {'the maps of the game lie ready': 'the map scenes are baked only with a picture'}

# Linux and Windows round the last bits of float maths differently, so the same seed plays a different match; Windows plays it
# exactly as the PC does (checked step by step). What is judged by how a match ends goes to Windows, the rest to the quicker Linux.
LINUX, WINDOWS = 'ubuntu-latest', 'windows-latest'
def plays_to_the_end(kind, part):
    return kind in ('check_bot', 'check_match') or kind == 'check_modes' and (not part or part.startswith('game'))
def named(system): return 'Windows' if system == WINDOWS else 'Linux'
def asked(want):
    """'win-all' -> ('all', WINDOWS), 'linux-all' -> ('all', LINUX), 'all' -> ('all', None): each job where it belongs."""
    for prefix, system in (('win-', WINDOWS), ('linux-', LINUX)):
        if want.startswith(prefix): return want[len(prefix):], system
    return want, None

def book(): return json.loads((HERE / 'ci' / 'checks.json').read_text())

def chosen():
    f = HERE / 'ci' / 'set.txt'
    return (os.environ.get('CHECK_SET') or (f.read_text().strip() if f.is_file() else '') or 'all')

HUNG = 180      # a script that failed and then says nothing this long will not end by itself

def wait(proc, log, limit):
    """Until the engine ends. True: it was stopped, at the limit or as hung after a script error."""
    start = time.time()
    size, since = -1, start
    while proc.poll() is None:
        time.sleep(1)
        now = log.stat().st_size if log.is_file() else 0
        if now != size: size, since = now, time.time()
        hung = size > 0 and time.time() - since > HUNG and 'SCRIPT ERROR' in log.read_text(encoding='utf-8', errors='replace')
        if hung or time.time() - start > limit:
            proc.kill()
            proc.wait()
            return True
    return False

def engine(args, name, limit, extra=None):
    """Runs Godot with its own journal; returns (journal text, seconds, timed out)."""
    TMP.mkdir(parents=True, exist_ok=True)
    log = TMP / f'{name}.log'
    env = dict(os.environ, TEMP=str(TMP), TMP=str(TMP), RTS_RUN_DIR=str(TMP), **(extra or {}))
    start = time.time()
    log.unlink(missing_ok=True)
    proc = subprocess.Popen([ENGINE, '--headless', '--path', str(HERE), '--no-header', '--audio-driver', 'Dummy', '--log-file', str(log), *args],
                            env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    late = wait(proc, log, limit)
    text = log.read_text(encoding='utf-8', errors='replace') if log.is_file() else ''
    return text, round(time.time() - start), late

def errors_of(text):
    lines = text.splitlines()
    bad = [q for q in lines if re.search('ERROR:', q, re.I)]
    if not bad: return []
    count = {}
    for q in bad: count[q] = count.get(q, 0) + 1
    out = [f'ERRORS: {len(bad)}'] + [f'{n} x {q}' for q, n in sorted(count.items(), key=lambda x: -x[1])[:6]]
    return out + [q for q in lines if re.search(r'at:|GDScript|res://', q, re.I)][:8]

def keep(name, data):
    OUT.mkdir(exist_ok=True)
    (OUT / f'{name}.json').write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding='utf-8')

def check(kind, part):
    q = book()[kind]
    args = ['--script', q['script'], '--', *(q['tail'] or ([part] if part else []))]
    name = re.sub(r'[^\w.-]+', '_', f'{kind}-{part}').strip('-_')[:80]
    text, seconds, late = engine(args, name, q['limit'])
    lines = [x for x in text.splitlines() if re.match(r'(PASS|BAD|END) |  ', x, re.I)]
    end = re.search(r'^END PASS (\d+) BAD (\d+)', text, re.M)
    errors = errors_of(text)
    passed = int(end.group(1)) if end else sum(x.startswith('PASS ') for x in lines)
    bad = int(end.group(2)) if end else sum(x.startswith('BAD ') for x in lines)
    aside = [x for x in lines if x.startswith('BAD ') and any(x[4:].startswith(k) for k in PC_ONLY_LINES)]
    lines = [('PC_ONLY ' + x[4:]) if x in aside else x for x in lines]
    bad -= len(aside)
    ok = bool(end) and bad == 0 and not errors and not late
    for x in lines + errors: print(x)
    if late: print('TIMEOUT')
    print(f'{kind} {part}: PASS {passed} BAD {bad}, {seconds} s, {"green" if ok else "RED"}')
    keep(name, {'kind': kind, 'part': part, 'system': named(WINDOWS if os.name == 'nt' else LINUX), 'passed': passed, 'bad': bad, 'seconds': seconds, 'ok': ok, 'finished': bool(end),
                'late': late, 'errors': errors, 'lines': lines, 'tail': [] if end else text.splitlines()[-15:]})
    return 0 if ok else 1

def maps():
    f = HERE / 'maps' / 'index.json'
    return [m['id'] for m in json.loads(f.read_text(encoding='utf-8'))['maps']] if f.is_file() else ['duel']

def import_key():
    """What the engine's import depends on: every .import with its source, and the project's settings."""
    files = [f for f in HERE.rglob('*.import') if '.godot' not in f.relative_to(HERE).parts]
    files = sorted(files + [f.with_suffix('') for f in files] + [HERE / 'project.godot'], key=lambda f: f.relative_to(HERE).as_posix())
    h = hashlib.sha256()
    for f in files:
        h.update(f.relative_to(HERE).as_posix().encode() + b'\0' + (hashlib.sha256(f.read_bytes()).digest() if f.is_file() else b'-'))
    return h.hexdigest()[:40]

def bake():
    """Every map once, so that the parts of the checks do not each bake it. A map that fails here fails in its check."""
    def one(name):
        return name, engine(['--script', 'res://ci/bake.gd', '--', name], f'bake-{name}', 900, {'RTS_MAP': name})
    # every map writes files of its own, so as many at once as the runner has processors
    with ThreadPoolExecutor(os.cpu_count() or 2) as pool:
        for name, (text, seconds, late) in pool.map(one, maps()):
            done = 'END bake' in text and not late
            print(f'bake {name}: {"ok" if done else "NOT BAKED"}, {seconds} s', flush=True)
            for x in errors_of(text)[:4]: print('  ', x)
    return 0

def fight(of, size, pairs, seeds):
    """Small battles of the two halves of a perk; what counts are the END lines of the script."""
    name = re.sub(r'[^\w.-]+', '_', f'fight-{of}-{size}-{pairs}')
    extra = {k: os.environ[v] for k, v in (('RTS_LEVEL', 'LEVEL'), ('RTS_GIVES', 'GIVES')) if os.environ.get(v)}
    text, seconds, late = engine(['--script', 'res://rts/tests/perk_fights.gd', '--', of, size, seeds, pairs], name, 3000, extra)
    ends = [x for x in text.splitlines() if x.startswith('END ')]
    errors = errors_of(text)
    for x in ends + errors: print(x)
    ok = len(ends) == len(pairs.split('+')) and not errors and not late
    keep(name, {'kind': 'fight', 'what': of, 'size': int(size), 'pairs': pairs, 'seconds': seconds, 'lines': ends, 'ok': ok,
                'errors': errors, 'late': late, 'given': ' '.join(f'{k}={v}' for k, v in extra.items()),
                'tail': [] if ok else text.splitlines()[-15:]})
    return 0 if ok else 1

def game(left, right, seed, land='duel', factions='', probe=None):
    if os.environ.get('FIGHT'): return fight(left, right, seed, os.environ['FIGHT'])
    # the seats are part of the name: both halves of a swapped pair share the seed, and the summary merges the files
    name = re.sub(r'[^\w.-]+', '_', f'game-{land}-{left}-{right}-{seed}-{factions}').strip('-')
    rules = os.environ.get('RTS_RULES', '')
    # on a runner the file of numbers lies inside the copy
    if rules and os.environ.get('GITHUB_ACTIONS') and (rules.startswith(('/', '\\')) or ':' in rules or '..' in rules):
        sys.exit(f'RTS_RULES must be a path inside the copy: {rules}')
    extra = {'RTS_MAP': land, 'RTS_JOURNAL': str(TMP), **({'RTS_FACTIONS': factions} if factions else {})}
    script = 'res://rts/tests/botwar.gd'
    if probe:      # "<seconds>[,<first step>-<last step>]": checksums of every step, for finding where two machines part
        seconds_, _, window = probe.partition(',')
        OUT.mkdir(exist_ok=True)
        script = 'res://ci/probe.gd'
        extra.update(RTS_LIMIT=seconds_, RTS_DUMP=window, RTS_PROBE_OUT=str(OUT / f'trace-{name}.txt'))
    text, seconds, late = engine(['--script', script, '--', left, right, str(seed)], name, 3000, extra)
    journal = TMP / f'war_{left}_{right}_{seed}.json'
    data = json.loads(journal.read_text(encoding='utf-8')) if journal.is_file() else None
    errors = errors_of(text)
    for x in text.splitlines():
        if x.startswith('END '): print(x.split('  -> ')[0])
    for x in errors + [q for q in text.splitlines() if q.startswith('PROBE ')]: print(x)
    keep(name, {'kind': 'game', 'map': land, 'left': left, 'right': right, 'seed': int(seed), 'seconds': seconds,
                'ok': data is not None and not errors and not late, 'errors': errors, 'journal': data, 'late': late,
                'tail': [] if data else text.splitlines()[-15:], **({'rules': rules} if rules else {})})
    return 0 if data is not None and not errors and not late else 1

def series(seeds, land='duel'):
    for f in OUT.glob('game-*.json'): f.unlink()
    with ThreadPoolExecutor(int(os.environ.get('SERIES_JOBS') or 1)) as pool:
        list(pool.map(lambda seed: game('medium', 'medium', seed, land), range(1, int(seeds) + 1)))
    return summary()

# ---------- plan and summary ----------
PAIRS = [('rush', 'economy'), ('rush', 'tech'), ('economy', 'tech')]

def games(seeds, land):
    """The series of rts/tests/botseries.ps1: styles of medium against each other both ways, medium against easy, easy."""
    out = []
    for seed in range(1, seeds + 1):
        for a, b in PAIRS:
            out += [(f'medium.{a}', f'medium.{b}', seed), (f'medium.{b}', f'medium.{a}', seed)]
        out += [('medium', 'easy', seed), ('easy', 'medium', seed), ('easy', 'easy', seed)]
    return [{'left': a, 'right': b, 'seed': s, 'map': land} for a, b, s in out]

def games59():
    """The big series of rts/tests/series59.ps1: every pair of factions with the seats swapped on two maps for two,
    all twelve even orders of the four on two maps for four. 48 games, the same seeds."""
    f = ['cyan', 'green', 'yellow', 'purple']
    out, seed = [], 590
    for land in ('duel', 'canyon'):
        for i in range(4):
            for k in range(i + 1, 4):
                seed += 1
                out += [(land, f'{f[i]},{f[k]}', seed), (land, f'{f[k]},{f[i]}', seed)]
    orders = ('cyan,green,yellow,purple cyan,yellow,purple,green cyan,purple,green,yellow green,cyan,purple,yellow '
              'green,yellow,cyan,purple green,purple,yellow,cyan yellow,cyan,green,purple yellow,green,purple,cyan '
              'yellow,purple,cyan,green purple,cyan,yellow,green purple,green,cyan,yellow purple,yellow,green,cyan').split()
    for land in ('four', 'crater'):
        for o in orders:
            seed += 1
            out.append((land, o, seed))
    return [{'left': 'medium', 'right': 'medium', 'seed': s, 'map': m, 'factions': q} for m, q, s in out]

def plan(want, sort):
    """sort: checks | series. Writes run=... and matrix=... for the next jobs.
    game:<seed>[@map][:cyan-green] is one match of medium against medium, as in the big series of the PC.
    fights:<perks>:<sizes>:<seeds>:<pairs> (lists by +, then :level=N and :gives=a.b=1,c.d=2) is rts/tests/perk_fights.gd."""
    want, forced = asked(want or chosen())
    want, _, named_rules = want.partition(',rules:')
    if named_rules and not re.fullmatch(r'[\w-]+', named_rules): sys.exit(f'no such name of numbers: {named_rules}')
    system = forced or WINDOWS    # of a series: its games must be the games of the PC; checks are dealt out below
    rows = []
    series = re.fullmatch(r'series(?::(\d+))?(?:@(\w+))?', want)
    one = re.fullmatch(r'game:(\d+)(?:@(\w+))?(?::([a-z-]+))?', want)
    if sort == 'series' and one:
        rows = [{'left': 'medium', 'right': 'medium', 'seed': int(one.group(1)), 'map': one.group(2) or 'duel',
                 'factions': (one.group(3) or '').replace('-', ',')}]
    look = re.fullmatch(r'probe:(\d+)(?:@(\w+))?(?::([a-z-]+))?:(\d+)(?::(\d+-\d+))?', want)
    if sort == 'series' and look:
        rows = [{'left': 'medium', 'right': 'medium', 'seed': int(look.group(1)), 'map': look.group(2) or 'duel',
                 'factions': (look.group(3) or '').replace('-', ','), 'probe': look.group(4) + (',' + look.group(5) if look.group(5) else '')}]
    fights = re.fullmatch(r'fights:([\w+]+):([\d+]+):(\d+):([ab0+]+)(?::level=(\d+))?(?::gives=([\w.=,-]+))?', want)
    if want.startswith('fights') and not fights: sys.exit('fights:<perks by +>:<sizes by +>:<seeds>:<pairs ab, a0, b0 by +>')
    if sort == 'series' and fights:           # one job for a perk and a size; left, right and seed only name the job
        what, sizes, seeds, pairs, level, gives = fights.groups()
        rows = [{'left': of, 'right': size, 'seed': pairs, 'fight': seeds, 'level': level or '', 'gives': gives or ''}
                for of in what.split('+') for size in sizes.split('+')]
    if sort == 'series' and want == 'series59': rows = games59()
    if sort == 'series' and series:
        rows = games(min(int(series.group(1) or 2), 20), series.group(2) or 'duel')
    # arena:... belongs to arena.yml (ci/arena.py): nothing of it is a check or a series
    if sort == 'checks' and not series and not one and not look and not fights and want != 'series59' and not want.startswith(('arena:', 'shots:')):
        b = book()
        names = [k for k in b if k.startswith('check_') and k not in PC_ONLY_CHECKS] if want == 'all' else want.split(',')
        for n in names:
            kind, _, part = n.partition(':')
            if kind not in b and 'check_' + kind in b: kind = 'check_' + kind
            if kind not in b: sys.exit(f'no such check in this branch: {kind}')
            # "economy:books" picks the part that has this word among its own
            parts = [p for p in b[kind]['parts'] if not part or part in p.split(',') or part == p]
            if not parts: sys.exit(f'no such part of {kind}: {part}; there are: {" / ".join(b[kind]["parts"])}')
            rows += [{'kind': kind, 'part': p, 'os': forced or (WINDOWS if plays_to_the_end(kind, p) else LINUX)} for p in parts]
    assert len(rows) <= 256, 'GitHub takes at most 256 jobs in one matrix'
    if named_rules and sort == 'series': rows = [{**q, 'rules': f'rts/balance/{named_rules}.json'} for q in rows]
    def matrix(q): return json.dumps({'include': q or [{'kind': 'none'}]})
    print('os=' + system)
    print('parallel=' + ('4' if fights else '6'))
    print('run=' + ('true' if rows else 'false'))
    print('matrix=' + matrix(rows))
    for key, one_system in (('linux', LINUX), ('windows', WINDOWS)):
        here = [q for q in rows if q.get('os') == one_system]
        print(f'run_{key}=' + ('true' if here else 'false'))
        print(f'{key}=' + matrix(here))
    return 0

# The numbers of the economy, one line a match: results of a branch that writes "balance" into its journals.
MATCH = ['map', 'seed', 'rules', 'winner_side', 'winner_faction', 'seconds']
SIDE = ['minerals_per_min', 'elements_per_min', 'raw_mined', 'raw_delivered', 'raw_stock_end', 'dock_wait_s', 'separator_wait_s',
        'tanks_made', 'tanks_lost', 't2_s', 't3_s', 'emergency_s', 'mode_minerals_s', 'mode_elements_s', 'separators_end']
def table_of(wars):
    found = [q for q in sorted(wars, key=lambda q: (q['map'], q['seed'])) if (q.get('journal') or {}).get('balance')]
    if not found: return []
    seats = max(len(q['journal']['balance']) for q in found)
    rows = [MATCH + [f's{i}_{k}' for i in range(seats) for k in SIDE]]
    text = ['', 'economy, the sides of a match by " / ":']
    for q in found:
        j, b = q['journal'], q['journal']['balance']
        w = j['winner']
        rows.append([q['map'], q['seed'], (j.get('rules') or {}).get('file', ''), w if w >= 0 else '', j['factions'][w] if w >= 0 else '', j['seconds']]
                    + [b[i][k] if i < len(b) else '' for i in range(seats) for k in SIDE])
        text.append(f'seed {q["seed"]} {q["map"]}: ' + ('winner %d %s' % (w, j['factions'][w]) if w >= 0 else 'no winner')
                    + f', {int(j["seconds"]) // 60}:{int(j["seconds"]) % 60:02d}, rules {(j.get("rules") or {}).get("file", "-")}')
        text += [f'  {k}: ' + ' / '.join(str(x[k]) for x in b) for k in SIDE]
    (HERE / 'summary.csv').write_text(''.join(';'.join(str(x) for x in r) + '\n' for r in rows), encoding='utf-8')
    return text

def summary():
    done = [json.loads(f.read_text(encoding='utf-8')) for f in sorted(OUT.rglob('*.json'))]
    expected = json.loads(os.environ['MATRIX'])['include'] if os.environ.get('MATRIX') else done      # by hand: what there is
    lines, red = [], []
    checks = [q for q in done if q['kind'] not in ('game', 'fight')]
    fights = sorted((q for q in done if q['kind'] == 'fight'), key=lambda q: (q['what'], q['size'], q['pairs']))
    wars = [q for q in done if q['kind'] == 'game']
    if checks:
        by = {}
        for q in checks: by.setdefault((q['kind'], q['system']), []).append(q)
        for (kind, system), parts in sorted(by.items()):
            lines.append(f'{kind} [{system}]: PASS {sum(q["passed"] for q in parts)} BAD {sum(q["bad"] for q in parts)}, '
                         f'{sum(q["seconds"] for q in parts)} s' + ('' if all(q['ok'] for q in parts) else '  RED'))
        lines.append(f'TOTAL PASS {sum(q["passed"] for q in checks)} BAD {sum(q["bad"] for q in checks)}, parts finished {len(checks)} of {len(expected)}')
        if asked(chosen())[0] == 'all':
            lines += [f'only on the PC: {k} ({why})' for k, why in PC_ONLY_CHECKS.items()]
        for q in checks:
            lines += [f'only on the PC: {q["kind"]}: {x[8:]} ({why})' for x in q['lines'] for k, why in PC_ONLY_LINES.items() if x.startswith('PC_ONLY ' + k)]
        for q in checks:
            if q['ok']: continue
            mark = f'[{q["system"]}] '
            red.append(f'--- {mark}{q["kind"]} {q["part"]}' + (' TIMEOUT' if q['late'] else '') + ('' if q['finished'] else ' did not finish'))
            red += [mark + x for x in [x for x in q['lines'] if x.startswith('BAD ')][:20] + q['errors'][:8] + q['tail'][-8:]]
    if wars:
        lines.append('| map | seats | seed | winner | time | income/min | tanks made | lost | orders/min | wall, s |')
        lines.append('|' + '---|' * 10)
        for q in sorted(wars, key=lambda q: (q['map'], q['seed'], q['left'], q['right'])):
            j = q.get('journal')
            even = q['left'] == q['right']
            seats = ' / '.join(j['factions']) if j and even else f'{q["left"]} / {q["right"]}'
            who = 'nobody'
            if j and j['winner'] >= 0: who = j['factions'][j['winner']] if even else (q['left'], q['right'])[min(j['winner'], 1)]
            if not j:
                lines.append(f'| {q["map"]} | {seats} | {q["seed"]} | NO JOURNAL | | | | | | {q["seconds"]} |')
                red += [f'--- game {q["left"]} {q["right"]} {q["seed"]}'] + q['errors'][:8] + q['tail'][-8:]
                continue
            s = j['sides']
            col = lambda f: ' / '.join(str(f(x)) for x in s)
            lines.append('| %s | %s | %d | %s | %d:%02d | %s | %s | %s | %s | %d |' % (
                q['map'], seats, q['seed'], who, int(j['seconds']) // 60, int(j['seconds']) % 60,
                col(lambda x: int(sum(x['income']) / max(1, len(x['income'])))), col(lambda x: x['tanks']),
                col(lambda x: x['tanks_lost']), col(lambda x: x['apm']), q['seconds']))
        tally = {}
        for q in wars:
            j = q.get('journal')
            if not j: continue
            # equal levels: who wins is a question of factions; else of levels
            names = j['factions'] if q['left'] == q['right'] else (q['left'], q['right'])
            for i, name in enumerate(names):
                t = tally.setdefault(name, [0, 0])
                t[0] += j['winner'] == i
                t[1] += 1
        lines.append('wins: ' + ', '.join(f'{k} {w} of {n}' for k, (w, n) in sorted(tally.items())))
        lines.append(f'games finished {sum(q["ok"] for q in wars)} of {len(expected)}')
        lines += table_of(wars)
    if fights:
        if fights[0]['given']: lines.append(fights[0]['given'])
        lines += [x for q in fights for x in q['lines']]
        lines.append(f'fights finished {sum(q["ok"] for q in fights)} of {len(expected)}')
        for q in fights:
            if q['ok']: continue
            red.append(f'--- fight {q["what"]} {q["size"]} {q["pairs"]}' + (' TIMEOUT' if q['late'] else ''))
            red += q['errors'][:8] + q['tail'][-8:]
    ok = bool(done) and len(done) == len(expected) and all(q['ok'] for q in done)
    if len(done) != len(expected):
        red.append(f'--- jobs without a result: {len(expected) - len(done)} of {len(expected)}')
        had = {(q.get('kind'), q.get('part')) for q in done}
        red += [f'[{named(q["os"])}] no result: {q["kind"]} {q["part"]}' for q in expected if 'part' in q and (q['kind'], q['part']) not in had]
    text = '\n'.join(lines + ([''] + red if red else []) + ['', 'RESULT ' + ('green' if ok else 'RED')])
    print(text)
    (HERE / 'summary.txt').write_text(text + '\n', encoding='utf-8')
    step = os.environ.get('GITHUB_STEP_SUMMARY')
    if step:
        with open(step, 'a', encoding='utf-8') as f: f.write('```\n' + text + '\n```\n' if checks else text + '\n')
    return 0 if ok else 1

if __name__ == '__main__':
    what, rest = sys.argv[1], sys.argv[2:]
    if what == 'plan': sys.exit(plan(rest[0] if rest else '', rest[1] if len(rest) > 1 else 'checks'))
    if what == 'import':
        text, seconds, late = engine(['--import'], 'import', 2700)
        print(f'import {seconds} s' + (' TIMEOUT' if late else ''))
        for x in errors_of(text): print(x)
        sys.exit(1 if late else 0)
    if what == 'run': sys.exit(check(rest[0], rest[1] if len(rest) > 1 else ''))
    if what == 'importkey': sys.exit(print(import_key()))
    if what == 'bake': sys.exit(bake())
    if what == 'game': sys.exit(game(*rest))
    if what == 'summary': sys.exit(summary())
    if what == 'series': sys.exit(series(*rest))
    sys.exit(f'unknown: {what}')
