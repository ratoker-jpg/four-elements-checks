"""Rules of the maps. A recipe lays out one seat (north-west) and calls the helpers of land.py; the seed moves the points."""
import math
from .land import Land
from .check import spline

INF = 1e9


def box(x0, z0, x1, z1, cut=3.):
    """High ground: a rectangle with its corners cut off."""
    def f(x, z):
        if not (x0 < x < x1 and z0 < z < z1):
            return False
        return min(x - x0, x1 - x) + min(z - z0, z1 - z) > cut
    return f


def corner(n, w, h, cut=4.):
    """High ground in the north-west corner of the map; only the inner corner is cut."""
    return lambda x, z: x < -n + w and z < -n + h and (-n + w - x) + (-n + h - z) > cut


def base(L, few=False, yaw=0):
    """Headquarters in the corner, with the same deposits behind it on every map."""
    n = L.half
    c = lambda x, z: (-n + x, -n + z)
    L.hq = (-n + 9.5, -n + 8.5, yaw)
    L.ore('large', c(3, 4.4))
    L.ore('medium', c(6.4, 2.6), c(2.8, 8.4))
    L.ore('small', c(1.5, 6.5), c(4.5, 1.5), c(2.5, 11.5), *([] if few else [c(9.5, 1.5)]))
    L.ore('tiny', c(1.5, 10.5), c(1.5, 13.5), c(11.5, 1.5), c(13.5, 1.5), *([] if few else [c(4.5, 12.5)]))
    L.yards.append((-n + 5.3, -n + 6.6, 1.5, 1.2))
    h = L.hq
    L.road((h[0] - .5, h[1] + 3.6), (h[0] - 4, h[1] + 2.6), (h[0] - 4.9, h[1] + .6), (h[0] - 4.2, h[1] - 1.3))
    return h


def reserve(L, p, away=(0, -1), few=False):
    """The rich place outside the base: a huge deposit with company. away: from the road to the rock behind."""
    a, s = away, (-away[1], away[0])
    q = lambda u, v: (p[0] + s[0] * u + a[0] * v, p[1] + s[1] * u + a[1] * v)
    L.ore('huge', q(0, 0))
    L.ore('medium', q(-3.7, .8), q(3.7, .8))
    L.ore('small', q(-5.4, -1.2), q(5.4, -1.2), *([] if few else [q(3.4, -2.6)]))
    y = q(0, -3.1)
    L.yards.append((y[0], y[1], *((3., 1.) if s[0] else (1., 3.))))
    return q(0, -3.6)


def over(L, river, p, kind, **o):
    """A crossing square to the stream at the point of it nearest to p. Returns the road over it."""
    line = spline(river['points'])
    i = min(range(1, len(line) - 1), key=lambda k: math.dist(line[k], p))
    d = line[i + 1] - line[i - 1]
    a = math.degrees(math.atan2(d[0], -d[1])) % 180
    at = (float(line[i][0]), float(line[i][1]))
    if kind == 'bridge':
        a = o.get('angle', round(a / 15) * 15 % 180)
        return L.bridge(at, a, o.get('long', 6.5))
    L.fords.append(dict(at=at, angle=a, width=o.get('wide', 4.)))
    v = (math.cos(math.radians(a)), math.sin(math.radians(a)))
    far = river['width'] / 2 + 2.2
    return [(at[0] - v[0] * far, at[1] - v[1] * far), at, (at[0] + v[0] * far, at[1] + v[1] * far)]


