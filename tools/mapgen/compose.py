"""Puts the layers together: a base, a skeleton, heights, riches, then pieces along the roads."""
import math
import numpy as np
from .check import Raster, spline
from .mix import Mix
from .pieces import scatter_pieces
from .skeletons import DRAW, half


def base(L):
    """Headquarters with the usual home deposits. Returns the ways out: east and south."""
    n = L.half
    few = L.seats == 4
    c = lambda x, z: (-n + x, -n + z)
    L.hq = (*c(9.5, 8.5), 0)
    L.ore('large', c(3, 4.4))
    L.ore('medium', c(6.4, 2.6), c(2.8, 8.4))
    L.ore('small', c(1.5, 6.5), c(4.5, 1.5), c(2.5, 11.5), *([] if few else [c(9.5, 1.5)]))
    L.ore('tiny', c(1.5, 10.5), c(1.5, 13.5), c(11.5, 1.5), c(13.5, 1.5), *([] if few else [c(4.5, 12.5)]))
    L.yards.append((-n + 5.3, -n + 6.6, 1.5, 1.2))
    h = L.hq
    L.road((h[0] - .5, h[1] + 3.6), (h[0] - 4, h[1] + 2.6), (h[0] - 4.9, h[1] + .6), (h[0] - 4.2, h[1] - 1.3))
    if L.height == 'terraces':
        w, d = (20, 19) if few else (19, 18)
        # both rims of the map belong to the table, only its inner corner is cut
        L.tables.append((-n - 30, -n - 30, -n + w, -n + d, 4.))
        east = L.ramp((-n + w, -n + (6.5 if few else 10.5)), '+x')
        south = L.ramp((-n + (7.5 if few else 13.5), -n + d), '+z')
        return [(h[0] + .5, h[1] + 3.6), (h[0] + 5, h[1] + (1.4 if few else 2.5)), *east], [(h[0], h[1] + 3.6), (south[0][0], south[0][1] - 1.6), *south]
    L.pools.append((h[0] - 1, h[1] - 1, 14.5))
    L.pools.append((h[0] + 5, h[1] + 5, 9.))
    return ([(h[0] + .6, h[1] + 3.6), (h[0] + 6, h[1] + 5.), (h[0] + 13, h[1] + (2.5 if few else 3.5))],
            [(h[0], h[1] + 3.6), (h[0] - .4, h[1] + 8.5), (h[0] - (1.5 if few else .2), h[1] + 14)])


def hill(L):
    """High ground in the middle of the map with ways up for everybody."""
    r = 9 if L.seats == 2 else 8 if L.symmetry == 'turn4' else 10
    L.table(-r, -r + (1 if L.symmetry != 'turn4' else 0), r, r - (1 if L.symmetry != 'turn4' else 0), 3.5)
    west = L.ramp((-r, 0), '-x', 4, 4)
    ways = [west]
    if L.symmetry == 'turn2':
        ways.append(L.ramp((0, -r + 1), '-z', 4, 4))
    elif L.symmetry in ('mirror', 'cross'):
        ways.append(L.ramp((0, -r + 1), '-z', 4, 4))
        if L.symmetry == 'mirror':
            ways.append(L.ramp((0, r - 1), '+z', 4, 4))
    for w in ways:
        inner = (w[1][0] * .35, w[1][1] * .35)
        out = w[-1]
        far = [q for _, line in L.roads for q in line]
        images = [p for q in far for p in L.images(q)]
        to = min(images, key=lambda q: math.dist(q, (out[0] * 1.25, out[1] * 1.25)) if math.dist(q, (0, 0)) > r + 4.4 else 1e9)
        L.lane(inner, *w, *([to] if math.dist(to, out) > .8 else []))
    L.used.append((0, 0, r + 5.))


def ledge(L):
    """A shelf near the base: from its rim a railgun reaches the outer buildings but not the headquarters."""
    h = L.hq
    x0, z0 = math.floor(h[0] + 7.5), math.floor(h[1] + 7.5)
    L.table(x0, z0, x0 + 7, z0 + 6, 1.8)
    way = L.ramp((x0 + 7, z0 + 3.5), '+x', 4)
    L.yards.append((x0 + 2.8, z0 + 3., 1.5, 1.5))
    L.ledge = (x0, z0, x0 + 7, z0 + 6)
    L.lane((x0 + 3, z0 + 3.3), *way, join(L, way[-1]))
    L.used.append((x0 + 4, z0 + 3, 6.5))


def join(L, p, least=1.):
    """The nearest place on the roads there are; in pairs of allies not across the spur, it is there to be driven round."""
    dots = np.concatenate([spline(q, .5) for line in L.lanes for q in [[*i] for i in zip(*[L.images(v) for v in line])]])
    d = np.hypot(dots[:, 0] - p[0], dots[:, 1] - p[1])
    d[d < least] = 1e9
    if L.symmetry == 'cross' and p[0] > -14 and p[1] < -16:
        d[(np.abs(dots[:, 0]) > 13) | (dots[:, 1] > 0)] = 1e9
    return tuple(float(v) for v in dots[int(np.argmin(d))])


