"""Pieces: small places with a road at their edge. A map gets 4-8 of them in every sector, crossings and gates of crystal included."""
import math
import numpy as np
from .check import Raster, Net, BODY, gate_of, spline

# piece -> how many cells of free ground round its middle it needs
SIDE = dict(lake=3.6, pocket=4.2, ruins=3.4, waste=3.2)
LIKES = dict(green=['lake', 'pocket', 'grove', 'ruins', 'waste'], sand=['pocket', 'ruins', 'lake', 'waste', 'grove'],
             snow=['lake', 'ruins', 'pocket', 'grove', 'waste'], ash=['ruins', 'waste', 'pocket', 'lake', 'grove'])


class Ground:
    """What is free on the map drawn so far."""
    def __init__(self, L):
        self.L = L
        self.n = L.half
        self.r = Raster(L.data())
        self.seats = L.places()

    def look(self, field, p):
        x, z = int((p[0] + self.n) * 4), int((p[1] + self.n) * 4)
        return field[z, x] if 0 <= x < self.r.n and 0 <= z < self.r.n else -9.

    def free(self, p, r, road=0.):
        """road: how many metres the edge of the place may be from a road at most, 0 any."""
        L, g = self.L, self.r
        if max(abs(p[0]), abs(p[1])) > self.n - r - 1 or min(math.dist(p, q['at']) for q in self.seats) < (14 if L.seats == 2 else 12) + r:
            return False
        m = r * 4
        if self.look(g.wall, p) < m + 1 or self.look(g.water, p) < m + 2 or self.look(g.stuff, p) < m + 2 or self.look(g.road, p) < m - .5:
            return False
        if g.high[int((p[1] + self.n) * 4), int((p[0] + self.n) * 4)] or road and self.look(g.road, p) > m + road:
            return False
        if any(math.dist(p, q) < r + o for x, z, o in L.used for q in L.images((x, z))):
            return False
        return all(math.dist(p, q) > 2 * r + 1.5 for q in L.images(p)[1:])


def nearest_road(L, p):
    dots = np.array([q for line in L.lanes for q in spline(line, .5)])
    dots = np.concatenate([np.stack([t[0] * dots[:, 0] + t[1] * dots[:, 1], t[2] * dots[:, 0] + t[3] * dots[:, 1]], 1) for t in L.group])
    i = int(np.argmin(np.hypot(dots[:, 0] - p[0], dots[:, 1] - p[1])))
    return float(dots[i][0]), float(dots[i][1])


def lake(L, p, _to):
    a = L.rng.uniform(0, math.pi)
    d = (math.cos(a), math.sin(a))
    L.rivers.append(dict(width=L.rng.uniform(2.6, 3.4), points=[(p[0] - d[0] * 1.2, p[1] - d[1] * 1.2), p, (p[0] + d[0] * 1.3, p[1] + d[1] * 1.1)]))


def pocket(L, p, to):
    """Stones round a deposit, open towards the road."""
    a = math.atan2(to[1] - p[1], to[0] - p[0])
    at = lambda q, r: (p[0] + math.cos(a + q) * r, p[1] + math.sin(a + q) * r)
    for q0, q1 in ((1.15, 2.1), (2.35, 3.93), (4.18, 5.13)):
        L.ridge(at(q0, 3.5), at(q1, 3.5), 2.)
    L.ore('medium', at(math.pi, .3))
    if L.seats == 2:
        L.ore('tiny', at(2., 1.9), at(-2., 1.9))
    L.lane(at(0, 2.5), to)


def ruins(L, p, to):
    """Broken walls of a yard."""
    rng = L.rng
    s = 2.3
    for i in range(4):
        c, d = [(-s, -s), (s, -s), (s, s), (-s, s)][i], [(1, 0), (0, 1), (-1, 0), (0, -1)][i]
        door = rng.uniform(.3, .6) * 2 * s
        t = 0.
        while t < 2 * s:
            if abs(t - door) > .95 and rng.random() < .86:
                L.stones.append((p[0] + c[0] + d[0] * t, p[1] + c[1] + d[1] * t, rng.uniform(.75, 1.25), rng.choice([2, 5, 6])))
            t += rng.uniform(.45, .6)
    L.yards.append((p[0], p[1], 1.4, 1.4))
    L.keep.append((p[0], p[1], 3.2))