# ---------------------------------------------------------------- two seats
def canyon(seed):
    L = Land('canyon', seed, 30, 'turn2', 'sand', 'Каньон', ['1x1'], 'Узкие проходы между столами. Кто наверху, тот видит и бьёт первым.')
    n, j = L.half, L.near
    h = base(L)
    east = L.ramp((-11, -19.5), '+x')
    south = L.ramp((-16.5, -12), '+z')
    e, s = east[-1], south[-1]
    a, b, c = j((3, -19)), j((13.5, -13)), j((18.5, -3))
    link, mid = j((8.3, -11.5), .4), j((-9, -4.2))
    skirt = [e, j((-6.2, -13), .5), j((-10.3, -8.4), .5), s]
    # a gully to the rim of the map: the base table must not run on into the rocks behind it
    gully = [s, j((-22.5, -7.4), .5), (-n - 1, -8)]
    lanes = [(gully, 2.1), ([e, a, b, c, (16.5, 7), (16.5, 5.4)], 2.5), ([s, mid, (-4.5, -2), (0, 0)], 2.4), ([a, (7.6, -17), link, (5, -5), (0, 0)], 2.3), (skirt, 2.2)]
    ore_at = j((3.2, -25.2), .5)
    pond = j((18.5, -17.5), .7)
    pools = [((0, 0), 6.6), (ore_at, 5.2), (pond, 4.6), (j((-1.5, -21.5)), 3.4), (mid, 4.), (c, 3.8)]
    dense = [(spline(p, .4), w) for p, w in lanes]

    def low(x, z):
        k = .55 * L.noise.at(x, z, .33)
        return any(((q[:, 0] - x) ** 2 + (q[:, 1] - z) ** 2).min() < (w + k) ** 2 for q, w in dense) or any((x - p[0]) ** 2 + (z - p[1]) ** 2 < (r + k) ** 2 for p, r in pools)
    home = corner(n, 19, 18)
    L.shapes.append(lambda x, z: home(x, z) or home(-x, -z) or not (low(x, z) or low(-x, -z)))
    # the watch post over the middle
    post = L.ramp((round(link[0] - 1.7) - 5, round(link[1]) + .5), '+x', 5)
    L.road(post[0], post, (link[0], round(link[1]) + .5))
    L.yards.append((post[0][0] - 1.4, post[0][1], 1.6, 1.6))
    L.road((h[0] + .5, h[1] + 3.6), (h[0] + 4, -19.5), east, a, b, c, (16.6, 5.5), [(16.5, 7)])
    L.road((h[0], h[1] + 3.6), (-16.5, -15.6), south, mid, (-4.6, -2.2), (-2.2, -1.2))
    L.road(a, (7.4, -16.5), link, (5.2, -5.4), (1.8, -2.))
    L.road(*skirt)
    L.rivers.append(dict(width=2.6, points=[(pond[0] - 1.2, pond[1] - 1.), pond, (pond[0] + 1.3, pond[1] + .6)]))
    way = reserve(L, ore_at)
    L.road(way, (a[0], a[1] - .6))
    L.sites = dict(large=[(-9.5, -6.8), (17, -8)])
    L.look = dict(center=(0, 0))
    L.yards.append((0, 0, 3.3, 3.3))                  # trodden all round the common deposit
    L.belt_count, L.flowers = 240, 70
    return L


def delta(seed):
    L = Land('delta', seed, 34, 'turn2', 'green', 'Дельта', ['1x1'], 'Река разошлась на рукава. Броды повсюду, но вода замедляет.')
    n, j = L.half, L.near
    h = base(L)
    moat = dict(width=1.7, points=[(-n - 2, -10), j((-27, -9.4)), j((-18.5, -10.6)), j((-12.6, -15.5)), j((-11.6, -23)), (-12.5, -n - 2)])
    split = j((-26, 18), .6)
    upper = dict(width=1.9, points=[split, j((-17.5, 5.6)), j((-7.5, -6.4)), j((4, -12.6)), j((16, -14)), (-split[0], -split[1])])
    main = dict(width=2.1, points=[(-n - 2, 27), (-30, 22.5), split, j((-16.5, 10.6), .6), (-8.5, 4.4), (-3.6, 1.6), (0, 0)],
                swell=[dict(at=(0, 0), add=3.2, inner=1.8, outer=7.6)])
    main['points'] += [(-x, -z) for x, z in main['points'][-2::-1]]
    L.rivers += [moat, upper, main]
    L.fords.append(dict(at=(0, 0), angle=round(math.degrees(math.atan2(8.5, 4.4))) % 180, width=11., island=2.65, across=8.5))
    gate_e = over(L, moat, (-11.6, -22), 'bridge', long=6)
    gate_s = over(L, moat, (-23, -10), 'ford', wide=4.5)
    up_b = over(L, upper, (2, -12), 'bridge')
    up_f = over(L, upper, (-12.6, -.4), 'ford', wide=4.5)
    mid_f = over(L, main, (up_f[1][0] + 1.2, up_f[1][1] + 7.4), 'ford', wide=4.)
    order = lambda line, near: line if math.dist(line[0], near) < math.dist(line[-1], near) else line[::-1]
    # a table of rock over the reserve: the only height here
    L.shapes.append(box(15, -n - 5, 26, -24, 3.))
    post = L.ramp((15, -28.5), '-x', 4)
    L.road(post[0], post, (8., -27.4), (7., -22.4))
    L.yards.append((18.5, -28.5, 1.8, 1.8))
    fork = j((-3.5, -20.5))
    L.road((h[0] + .5, h[1] + 3.6), (h[0] + 4, h[1] + 4), order(gate_e, (-20, -22)), fork, order(up_b, fork), (4.4, -5.6), (2.8, -4.2))
    L.road((h[0], h[1] + 3.6), (h[0] + .3, -17), order(gate_s, (-23, -20)), (-20, -4.2), order(up_f, (-20, -5)), order(mid_f, (-14, 0)), (-6.4, 9.6), (-3., 9.))
    L.road(fork, (6, -22.5), (12, -20.5), (20, -19.5))
    L.road((4.4, -5.6), (9, -7.4), (12.6, -5.8))
    way = reserve(L, j((-1., -28.5), .5))
    L.road(way, fork)
    L.yards.append((20.5, -19.3, 2.2, 1.3))
    L.sites = dict(large=[(-2.5, -8.2)], medium=[(23.5, -20.5)])
    L.look = dict(center=(0, 0))
    L.belt_count, L.flowers = 250, 190
    return L


