"""What fills a finished layout: the remaining deposits, woods, rocks and grass. Keeps clear of roads and cliffs."""
import math
import numpy as np
from .check import EDGE, WORK, Raster, Net, reach as sides_of, ACROSS, BODY, gate_of, spline

WOODS = dict(green=['grove', 'pines', 'grove', 'dead', 'grass', 'grass', 'pines'], sand=['pines', 'grove', 'dead', 'grass', 'pines'],
             snow=['pines', 'pines', 'pines', 'grove', 'dead', 'grass'], ash=['dead', 'pines', 'dead', 'grass', 'grove'])


def first_twin(L, p):
    """True for one place of every set of twins."""
    me = (round(p[0], 3), round(p[1], 3))
    return me == min((round(a, 3), round(b, 3)) for a, b in L.images(p))


def fill(L):
    rng = L.rng
    edge = getattr(L, 'edge', EDGE)
    r = Raster(L.data())
    net = Net(r, r.room(False), BODY)
    s = L.data()['seats'][0]
    tree = net.from_place(gate_of(s))
    if tree is None:
        return
    n = L.half
    size = net.size

    def look(field, p):
        x, z = int((p[0] + n) * 4), int((p[1] + n) * 4)
        return field[z, x] if 0 <= x < r.n and 0 <= z < r.n else -9.

    def reach(p):
        k = net.node((p[0] * 4, p[1] * 4))
        if k is None or not np.isfinite(tree[0][k]):
            return False
        x, z = (k % size + .5) * 2 - r.half, (k // size + .5) * 2 - r.half
        return math.dist((x, z), (p[0] * 4, p[1] * 4)) < 5

    taken = [(p, ACROSS[k] * .53) for k, x, z in L.ores for p in L.images((x, z))] + [((0, 0), 7.5)]

    def fits(p, k, apart=5.):
        rad = ACROSS[k] * .53
        if min(n - abs(p[0]), n - abs(p[1])) * 4 < rad + 5:
            return False
        if look(r.road, p) < rad + 1.2 or look(r.wall, p) < rad + edge or look(r.water, p) < rad + EDGE or look(r.stuff, p) < rad + 3.5:
            return False
        if any(math.dist(p, q) * 4 < rad + o + apart for q, o in taken):
            return False
        twins = L.images(p)
        return all(math.dist(twins[0], q) * 4 > rad * 2 + 8 for q in twins[1:]) and sides_of(net, tree, (p[0] * 4, p[1] * 4), k)[1] >= 6

    def add(p, k):
        L.ores.append((k, p[0], p[1]))
        taken.extend((q, ACROSS[k] * .53) for q in L.images(p))

    # those the recipe has put against a cliff step away from it, or go
    placed, L.ores = L.ores, []
    for k, x, z in placed:
        rad = ACROSS[k] * .53
        others = [(p, ACROSS[q[0]] * .53) for q in placed if q != (k, x, z) for p in L.images(q[1:])]
        for i in range(400):
            q = (x, z) if i == 0 else (x + rng.gauss(0, 1) * i * .012, z + rng.gauss(0, 1) * i * .012)
            if look(r.wall, q) >= rad + edge and look(r.road, q) > rad + .6 and all(math.dist(q, p) * 4 > rad + o + 1.5 for p, o in others) and (i == 0 or reach(q)):
                L.ores.append((k, q[0], q[1]))
                break
    taken[:] = [(p, ACROSS[k] * .53) for k, x, z in L.ores for p in L.images((x, z))] + [((0, 0), 7.5)]
    r.things(L.data())

    # deposits the recipe asked for, moved a little if the ground there is taken
    for k, places in L.sites.items():
        for p in places:
            for i in range(160):
                q = (p[0] + rng.gauss(0, 1) * i * .035, p[1] + rng.gauss(0, 1) * i * .035)
                if fits(q, k):
                    add(q, k)
                    break
    home = (s['at'][0], s['at'][1])
    want = [('medium', 2), ('small', 4), ('tiny', 6)] if L.seats == 2 else [('medium', 2), ('small', 2), ('tiny', 3)]
    for k, count in want:
        for _ in range(count):
            for _try in range(900):
                q = (rng.uniform(-n, n), rng.uniform(-n, n))
                if not first_twin(L, q):
                    continue
                if min(math.dist(q, b['at']) for b in L.data_seats) < 15 or look(r.road, q) > 22:
                    continue
                if fits(q, k, 9. if k == 'medium' else 6.):
                    add(q, k)
                    break
    r.things(L.data())
    # rock ridges in the open
    made = 0
    for _ in range(4000):
        if made >= (5 if L.seats == 2 else 7):
            break
        a = (rng.uniform(-n + 2, n - 2), rng.uniform(-n + 2, n - 2))
        t, long, big = rng.uniform(0, math.pi), rng.uniform(1.2, 4.2), rng.uniform(1.6, 2.9)
        b = (a[0] + math.cos(t) * long, a[1] + math.sin(t) * long)
        if not first_twin(L, a) or max(abs(b[0]), abs(b[1])) > n - 1.5 or min(math.dist(a, q['at']) for q in L.data_seats) < 15:
            continue
        if all(look(r.road, q) > big + 6 and look(r.wall, q) > big + 5 and look(r.water, q) > big + 3 and look(r.stuff, q) > big + 6 for q in (a, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), b)):
            L.ridge(a, b, big)
            made += 1
            r.things(L.data())
    for _ in range(14 if L.seats == 2 else 12):
        a = (rng.uniform(-n + 1, n - 1), rng.uniform(-n + 1, n - 1))
        if first_twin(L, a) and look(r.road, a) > 7 and look(r.water, a) > 2.5 and look(r.stuff, a) > 4 and abs(look(r.wall, a) - 4) < 3:
            for _i in range(5):
                L.stones.append((a[0] + rng.uniform(-1, 1), a[1] + rng.uniform(-1, 1), rng.uniform(.65, 2.1), rng.randrange(8)))
    # rocks may have closed the way to a scattered deposit: it goes away on all sides
    after = Net(r, r.room(False), BODY)
    now = [after.from_place(gate_of(q)) for q in L.data_seats]
    L.ores = [q for q in L.ores if all(t is not None and all(sides_of(after, t, (p[0] * 4, p[1] * 4), q[0])[1] >= 3 for p in L.images(q[1:])) for t in now)]
    # woods and meadows
    r.things(L.data())
    got = []
    most = 26 if L.seats == 2 else 22
    kinds = WOODS[L.biome]
    for _ in range(6000):
        if len(got) >= most:
            break
        p, rad = (rng.uniform(-n + 2, n - 2), rng.uniform(-n + 2, n - 2)), rng.uniform(1.3, 2.4)
        if not first_twin(L, p) or min(math.dist(p, q['at']) for q in L.data_seats) < 13:
            continue
        if look(r.road, p) < rad * 4 * .7 + 3.6 or look(r.wall, p) < rad * 4 + 2 or look(r.water, p) < rad * 4 + 1 or look(r.stuff, p) < rad * 3 + 2:
            continue
        if any(math.dist(p, q) < rad + o + .6 for o, q in got):
            continue
        got.extend((rad, q) for q in L.images(p)[:1])
        L.groups.append((kinds[len(L.groups) % len(kinds)], p[0], p[1], rad))
    # belts: first the rim of the map, then winding rows
    out = []
    cells = [i + .5 for i in range(-n, n)]
    noise = L.noise
    for z in cells:
        for x in cells:
            if not first_twin(L, (x, z)):
                continue
            if look(r.road, (x, z)) < 5.4 or look(r.water, (x, z)) < 2.5 or look(r.stuff, (x, z)) < 2.2 or look(r.wall, (x, z)) < 3.:
                continue
            if min(math.dist((x, z), q['at']) for q in L.data_seats) < 14.5 and min(n - abs(x), n - abs(z)) > 1.6:
                continue
            edge = min(n - abs(x), n - abs(z))
            lost = 0 if reach((x, z)) else 1.6            # tops nobody reaches may be overgrown
            row = abs(noise.at(x, z, .12)) * 9 + abs(noise.at(x + 50, z, .31)) * 1.5
            out.append((min(edge * .69, row) - lost + rng.random() * 1.25, x, z))
    out.sort()
    L.belts = [(x, z) for _, x, z in out]
    # last of all: no deposit in a slot as wide as one machine, the cliffs of the game may close it
    sure = Net(r, r.room(False), WORK)
    now = [sure.from_place(gate_of(q)) for q in L.data_seats]
    L.ores = [q for q in L.ores if all(any(t is not None and sides_of(sure, t, (p[0] * 4, p[1] * 4), q[0])[1] for t in now) for p in L.images(q[1:]))]
    thin(L)
    spill(L)


