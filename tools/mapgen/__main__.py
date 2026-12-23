"""python -m tools.mapgen make <recipe> <seed>     one map, written to maps/ if it passes its own check
python -m tools.mapgen all                          the maps of the game
python -m tools.mapgen seeds <2|4> <how many> [first] [folder]    share of good random maps and why the others fail
python -m tools.mapgen mix <2|4> <how many> [first] [folder]      the same for maps made of layers, see layers.py
python -m tools.mapgen sheet <file.png> <choice[:seed]>...       small pictures with names
python -m tools.mapgen set                          the dozen of layered maps of the game
python -m tools.mapgen random <2|4> <seed> [word]... one good random map with these layers -> maps/random_<seed>.json, the oldest goes
python -m tools.mapgen spoil                        good maps broken on purpose: the check must refuse every one
python -m tools.mapgen index                        maps/index.json from the files in maps/"""
import json
import math
import random
import sys
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from .build import good, make, trial
from .layers import EPITHET, every
from .recipes import TWO, FOUR

ROOT = Path(__file__).resolve().parents[2]
MAPS = ROOT / 'maps'
# recipe -> seed of the map that ships
CHOSEN = dict(canyon=2, delta=2, four=1, crater=3)
CHOSEN['pass'] = 1
ORDER = ['duel', 'canyon', 'delta', 'fords', 'wasteland', 'rift', 'thicket', 'icering', 'blackridge',
         'four', 'crater', 'pass', 'whiteridge', 'vent', 'gullies', 'dryriver', 'threeroads', 'winterwood']
# the dozen made of layers: name of the file -> (choice, seed)
SET = dict(
    fords=('turn2.river.terraces.fat.green', 1), wasteland=('turn2.open.terraces.scatter.sand', 3), rift=('turn2.lanes.flat.fat.ash', 2),
    thicket=('turn2.thicket.ledge.scatter.green', 1), icering=('mirror.ring.hill.flanks.snow', 1), blackridge=('mirror.pass.ledge.scatter.ash', 5),
    whiteridge=('turn4.pass.flat.between.snow', 6), vent=('turn4.ring.hill.fat.ash', 2), gullies=('turn4.lanes.flat.flanks.sand', 3),
    dryriver=('turn4.river.flat.scatter.sand', 1), threeroads=('cross.lanes.flat.scatter.green', 5), winterwood=('cross.thicket.flat.flanks.snow', 1))
KEEP = 3                    # random maps that stay on the disk with all they weigh


def save(name, data):
    head = {k: data[k] for k in ('title', 'idea', 'size', 'seats', 'biome', 'modes', 'recipe', 'seed')}
    rest = {k: v for k, v in data.items() if k not in head}
    text = json.dumps(head | rest, ensure_ascii=False, separators=(',', ':')).replace(',"', ',\n"').replace('],[', '],\n[') + '\n'
    (MAPS / f'{name}.json').write_text(text, encoding='utf8', newline='\n')


def index(fresh=None):
    """The numbers of the check live here and not in the maps: a map file changes only when the map does."""
    old = MAPS / 'index.json'
    facts = {q['id']: q.get('facts') for q in json.loads(old.read_text(encoding='utf8'))['maps']} if old.exists() else {}
    facts.update(fresh or {})
    out = []
    for f in sorted(MAPS.glob('*.json'), key=lambda f: (ORDER.index(f.stem) if f.stem in ORDER else 99, f.stem)):
        if f.stem == 'index':
            continue
        q = json.loads(f.read_text(encoding='utf8'))
        half = q['size'][0] / 2
        out.append(dict(id=f.stem, title=q['title'], idea=q.get('idea', ''), seats=len(q['seats']), size=q['size'], metres=q['size'][0] * 4, biome=q['biome'], modes=q['modes'],
                        preview=f'res://maps/preview/{f.stem}.png',
                        facts=facts.get(f.stem),
                        # where to draw the seats on the picture, 0..1 from its left upper corner
                        places=[dict(hq=s['hq'], x=round(s['at'][0] / half / 2 + .5, 4), y=round(s['at'][1] / half / 2 + .5, 4)) for s in q['seats']]))
    (MAPS / 'index.json').write_text(json.dumps(dict(maps=out), ensure_ascii=False, indent=1) + '\n', encoding='utf8', newline='\n')
    print('index:', ', '.join(q['id'] for q in out))


