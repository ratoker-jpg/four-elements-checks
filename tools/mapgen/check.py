"""Would the map be fair and open? Looks at the finished data only, not at how it was made."""
import math
import numpy as np
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra

STEP = 1.                  # metres of the raster
THIRD = -1                 # the third floor in Raster.kind
PACE = 10.2                # metres a second: a Wasp M0 on the roads of "Duel", measured in the game
LANE = 3.2                 # clearance of a column of two abreast
BODY = 1.35                # clearance of one hull, as in auto/field.gd
WORK = 2.4                 # clearance on the way to a deposit: the cliffs of the game stand up to a metre off the plan
SAME = .03
ODD = .04                  # the same for the ways to one deposit: the game allows .05
EDGE = 5.                  # metres from the rim of a deposit to a cliff: a harvester stands there, or one seat meets a wall where another has a place
STOCK = dict(tiny=240, small=600, medium=1600, large=4000, huge=10000)
ACROSS = dict(tiny=2., small=3.5, medium=6., large=9., huge=12., endless=14.)
HAUL = 5.8                 # metres a second of an empty harvester on the way, measured in the game on "Delta"
SHOT = 38.                 # a T1 railgun reaches 30 m, the headquarters is up to 8 m from its middle to a corner
SECOND = (15., 25.)        # seconds of a harvester to the second rich place
DOWN = {'+x': (1, 0), '-x': (-1, 0), '+z': (0, 1), '-z': (0, -1)}


def spline(points, step=.2):
    """The same curve as in land_map.gd, cells."""
    p = [np.array(q, float) for q in points]
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        n = max(2, int(np.linalg.norm(c - b) / step))
        for k in range(n):
            t = k / n
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-1])
    return np.array(out)


