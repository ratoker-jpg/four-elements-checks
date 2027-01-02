"""One map under construction. Everything is given for one seat, the rest comes from the symmetry.
Distances are cells of 4 m, the middle of the map is (0,0), x to the east, z to the south."""
import math
import random

GROUPS = dict(
    turn2=[(1, 0, 0, 1), (-1, 0, 0, -1)],
    mirror=[(1, 0, 0, 1), (-1, 0, 0, 1)],
    turn4=[(1, 0, 0, 1), (0, -1, 1, 0), (-1, 0, 0, -1), (0, 1, -1, 0)],
    cross=[(1, 0, 0, 1), (-1, 0, 0, 1), (1, 0, 0, -1), (-1, 0, 0, -1)],
)
# Numbers of the headquarters, as in rules.json: the colour the models have when nobody has chosen a faction.
SEATS = [1, 3, 0, 2]
DIRS = {'+x': (1, 0), '-x': (-1, 0), '+z': (0, 1), '-z': (0, -1)}
R = lambda v: round(v, 3) + 0.  # no minus zeros


def turned(t, p):
    return (t[0] * p[0] + t[1] * p[1], t[2] * p[0] + t[3] * p[1])


def dir_of(v):
    return next(k for k, d in DIRS.items() if round(v[0]) == d[0] and round(v[1]) == d[1])


class Noise:
    """Smooth value noise, about -1..1."""
    def __init__(self, rng):
        self.shift = (rng.uniform(0, 999), rng.uniform(0, 999))

    def at(self, x, z, k=1.):
        x, z = x * k + self.shift[0], z * k + self.shift[1]
        i, j = math.floor(x), math.floor(z)
        u, v = x - i, z - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        h = lambda a, b: random.Random(a * 7919 + b * 104729).random() * 2 - 1
        return (h(i, j) * (1 - u) + h(i + 1, j) * u) * (1 - v) + (h(i, j + 1) * (1 - u) + h(i + 1, j + 1) * u) * v