def lots(count_seats, first, many):
    """Choices drawn at random, every kind of drive as often as any other."""
    dice, pool = random.Random(first), {}
    for q in every(count_seats):
        pool.setdefault(q[:2], []).append(q)
    keys = sorted(pool)
    return ['.'.join(dice.choice(pool[dice.choice(keys)])) for _ in range(many)]


def mix(count_seats, many, first=1000, folder=None):
    jobs = [(name, first + i, folder) for i, name in enumerate(lots(count_seats, first, many))]
    if folder:
        Path(folder).mkdir(parents=True, exist_ok=True)
    right, why = 0, Counter()
    with ProcessPoolExecutor(4) as pool:
        for name, seed, bad, _ in pool.map(trial, jobs):
            right += not bad
            why.update(bad)
            print(f'SEED {name} {seed}', 'ok' if not bad else 'refused: ' + '; '.join(bad), flush=True)
    print(f'SHARE {right} of {many}', dict(why))


def luck(job):
    """One more try of random(): a choice of its own and a seed of its own."""
    name, seed = job
    return good(name, seed, 1)


def random_map(count_seats, seed, words=()):
    """The first good map of a row of choices; the same seed always gives the same map."""
    names = [n for n in lots(count_seats, seed, 400) if all(w in n.split('.') for w in words)]
    with ProcessPoolExecutor(3) as pool:
        for at in range(0, 24, 3):
            for (s, data, facts, _), name in zip(pool.map(luck, [(n, seed + at + i) for i, n in enumerate(names[at:at + 3])]), names[at:at + 3]):
                if data is None:
                    continue
                file = f'random_{seed}'
                data['title'] = f"{data['title']} · {EPITHET[data['layers'][3]]}"
                save(file, data)
                from .draw import thumb
                (MAPS / 'preview').mkdir(exist_ok=True)
                thumb(data, 640).save(MAPS / 'preview' / f'{file}.png')
                forget(file)
                index({file: facts})
                print('RANDOM', file, name, s)
                return
    print('RANDOM none')
    sys.exit(1)


def forget(newest):
    """Random maps are kept by three: the older ones go with their pictures and their cache. Nothing else is touched."""
    maps = sorted((f for f in MAPS.glob('random_*.json') if f.stem[7:].isdigit()), key=lambda f: (f.stem == newest, f.stat().st_mtime), reverse=True)
    for f in maps[KEEP:]:
        cache = ROOT / 'cache'
        old = [f, MAPS / 'preview' / f'{f.stem}.png', MAPS / 'preview' / f'{f.stem}.png.import'] + [cache / f'{f.stem}{e}' for e in ('.dat', '.key', '.scn')]
        for q in old + list(cache.glob(f'field_{f.stem}.dat')) + list(cache.glob(f'field_{f.stem}_without_*.dat')):
            q.unlink(missing_ok=True)


def pictures(args):
    """sheet <file> <choice[:seed]>...: the small pictures of these maps together."""
    from .draw import sheet
    jobs = [(a.split(':')[0], int(a.split(':')[1]) if ':' in a else 1) for a in args[1:]]
    with ProcessPoolExecutor(5) as pool:
        got = list(pool.map(good, *zip(*jobs)))
    for (name, _), (s, _, _, refused) in zip(jobs, got):
        print(name, s, refused)
    sheet([(f"{i + 1}. {d['title']} · {EPITHET[d['layers'][3]]}", d) for i, (_, d, _, _) in enumerate(q for q in got if q[1])], args[0], head='Карты из кусочков')


def seeds(count_seats, many, first=1000, folder=None):
    names = TWO if count_seats == 2 else FOUR
    if folder:
        Path(folder).mkdir(parents=True, exist_ok=True)
    jobs = [(names[i % len(names)], first + i, folder) for i in range(many)]
    good, why = 0, Counter()
    with ProcessPoolExecutor(4) as pool:
        for name, seed, bad, facts in pool.map(trial, jobs):
            good += not bad
            why.update(bad)
            print(f'SEED {name} {seed}', 'ok' if not bad else 'refused: ' + '; '.join(bad), facts.get('neighbours_s', ''), flush=True)
    print(f'SHARE {good} of {many}', dict(why))