def waste(L, p, _to):
    """Trodden ground with nothing on it: room for a base ahead or a fight."""
    L.yards.append((p[0], p[1], 2.8, 2.2))
    L.keep.append((p[0], p[1], 3.6))


def grove(L, g):
    """Trees close on both sides of a road."""
    rng = L.rng
    for _ in range(80):
        line = spline(rng.choice(L.lanes), .5)
        if len(line) < 8:
            continue
        i = rng.randrange(3, len(line) - 3)
        p, d = line[i], line[i + 1] - line[i - 1]
        d = d / np.hypot(*d)
        sides = [(float(p[0] - s * d[1] * 3.3), float(p[1] + s * d[0] * 3.3)) for s in (1, -1)]
        if max(map(abs, p)) > L.half - 5 or min(math.dist(p, q['at']) for q in g.seats) < 16 or math.dist(p, (0, 0)) < 11:
            continue
        if all(g.look(g.r.wall, q) > 8 and g.look(g.r.water, q) > 7 and g.look(g.r.stuff, q) > 7 and g.look(g.r.road, q) > 6 for q in sides) and not any(math.dist(p, q) < 4 + o for x, z, o in L.used for q in L.images((x, z))):
            for q in sides:
                L.groups.append(({'ash': 'dead', 'sand': 'pines', 'snow': 'pines'}.get(L.biome, 'grove'), q[0], q[1], 1.7))
            L.used.append((float(p[0]), float(p[1]), 5.))
            L.pieces.append(('grove', float(p[0]), float(p[1])))
            return True
    return False


def objective(L, g):
    """The ground of an object to hold (brief 58): off the middle, as nearly as possible the same way from two rivals."""
    net = Net(g.r, g.r.room(False), BODY)
    trees = [net.from_place(gate_of(s)) for s in g.seats]
    if trees[0] is None:
        return False
    rng, best = L.rng, None
    for r in (3.4, 2.9, 2.5):
        for _ in range(1500):
            p = (rng.uniform(-g.n, g.n), rng.uniform(-g.n, g.n))
            if math.dist(p, (0, 0)) < g.n * .42 or min(math.dist(p, q) for q in L.images(p)[1:]) < g.n * .6 or not g.free(p, r, 14.):
                continue                             # two of them side by side would be one
            node = net.node((p[0] * 4, p[1] * 4))
            far = [t[0][node] for t in trees if t] if node is not None else [math.inf]
            if not np.isfinite(far).all():
                continue
            a, b = sorted(far)[:2]
            score = (b - a) / a + rng.random() * .06
            if best is None or score < best[0]:
                best = (score, p, r)
        if best:
            break
    if not best:
        return False
    p = best[1]
    L.objects.append(p)
    L.yards.append((p[0], p[1], 2.2, 2.2))
    L.keep.append((p[0], p[1], 3.4))
    L.used.append((p[0], p[1], best[2] + 1.))
    to = nearest_road(L, p)
    a = math.atan2(to[1] - p[1], to[0] - p[0])
    if math.dist(p, to) > 2.6:
        L.lane((p[0] + math.cos(a) * 1.8, p[1] + math.sin(a) * 1.8), to)
    L.pieces.append(('object', *p))
    return True


def scatter_pieces(L):
    rng = L.rng
    L.pieces = [('crossing', *p) for p in getattr(L, 'crossing', [])] + [('gate', q[1], q[2]) for q in L.plugs]
    g = Ground(L)
    objective(L, g)
    L.redo()
    g = Ground(L)
    order = LIKES[L.biome][:]
    rng.shuffle(order)
    most = rng.randint(5, 7)
    for name in order + order:
        if len(L.pieces) >= most:
            break
        if name == 'grove':
            grove(L, g)
            continue
        if name == 'pocket' and (sum(1 for q in L.pieces if q[0] == name) or L.seats == 4 and L.riches == 'scatter'):
            continue
        tight = 1. if L.seats == 2 else .86
        for _ in range(900):
            p = (rng.uniform(-g.n, g.n), rng.uniform(-g.n, g.n))
            if math.dist(p, (0, 0)) > 12 and g.free(p, SIDE[name] * tight, 12. if L.seats == 2 else 24.):
                globals()[name](L, p, nearest_road(L, p))
                L.used.append((*p, SIDE[name] + .6))
                L.pieces.append((name, *p))
                L.redo()
                g = Ground(L)
                break