class Land:
    def __init__(self, name, seed, half, symmetry, biome, title, modes, idea):
        self.name, self.seed, self.half, self.symmetry = name, seed, half, symmetry
        self.biome, self.title, self.modes, self.idea = biome, title, modes, idea
        self.rng = random.Random(f'{name}-{seed}')
        self.noise = Noise(self.rng)
        self.group = GROUPS[symmetry]
        self.seats = len(self.group)
        self.hq = None                  # x, z, yaw of the first seat
        self.shapes = []                # functions (x,z)->bool: high ground of one sector
        self.crowns = []                # the same for the third floor, it need not be named in shapes
        self.ramps, self.rivers, self.fords, self.bridges = [], [], [], []
        self.roads, self.yards, self.ores, self.stones, self.groups = [], [], [], [], []
        self.belts, self.belt_count, self.flowers = [], 0, 0
        self.views = {}

    # ---------- helpers for recipes ----------
    def images(self, p):
        return [turned(t, p) for t in self.group]

    def jig(self, v=1.):
        return self.rng.uniform(-v, v)

    def near(self, p, v=1.):
        return (p[0] + self.jig(v), p[1] + self.jig(v))

    def ramp(self, top, down, long=5, wide=3):
        """top: middle of the upper edge, in whole or half cells. Returns the road through it: on the top, at the foot."""
        d = DIRS[down]
        a = (top[0] - abs(d[1]) * wide / 2, top[1] - abs(d[0]) * wide / 2)
        b = (top[0] + abs(d[1]) * wide / 2 + d[0] * long, top[1] + abs(d[0]) * wide / 2 + d[1] * long)
        x0, x1 = sorted((a[0], b[0]))
        z0, z1 = sorted((a[1], b[1]))
        assert all(abs(v - round(v)) < 1e-6 for v in (x0, z0)), f'ramp off the grid {top} {down}'
        self.ramps.append((x0, z0, x1 - x0, z1 - z0, down))
        return [(top[0] - d[0] * 1.6, top[1] - d[1] * 1.6), top, (top[0] + d[0] * long / 2, top[1] + d[1] * long / 2),
                (top[0] + d[0] * long, top[1] + d[1] * long), (top[0] + d[0] * (long + 1.6), top[1] + d[1] * (long + 1.6))]

    def bridge(self, at, angle, long=7, wide=3):
        self.bridges.append((at[0], at[1], angle, wide, long, 1.25))
        d = (math.cos(math.radians(angle)), math.sin(math.radians(angle)))
        return [(at[0] + d[0] * t, at[1] + d[1] * t) for t in (-long / 2 - 1.6, -long / 2, 0, long / 2, long / 2 + 1.6)]

    def road(self, *points, width=1.05):
        line = []
        for p in points:
            line.extend(p if isinstance(p, list) else [p])
        self.roads.append((width, line))

    def ore(self, kind, *places):
        for p in places:
            self.ores.append((kind, p[0], p[1]))

    def ridge(self, a, b, big):
        """A row of big rocks with small ones at their feet."""
        n = max(1, int(math.dist(a, b) * 4 / (big * .95)))
        rng = self.rng
        for i in range(n + 1):
            t = i / n
            x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            k = 1 - 1.1 * (t - .5) ** 2
            self.stones.append((x + rng.uniform(-.2, .2), z + rng.uniform(-.2, .2), big * k * rng.uniform(.75, 1.1), [4, 7, 3, 1, 7, 4, 0][i % 7]))
            for _ in range(2):
                q = rng.random() * 6.28
                self.stones.append((x + math.cos(q) * big * .4, z + math.sin(q) * big * .4, big * rng.uniform(.16, .36), rng.randrange(8)))

    # ---------- the finished file ----------
    def high_at(self, x, z):
        return any(f(*p) for p in self.images((x, z)) for f in self.shapes)

    def levels(self):
        if hasattr(self, 'done'):
            return self.done
        n = self.half
        cells = [i + .5 for i in range(-n, n)]
        top = lambda x, z: any(f(*p) for p in self.images((x, z)) for f in self.crowns)
        self.done = [''.join('2' if top(x, z) else '1' if self.high_at(x, z) else '0' for x in cells) for z in cells]
        return self.done

    def all_ramps(self):
        out = []
        for t in self.group:
            for x, z, w, h, down in self.ramps:
                a, b = turned(t, (x, z)), turned(t, (x + w, z + h))
                q = dict(cell=[R(min(a[0], b[0])), R(min(a[1], b[1]))], size=[R(abs(a[0] - b[0])), R(abs(a[1] - b[1]))], down=dir_of(turned(t, DIRS[down])))
                if q not in out:
                    out.append(q)
        return out

    def spread(self, items, key):
        """Twins of every item, those that fall on themselves are taken once."""
        out, seen = [], set()
        for q in items:
            for i, t in enumerate(self.group):
                v = key(q, t, i)
                mark = str(v)
                if mark not in seen:
                    seen.add(mark)
                    out.append(v)
        return out

    def line(self, points, t):
        return [[R(v) for v in turned(t, p)] for p in points]

    def angle(self, a, t):
        d = turned(t, (math.cos(math.radians(a)), math.sin(math.radians(a))))
        return R(math.degrees(math.atan2(d[1], d[0])) % 180)

    def places(self):
        out = []
        x, z, yaw = self.hq
        for i, t in enumerate(self.group):
            p = turned(t, (x, z))
            f = turned(t, (math.sin(math.radians(yaw)), math.cos(math.radians(yaw))))
            out.append(dict(at=[R(p[0]), R(p[1])], yaw=round(math.degrees(math.atan2(f[0], f[1]))) % 360, hq=SEATS[i]))
        return out

    def rivers_out(self):
        def one(q, t, _i):
            line = self.line(q['points'], t)
            out = dict(width=q['width'], points=line)
            if q.get('swell'):
                out['swell'] = [dict(w, at=self.line([w['at']], t)[0]) for w in q['swell']]
            return out
        out = []
        for q in self.spread(self.rivers, one):
            back = dict(q, points=q['points'][::-1])
            if not any(o['points'] == back['points'] for o in out):
                out.append(q)
        return out

    def data(self):
        n = self.half
        seats = self.places()
        return dict(
            title=self.title, idea=self.idea, size=[2 * n, 2 * n], seats=seats, biome=self.biome, modes=self.modes,
            recipe=self.name, seed=self.seed, rotation=True, symmetry=self.symmetry, origin=[-n, -n], levels=self.levels(),
            rivers=self.rivers_out(),
            fords=self.spread(self.fords, lambda q, t, i: dict(q, at=self.line([q['at']], t)[0], angle=self.angle(q['angle'], t))),
            bridges=self.spread(self.bridges, lambda q, t, i: dict(at=self.line([q[:2]], t)[0], angle=self.angle(q[2], t), width=q[3], length=q[4], hump=q[5])),
            ramps=self.all_ramps(),
            roads=self.spread(self.roads, lambda q, t, i: dict(width=q[0], points=self.line(q[1], t))),
            yards=self.spread(self.yards, lambda q, t, i: dict(at=self.line([q[:2]], t)[0], size=[R(abs(v)) for v in turned(t, q[2:])])),
            buildings=[dict(type='hq', at=s['at'], team=s['hq'], yaw=s['yaw']) for s in seats],
            ores=[{'at': self.line([q[1:]], t)[0], 'class': q[0], 'variant': j + i} for j, q in enumerate(self.ores) for i, t in enumerate(self.group)]
            + [{'at': [0, 0], 'class': 'endless', 'variant': 0}],
            stones=self.spread(self.stones, lambda q, t, i: self.line([q[:2]], t)[0] + [R(q[2]), q[3]]),
            groups=[dict(kind=q[0], at=[R(q[1]), R(q[2])], radius=R(q[3])) for q in self.groups],
            belts=[[R(a), R(b)] for a, b in self.belts], belt_count=self.belt_count, flowers=self.flowers,
            forests=[], tanks=[], patrols=[], views=self.views)