def spoil():
    """Is the check strict? Every damage below must be noticed."""
    from .check import inspect
    load = lambda name: json.loads((MAPS / f'{name}.json').read_text(encoding='utf8'))
    big = lambda d: next(i for i, q in enumerate(d['ores']) if q['class'] == 'huge')

    def no_ways(d): d['bridges'], d['fords'] = [], []
    def one_way(d): d['ramps'] = d['ramps'][:1] + d['ramps'][4:]
    def poorer(d): d['ores'].pop(big(d))
    def rich_twice(d): d['ores'].append({'at': [6, 6], 'class': 'endless', 'variant': 0})
    def aside(d): d['ores'][-1]['at'] = [7, 4]
    def crowded(d): d['stones'] += [[s['at'][0] + a, s['at'][1] + b, 1.5, 0] for s in d['seats'][:1] for a in range(-16, 17, 3) for b in range(-16, 17, 3) if max(abs(a), abs(b)) > 3]
    def buried(d):
        x, z = d['ores'][big(d)]['at']
        d['stones'] += [[x + 3.2 * math.cos(a / 4), z + 3.2 * math.sin(a / 4), 3., 0] for a in range(26)]
    def bad_road(d): d['roads'].append({'width': 1, 'points': [[-20, 0], [0, 0], [20, 0]]})
    missed = 0
    for name, harm, what in (('four', no_ways, 'нет мостов и бродов'), ('delta', no_ways, 'нет мостов и бродов'), ('crater', one_way, 'сняты спуски'), ('canyon', poorer, 'у одного нет огромной залежи'),
                             ('four', rich_twice, 'две бесконечные'), ('delta', aside, 'бесконечная сдвинута'), ('canyon', crowded, 'база завалена камнями'), ('pass', buried, 'залежь обложена скалами'),
                             ('four', bad_road, 'дорога сквозь реку')):
        d = load(name)
        harm(d)
        bad, _ = inspect(d)
        missed += not bad
        print('SPOIL', name, f'{what}:', '; '.join(bad) if bad else 'НЕ ЗАМЕЧЕНО')
    print('MISSED', missed)


def main(args):
    sys.stdout.reconfigure(encoding='utf8')
    if not args:
        print(__doc__)
    elif args[0] in ('make', 'all', 'plan'):
        jobs = CHOSEN.items() if args[0] == 'all' else [(args[1], int(args[2]) if len(args) > 2 else CHOSEN[args[1]])]
        fresh = {}
        for name, seed in jobs:
            data, bad, facts = make(name, seed)
            print(name, seed, 'ok' if not bad else 'REFUSED: ' + '; '.join(bad), facts)
            if args[0] == 'plan':
                from .draw import plan
                plan(data, args[3])
            elif not bad:
                save(name, data)
                fresh[name] = facts
            else:
                print('  the old file stays')
        if args[0] != 'plan':
            index(fresh)
    elif args[0] == 'seeds':
        seeds(int(args[1]), int(args[2]), int(args[3]) if len(args) > 3 else 1000, args[4] if len(args) > 4 else None)
    elif args[0] == 'mix':
        mix(int(args[1]), int(args[2]), int(args[3]) if len(args) > 3 else 1000, args[4] if len(args) > 4 else None)
    elif args[0] == 'sheet':
        pictures(args[1:])
    elif args[0] == 'random':
        random_map(int(args[1]), int(args[2]), args[3:])
    elif args[0] == 'set':
        jobs = {k: v for k, v in SET.items() if len(args) < 2 or k in args[1:]}
        fresh = {}
        with ProcessPoolExecutor(5) as pool:
            for (name, (choice, seed)), (data, bad, facts) in zip(jobs.items(), pool.map(make, *zip(*jobs.values()))):
                print(name, choice, seed, 'ok' if not bad else 'REFUSED: ' + '; '.join(bad), facts)
                if not bad:
                    save(name, data)
                    fresh[name] = facts
        index(fresh)
    elif args[0] == 'spoil':
        spoil()
    elif args[0] == 'index':
        index()


if __name__ == '__main__':
    main(sys.argv[1:])