# ---------------------------------------------------------------- four seats
def four(seed):
    L = Land('four', seed, 45, 'turn4', 'green', 'Четыре стороны', ['ffa', '2x2', '1x2'], 'Река делит землю крестом. Все дороги сходятся у общего кристалла.')
    n, j = L.half, L.near
    h = base(L, True)
    L.shapes.append(corner(n, 20, 19))
    east = L.ramp((-25, -38.5), '+x')
    south = L.ramp((-37.5, -26), '+z')
    arm = dict(width=2.1, points=[(0, 0), (.6, -5), j((1.6, -9.5), .5), j((-.6, -15), .6), j((.6, -22), .5), j((2.2, -31)), j((0, -38)), (0, -n - 2)],
               swell=[dict(at=(0, 0), add=3.4, inner=2., outer=8.)])
    L.rivers.append(arm)
    L.fords.append(dict(at=(0, 0), angle=90, width=11.6, island=2.65, round=True))
    span = over(L, arm, (0, -12.4), 'bridge', angle=0)
    span = span if span[0][0] < span[-1][0] else span[::-1]
    # the hill in the middle of every quarter turns the roads aside
    x0, z0 = -21 + round(L.jig(1)), -31 + round(L.jig(1))
    L.shapes.append(box(x0, z0, -7, -10, 3.5))
    L.shapes.append(box(-31 + round(L.jig(.7)), -18, -23, -9, 2.5))
    post = L.ramp((-13.5, -15), '+z')
    L.road(post[0], post, (-13., -7.4))
    L.yards.append((-13.5, -18.5, 1.9, 1.9))
    bend, turn = j((-8.4, -34.5), .5), ((-3.4, -27), (-4.2, -18))
    L.road((h[0] + .5, h[1] + 3.6), (h[0] + 5, h[1] + 1.2), east[0], *east[1:], bend, *turn, (-5.5, -14.6), span)
    L.road((h[0], h[1] + 3.6), (-37.2, -30), south, j((-35.4, -14), .5), (-31.5, -6.8), (-23, -5.9), (-12.5, -7.2), (-6.4, -5.2), (-4.6, -3.6))
    L.road((-5.5, -14.6), (-5.9, -10.), (-6.4, -5.2))
    way = reserve(L, j((-10., -40.6), .3), few=True)
    L.road(way, bend)
    L.sites = dict(large=[(-38.5, -10)])
    L.look = dict(center=(0, 0))
    L.belt_count, L.flowers = 560, 330
    return L


