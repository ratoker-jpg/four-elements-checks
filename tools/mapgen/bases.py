"""Maps of bases on three floors. Every side has a home, a second base and more of them out in the open.

A plan (PLANS) is data, one seat of it in the north-west corner, cells of 4 m, the rest comes from the symmetry:
  home      outline of the third floor, one ramp down, to the second base and nowhere else
  floor     outlines of the second floor: the second base with its only way out, the mountain of the fourth
  ramps     (middle of the upper edge, where it goes down, wide); the first is the way out of the home, the second that of the second base
  bases     (place, where the deposits lie in degrees, raw in all, is it rich). The first is the headquarters, the second the next one,
            the third, the fourth and the fifth follow as they are numbered in docs/31
  roads, ring   roads through the ramps by their number; big stones round the point in the middle
Another map: another plan, the checks below say whether it holds. The stock stands in the map file, "stock" of every deposit:
rts/deposits.gd then counts nothing anew (neither home_stock nor stock_groups)."""
import math
import numpy as np
from scipy import ndimage
from .check import ACROSS, BODY, EDGE, LANE, THIRD, WORK, Net, Raster, gate_of, reach, spline, two_ways
from .land import Land, turned

ARC = 5.2                   # cells from the middle of a base to its deposits
GAP = 2.2                   # metres between the rims of two of them: closer, and decor.py would push them about
RICH = [('small', 2), ('medium', 4), ('small', 2), ('large', 7), ('small', 2), ('medium', 4), ('small', 2)]      # class and share of the stock
PLAIN = [('small', 2), ('medium', 4), ('small', 2), ('medium', 4), ('small', 2), ('medium', 4), ('small', 2)]
MIDDLE = 8.2                # metres a second of a middle hull (Hunter of the first level) on the road

PLANS = dict(bases=dict(
    title='Плато', biome='green', half=32, symmetry='turn2',
    idea='Три этажа и пять баз у каждого. Дом на горе, вниз один спуск, через вторую базу. В середине одна точка.',
    home=[(-40, -40), (-13.5, -40), (-13.5, -31), (-11.5, -28), (-12.5, -21), (-15, -18), (-15, -16), (-40, -16)],
    floor=[[(-40, -18), (-13, -21.5), (-10, -19.5), (-8, -15.5), (-8, -7.6), (-12.5, -4.4), (-20.5, -2.5), (-40, -2)],
           [(-2, -40), (12, -40), (12, -31), (14, -28), (13, -22.5), (18, -16.5), (17.8, -9.5), (11, -6.4), (5, -7.8), (5, -14), (1, -20), (-2, -26)]],
    ramps=[((-17.5, -18), '+z', 3), ((-9, -10), '+x', 4), ((5, -16.5), '-x', 3), ((17, -11.5), '+x', 3), ((7.5, -9), '+z', 3)],
    bases=[((-24.5, -24.5), 200, 3000, False), ((-24, -9), 180, 3000, False), ((-24, 6), 192, 4000, True), ((5, -24), 270, 3000, False), ((24, -24), 315, 4000, True)],
    roads=[[(-24.5, -20.9), (-22.3, -19.9), 0, (-16.6, -10.8), (-13, -10), 1, (-.9, -6.4), (0, 0)],
           [(-2.4, -10), (-3.6, -6.3), (-9.6, -1.6), (-16.5, 2.4), (-20.6, 5.4)],
           [(-2.4, -10), (-2.2, -14.6), 'up', 2, (7, -19.4), (6, -21.4)],
           [(7.4, -18), (11.6, -14.4), 3, (24.8, -12.8), (25.4, -16), (24, -20.4)],
           [(8, -14), 4, (5.2, -1.6), (0, 0)],
           [(23.6, -11.5), (24, -9), (22.9, -6.6), (20.6, -5.4)]],
    ring=(21., 3.1),
    # brief 462, places to lie in wait: groves between a road and a cliff (kind, place, radius) and behind them the lairs, where the
    # scattered trees give way and five tanks find room. They come last, so the rest of the map stays as it was.
    #   1, 2  both sides of the road to the third base     3  the road from the second base to the middle
    #   4     the foot of the way out of the second base   5  the road between the fourth and the fifth base
    groves=[('pines', -20.6, 1.7, 1.), ('pines', -18.6, .5, 1.2), ('grove', -16.3, -.8, 1.2), ('pines', -13.8, -2.1, 1.2), ('grove', -12.1, -3.3, .8),
            ('pines', -18.2, 5.7, 1.2), ('pines', -16.3, 4.5, 1.2), ('pines', -14.2, 3.6, 1.),
            ('pines', .9, -7.6, 1.), ('grove', 1.5, -5.6, 1.), ('pines', 3.3, -4.7, .8), ('pines', .8, -11.4, 1.1), ('pines', .9, -13.4, 1.),
            ('grove', -4.5, -14.4, 1.), ('pines', -4.5, -16.4, 1.2),
            ('pines', 22.6, -15., 1.2), ('grove', 22.6, -17.4, 1.3), ('pines', 21.4, -19.4, 1.1)],
    lairs=[(-18.5, -1.7, .9), (-16.4, -2.8, .9), (-14.2, 6., 1.3), (-12.2, 5.8, .9), (-16.3, 7., 1.1), (3.2, -9.3, 1.3), (3.1, -7.1, 1.2),
           (-7., -14.8, 1.4), (-6.6, -13., 1.2), (20.1, -15.8, 1.4), (20.1, -17.6, 1.4)]))