class Raster:
    def __init__(self, data):
        self.data = data
        self.half = data['size'][0] * 2.
        n = int(self.half * 2 / STEP)
        self.n = n
        axis = (np.arange(n) + .5) * STEP - self.half
        self.x, self.z = np.meshgrid(axis, axis)
        lev = np.array([[c == '1' for c in row] for row in data['levels']])
        kind = lev.astype(int)                       # 0 low, 1 high, -1 the third floor, 2.. ramps
        kind[np.array([[c == '2' for c in row] for row in data['levels']])] = THIRD
        o = int(data['size'][0] / 2)
        self.ramps = data['ramps']
        self.broken_ramps = []
        for i, r in enumerate(self.ramps):
            x, z, w, h = int(r['cell'][0]) + o, int(r['cell'][1]) + o, int(r['size'][0]), int(r['size'][1])
            kind[z:z + h, x:x + w] = 2 + i
        self.kind = kind
        self.high = np.kron((kind == 1) | (kind == THIRD), np.ones((4, 4), bool))
        self.wall = self.walls()
        self.line_dist = lambda line: self.far_from(line)
        self.road = np.full((n, n), 99.)
        for q in data['roads']:
            self.road = np.minimum(self.road, self.far_from(spline(q['points'])) - q['width'] * 2)
        self.water = np.full((n, n), 99.)
        for q in data['rivers']:
            line = spline(q['points'])
            half = np.full((n, n), q['width'] * 2.)
            for w in q.get('swell', []):
                d = np.hypot(self.x - w['at'][0] * 4, self.z - w['at'][1] * 4)
                k = np.clip((d / 4 - w['inner']) / (w['outer'] - w['inner']), 0, 1)
                half += w['add'] * 4 * (1 - k * k * (3 - 2 * k))
            self.water = np.minimum(self.water, self.far_from(line) - half)
        self.water[self.high] = 99.
        self.cross = np.zeros((n, n), bool)          # where water may be crossed
        for b in data['bridges']:
            u, v = self.local(b)
            self.cross |= (abs(u) < b['length'] * 2 + 1) & (abs(v) < b['width'] * 2 - .4)
        for f in data['fords']:
            u, v = self.local(f)
            if 'island' in f:
                near = np.hypot(self.x - f['at'][0] * 4, self.z - f['at'][1] * 4) < f['width'] * 2 + .8 if f.get('round') else abs(v) < f['width'] * 2
                if f.get('across'):
                    near &= abs(u) < f['across'] * 4
                else:
                    near &= abs(u) < f['width'] * 4
                self.cross |= near
            else:
                self.cross |= (abs(u) < 16) & (abs(v) < f['width'] * 2)
        self.things(data)

    def things(self, data):
        """Only what lies on the ground: deposits, stones, houses, trees."""
        n, self.data = self.n, data
        self.stuff = np.full((n, n), 99.)
        for q in data['ores']:
            self.disc(self.stuff, q['at'][0] * 4, q['at'][1] * 4, ACROSS[q['class']] * .53, 30)
        for q in data['stones']:
            self.disc(self.stuff, q[0] * 4, q[1] * 4, q[2] * 1.05)
        for b in data['buildings']:
            u = np.maximum(abs(self.x - b['at'][0] * 4), abs(self.z - b['at'][1] * 4)) - 6.
            self.stuff = np.minimum(self.stuff, u)
        self.trees = np.full((n, n), 99.)
        for q in data['groups']:
            if q['kind'] != 'grass':
                for p in twins(data, q['at']):
                    self.disc(self.trees, p[0] * 4, p[1] * 4, q['radius'] * 4 + 1)
        if 'layers' in data:                         # the first recipes were tuned without their belts
            each = len(twins(data, (1, 1)))
            for q in data['belts'][:data.get('belt_count', 0) // each]:
                for p in twins(data, q):
                    self.disc(self.trees, p[0] * 4, p[1] * 4, 2., 6)

    def disc(self, field, x, z, r, reach=14):
        a, b = int((x + self.half - r - reach) / STEP), int((x + self.half + r + reach) / STEP)
        c, d = int((z + self.half - r - reach) / STEP), int((z + self.half + r + reach) / STEP)
        s = (slice(max(0, c), max(0, d)), slice(max(0, a), max(0, b)))
        field[s] = np.minimum(field[s], np.hypot(self.x[s] - x, self.z[s] - z) - r)

    def local(self, q):
        a = math.radians(q['angle'])
        x, z = self.x - q['at'][0] * 4, self.z - q['at'][1] * 4
        return x * math.cos(a) + z * math.sin(a), -x * math.sin(a) + z * math.cos(a)

    def far_from(self, line):
        """Distance to a curve given in cells, metres."""
        m = np.ones((self.n, self.n), bool)
        p = np.floor((line * 4 + self.half) / STEP).astype(int)
        p = p[((p >= 0) & (p < self.n)).all(1)]
        if len(p) == 0:
            return np.full((self.n, self.n), 99.)
        m[p[:, 1], p[:, 0]] = False
        return ndimage.distance_transform_edt(m) * STEP

    def walls(self):
        """Distance to the nearest cliff: a border between levels that is not the head or the foot of a ramp."""
        k = self.kind
        s = k.shape[0]
        m = np.ones((s * 4 + 1, s * 4 + 1), bool)    # corners of the raster squares
        gate = {}
        for i, r in enumerate(self.ramps):
            gate[2 + i] = DOWN[r['down']]
        heads, feet = {}, {}
        # what the ramp leads from and to, by the cell behind its upper edge
        self.head, self.foot = [], []
        o = s // 2
        for q in self.ramps:
            d = DOWN[q['down']]
            x, z = q['cell'][0] + o + q['size'][0] / 2, q['cell'][1] + o + q['size'][1] / 2
            x, z = int(x - d[0] * (q['size'][0] / 2 + .5)), int(z - d[1] * (q['size'][1] / 2 + .5))
            up = 0 <= x < s and 0 <= z < s and k[z, x] == THIRD
            self.head.append(THIRD if up else 1)
            self.foot.append(1 if up else 0)
        for z in range(s):
            for x in range(s):
                for dx, dz in ((1, 0), (0, 1)):
                    if x + dx >= s or z + dz >= s:
                        continue
                    a, b = k[z, x], k[z + dz, x + dx]
                    if a == b:
                        continue
                    for r, other, way in ((a, b, 1), (b, a, -1)):
                        if r >= 2:
                            d = gate[r]
                            along = (dx * d[0] + dz * d[1]) * way
                            if along == 1:
                                feet.setdefault(r, []).append(other)
                            elif along == -1:
                                heads.setdefault(r, []).append(other)
                    free = False
                    for r, other, way in ((a, b, 1), (b, a, -1)):
                        if r >= 2:
                            along = (dx * gate[r][0] + dz * gate[r][1]) * way
                            # down to the low ground or, from the third floor, to the second
                            free = free or (along == 1 and other == self.foot[r - 2]) or (along == -1 and other == self.head[r - 2])
                    if free:
                        continue
                    x0, z0 = (x + dx) * 4, (z + dz) * 4
                    if dx:
                        m[z0:z0 + 5, x0] = False
                    else:
                        m[z0, x0:x0 + 5] = False
        for r in gate:
            if set(feet.get(r, [9])) != {self.foot[r - 2]} or set(heads.get(r, [9])) != {self.head[r - 2]}:
                self.broken_ramps.append(self.ramps[r - 2])
        d = ndimage.distance_transform_edt(m)
        return (d[:-1, :-1] + d[1:, 1:] + d[1:, :-1] + d[:-1, 1:]) * .25

    def shut(self, trees):
        closed = (self.wall < 2.1) | (self.stuff < 0) | ((self.water < .8) & ~self.cross)
        if trees:
            closed |= (self.trees < 0) & (self.road > 4.8)
        closed[:3], closed[-3:], closed[:, :3], closed[:, -3:] = True, True, True, True
        return closed

    def room(self, trees):
        return ndimage.distance_transform_edt(~self.shut(trees)) * STEP


def twins(data, p):
    from .land import GROUPS, turned
    return [turned(t, p) for t in GROUPS[data['symmetry']]]


class Net:
    """Path grid of 2 m, as the game drives."""
    def __init__(self, raster, room, least):
        self.r = raster
        s = room[1::2, 1::2]
        self.open = s >= least
        self.size = s.shape[0]
        self.cost = 1 + .1 * np.maximum(0, 3 - s)
        self.build(self.open)

    def build(self, ok):
        n = self.size
        ids = np.arange(n * n).reshape(n, n)
        rows, cols, val = [], [], []
        for dz, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
            a = (slice(0, n - dz), slice(max(0, -dx), n - max(0, dx)))
            b = (slice(dz, n), slice(max(0, dx), n - max(0, -dx)))
            good = ok[a] & ok[b]
            if dz and dx:
                good &= ok[a[0], b[1]] & ok[b[0], a[1]]
            rows.append(ids[a][good]); cols.append(ids[b][good])
            val.append((2. * math.hypot(dx, dz) * (self.cost[a] + self.cost[b]) * .5)[good])
        r, c, v = map(np.concatenate, (rows, cols, val))
        self.graph = coo_matrix((v, (r, c)), (n * n, n * n)).tocsr()
        self.ok = ok

    def node(self, p, ok=None):
        """The open node nearest to a place in metres."""
        ok = self.ok if ok is None else ok
        n = self.size
        c = [(v + self.r.half) / 2 - .5 for v in p]
        best, pick = 1e9, None
        for z in range(max(0, int(c[1]) - 7), min(n, int(c[1]) + 9)):
            for x in range(max(0, int(c[0]) - 7), min(n, int(c[0]) + 9)):
                d = math.hypot(x - c[0], z - c[1])
                if ok[z, x] and d < best:
                    best, pick = d, z * n + x
        return pick

    def from_place(self, p):
        a = self.node(p)
        return dijkstra(self.graph, False, a, return_predecessors=True) if a is not None else None

    def path(self, tree, to):
        dist, back = tree
        if to is None or not np.isfinite(dist[to]):
            return None
        out = [to]
        while back[out[-1]] >= 0:
            out.append(back[out[-1]])
        return [(o % self.size, o // self.size) for o in out[::-1]]

    def meters(self, path):
        return sum(math.dist(a, b) for a, b in zip(path, path[1:])) * 2


def gate_of(seat, far=12.):
    a = math.radians(seat['yaw'])
    return (seat['at'][0] * 4 + math.sin(a) * far, seat['at'][1] * 4 + math.cos(a) * far)


def two_ways(net, a, b):
    """Two routes that share nothing outside the bases. Returns their lengths."""
    n = net.size
    zz, xx = np.mgrid[0:n, 0:n]
    home = lambda q: np.hypot((xx + .5) * 2 - net.r.half - q[0], (zz + .5) * 2 - net.r.half - q[1]) < 34
    free = home(a) | home(b)

    def drive(ok, cost):
        other = Net.__new__(Net)
        other.r, other.open, other.size, other.cost = net.r, net.open, n, cost
        other.build(ok)
        tree = other.from_place(a)
        return other.path(tree, other.node(b)) if tree else None

    def tube(path):
        m = np.ones((n, n), bool)
        for x, z in path:
            m[z, x] = False
        return (ndimage.distance_transform_edt(m) * 2 <= 7.) & ~free

    first = drive(net.open, net.cost)
    if not first:
        return []
    # the shortest way may lie across both others: then a dearer one is tried in its place
    # (small changes of the price of the ground, the same at every run)
    dice, way = np.random.default_rng(5), first
    for _ in range(16):
        t = tube(way)
        second = drive(net.open & ~t, net.cost)
        if second:
            return sorted((net.meters(way), net.meters(second)))
        hills = ndimage.zoom(dice.normal(0, .75, (7, 7)), n / 7, order=1)[:n, :n]
        way = drive(net.open, net.cost * np.exp(hills))
    return [net.meters(first)]


def plots(raster, seat):
    """How many 2x2 buildings with a free cell between them fit near the headquarters."""
    d = raster.data
    s = d['size'][0]
    o = s // 2
    bad = (raster.wall < 1.2) | (raster.stuff < .3) | (raster.water < 1.2)
    cell = bad.reshape(s, 4, s, 4).any((1, 3))
    k = raster.kind
    hx, hz = int(math.floor(seat['at'][0])) + o, int(math.floor(seat['at'][1])) + o
    cell |= k != k[hz, hx]
    cell[:1], cell[-1:], cell[:, :1], cell[:, -1:] = True, True, True, True
    cell[max(0, hz - 2):hz + 3, max(0, hx - 2):hx + 3] = True
    a = math.radians(seat['yaw'])
    for i in range(2, 5):                            # the lane before the gate
        for j in range(-1, 2):
            x, z = hx + round(math.sin(a)) * i + round(math.cos(a)) * j, hz + round(math.cos(a)) * i + round(math.sin(a)) * j
            if 0 <= x < s and 0 <= z < s:
                cell[z, x] = True
    got = 0
    spots = sorted(((x - hx) ** 2 + (z - hz) ** 2, z, x) for z in range(1, s - 2) for x in range(1, s - 2) if (x - hx) ** 2 + (z - hz) ** 2 < 15 ** 2)
    for _, z, x in spots:
        if not cell[z:z + 2, x:x + 2].any():
            got += 1
            cell[z - 1:z + 3, x - 1:x + 3] = True
    return got


def reach(net, tree, at, klass):
    """The shortest way to the rim of a deposit and from how many of twelve sides a harvester can stand at it."""
    best, sides = 1e9, 0
    rim = ACROSS[klass] * .53 + 2.6
    for a in range(12):
        p = (at[0] + math.cos(a * math.pi / 6) * rim, at[1] + math.sin(a * math.pi / 6) * rim)
        node = net.node(p)
        if node is None or not np.isfinite(tree[0][node]):
            continue
        x, z = (node % net.size + .5) * 2 - net.r.half, (node // net.size + .5) * 2 - net.r.half
        if math.dist((x, z), p) < 3:
            sides += 1
            best = min(best, tree[0][node])
    return best, sides


def inspect(data):
    """Returns (list of what is wrong, numbers for people)."""
    if 'bases' in data:                              # the maps of bases have rules of their own
        from .bases import inspect_bases
        return inspect_bases(data)
    bad, facts = [], {}
    r = Raster(data)
    seats = data['seats']
    if r.broken_ramps:
        bad.append('спуск не соединяет верх и низ')
        facts['ramps'] = r.broken_ramps[:3]
    if data['size'][0] > 90:
        bad.append('больше 90 клеток: следам гусениц не хватит памяти видеокарты')
    if len(data['ores']) > 96:
        bad.append('залежей больше 96')
    # a column, every wood taken as a wall; on the layered maps with something to spare for the uneven cliffs of the game
    tight = Net(r, r.room(True), LANE + (.7 if 'layers' in data else 0))
    loose = Net(r, r.room(False), BODY)              # one machine through the thinnest wood
    gates = [gate_of(s) for s in seats]
    ways, times = {}, {}
    worst = 2
    for i in range(len(seats)):
        for j in range(i):
            w = two_ways(tight, gates[j], gates[i])
            ways[f'{j}-{i}'] = [round(v) for v in w]
            worst = min(worst, len(w))
    if worst < 2:
        bad.append('между базами меньше двух широких путей')
    trees = [loose.from_place(g) for g in gates]
    if any(t is None for t in trees):
        return bad + ['выезд с базы закрыт'], facts
    for i in range(len(seats)):
        for j in range(i):
            p = loose.path(trees[j], loose.node(gates[i]))
            if p is None:
                return bad + ['базы не соединены'], facts
            times[f'{j}-{i}'] = round(loose.meters(p) / PACE, 1)
    facts['ways_m'], facts['wasp_s'] = ways, times
    # raw material: every deposit belongs to whoever drives to it the shortest way
    share = [0.] * len(seats)
    locked = 0
    sure = Net(r, r.room(False), WORK)
    safe = [sure.from_place(g) for g in gates]
    endless = []
    for q in data['ores']:
        at = (q['at'][0] * 4, q['at'][1] * 4)
        far = []
        for t, g in zip(trees, gates):
            best = reach(loose, t, at, q['class'])[0]
            far.append(best)
        if min(far) > 1e8 or not q.get('plug') and all(t is None or reach(sure, t, at, q['class'])[0] > 1e8 for t in safe):
            locked += 1
            facts.setdefault('locked', []).append((q['class'], q['at']))
            continue
        if q['class'] == 'endless':
            endless.append(far)
            continue
        if q.get('plug'):
            continue                                 # a gate of crystal is nobody's store, see gates()
        near = [max(0., 1 - (v / min(far) - 1) * 5) for v in far]      # nearly equal ways share, without a hard border
        for i, v in enumerate(near):
            share[i] += STOCK[q['class']] * v / sum(near)
    if locked:
        bad.append('залежь заперта')
    facts['raw'] = [round(v) for v in share]
    if max(share) - min(share) > SAME * max(share):
        bad.append('сырьё поделено не поровну')
    if not endless:
        bad.append('бесконечной залежи нет или она заперта')
    else:
        # the nearest of one seat against the nearest of another, then the second ones
        ranks = list(zip(*[sorted(e[i] for e in endless) for i in range(len(seats))]))
        facts['endless_m'] = [round(v) for v in ranks[0]]
        if len(endless) > 1:
            facts['endless'] = len(endless)
        if any(max(e) - min(e) > SAME * max(e) + 2 for e in ranks):
            bad.append('до бесконечной залежи не поровну')
    tight_ore = [q for q in data['ores'] if not q.get('plug') and r.wall[int(q['at'][1] * 4 + r.half), int(q['at'][0] * 4 + r.half)] < ACROSS[q['class']] * .53 + EDGE - .5]
    if tight_ore:
        bad.append('залежь вплотную к скале')
        facts['tight_ore'] = [(q['class'], q['at']) for q in tight_ore][:4]
    facts['plots'] = [plots(r, s) for s in seats]
    if min(facts['plots']) < 8:
        bad.append('у базы нет места под 8 зданий')
    # large open places nobody can reach: fine on top of a rock, not on the way
    if len(seats) == 4:
        next_to = [times[k] for k in times if is_neighbour(data, k)]
        facts['neighbours_s'] = [min(next_to), max(next_to)]
        if min(next_to) < 40 or max(next_to) > 70:
            bad.append('дорога между соседями не 40–70 с')
    if 'layers' in data:
        layered(data, r, tight, loose, trees, bad, facts)
    outposts(data, r, loose, trees, bad, facts)
    # roads must be drivable from end to end
    broken, where = 0, []
    for q in data['roads']:
        for p in spline(q['points'], .5):
            x, z = int(p[0] * 4 + r.half), int(p[1] * 4 + r.half)
            if 3 <= x < r.n - 3 and 3 <= z < r.n - 3 and ((r.wall[z, x] < 2.4) or (r.water[z, x] < .8 and not r.cross[z, x]) or r.stuff[z, x] < .5):
                broken += 1
                where.append((round(float(p[0]), 1), round(float(p[1]), 1)))
    facts['road_faults'] = broken
    if broken:
        facts['faults_at'] = where[:12]
    if broken > 2:
        bad.append('дорога упирается в скалу, воду или залежь')
    return bad, facts


def layered(data, r, tight, loose, trees, bad, facts):
    """The rules of brief 64, for maps made of layers."""
    seats = data['seats']
    gates = [gate_of(s) for s in seats]
    # wider than the raw material: the ways themselves
    pairs = {}
    for k, v in facts['wasp_s'].items():
        pairs.setdefault(kin(data, k), []).append(v)
    if any(max(v) - min(v) > SAME * max(v) + .4 for v in pairs.values()):
        bad.append('дороги между базами не равны')
    if len(seats) == 2 and min(facts['wasp_s'].values()) < 18:
        bad.append('базы ближе 18 с')
    # every deposit and its twins: the same way for the one whose twin it is
    from .land import GROUPS, turned
    spot = {(round(q['at'][0], 1) + 0., round(q['at'][1], 1) + 0.): q for q in data['ores']}
    odd = []
    # on bare ground and between the trees: where one has to squeeze past something, a hair decides who goes round
    woody = Net(r, r.room(True), BODY)
    for net, from_ in ((loose, trees), (woody, [woody.from_place(g) for g in gates])):
        for q in data['ores']:
            line = []
            for t in GROUPS[data['symmetry']]:
                p, h = turned(t, q['at']), turned(t, seats[0]['at'])
                twin = spot.get((round(p[0], 1) + 0., round(p[1], 1) + 0.))
                i = min(range(len(seats)), key=lambda i: math.dist(seats[i]['at'], h))
                if twin and from_[i] is not None:
                    line.append(reach(net, from_[i], (twin['at'][0] * 4, twin['at'][1] * 4), q['class'])[0])
            if line and 50 < min(line) < 1e8 and max(line) - min(line) > min(line) * ODD + 2:
                odd.append((q['class'], q['at'], [round(float(min(v, 9999))) for v in line]))
    if odd:
        bad.append('до одинаковых залежей разная дорога')
        facts['odd'] = odd[:3]
    # the second rich place: not at home, not at the end of the world
    home = seats[0]['at']
    out = [reach(loose, trees[0], (q['at'][0] * 4, q['at'][1] * 4), q['class'])[0] / HAUL for q in data['ores']
           if q['class'] in ('large', 'huge') and (not q.get('plug') or q['class'] == 'huge') and math.dist(q['at'], home) > 11]
    facts['second_s'] = round(float(min(out)), 1) if out else None
    if not out or not SECOND[0] <= min(out) <= SECOND[1]:
        bad.append('вторая крупная залежь не в 15–25 с')
    # nobody shoots at a headquarters from a height in the first minute
    s = loose.size
    high = r.kind == 1
    spots, _ = ndimage.label(high)
    for i, seat in enumerate(seats):
        a = seat['at']
        o = data['size'][0] // 2
        mine = spots[int(math.floor(a[1])) + o, int(math.floor(a[0])) + o]
        near = 1e9
        for q in range(len(trees)):
            if trees[q] is None:
                continue
            got = np.isfinite(trees[q][0]).reshape(s, s)
            z, x = np.nonzero(got)
            cx, cz = x // 2, z // 2                  # path nodes are 2 m, cells 4 m
            up = high[cz, cx] & ((spots[cz, cx] != mine) | (mine == 0))
            d = np.hypot((x + .5) * 2 - r.half - a[0] * 4, (z + .5) * 2 - r.half - a[1] * 4)[up]
            near = min(near, d.min() if len(d) else 1e9)
        if i == 0 and near < 1e8:
            facts['height_m'] = round(float(near))
        if near < SHOT:
            bad.append('штаб простреливают с уступа')
            break
    # a wood that has grown again must not lock a deposit
    grown = Net(r, r.room(True), BODY)
    tree = grown.from_place(gates[0])
    lost = [q for q in data['ores'] if tree is None or reach(grown, tree, (q['at'][0] * 4, q['at'][1] * 4), q['class'])[0] > 1e8]
    if lost:
        bad.append('залежь зарастает лесом')
        facts['overgrown'] = [(q['class'], q['at']) for q in lost][:4]
    gates_of_crystal(data, r, loose, bad, facts)


# Where the ore of the base runs out a side goes for its far deposit and puts an outpost beside it.
FAR = (60., 170.)          # metres from the headquarters in a straight line at least (the bot counts nearer ore as home) and by road at most
FAR_STOCK = 2500           # raw in it at least
NOT_THEIRS = 1.25           # by how much longer the way of any rival is
DOOR = 70.                 # metres to another headquarters at least


def outposts(data, r, loose, trees, bad, facts):
    """Every base has a rich deposit of its own away from home, equally far for all, with level ground beside it for an
    outpost of 2x2 cells and for the harvester that backs up to its gate."""
    seats = data['seats']
    flat = (r.wall > 1.6) & (r.stuff > .6) & (r.water > 1.6) & ((r.trees > .6) | (r.road < 4.8))
    room = r.room(True)
    out = []
    for i, s in enumerate(seats):
        best = {}
        for q in data['ores']:
            if q.get('plug') or q['class'] == 'endless' or STOCK[q['class']] < FAR_STOCK or math.dist(q['at'], s['at']) * 4 < FAR[0]:
                continue
            at = (q['at'][0] * 4, q['at'][1] * 4)
            way = [reach(loose, t, at, q['class'])[0] for t in trees]
            foes = [k for k in range(len(seats)) if k != i]
            if way[i] > FAR[1] or any(way[k] < way[i] * NOT_THEIRS for k in foes) or min(math.dist(q['at'], seats[k]['at']) * 4 for k in foes) < DOOR:
                continue
            if (q['class'] not in best or way[i] < best[q['class']][1]) and plot_beside(r, flat, room, q, at):
                best[q['class']] = (STOCK[q['class']], way[i], math.dist(q['at'], s['at']) * 4)
        out.append(best)
    # the same kind for everybody, the nearer of two
    common = [k for k in out[0] if all(k in b for b in out)]
    if not common:
        bad.append('у базы нет своей дальней залежи с местом под Форпост')
        return
    kind = min(common, key=lambda k: max(b[k][1] for b in out))
    out = [b[kind] for b in out]
    facts['outpost'] = [[b[0], round(float(b[1])), round(b[2])] for b in out]
    line = [b[1] for b in out]
    if max(line) - min(line) > .05 * min(line) + 3:
        bad.append('дальние залежи не равны')


def plot_beside(r, flat, room, q, at):
    """A place on the building grid of the game: 8x8 m of level ground, and one side of it free for the gate."""
    rim = ACROSS[q['class']] * .53
    level = lambda x, z: r.kind[int((z + r.half) // 4), int((x + r.half) // 4)]
    inside = lambda x, z: 3 <= x + r.half < r.n - 3 and 3 <= z + r.half < r.n - 3
    home = level(*at)
    ok = lambda x, z: inside(x, z) and flat[int(z + r.half), int(x + r.half)] and level(x, z) == home
    cx, cz = round(at[0] / 4), round(at[1] / 4)
    for a in range(-6, 7):
        for b in range(-6, 7):
            x, z = (cx + a) * 4., (cz + b) * 4.
            if not rim + 5 < math.dist((x, z), at) < rim + 16 or not all(ok(x + u, z + v) for u in range(-4, 5, 2) for v in range(-4, 5, 2)):
                continue
            for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                gate = all(ok(x + dx * g + dz * w, z + dz * g + dx * w) for g in range(5, 13, 2) for w in (-3, 0, 3))
                px, pz = x + dx * 12.5, z + dz * 12.5
                if gate and inside(px, pz) and room[int(pz + r.half), int(px + r.half)] > 2.4:
                    return True
    return False


def kin(data, pair):
    """Pairs of seats that ought to be equally far: they stand in the same way to each other."""
    a, b = (data['seats'][int(i)]['at'] for i in pair.split('-'))
    if data['symmetry'] == 'cross':
        return (a[0] * b[0] < 0, a[1] * b[1] < 0)
    return a[0] * b[0] < 0 and a[1] * b[1] < 0


def gates_of_crystal(data, r, loose, bad, facts):
    """A gate of crystal is shut at first, shortens the way once dug out, and there always is a way round."""
    plugs = [q for q in data['ores'] if q.get('plug')]
    if not plugs:
        return
    r.things(dict(data, ores=[q for q in data['ores'] if not q.get('plug')]))
    dug = Net(r, r.room(False), BODY)
    r.things(data)
    out = []
    for q in plugs:
        x, z = q['at'][0] * 4, q['at'][1] * 4
        best = None
        for d in ((26, 0), (0, 26)):
            a, b = (x - d[0], z - d[1]), (x + d[0], z + d[1])
            now, then = (net.from_place(a) for net in (loose, dug))
            if now is None or then is None or loose.node(b) is None or dug.node(b) is None:
                continue
            u, v = now[0][loose.node(b)], then[0][dug.node(b)]
            if np.isfinite(v) and v < 110 and (best is None or u - v > best[0] - best[1]):
                best = (float(u), float(v))
        out.append(best)
    if any(b is None for b in out):
        bad.append('проход из кристаллов никуда не ведёт')
        return
    facts['gate_m'] = [[round(v) if np.isfinite(v) else -1 for v in b] for b in out][:2]
    if any(not np.isfinite(b[0]) for b in out):
        bad.append('проход из кристаллов — единственная дорога')
    elif any(b[0] - b[1] < 28 for b in out):
        bad.append('проход из кристаллов ничего не срезает')


def is_neighbour(data, pair):
    """Seats that share a side of the map. In 2x2 the allies stand close on purpose and are not counted."""
    a, b = (data['seats'][int(i)]['at'] for i in pair.split('-'))
    if a[0] * b[0] < 0 and a[1] * b[1] < 0:
        return False
    return not (data['modes'] == ['2x2'] and a[0] * b[0] > 0)
