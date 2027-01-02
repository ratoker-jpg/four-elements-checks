# The runner side of the tournament matches on GitHub (brief 447, .github/workflows/tour.yml).
#   plan        outputs of the workflow from ci/tour.json: {"ready", "from", "jobs", "map"}
#   bake        the cache of the one map (the preparing job)
#   play <n>    match n of tour/payload.bin -> sealed/<n>.bin
# The repository is public: nothing of a match is ever printed. The bots come sealed and lie outside the repository folder;
# the whole of a match (journals, records, result) goes back sealed, and so does whatever went wrong.
import io, json, os, sys, tempfile, traceback, zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE / 'ci'))
import tour_seal  # noqa: E402


def config():
    return json.loads((HERE / 'ci' / 'tour.json').read_text(encoding='utf-8'))


def plan():
    q = config()
    print(f'ready={int(q["ready"])}')
    print(f'from={int(q["from"])}')
    print(f'jobs={int(q["jobs"])}')
    print('matrix=' + json.dumps({'job': list(range(max(1, int(q['jobs']))))}))


def bake():
    import run_checks
    land = config()['map']
    text, seconds, late = run_checks.engine(['--script', 'res://ci/bake.gd', '--', land], 'bake', 900, {'RTS_MAP': land})
    print(f'bake {land}: {"ok" if "END bake" in text and not late else "NOT BAKED"}, {seconds} s')


def play(n):
    key = os.environ.get('TOUR_KEY', '')
    try:
        box = zipfile.ZipFile(io.BytesIO(tour_seal.unseal((HERE / 'tour' / 'payload.bin').read_bytes(), key)))
        job = json.loads(box.read('job.json').decode('utf-8'))
        match = job['matches'][n]
    except Exception as e:
        print(f'match {n}: the payload could not be opened ({type(e).__name__})')
        return 1
    work = Path(tempfile.mkdtemp(prefix='tour_'))          # outside the folder of the repository
    out = work / 'out'
    out.mkdir()
    status = {'ok': False, 'error': ''}
    quiet = open(out / 'run.log', 'w', encoding='utf-8', errors='replace')
    screen = sys.stdout, sys.stderr
    sys.stdout = sys.stderr = quiet
    try:
        sides = []
        for seat, side in enumerate(match['sides']):
            if 'builtin' in side:
                sides.append(side['builtin'])
                continue
            where = work / 'bots' / str(seat) / Path(side['file']).name
            where.parent.mkdir(parents=True)
            where.write_bytes(box.read(side['file']))
            sides.append(str(where))
        os.environ['RTS_GODOT'] = os.environ['GODOT']
        os.environ['RTS_ARENA'] = str(work / 'arena')
        for name in ('RTS_FACTIONS', 'RTS_MAP', 'RTS_SCENARIO', 'RTS_ARENA_LIMITS'):
            os.environ.pop(name, None)
        if match.get('seconds'):                           # a short match of a trial: never of the tournament
            limits = json.loads((HERE / 'rts' / 'tournament' / 'limits.json').read_text(encoding='utf-8'))
            limits['match_seconds'] = match['seconds']
            (work / 'limits.json').write_text(json.dumps(limits), encoding='utf-8')
            os.environ['RTS_ARENA_LIMITS'] = str(work / 'limits.json').replace('\\', '/')
        sys.path.insert(0, str(HERE / 'rts' / 'tournament'))
        import arbiter, version
        rules = job['rules']          # the version of the organizer's game: the snapshot's words differ, its numbers do not
        version.version = lambda: rules
        arbiter.owner_plays = lambda: False
        arbiter.play(sides[0], sides[1], match['seed'], str(out), match['labels'])
        status['ok'] = True
    except BaseException:                                  # SystemExit with words too: they go home sealed
        status['error'] = traceback.format_exc()[-4000:]
    finally:
        sys.stdout, sys.stderr = screen
        quiet.close()
    try:
        (out / 'status.json').write_text(json.dumps(status), encoding='utf-8')
        pack = io.BytesIO()
        with zipfile.ZipFile(pack, 'w', zipfile.ZIP_DEFLATED) as z:
            for f in sorted(out.rglob('*')):
                if f.is_file():
                    z.write(f, f.relative_to(out).as_posix())
        (HERE / 'sealed').mkdir(exist_ok=True)
        (HERE / 'sealed' / f'{n}.bin').write_bytes(tour_seal.seal(pack.getvalue(), key))
    except Exception as e:
        print(f'match {n}: the result could not be sealed ({type(e).__name__})')
        return 1
    print(f'match {n}: ' + ('played' if status['ok'] else 'failed, the reason is in the sealed result'))
    return 0


if __name__ == '__main__':
    what, rest = sys.argv[1], sys.argv[2:]
    if what == 'plan': plan()
    elif what == 'bake': bake()
    elif what == 'play': sys.exit(play(int(rest[0])))
    else: sys.exit(f'unknown: {what}')
