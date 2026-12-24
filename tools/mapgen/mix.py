"""A map of layers under construction: Land plus rock walls that make way for the roads by themselves."""
import math
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree
from .check import spline
from .land import Land, DIRS, turned
from .layers import MODES, title, idea

LANE = 2.7            # cells from the middle of a road to the rock
MOAT = 3.2            # cells between a wall and a table: rock nobody drives on must not become a way


class Mix(Land):
    def __init__(self, words, seed, half):
        self.words = words
        sym, self.skeleton, self.height, self.riches, ground = words
        super().__init__('.'.join(words), seed, half, sym, ground, title(words), MODES[sym], idea(words))
        self.tables = []        # x0, z0, x1, z1, cut: high ground with ramps, in whole cells
        self.walls = []         # f(X, Z, noise) -> mask: rock nobody drives on
        self.lanes = []         # roads between places, without the service road of the base
        self.pools = []         # x, z, r: low ground whatever the walls say
        self.gates = []         # x0, z0, x1, z1: gaps closed by crystals, in whole cells
        self.plugs, self.objects, self.keep, self.used = [], [], [], []
        self.want, self.ridges, self.woods, self.belt_room = None, None, None, 5.4
        self.sites = {}

    # ---------- parts of the ground ----------
    def lane(self, *points, width=1.05):
        self.road(*points, width=width)
        self.lanes.append(self.roads[-1][1])
        return self.lanes[-1]

    def table(self, x0, z0, x1, z1, cut=3.):
        self.tables.append((x0, z0, x1, z1, cut))

    def band(self, points, wide, rough=.8):
        """A wall along a curve. wide: cells from its middle line to the edge."""
        line = spline(points, .3)

        def f(X, Z, N):
            d, _ = cKDTree(line).query(np.stack([X.ravel(), Z.ravel()], 1))
            return d.reshape(X.shape) < wide + rough * N
        self.walls.append(f)

    def bowl(self, r0, r1, rough=.7):
        """A round wall about the middle."""
        self.walls.append(lambda X, Z, N: (np.hypot(X, Z) > r0 + rough * N) & (np.hypot(X, Z) < r1 + rough * N))

    def plug(self, x, z, way, wide=3, long=4, kind='large'):
        """A gap in a wall shut by a deposit: whoever digs it out has a short cut. way: 'x' or 'z', the way through."""
        # whole cells: an odd gap has its middle in a cell, an even one between two
        snap = lambda v: math.floor(v) + .5 if wide % 2 else float(round(v))
        x, z = (x, snap(z)) if way == 'x' else (snap(x), z)
        a, b = (long, wide / 2) if way == 'x' else (wide / 2, long)
        self.gates.append((x - a, z - b, x + a, z + b))
        self.plugs.append((kind, x, z))
        self.used.append((x, z, 6.))

    # ---------- the levels ----------
    def grid(self):
        n = self.half
        axis = np.arange(-n, n) + .5
        return np.meshgrid(axis, axis)

    def twin_grids(self, X, Z):
        """The coordinates of every cell as each of the seats sees them."""
        return [(t[0] * X + t[1] * Z, t[2] * X + t[3] * Z) for t in self.group]

    def levels(self):
        if hasattr(self, 'done'):
            return self.done
        n, (X, Z) = self.half, self.grid()
        grids = self.twin_grids(X, Z)
        any_of = lambda f: np.any([f(x, z) for x, z in grids], 0)
        table = np.zeros(X.shape, bool)
        for x0, z0, x1, z1, cut in self.tables:
            table |= any_of(lambda x, z: (x > x0) & (x < x1) & (z > z0) & (z < z1) & (np.minimum(x - x0, x1 - x) + np.minimum(z - z0, z1 - z) > cut))
        dice = np.random.default_rng(self.rng.randrange(1 << 30))
        size = 2 * n + 12
        raw = ndimage.zoom(dice.normal(0, 1, (size // 4 + 2, size // 4 + 2)), 4, order=3)[:size, :size]
        at = lambda x, z: raw[np.clip(np.round(z + n - .5).astype(int), 0, size - 1), np.clip(np.round(x + n - .5).astype(int), 0, size - 1)]
        noise = np.clip(sum(at(x, z) for x, z in grids) / math.sqrt(len(grids)), -1.4, 1.4)
        wall = np.zeros(X.shape, bool)
        for f in self.walls:
            wall |= any_of(lambda x, z: f(x, z, noise))
        # what the rock makes way for
        dots = np.concatenate([spline(p, .4) for _, p in self.roads])
        free = any_of(lambda x, z: cKDTree(dots).query(np.stack([x.ravel(), z.ravel()], 1))[0].reshape(x.shape) < LANE + .35 * noise)
        for q in self.rivers:
            line = spline(q['points'], .4)
            free |= any_of(lambda x, z: cKDTree(line).query(np.stack([x.ravel(), z.ravel()], 1))[0].reshape(x.shape) < q['width'] / 2 + 2.2)
        for x0, z0, r in self.pools:
            free |= any_of(lambda x, z: np.hypot(x - x0, z - z0) < r + .5 * noise)
        slopes = np.zeros(X.shape, bool)
        for x, z, w, h, _ in self.ramps:
            slopes |= any_of(lambda a, b: (a > x) & (a < x + w) & (b > z) & (b < z + h))
        if table.any() or slopes.any():
            free |= ndimage.distance_transform_edt(~table) < getattr(self, 'moat', MOAT)
            free |= ndimage.distance_transform_edt(~slopes) < MOAT if slopes.any() else False
        gate = np.zeros(X.shape, bool)
        for x0, z0, x1, z1 in self.gates:
            gate |= any_of(lambda x, z: (x > x0) & (x < x1) & (z > z0) & (z < z1))
        wall &= ~(free | gate)
        wall = ndimage.binary_opening(np.pad(wall, 3, mode='edge'), np.ones((2, 2)))[3:-3, 3:-3] & ~(free | gate)
        # islands too small to be rock and hollows nobody can get into
        for mask, least, value in ((wall, 7, False), (~wall & ~table, 90, True)):
            spots, count = ndimage.label(mask)
            for i, much in enumerate(ndimage.sum(mask, spots, range(1, count + 1))):
                if much < least:
                    wall[spots == i + 1] = value
        wall &= ~table
        high = table | wall
        # two cells that touch by a corner only: the rock between them is cut away
        for _ in range(4):
            a, b, c, d = high[:-1, :-1], high[:-1, 1:], high[1:, :-1], high[1:, 1:]
            k = (a & d & ~b & ~c) | (b & c & ~a & ~d)
            if not k.any():
                break
            cut = np.zeros(X.shape, bool)
            for s in ((slice(0, -1), slice(0, -1)), (slice(0, -1), slice(1, None)), (slice(1, None), slice(0, -1)), (slice(1, None), slice(1, None))):
                cut[s] |= k
            high &= ~(cut & ~table)
        at = lambda x, z: high[np.round(z + n - .5).astype(int), np.round(x + n - .5).astype(int)]
        high = np.all([at(x, z) for x, z in grids], 0)
        self.done = [''.join('1' if v else '0' for v in row) for row in high]
        return self.done

    def redo(self):
        if hasattr(self, 'done'):
            del self.done

    def data(self):
        d = super().data()
        seen, ores = set(), []
        for q in d['ores']:                       # a deposit on the axis of a mirror is its own twin
            key = (round(q['at'][0], 2), round(q['at'][1], 2))
            if key not in seen:
                seen.add(key)
                ores.append(q)
        for kind, x, z in self.plugs:
            for p in self.images((x, z)):
                key = (round(p[0], 2), round(p[1], 2))
                if key not in seen:
                    seen.add(key)
                    ores.append({'at': [round(p[0], 3) + 0., round(p[1], 3) + 0.], 'class': kind, 'variant': len(ores), 'plug': True})
        d['ores'] = ores
        d['layers'] = list(self.words)
        d['objects'] = self.spread(self.objects, lambda q, t, i: dict(at=self.line([q], t)[0]))
        return d