def terraces(L):
    """Tables wherever a skeleton leaves room for them."""
    rng, n = L.rng, L.half
    r = Raster(L.data())
    made, limit = 0, 3 if L.seats == 2 else 3
    here = []
    field = np.minimum(np.minimum(r.road, r.water), r.wall)

    def least(x0, z0, x1, z1):
        a, b, c, d = (int((v + n) * 4) for v in (x0, x1, z0, z1))
        if a < 4 or c < 4 or b > r.n - 4 or d > r.n - 4:
            return -9
        return field[c:d, a:b].min()
    for w, d, far in ((9, 8, 9.), (8, 7, 8.), (7, 7, 6.5), (7, 6, 6.), (6, 6, 5.), (6, 5, 4.5)):
        for _ in range(1200):
            if made >= limit:
                return
            x0, z0 = rng.randrange(-n + 1, n - w), rng.randrange(-n + 1, n - d)
            mid = (x0 + w / 2, z0 + d / 2)
            if math.dist(mid, (0, 0)) < 12 or min(math.dist(mid, q['at']) for q in L.places()) < 20 or any(math.dist(mid, (a, b)) < c + w * .5 for a, b, c in taken(L)):
                continue
            if any(math.dist(p, q) < 14 for q in here for p in L.images(mid)) or any(math.dist(mid, p) < 13 for p in L.images(mid)[1:]):
                continue
            if least(x0, z0, x0 + w, z0 + d) < far:
                continue
            to = join(L, mid)
            dx, dz = to[0] - mid[0], to[1] - mid[1]
            if abs(dx) > abs(dz):
                s = '+x' if dx > 0 else '-x'
                top = (x0 + w if dx > 0 else x0, z0 + d // 2 + .5)
                foot = (top[0], top[1] - 2.5, top[0] + 6, top[1] + 2.5) if dx > 0 else (top[0] - 6, top[1] - 2.5, top[0], top[1] + 2.5)
            else:
                s = '+z' if dz > 0 else '-z'
                top = (x0 + w // 2 + .5, z0 + d if dz > 0 else z0)
                foot = (top[0] - 2.5, top[1], top[0] + 2.5, top[1] + 6) if dz > 0 else (top[0] - 2.5, top[1] - 6, top[0] + 2.5, top[1])
            if least(*foot) < 1.:
                continue
            L.table(x0, z0, x0 + w, z0 + d, 2.5 if min(w, d) > 7 else 1.8)
            way = L.ramp(top, s, 4)
            L.lane(*way, join(L, way[-1]))
            # the largest top of all has something to dig, the others are for looking and shooting
            if min(w, d) >= 7 and not here:
                L.ore('medium', mid)
            else:
                L.yards.append((mid[0], mid[1], 1.6, 1.6))
            L.used.append((mid[0], mid[1], max(w, d) * .6))
            L.summits.append(mid)
            here.append(mid)
            made += 1


def taken(L):
    return [(*p, r) for x, z, r in L.used for p in L.images((x, z))]


def store(L, p, away, kinds, room=6.6):
    """A rich place with its back to the rim of the map: kinds are its middle and the two at its sides."""
    a, s = away, (-away[1], away[0])
    q = lambda u, v: (p[0] + s[0] * u + a[0] * v, p[1] + s[1] * u + a[1] * v)
    L.ore(kinds[0], q(0, 0))
    for k, u in zip(kinds[1:], (-3.8, 3.8, -6., 6.)):
        L.ore(k, q(u, -.4 if abs(u) > 5 else .6))
    L.pools.append((p[0], p[1], room))
    L.used.append((p[0], p[1], 6.6))
    L.lane(q(0, -3.6), join(L, q(0, -3.6), .2))


def riches(L):
    """Where to go when the store at home runs out."""
    n, sym, kind = L.half, L.symmetry, L.riches
    second = dict(turn2=((1.5, -n + 5.), (0, -1)), mirror=((-n + 5., 6.), (-1, 0)), turn4=((-8.4, -n + 4.4), (0, -1)), cross=((-n + 5., -11.), (-1, 0)))[sym]
    p = L.near(second[0], .4)
    kinds = dict(scatter=['large', 'small', 'small'], fat=['large', 'medium', 'small'], flanks=['large', 'medium'], between=['large', 'medium'])[kind]
    if L.seats == 4:
        kinds = kinds[:2]
    if not (sym == 'turn4' and L.skeleton == 'river' and kind == 'between'):
        store(L, p, second[1], kinds, 5. if sym == 'turn4' else 6.6)
    L.second = p
    if kind == 'scatter':
        L.want = [('medium', 4), ('small', 9), ('tiny', 9)] if L.seats == 2 else [('medium', 3), ('small', 4), ('tiny', 3)]
    elif kind == 'fat':
        L.want = [('medium', 1), ('small', 2), ('tiny', 5)] if L.seats == 2 else [('small', 1), ('tiny', 3)]
        heart(L)
    elif kind == 'flanks':
        L.want = [('medium', 1), ('small', 3), ('tiny', 5)] if L.seats == 2 else [('medium', 1), ('small', 2), ('tiny', 3)]
        flank(L)
    else:
        L.want = [('medium', 1), ('small', 2), ('tiny', 3)]
        border(L)


def heart(L):
    """More of the endless in the middle, and large ones round it."""
    wet = L.skeleton == 'river'
    if L.seats == 2:
        spots = [('endless', 5.2, 90 if L.symmetry == 'mirror' else 135), ('huge', 5.4, 0 if L.symmetry == 'mirror' else 45)]
    else:
        spots = [('endless', 5.6, 45), ('large', 5.6, 0)]
    if L.height == 'hill':
        spots = [(k, r - .2, a) for k, r, a in spots]
    if L.symmetry == 'cross':
        spots = [('endless', 5.4, 225), ('large', 5.4, 180)]
    if L.symmetry == 'turn4':
        spots = [('endless', 5.6, 225), ('large', 9.4, 247)] if L.height != 'hill' and L.skeleton != 'ring' else [('endless', 5., 225)]
    if wet:
        # the island is taken: the riches stand on both banks of the ford
        spots = [('endless', 11., 178 if L.symmetry == 'turn2' else 205), ('huge' if L.seats == 2 else 'large', 11., 268 if L.symmetry == 'turn2' else 232)]
    if L.skeleton == 'ring' and L.height != 'hill':
        # between the gates, whose roads end in the middle
        spots = [('endless', 5.15, 180 if L.symmetry == 'mirror' else 225)]
    for k, r, a in spots:
        p = (r * math.cos(math.radians(a)), r * math.sin(math.radians(a)))
        L.sites.setdefault(k, []).append(p)
    if not wet:
        L.pools.append((0, 0, 9.5 if L.skeleton not in ('ring',) else 6.6))
    L.heart = True


def flank(L):
    """Huge ones at the far ends of the roads, as near to one side as to the other."""
    n, s = L.half, L.skeleton
    if L.symmetry == 'turn2':
        store(L, getattr(L, 'corner', (n - 7.5, -n + 7.5)) if s != 'river' else (n - 17., -n + 5.), (.707, -.707) if s != 'river' else (0, -1), ['huge', 'medium', 'medium'])
    elif L.symmetry == 'mirror':
        store(L, (-7., n - 5.), (0, 1), ['huge', 'medium', 'medium'])
    elif L.symmetry == 'turn4':
        store(L, (-n + 4.6, -8.8), (-1, 0), ['huge', 'medium'], 5.4)
    else:
        store(L, (-7.5, -n + 5.), (0, -1), ['huge', 'medium'])


def border(L):
    """A huge one in the wall between neighbours: dug from both sides, and when it is gone the wall has a door."""
    n = L.half
    if L.symmetry == 'turn4':
        z = -34. if L.skeleton != 'river' else None
    else:
        z = -38. if L.skeleton != 'river' else None
    if z is None:
        # a river has no wall to put it into: one on each bank
        store(L, (-7., -n + 5.), (0, -1), ['huge', 'medium'])
        return
    L.gates[:] = [g for g in L.gates if math.dist(((g[0] + g[2]) / 2, (g[1] + g[3]) / 2), (0, z)) > 14]
    kept = [q for q in L.plugs if any(g[0] < q[1] < g[2] and g[1] < q[2] < g[3] for g in L.gates)]
    L.plugs[:] = kept
    L.plug(0, z, 'x', 4, 6, 'huge')
    L.lane((-4.6, z), join(L, (-4.6, z), .2))
    if L.symmetry == 'turn4':
        L.lane((4.6, z), join(L, (4.6, z), .2))


def compose(words, seed):
    L = Mix(words, seed, half(words))
    L.summits, L.look = [], {}
    L.belt_count, L.flowers = (230, 130) if L.seats == 2 else (480, 260)
    east, south = base(L)
    if L.height == 'hill':
        L.pools.append((0, 0, 14.5))
    DRAW[words[0], words[1]](L, east, south)
    if L.height == 'hill':
        hill(L)
    if L.height == 'ledge':
        ledge(L)
    riches(L)
    if L.height == 'terraces':
        terraces(L)
        L.redo()
    if L.skeleton != 'river':
        L.yards.append((0, 0, 3.3, 3.3))
    scatter_pieces(L)
    L.redo()
    return L