# The store at home feeds three separators for 10-15 minutes, about 7 000 of raw: after that a side has to go out.
# Only the class of a deposit changes, at the very end, so the rest of the map stays where it was.
HOME = 10.
THINNER = {2: [('small', 'tiny'), ('large', 'small')], 4: [('small', 'tiny'), ('small', 'tiny'), ('large', 'medium')]}


def thin(L):
    at = L.data_seats[0]['at']
    for was, now in THINNER[L.seats]:
        for i, q in enumerate(L.ores):
            if q[0] == was and math.dist(q[1:], at) <= HOME:
                L.ores[i] = (now, q[1], q[2])
                break


# Where the shares of the seats differ, what was taken from home must not make the difference weigh more: part of it
# goes back into the field, the furthest from every headquarters.
SPILL = dict(pass_=[('medium', 'large')])


def spill(L):
    for was, now in SPILL.get(L.name + '_', []):
        far = [(min(math.dist(q[1:], s['at']) for s in L.data_seats), i) for i, q in enumerate(L.ores) if q[0] == was]
        far = [f for f in far if f[0] > HOME]
        if far:
            i = max(far)[1]
            L.ores[i] = (now, L.ores[i][1], L.ores[i][2])


def finish(L):
    L.data_seats = L.places()
    L.sites = getattr(L, 'sites', {})
    fill(L)
    n = L.half
    h = L.data_seats[0]
    L.views = dict(base=[h['at'][0] + 2, h['at'][1] + 4], center=[0, 0])
    return L.data()