def crater(seed):
    L = Land('crater', seed, 45, 'turn4', 'ash', 'Кратер', ['ffa', '2x2', '1x2'], 'Базы сидят на кромке. Всё богатство внизу, в чаше, у всех на виду.')
    n, j = L.half, L.near
    h = base(L, True)
    rim = 27.5 + L.jig(.5)
    L.edge = 6.6                                  # the gorges are narrow: deposits there keep to the middle
    wall = [L.jig(.9) for _ in range(5)]

    def edge(x, z):
        """Radius of the bowl, a little uneven; the same in all quarters because every sector is asked in turn."""
        a = math.atan2(z, x) * 4
        return rim + .8 * math.sin(a + wall[0]) + .6 * math.sin(2 * a + wall[1])

    def high(x, z):
        r = math.hypot(x, z)
        if r < edge(x, z):
            return False
        if math.hypot(x + 10.5, z + 23.5) < 3.4:
            return False                            # level ground at the foot of the ramp
        return not (abs(x + .4 * math.sin(z * .4)) < 5.3 or abs(z + .4 * math.sin(x * .4)) < 5.3)
    L.shapes.append(lambda x, z: all(high(*p) for p in L.images((x, z))))
    # both ways down start on the arm of the rim that points at the next seat
    gorge = L.ramp((-9, -36.5), '+x', 5)
    bowl = L.ramp((-10.5, -30), '+z', 5)
    fork = j((-22, -35), .6)
    L.road((h[0] + .5, h[1] + 3.6), (h[0] + 5, h[1] + 2.5), fork, (-14, -36.4), gorge, (-1.2, -33.5), (-.4, -27), j((1.2, -20), .5), (1.8, -11.5), (.5, -6.5), (0, -2.4))
    L.road(fork, (-14, -34), (-10.6, -33.), bowl, j((-10, -18), .5), j((-7.4, -10.5), .5), (-4.6, -5.2), (-1.8, -1.9))
    L.road((-10, -18), j((-17, -12), .5), (-18, -10.))
    L.yards.append((-22, -26.5, 1.8, 1.8))
    L.road(fork, (-22.4, -30), (-22, -27))
    way = reserve(L, (.4, -41.2), few=True)
    L.road(way, (-1.2, -34.2))
    # steaming ponds and teeth of rock round the middle
    a = .36 + L.jig(.04)
    ray = lambda q, v: (-q * math.cos(a) + v * math.sin(a), -q * math.sin(a) - v * math.cos(a))
    L.rivers.append(dict(width=2.3, points=[ray(11.2, 0), ray(15, .8 + L.jig(.5)), ray(19.5, -.6), ray(25.5, .4)]))
    L.ridge((-5.6, -13.8), (-3.4, -10.6), 2.6)
    L.sites = dict(large=[(-12.6, -13.)])
    L.look = dict(center=(0, 0))
    L.yards.append((0, 0, 3.3, 3.3))                  # trodden all round the common deposit
    L.belt_count, L.flowers = 330, 200
    return L


def ridge_pass(seed):
    L = Land('pass', seed, 42, 'cross', 'snow', 'Перевал', ['2x2'], 'Союзник рядом, враг за хребтом. Пройти можно в трёх местах.')
    n, j = L.half, L.near
    h = base(L, True)
    L.shapes.append(corner(n, 19, 19))
    south = L.ramp((-36.5, -23), '+z')
    second = L.ramp((-28.5, -23), '+z')
    gap = -27.5 + L.jig(.8)
    wide = 3.2

    def spine(x, z):
        k = .8 * L.noise.at(z, 5, .3)
        return -4.6 - k < x < 1 and z < .6 and abs(z - gap - .5 * x * .3) > wide and z > -n - 9
    L.shapes.append(spine)
    L.shapes.append(box(-11, -10, 11, 10, 4.))
    up = L.ramp((-11, 0), '-x', 5, 4)
    # a spur between the base and the ridge: the way to the side pass goes round it
    foot = -12 + round(L.jig(1))
    L.shapes.append(lambda x, z: -18 < x < -12 and z < foot and not (z > foot - 1 and (x < -17 or x > -13)))
    post = L.ramp((-14.5, foot - 5), '+z')
    L.road(post[0], post, (-14.9, foot + 3.6), (-19.5, foot + 3.2))
    L.yards.append((-15, foot - 8, 1.5, 1.8))
    ring = j((-20.5, -9), .5)
    L.road((h[0], h[1] + 3.6), (-35.6, -27.), south, (-33.5, -12), ring, (-19.4, -3.5), (-18.6, 0), up, (-6.6, 0), (-2.6, 0))
    L.road((h[0] + .5, h[1] + 3.6), (h[0] + 3, h[1] + 4.6), (-28.5, -26.4), second, j((-25.8, -13.5), .5), ring)
    L.road(ring, (-14.4, foot + 3.6), (-9.3, foot + 1), (-8., gap + 6), (-6.4, gap + 1), (-2.5, gap - .4), (0, gap - .2))
    L.road((-33.5, -12), (-34.5, -5), (-34.5, 0))
    way = reserve(L, (-8.3, -n + 3.4), few=True)
    L.road((-7.8, gap + 4), (-8.6, gap - 1.5), (-8.3, -n + 7.4), way)
    p = j((-26, 0), .4)
    L.rivers.append(dict(width=4.2, points=[(p[0] - .8, -3.2), (p[0], 0), (p[0] - .8, 3.2)]))
    L.sites = dict(large=[(-37.5, -14)])
    L.look = dict(center=(0, 0))
    L.yards.append((0, 0, 3.3, 3.3))                  # trodden all round the common deposit
    L.belt_count, L.flowers = 500, 160
    return L


RECIPES = dict(canyon=canyon, delta=delta, four=four, crater=crater)
RECIPES['pass'] = ridge_pass
TWO = ['canyon', 'delta']
FOUR = ['four', 'crater', 'pass']
