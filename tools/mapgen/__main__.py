"""python -m tools.mapgen make <recipe> <seed>     one map, written to maps/ if it passes its own check
python -m tools.mapgen all                          the maps of the game
python -m tools.mapgen seeds <2|4> <how many> [first] [folder]    share of good random maps and why the others fail
python -m tools.mapgen mix <2|4> <how many> [first] [folder]      the same for maps made of layers, see layers.py
python -m tools.mapgen sheet <file.png> <choice[:seed]>...       small pictures with names
python -m tools.mapgen set                          the dozen of layered maps of the game
python -m tools.mapgen random <2|4> <seed> [word]... one good random map with these layers -> maps/random_<seed>.json, the oldest goes
python -m tools.mapgen pool [how many]              the store of random maps for computers without Python, maps/pool.json
python -m tools.mapgen spoil                        good maps broken on purpose: the check must refuse every one
python -m tools.mapgen index                        maps/index.json from the files in maps/"""
import json
import math
import random
import sys
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from .build import good, luck, make, trial
from .layers import EPITHET, every
from .recipes import TWO, FOUR

ROOT = Path(__file__).resolve().parents[2]
MAPS = ROOT / 'maps'
# recipe -> seed of the map that ships
CHOSEN = dict(canyon=2, delta=2, four=1, crater=3)
CHOSEN['pass'] = 1
CHOSEN['bases'] = 1         # three floors and five bases for each side, see bases.py
ORDER = ['duel', 'canyon', 'delta', 'fords', 'wasteland', 'rift', 'thicket', 'icering', 'blackridge',
         'sandring', 'snowcrest', 'junction', 'taiga', 'oasis', 'tundra',
         'four', 'crater', 'pass', 'whiteridge', 'vent', 'gullies', 'dryriver', 'threeroads', 'winterwood',
         'fourfords', 'deepwood', 'boiling', 'summit', 'arena', 'snowpine', 'ring', 'redridge', 'bases']
# the layers of the first maps, by their nature: the lobby sorts all maps by the same words
OLD = dict(duel=['turn2', 'river', 'terraces', 'scatter', 'green'], canyon=['turn2', 'lanes', 'terraces', 'flanks', 'sand'], delta=['turn2', 'river', 'ledge', 'flanks', 'green'],
           four=['turn4', 'river', 'terraces', 'flanks', 'green'], crater=['turn4', 'ring', 'terraces', 'flanks', 'ash'])
OLD['pass'] = ['cross', 'pass', 'terraces', 'flanks', 'snow']
# the maps made of layers: name of the file -> (choice, seed) and, where the name by layers is taken already, another one
SET = dict(
    fords=('turn2.river.terraces.fat.green', 1), wasteland=('turn2.open.terraces.scatter.sand', 3), rift=('turn2.lanes.flat.fat.ash', 2),
    thicket=('turn2.thicket.ledge.scatter.green', 1), icering=('mirror.ring.hill.flanks.snow', 1), blackridge=('mirror.pass.ledge.scatter.ash', 5),
    whiteridge=('turn4.pass.flat.between.snow', 6), vent=('turn4.ring.hill.fat.ash', 2), gullies=('turn4.lanes.flat.flanks.sand', 3),
    dryriver=('turn4.river.flat.scatter.sand', 1), threeroads=('cross.lanes.flat.scatter.green', 5), winterwood=('cross.thicket.flat.flanks.snow', 1),
    # the second dozen, by the numbers of the sheet: 4 5 9 10 11 12, 13 17 18 19 21 22 23 24
    sandring=('turn2.ring.flat.fat.sand', 1), snowcrest=('turn2.pass.flat.flanks.snow', 4, 'Снежный гребень'), junction=('mirror.lanes.flat.fat.green', 2, 'Развилка'),
    taiga=('mirror.thicket.hill.flanks.snow', 3, 'Тайга'), oasis=('turn2.river.ledge.flanks.sand', 1, 'Оазис'), tundra=('turn2.open.hill.fat.snow', 1),
    fourfords=('turn4.river.terraces.scatter.green', 3, 'Четыре брода'), deepwood=('turn4.thicket.hill.scatter.green', 5, 'Дремучий лес'),
    boiling=('cross.river.flat.fat.ash', 1), summit=('cross.pass.hill.between.snow', 1, 'Вершина'), arena=('cross.ring.flat.flanks.sand', 8, 'Арена'),
    snowpine=('cross.thicket.flat.fat.snow', 1, 'Снежный бор'), ring=('turn4.ring.hill.flanks.green', 5), redridge=('turn4.pass.terraces.fat.sand', 1))
KEEP = 3                    # random maps that stay on the disk with all they weigh


def save(name, data):
    head = {k: data[k] for k in ('title', 'idea', 'size', 'seats', 'biome', 'modes', 'recipe', 'seed')}
    rest = {k: v for k, v in data.items() if k not in head}
    text = json.dumps(head | rest, ensure_ascii=False, separators=(',', ':')).replace(',"', ',\n"').replace('],[', '],\n[') + '\n'
    (MAPS / f'{name}.json').write_text(text, encoding='utf8', newline='\n')


def record(ident, q, facts, preview):
    """What the lobby has to know about a map without opening it."""
    half = q['size'][0] / 2
    return dict(id=ident, title=q['title'], idea=q.get('idea', ''), seats=len(q['seats']), size=q['size'], metres=q['size'][0] * 4, biome=q['biome'], modes=q['modes'],
                layers=q.get('layers') or OLD.get(ident), preview=preview, facts=facts,
                # where to draw the seats on the picture, 0..1 from its left upper corner
                places=[dict(hq=s['hq'], x=round(s['at'][0] / half / 2 + .5, 4), y=round(s['at'][1] / half / 2 + .5, 4)) for s in q['seats']])