def inside(points):
    """Is the place in the outline?"""
    def f(x, z):
        odd = False
        for (ax, az), (bx, bz) in zip(points, points[1:] + points[:1]):
            if (az > z) != (bz > z) and x < ax + (z - az) / (bz - az) * (bx - ax):
                odd = not odd
        return odd
    return f


def draw_bases(name, seed):
    from .decor import finish
    p = PLANS[name]
    L = Land(name, seed, p['half'], p['symmetry'], p['biome'], p['title'], ['1x1'], p['idea'])
    L.crowns.append(inside(p['home']))
    L.shapes.extend(inside(q) for q in p['floor'])
    ways = [L.ramp(top, down, 5, wide) for top, down, wide in p['ramps']]
    for road in p['roads']:
        line, up = [], False
        for q in road:
            if q == 'up':
                up = True
            elif isinstance(q, int):
                line += ways[q][::-1] if up else ways[q]
                up = False
            else:
                line.append(q)
        L.road(*line, width=1.15)
    L.bases = p['bases']
    (x, z), *_ = p['bases'][0]
    L.hq = (x, z, 0)
    L.keep = []
    for i, ((x, z), middle, _, rich) in enumerate(p['bases']):
        row = RICH if rich else PLAIN
        wide = [ACROSS[kind] * .53 for kind, _ in row]
        along = [sum(wide[j] + wide[j + 1] + GAP for j in range(k)) for k in range(len(row))]
        for k, (kind, _) in enumerate(row):
            a = math.radians(middle) + (along[k] - along[-1] / 2) / (ARC * 4)
            far = ARC + (.12 if kind != 'small' else -.1) + L.jig(.05)
            L.ore(kind, (x + math.cos(a) * far, z + math.sin(a) * far))
        # the yard of the base: a little away from the deposits, no stone and no tree on it
        a = math.radians(middle)
        L.keep.append((x - math.cos(a) * (2. if i < 2 else 1.), z - math.sin(a) * (2. if i < 2 else 1.), 9.5 if i < 2 else 7.))
        L.yards.append((x + math.cos(a) * 2.6, z + math.sin(a) * 2.6, 1.5, 1.5))
    L.keep.append((-17.5, -12, 5.))                      # where the army of the second base gathers
    L.keep.append((0, 0, 4.))
    L.yards.append((0, 0, 3.6, 3.6))
    far, big = p['ring']
    for a in range(4):                                   # half of them, the other half are their twins
        t = math.radians(a * 45 + 10)
        x, z = math.cos(t) * far / 4, math.sin(t) * far / 4
        L.stones.append((x, z, big * L.rng.uniform(.85, 1.05), [4, 7, 3, 7][a]))
        for _ in range(3):
            q = L.rng.random() * 6.28
            L.stones.append((x + math.cos(q) * big * .24, z + math.sin(q) * big * .24, big * L.rng.uniform(.18, .36), L.rng.randrange(8)))
    L.want, L.sites, L.woods = [('tiny', 0)], {}, 30
    L.belt_count, L.flowers = 330, 150
    data = finish(L)
    data['ores'] = [q for q in data['ores'] if q['class'] != 'endless']
    for kind, x, z, rad in p.get('groves', []):
        data['groups'].append(dict(kind=kind, at=[x, z], radius=rad))
    away = [(q, o) for x, z, o in p.get('lairs', []) for q in L.images((x, z))]
    data['belts'] = [b for b in data['belts'] if all(math.dist(b, q) > o for q, o in away)]
    data['bases'] = []
    for n, ((x, z), _, stock, rich) in enumerate(p['bases']):
        share = dict(RICH if rich else PLAIN)
        for i, t in enumerate(L.group):
            at = turned(t, (x, z))
            own = [q for q in data['ores'] if math.dist(q['at'], at) < ARC + 1.5]
            whole = sum(share[q['class']] for q in own)
            for q in own:
                q['stock'] = round(stock * share[q['class']] / whole / 10) * 10
            if own:
                own[len(own) // 2]['stock'] += stock - sum(q['stock'] for q in own)
            data['bases'].append(dict(at=[round(at[0], 3), round(at[1], 3)], n=n + 1, seat=i, stock=stock))
    data['objects'] = [dict(at=[0, 0])]
    data['layers'] = [p['symmetry'], 'bases', 'floors', 'bases', p['biome']]
    data['views'] = dict(home=[x + 2 for x in p['bases'][0][0]], second=list(p['bases'][1][0]), center=[0, 0])
    return data


# ---------------------------------------------------------------- the check
# 2x2 cells each. gate: with 2x2 free cells before one side; post: a turret, one cell
WANTS = {1: dict(gate=5, house=5, post=2), 2: dict(gate=6, house=4, post=2), 3: dict(gate=3, house=0, post=2), 4: dict(gate=3, house=0, post=2), 5: dict(gate=3, house=0, post=2)}


def fits(r, base, seats):
    """What of WANTS finds a place round the base: outpost, separators, factories (a gate before each), other houses, turrets."""
    s = r.kind.shape[0]
    o = s // 2
    bad = (r.wall < 1.6) | (r.stuff < .6) | (r.water < 1.6) | (r.trees < .6)
    shut = bad.reshape(s, 4, s, 4).any((1, 3))
    x0, z0 = base['at']
    shut |= r.kind != r.kind[int(math.floor(z0)) + o, int(math.floor(x0)) + o]
    shut[:1], shut[-1:], shut[:, :1], shut[:, -1:] = True, True, True, True
    # the road of the army stays free
    lane = (r.road < -.6).reshape(s, 4, s, 4).any((1, 3))
    lane[int(z0) + o - 3:int(z0) + o + 3, int(x0) + o - 3:int(x0) + o + 3] = False
    if base['n'] == 1:
        h = seats[base['seat']]
        hx, hz = int(math.floor(h['at'][0])) + o, int(math.floor(h['at'][1])) + o
        shut[hz - 2:hz + 3, hx - 2:hx + 3] = True
        d = (round(math.sin(math.radians(h['yaw']))), round(math.cos(math.radians(h['yaw']))))
        for i in range(2, 5):
            for j in range(-1, 2):
                shut[hz + d[1] * i + d[0] * j, hx + d[0] * i + d[1] * j] = True
    taken, free = shut | lane, ~shut
    got = dict(gate=0, house=0, post=0)
    far = 12.5 if base['n'] < 3 else 9.
    spots = sorted((math.hypot(x + 1 - o - x0, z + 1 - o - z0), z, x) for z in range(1, s - 2) for x in range(1, s - 2) if math.hypot(x + 1 - o - x0, z + 1 - o - z0) < far)
    want = WANTS[base['n']]
    for _, z, x in spots:
        if got['gate'] < want['gate'] and not taken[z:z + 2, x:x + 2].any():
            for dz, dx in ((2, 0), (-2, 0), (0, 2), (0, -2)):
                a = (slice(z + dz, z + dz + 2), slice(x + dx, x + dx + 2))
                if z + dz >= 0 and x + dx >= 0 and free[a].all() and free[a].shape == (2, 2):
                    got['gate'] += 1
                    taken[max(0, z - 1):z + 3, max(0, x - 1):x + 3] = True
                    free[z:z + 2, x:x + 2] = False
                    taken[a] = True
                    break
    for _, z, x in spots:
        if got['house'] < want['house'] and not taken[z:z + 2, x:x + 2].any():
            got['house'] += 1
            taken[max(0, z - 1):z + 3, max(0, x - 1):x + 3] = True
        elif got['house'] >= want['house'] and got['post'] < want['post'] and not taken[z, x]:
            got['post'] += 1
            taken[z, x] = True
    return got


def mask_of(net, ramps):
    """Path nodes on these ramps."""
    n = net.size
    zz, xx = np.mgrid[0:n, 0:n]
    x, z = ((xx + .5) * 2 - net.r.half) / 4, ((zz + .5) * 2 - net.r.half) / 4
    m = np.zeros((n, n), bool)
    for q in ramps:
        a, b = q['cell'], q['size']
        m |= (x > a[0]) & (x < a[0] + b[0]) & (z > a[1]) & (z < a[1] + b[1])
    return m


def without(net, mask):
    other = Net.__new__(Net)
    other.r, other.open, other.size, other.cost = net.r, net.open, net.size, net.cost
    other.build(net.open & ~mask)
    return other


def inspect_bases(data):
    bad, facts = [], {}
    r = Raster(data)
    seats, bases = data['seats'], data['bases']
    say = lambda wrong, words: bad.append(words) if wrong and words not in bad else None
    if r.broken_ramps:
        bad.append('спуск не соединяет соседние этажи')
        facts['ramps'] = r.broken_ramps[:3]
    say(data['size'][0] > 90, 'больше 90 клеток: следам гусениц не хватит памяти видеокарты')
    say(len(data['ores']) > 96, 'залежей больше 96')
    say(any(q['class'] == 'endless' for q in data['ores']), 'есть бесконечная залежь')
    say([q['at'] for q in data.get('objects', [])] != [[0, 0]], 'точка захвата не одна или не в центре')
    loose, tight, sure = Net(r, r.room(False), BODY), Net(r, r.room(True), LANE), Net(r, r.room(False), WORK)
    n, o = loose.size, data['size'][0] // 2
    gates = [gate_of(s) for s in seats]
    trees = [loose.from_place(g) for g in gates]
    if any(t is None for t in trees):
        return bad + ['выезд с базы закрыт'], facts
    cell = lambda p: (int(math.floor(p[1])) + o, int(math.floor(p[0])) + o)
    # every floor in one piece: which one is under a path node, and what stands on the same one
    spots = np.zeros_like(r.kind)
    for level in (THIRD, 1):
        part, _ = ndimage.label(r.kind == level)
        spots[part > 0] = part[part > 0] + spots.max()
    under = np.kron(spots, np.ones((2, 2), int))
    facts['exits'] = []
    doors, feet = [], []
    for i, s in enumerate(seats):
        home = spots[cell(s['at'])]
        second = spots[cell(next(b['at'] for b in bases if b['seat'] == i and b['n'] == 2))]
        say(r.kind[cell(s['at'])] != THIRD, 'дом не на третьем этаже')
        say(r.kind[cell(next(b['at'] for b in bases if b['seat'] == i and b['n'] == 2))] != 1, 'вторая база не на втором этаже')
        top, out = [], []
        for q, head in zip(r.ramps, r.head):
            d = dict([('+x', (1, 0)), ('-x', (-1, 0)), ('+z', (0, 1)), ('-z', (0, -1))])[q['down']]
            c = (q['cell'][0] + q['size'][0] / 2, q['cell'][1] + q['size'][1] / 2)
            up = (c[0] - d[0] * (q['size'][0] / 2 + .5), c[1] - d[1] * (q['size'][1] / 2 + .5))
            down = (c[0] + d[0] * (q['size'][0] / 2 + 2), c[1] + d[1] * (q['size'][1] / 2 + 2))
            if spots[cell(up)] == home:
                top.append(q)
                say(spots[cell(down)] != second, 'спуск из дома ведёт не во вторую базу')
            elif spots[cell(up)] == second:
                out.append(q)
                feet.append((down[0] * 4, down[1] * 4))
        facts['exits'].append([len(top), len(out)])
        say(len(top) != 1, 'в дом не один путь')
        say(len(out) != 1, 'из второй базы не один выход')
        # the same asked of the paths: with the ramp shut nobody leaves the home, with the other shut nobody leaves both bases
        for shut, held, words in ((top, {home}, 'в дом есть путь в обход спуска'), (out, {home, second}, 'к дому есть путь мимо второй базы')):
            t = without(loose, mask_of(loose, shut)).from_place(gates[i])
            if t is None:
                bad.append('выезд с базы закрыт')
                continue
            got = np.isfinite(t[0]).reshape(n, n)
            inner = mask_of(loose, top) if shut is out else np.zeros((n, n), bool)
            say((got & ~inner & ~np.isin(under, list(held)) & ~mask_of(loose, shut)).any(), words)
        doors.append(out)
    # two wide ways from one door to the other, and the time between the headquarters
    if len(feet) == len(seats):
        ways = two_ways(tight, feet[0], feet[1])
        facts['ways_m'] = {'0-1': [round(v) for v in ways]}
        say(len(ways) < 2, 'между выходами меньше двух широких путей')
    p = loose.path(trees[0], loose.node(gates[1]))
    if p is None:
        return bad + ['базы не соединены'], facts
    facts['hq_m'] = round(loose.meters(p))
    facts['middle_s'] = round(loose.meters(p) / MIDDLE, 1)
    from .check import PACE
    facts['wasp_s'] = {'0-1': round(loose.meters(p) / PACE, 1)}
    # the way to every base of one's own, the stock of it, the yard of it
    facts['bases_m'], facts['sites'], raw = {}, {}, {}
    safe = [sure.from_place(g) for g in gates]
    for b in bases:
        t = trees[b['seat']]
        at = (b['at'][0] * 4, b['at'][1] * 4)
        k = loose.node(at if b['n'] > 1 else gates[b['seat']])
        facts['bases_m'].setdefault(b['n'], []).append(round(float(t[0][k])) if k is not None and np.isfinite(t[0][k]) else -1)
        own = [q for q in data['ores'] if math.dist(q['at'], b['at']) < ARC + 1.5]
        raw.setdefault(b['n'], []).append(sum(q.get('stock', 0) for q in own))
        say(any('stock' not in q for q in own) or raw[b['n']][-1] != b['stock'], 'запас базы не тот, что записан')
        for q in own:
            p4 = (q['at'][0] * 4, q['at'][1] * 4)
            say(r.kind[cell(q['at'])] != r.kind[cell(b['at'])], 'залежь не на этаже своей базы')
            say(safe[b['seat']] is None or reach(sure, safe[b['seat']], p4, q['class'])[1] < 3, 'залежь заперта')
            say(r.wall[int(p4[1] + r.half), int(p4[0] + r.half)] < ACROSS[q['class']] * .53 + EDGE - .5, 'залежь вплотную к скале')
            rim = (data['size'][0] / 2 - max(abs(q['at'][0]), abs(q['at'][1]))) * 4
            say(rim < ACROSS[q['class']] * .53 + EDGE, 'залежь у самого края карты')
            # the harvesters keep to their side: the road of the army leaves the base elsewhere
            say(r.road[int(p4[1] + r.half), int(p4[0] + r.half)] < ACROSS[q['class']] * .53 + 5, 'залежь на дороге армии')
        got, want = fits(r, b, seats), WANTS[b['n']]
        facts['sites'].setdefault(b['n'], []).append(list(got.values()))
        say(any(got[k] < want[k] for k in want), f'базе {b["n"]} не хватает места')
    facts['raw'] = raw
    for i, v in facts['bases_m'].items():
        say(min(v) < 0, f'до базы {i} нет дороги')
        say(max(v) - min(v) > .03 * max(v) + 2, f'до базы {i} у сторон разная дорога')
    say(any(len(set(v)) > 1 for v in raw.values()), 'сырьё поделено не поровну')
    say(sum(len([q for q in data['ores'] if math.dist(q['at'], b['at']) < ARC + 1.5]) for b in bases) != len(data['ores']), 'залежь ничья')
    broken, where = 0, []
    for q in data['roads']:
        for c in spline(q['points'], .5):
            x, z = int(c[0] * 4 + r.half), int(c[1] * 4 + r.half)
            if 3 <= x < r.n - 3 and 3 <= z < r.n - 3 and (r.wall[z, x] < 2.4 or r.stuff[z, x] < .5):
                broken += 1
                where.append((round(float(c[0]), 1), round(float(c[1]), 1)))
    facts['road_faults'] = broken
    if broken:
        facts['faults_at'] = where[:12]
    say(broken > 2, 'дорога упирается в скалу, воду или залежь')
    return bad, facts