def index(fresh=None):
    """The numbers of the check live here and not in the maps: a map file changes only when the map does."""
    old = MAPS / 'index.json'
    facts = {q['id']: q.get('facts') for q in json.loads(old.read_text(encoding='utf8'))['maps']} if old.exists() else {}
    facts.update(fresh or {})
    out = []
    for f in sorted(MAPS.glob('*.json'), key=lambda f: (ORDER.index(f.stem) if f.stem in ORDER else 99, f.stem)):
        if f.stem == 'index' or f.stem.startswith('pool'):
            continue
        q = json.loads(f.read_text(encoding='utf8'))
        out.append(record(f.stem, q, facts.get(f.stem), f'res://maps/preview/{f.stem}.png'))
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


STORE = 52                  # random maps that travel with the game, half of them for two


def fill_store(many=STORE):
    """maps/pool_NN.json and their list maps/pool.json: ready random maps for computers without Python. No two alike and none like a map of the game."""
    taken = {v[0] for v in SET.values()}
    out = []
    with ProcessPoolExecutor(4) as pool:
        for seats, words, need in ((2, (), many // 2), (4, ('turn4',), many // 2 - 8), (4, ('cross',), 8)):
            # every kind of drive and every ground in turn, the rest by lot
            free = [q for q in every(seats) if all(w in q for w in words) and '.'.join(q) not in taken]
            dice = random.Random(640 + len(out))
            dice.shuffle(free)
            kinds, grounds, names = sorted({q[1] for q in free}), sorted({q[4] for q in free}), []
            for turn in range(200):
                fit = [q for q in free if q[1] == kinds[turn % len(kinds)] and q[4] == grounds[(turn + turn // len(kinds)) % len(grounds)] and '.'.join(q) not in names]
                if fit:
                    names.append('.'.join(fit[0]))
            got = 0
            for at in range(0, len(names), 4):
                part = names[at:at + 4]
                for name, (s, data, facts, _) in zip(part, pool.map(luck, [(n, 7000 + at + i) for i, n in enumerate(part)])):
                    if data is None or got >= need:
                        continue
                    got += 1
                    ident = f'pool_{len(out) + 1:02d}'
                    data['title'] = f"{data['title']} · {EPITHET[data['layers'][3]]}"
                    save(ident, data)
                    from .draw import thumb
                    thumb(data, 400).save(MAPS / 'preview' / f'{ident}.png', optimize=True)
                    out.append(record(ident, data, facts, f'res://maps/preview/{ident}.png'))
                    print(ident, name, s, flush=True)
                if got >= need:
                    break
    (MAPS / 'pool.json').write_text(json.dumps(dict(maps=out), ensure_ascii=False, indent=1) + '\n', encoding='utf8', newline='\n')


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
    # the map of bases: a second way into the home (from the low ground, then from the second floor), a home lower than it should be...
    def dig(d, cell, size, down): d['ramps'].append({'cell': cell, 'size': size, 'down': down})
    def side_door(d):
        d['levels'] = [row[:20] + '1' * 5 + row[25:] if 3 <= z < 6 else row for z, row in enumerate(d['levels'])]      # a shelf of the second floor beside the home
        dig(d, [-13, -29], [1, 3], '+x'); dig(d, [-7, -29], [5, 3], '+x')
    def back_door(d): dig(d, [-28, -18], [3, 5], '+z')
    def second_exit(d): dig(d, [-28, -4], [3, 5], '+z')
    def lower(d): d['levels'] = [row.replace('2', '1') for row in d['levels']]
    def short(d): d['ores'] = [q for q in d['ores'] if q['at'] != d['ores'][0]['at']]
    def two_points(d): d['objects'].append({'at': [0, 10]})
    missed = 0
    jobs = []
    for name, harm, what in (('four', no_ways, 'нет мостов и бродов'), ('delta', no_ways, 'нет мостов и бродов'), ('crater', one_way, 'сняты спуски'), ('canyon', poorer, 'у одного нет огромной залежи'),
                             ('four', rich_twice, 'две бесконечные'), ('delta', aside, 'бесконечная сдвинута'), ('canyon', crowded, 'база завалена камнями'), ('pass', buried, 'залежь обложена скалами'),
                             ('four', bad_road, 'дорога сквозь реку'), ('bases', side_door, 'в дом второй вход, с горки снаружи'), ('bases', back_door, 'из дома два спуска'),
                             ('bases', second_exit, 'из второй базы два выхода'), ('bases', lower, 'дом не на третьем этаже'), ('bases', short, 'у дома нет одной залежи'),
                             ('bases', two_points, 'две точки захвата')):
        d = load(name)
        harm(d)
        jobs.append((name, what, d))
    with ProcessPoolExecutor(4) as pool:
        for (name, what, _), (bad, _) in zip(jobs, pool.map(inspect, [q[2] for q in jobs])):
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
            for (name, (choice, seed, *other)), (data, bad, facts) in zip(jobs.items(), pool.map(make, *zip(*[v[:2] for v in jobs.values()]))):
                if other:
                    data['title'] = other[0]
                print(name, choice, seed, 'ok' if not bad else 'REFUSED: ' + '; '.join(bad), facts)
                if not bad:
                    save(name, data)
                    fresh[name] = facts
        index(fresh)
    elif args[0] == 'pool':
        fill_store(int(args[1]) if len(args) > 1 else STORE)
    elif args[0] == 'spoil':
        spoil()
    elif args[0] == 'index':
        index()


if __name__ == '__main__':
    main(sys.argv[1:])
