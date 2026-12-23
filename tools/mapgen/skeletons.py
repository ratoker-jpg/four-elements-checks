"""How one drives: the roads, walls and rivers of a sector. The seat is in the north-west, everything else is its image.
Every function takes the land and the two ways out of the base (lists of points) and draws up to the border of the sector."""
import math
from .layers import SKELETON
from .recipes import over

HALF = dict(turn2=32, mirror=36, turn4=45, cross=45)


def half(words):
    """Cells from the middle to the rim. 45 is the most: the marks of tracks need a layer of the card's memory for every
    8 m square, and there are 2048 of them (vfx/prints.gd)."""
    n = HALF[words[0]]
    return n + 2 if words[2] == 'terraces' and n < 40 else n


def ends(line, near):
    """The points of a crossing in the order one comes to them."""
    return line if math.dist(line[0], near) < math.dist(line[-1], near) else line[::-1]


def neg(p):
    return (-p[0], -p[1])


# ---------------------------------------------------------------- two seats, turned by 180 degrees
def corner_road(L, east, south, *way):
    """The road along the north and east rims to the other base."""
    return L.lane(*east, *way, *[neg(p) for p in south[::-1]])


def middle_road(L, east, south, last=(-2., -1.5)):
    j = L.near
    if L.height == 'hill':                            # the ways up begin where these end, see compose.hill()
        L.lane(*south, j((-16.5, -8), .5), (-16.5, -1))
        L.lane(east[-1], j((-5, -17), .5), (-.5, -16))
        return None
    low = L.height == 'ledge'                         # the shelf stands where these roads would run
    knot = j((-6.6, -5.) if low else (-7.6, -7.2), .4)
    L.lane(*south, j((-16., -5.8) if low else (-14.5, -8.5), .5), knot, *([last] if not isinstance(last, list) else last))
    L.lane(j((-3, -L.half + 9.5), .1) if low else east[-1], j((-1.8, -14.) if low else (-6.4, -14.), .4), knot)
    return knot


def turn2_open(L, east, south):
    n, j = L.half, L.near
    corner_road(L, east, south, j((-2, -n + 9.5), 1.5), j((n - 15, -n + 9.5), 1.5), j((n - 9.5, -n + 16), 1.5), j((n - 9.5, -5), 1.5))
    middle_road(L, east, south)
    if L.height != 'hill':
        L.lane(j((6, -n + 9.5), 1.), j((8, -13), 1.5), j((5, -5), .5), (1.8, -1.6))


def turn2_lanes(L, east, south):
    n, j = L.half, L.near
    corner_road(L, east, south, j((-1, -n + 8.5)), j((n - 14, -n + 8.5)), j((n - 8.5, -n + 15)), j((n - 8.5, -4)))
    middle_road(L, east, south)
    a, b = j((-4., -17.), .5), j((17., 5.5), .5)
    L.band([a, (6, -16.8), (12, -12), (16.8, -5), b], 3.)
    L.band([(3.5, -10.5), (10, -4)], 2.2)
    x = round(6 + L.jig(1.4)) + .5
    L.plug(x, -16.5, 'z', 3, 5)
    L.lane((x, -n + 7.2), (x, -21.4))
    if L.height != 'hill':
        L.lane((x, -12.6), j((2.2, -7.), .3), (1.2, -2.))


def circle(L):
    """The ring road: wider when the riches are inside."""
    r = 16.8 if L.riches == 'fat' and L.height != 'hill' else 14.7
    return r, lambda a, q=r: (q * math.cos(math.radians(a)), q * math.sin(math.radians(a)))


def turn2_ring(L, east, south):
    n, j = L.half, L.near
    r, at = circle(L)
    ring = [at(a) for a in range(-45, -226, -18)]
    L.lane(*ring)
    L.lane(*east, j((-6, -n + 13), .6), at(-108))
    L.lane(*south, at(-162))
    gate = -45 + L.jig(10)
    if L.height != 'hill':
        L.bowl(r - 8., r - 3.5)
        L.lane(at(gate), at(gate, r - 6), at(gate, 2.4))
        c = round((r - 5.8) * .707 - .5) + .5
        L.plug(-c, -c, L.rng.choice('xz'), 3, 5)
    # the far corner is a yard of its own, one road there
    L.lane(at(-52), j((n - 14.5, -n + 13.5), .8), j((n - 9, -n + 8.5), .8))
    L.band([(-1, -n + 2.), (6, -n + 6), j((9.5, -19.5), .5)], 1.9)
    L.band([(n - 2., 1), (n - 6, -6), j((19.5, -9.5), .5)], 1.9)
    L.corner = (n - 9, -n + 8.5)


def turn2_river(L, east, south):
    n, j = L.half, L.near
    half = [j((5.5, -6.), .4), j((10, -11.8), .8), j((16.6, -16.4), .6), j((24, -26), .8), (n + 2, -n - 2.)]
    river = dict(width=2.2, points=[neg(p) for p in half[::-1]] + [(0, 0)] + half, swell=[dict(at=(0, 0), add=3.2, inner=1.8, outer=7.6)])
    L.rivers.append(river)
    flow = half[0]
    a = math.degrees(math.atan2(flow[0], -flow[1])) % 180
    L.fords.append(dict(at=(0, 0), angle=round(a), width=11., island=2.65, across=8.5))
    kind = L.rng.choice(['bridge', 'ford'])
    cross = ends(over(L, river, half[2], kind, wide=4.5), (0, -n))
    L.crossing = [cross[len(cross) // 2]]
    corner_road(L, east, south, j((-1, -n + 10)), j((8, -n + 9.5), .8), *cross, j((n - 9.5, -5)))
    v = (math.cos(math.radians(a)), math.sin(math.radians(a)))
    v = v if v[0] + v[1] < 0 else neg(v)
    middle_road(L, east, south, [(v[0] * 5.6, v[1] * 5.6), (v[0] * 3.8, v[1] * 3.8)])
    L.used.append((0, 0, 9.))


def turn2_pass(L, east, south):
    n, j = L.half, L.near
    corner_road(L, east, south, j((-1, -n + 9.5)), j((9, -n + 10), .8), j((17.5, -17.5), .5), j((n - 10, -8), .8))
    L.band([(4, -4), (n + 1, -n - 1)], 3.4)
    if L.height == 'hill':
        pass                                         # the hill itself is the way through: a gate would cut nothing off
    else:
        middle_road(L, east, south)
        L.pools.append((0, 0, 5.8))
        L.plug(9.5, -9.5, L.rng.choice('xz'), 3, 7)
    L.moat = 1.1


def turn2_thicket(L, east, south):
    n, j = L.half, L.near
    corner_road(L, east, south, j((-3, -n + 6.5), 1.), j((4, -n + 12), 1.), j((n - 15, -n + 7.5), 1.), j((n - 8, -n + 13), 1.), j((n - 12, -8), 1.), j((n - 7.5, -2), .8))
    knot = middle_road(L, east, south)
    L.lane(j((4, -n + 12), .1), j((8.5, -14), 1.), j((14, -9), 1.), j((n - 12, -8), .1))
    if L.height != 'hill':
        L.lane((8.5, -14), j((4.5, -8), .8), (1.6, -2.))
    forest(L)


# ---------------------------------------------------------------- two seats, mirrored: neighbours with a wall between them
def mirror_roads(L, east, south, north=-14.):
    """The wall runs from the north rim to the first gate; the way through the empty south is the longest."""
    n, j = L.half, L.near
    L.lane(*east, j((-10, -n + 13.), .5), (-5.2, north - 1.4), (0, north))
    bend = j((-n + 11, -5), .8)
    if L.height != 'hill':
        L.lane(*south, bend, j((-13, .5), .8), (-2.4, 0))
    else:
        L.lane(*south, bend)
    L.lane(bend, j((-n + 8.5, 9), 1.), j((-n + 13, n - 13), 1.), j((-9, n - 10.5), .8), (0, n - 10.5))
    L.band([(0, -n - 1), (0, north - 3.6)], 2.6)
    # the shortest way of all, right between the bases, once the crystal is gone
    L.plug(0, -n + 8.5, 'x', 3, 6)
    return bend


def mirror_lanes(L, east, south):
    n, j = L.half, L.near
    mirror_roads(L, east, south, -17.5)
    L.band([j((-17.5, -8.5), .5), j((-9, -9.5), .3), (0, -9.5)], 2.6)
    L.band([j((-17.5, 9.5), .6), j((-9, 11.5), .4), (0, 11.5)], 3.2)


def mirror_ring(L, east, south):
    n, j = L.half, L.near
    r, at = circle(L)
    L.lane(*[at(a) for a in range(-90, -271, -18)])
    L.lane(*east, j((-11, -n + 14.), .5), at(-112))
    L.lane(*south, at(-168))
    L.lane(at(144), j((-n + 13, n - 14), .8), j((-9, n - 9), .8), (0, n - 9))
    if L.height != 'hill':
        L.bowl(r - 8., r - 3.5)
        L.lane(at(90), at(90, r - 6), at(90, 2.4))
        L.lane(at(-90), at(-90, r - 6), at(-90, 2.4))
    L.band([(0, -n - 1), (0, -r - 4.4)], 2.6)
    L.plug(0, -n + 8.5, 'x', 3, 6)
    L.band([(-6, n - 15.), (0, n - 15.5)], 1.7)


def mirror_pass(L, east, south):
    n, j = L.half, L.near
    mirror_roads(L, east, south)
    L.band([(0, -9.), (0, -4)], 2.8)
    L.band([(0, 4), (0, n + 1)], 3.)
    if L.height == 'hill':
        L.moat = 1.1
    else:
        L.pools.append((0, 0, 5.8))


def mirror_thicket(L, east, south):
    n, j = L.half, L.near
    mirror_roads(L, east, south)
    x = -17. if L.height == 'hill' else -13.          # the way up the hill needs its place
    L.lane(j((x, .5), .4), j((x + 4, 10), 1.), j((-13, 16), 1.), j((-9, n - 10.5), .4))
    if L.height == 'ledge':
        L.lane((-6, -16.5), j((-9.5, -9), .6), j((x, .5), .4))
    else:
        L.lane((-10, -n + 13), j((x - 1, -11), 1.), j((x, .5), .4))
    forest(L)


def forest(L):
    """Woods everywhere but on the roads and in the clearings."""
    L.woods = 64 if L.seats == 2 else 60
    L.belt_count = 1300 if L.seats == 2 else 1900
    L.dense = True


# ---------------------------------------------------------------- four seats, turned by 90 degrees
PASS4 = 12.5          # where the ways to the neighbours cross the arms


def turn4_roads(L, east, south, r=PASS4):
    """Every seat has a yard behind an angle of rock. Both ways out go round its ends, then along the arms of the map
    to the crossing: that is what makes the neighbour 40 seconds away on a map of 90 cells, the most the game can hold."""
    n, j = L.half, L.near
    k = (-5.5, -r - .6)
    # from a table the ramp already leads that way
    on = [] if L.height == 'terraces' else [j((-18, -n + 7.2), .3)]
    L.lane(*east, *on, j((-9.6, -n + 7.2), .3), j((-5.4, -31), .2), j((-5.4, -23), .2), k, (0, -r))
    L.lane(*south, *[p[::-1] for p in on], j((-n + 7.2, -9.6), .3), j((-31, -5.4), .2), j((-23, -5.4), .2), (k[1], k[0]), (-r, 0))
    m = (-5.6, -5.6) if L.height != 'hill' else (-8.4, -8.4)
    if L.skeleton == 'ring':                          # the ring road itself is the way on; the angle keeps off it
        knee = (-.707 * (r + 5.), -.707 * (r + 5.))
    else:
        L.lane(k, m, (k[1], k[0]))
        knee = (-11.6, -11.6)
    tip = -n + (12. if L.riches == 'flanks' else 10.6)      # the huge deposit stands across the road from the tip
    L.band([(-11, tip), j((-11.2, -23), .3), knee, j((-23, -11.2), .3), (tip, -11)], 2.1, .6)
    return m


def to_middle(L, m):
    if L.height != 'hill':
        L.lane(m, (-2, -2))


def arm(L, low, wide=2.7):
    n, j = L.half, L.near
    L.band([(0, -n - 1), j((0, -36), .5), j((0, -26), .4), (0, low)], wide)


def turn4_river(L, east, south):
    n, j = L.half, L.near
    arm = dict(width=2.1, points=[(0, 0), (.6, -5), j((1.2, -9.5), .3), j((-.3, -15), .4), j((.5, -23), .4), j((1., -32), .6), j((0, -40), .6), (0, -n - 2)],
               swell=[dict(at=(0, 0), add=3.4, inner=2., outer=8.)])
    L.rivers.append(arm)
    L.fords.append(dict(at=(0, 0), angle=90, width=11.6, island=2.65, round=True))
    span = ends(over(L, arm, (0, -12.4), 'bridge', angle=0), (-9, -12.4))
    L.crossing = [(0, -12.4)]
    L.lane(*east, j((-18, -n + 7.2), .3), j((-9.8, -n + 7.2), .3), j((-6., -31), .2), j((-6., -23), .2), (-6.4, -14.6), span)
    L.lane(*south, j((-n + 7.2, -18), .3), j((-n + 7.2, -9.8), .3), j((-31, -6.), .2), j((-23, -6.), .2), (-13.2, -7.2), (-6.8, -5.6), (-4.6, -3.6))
    L.lane((-6.4, -14.6), (-6.4, -10.), (-6.8, -5.6))
    L.band([(-11.4, -n + 10.6), j((-11.4, -23), .3), (-12, -12), j((-23, -11.4), .3), (-n + 10.6, -11.4)], 2.1, .6)
    L.used.append((0, 0, 9.))


def turn4_pass(L, east, south):
    m = turn4_roads(L, east, south, 14.4 if L.height == 'hill' else PASS4)
    to_middle(L, m)
    arm(L, -PASS4 - (5.6 if L.height == 'hill' else 4.))
    if L.height != 'hill':
        L.band([(0, -8.4), (0, -6.6)], 1.5)
        L.pools.append((0, 0, 5.5))
    L.plug(0, -27., 'x', 3, 6)


def turn4_ring(L, east, south):
    r, at = circle(L)
    L.lane(*[at(a) for a in range(-90, -181, -15)])
    turn4_roads(L, east, south, r)
    if L.height != 'hill':
        L.bowl(r - 8., r - 3.5)
        L.lane(at(-90), at(-90, r - 6), at(-90, 2.4))
    arm(L, -r - 4.2)
    L.plug(0, -31., 'x', 3, 6)


def turn4_lanes(L, east, south):
    """Three ways out of the yard: round both ends of the rock and, once the crystal is gone, straight through its side."""
    m = turn4_roads(L, east, south, 14.4 if L.height == 'hill' else PASS4)
    to_middle(L, m)
    arm(L, -PASS4 - (5.6 if L.height == 'hill' else 4.))
    if L.height != 'hill':
        L.band([(0, -8.4), (0, -6.6)], 1.5)
    L.plug(-11.2, -20.5, 'x', 3, 5)
    L.lane((-14.8, -20.5), (-18, -20.8), L.near((-22, -23.5), .4), L.near((-27, -29), .5), east[0])
    L.band([L.near((-26, -20), .3), (-20.5, -15.8)], 1.7)


def turn4_thicket(L, east, south):
    n, j = L.half, L.near
    m = turn4_roads(L, east, south, 14.4 if L.height == 'hill' else PASS4)
    to_middle(L, m)
    arm(L, -PASS4 - (5.6 if L.height == 'hill' else 4.), 2.4)
    L.lane(j((-18, -n + 7.2), .1), j((-17, -28), .8), j((-23, -22.5), .8), j((-28, -17), .8), j((-n + 7.2, -18), .1))
    forest(L)


# ---------------------------------------------------------------- four seats in pairs: the ally in the south, the enemy in the east
def cross_roads(L, east, south, gap, foot=-9.2):
    """East and south ways both have to go round a spur, or the enemy would be half a minute away."""
    n, j = L.half, L.near
    knot = j((-22, foot + 4.), .4)
    side = j((-n + 11, foot + 1), .6)
    L.lane(*south, side, knot)
    L.lane(*east, j((-25., -26), .4), knot)
    L.lane(side, j((-n + 8, -6), .4), (-n + 8, 0))
    L.lane(knot, (-15.5, foot + 3.6), (-8.4, foot - 1.5), (-6.5, gap + 2.), (0, gap))
    L.band([(-18.6, -n - 1), (-18.6, foot - 2.6)], 2.4)
    return knot


def spine(L, gap, low, wide=2.8):
    """The wall between the sides with its gap in the north; low: where it stops before the middle."""
    L.band([(0, -L.half - 1), (0, low)], wide)


def cross_river(L, east, south):
    n, j = L.half, L.near
    gap = -25.5
    river = dict(width=2.3, points=[(0, -n - 2), (0, -36), (0, -25), (0, -12), (0, 0), (0, 12), (0, 25), (0, 36), (0, n + 2)],
                 swell=[dict(at=(0, 0), add=3.2, inner=1.8, outer=7.6)] + [dict(at=(0, s * z), add=v, inner=1., outer=5.) for z, v in ((-38, 1.1 + L.jig(.5)), (-16, 1. + L.jig(.5))) for s in (1, -1)])
    L.rivers.append(river)
    L.fords.append(dict(at=(0, 0), angle=0, width=11., island=2.65, across=8.5))
    knot = cross_roads(L, east, south, gap)
    if L.rng.random() < .5:
        L.bridge((0, gap), 0, 6.5)
    else:
        L.fords.append(dict(at=(0, gap), angle=0, width=4.5))
    L.crossing = [(0, gap)]
    L.lane(knot, j((-18, -5), .4), (-9.5, -2.5), (-5.2, -1.2))
    L.used.append((0, 0, 9.))


def cross_middle(L, knot):
    if L.height != 'hill':
        L.lane(knot, L.near((-18, -4.5), .4), (-9, -1.2), (-2.4, 0))


def cross_pass(L, east, south):
    gap = -27.
    knot = cross_roads(L, east, south, gap)
    spine(L, gap, -8.2)
    cross_middle(L, knot)
    if L.height != 'hill':
        L.pools.append((0, 0, 6.))
    if L.height != 'hill':
        L.plug(0, -14.5, 'x', 3, 6)


def cross_lanes(L, east, south):
    gap = -28.5
    knot = cross_roads(L, east, south, gap)
    L.band([(-9.5, -10.5), (0, -11)], 3.2)
    spine(L, gap, -16, 2.4)
    cross_middle(L, knot)
    if L.riches != 'flanks':                          # there the riches themselves stand where the gate would lead
        L.plug(0, -40., 'x', 3, 6)
    L.band([(-30, -6), (-24, 0)], 2.)


def cross_ring(L, east, south):
    n, j = L.half, L.near
    r, at = circle(L)
    L.lane(*[at(a) for a in range(-90, -181, -15)])
    knot, side = j((-25.5, -8.), .4), j((-n + 11, -10.5), .6)
    L.lane(*south, side, knot, at(-150))
    L.lane(*east, j((-24.5, -27), .5), knot)
    L.lane(side, j((-n + 8, -6), .4), (-n + 8, 0))
    L.band([(0, -n - 1), (0, -20.5)], 2.9)
    L.band([(-20.5, -n - 1), (-20.5, -13.)], 2.4)
    if L.height != 'hill':
        L.bowl(r - 8., r - 3.5)
        L.lane(at(-90), at(-90, r - 6), at(-90, 2.4))
        L.plug(round(-r + 5.8), 0, 'x', 4, 4, 'large')


def cross_thicket(L, east, south):
    n, j = L.half, L.near
    gap = -26.
    knot = cross_roads(L, east, south, gap)
    spine(L, gap, -9., 2.2)
    cross_middle(L, knot)
    forest(L)


DRAW = {(sym, name): globals()[f'{sym}_{name}'] for sym in HALF for name in SKELETON if f'{sym}_{name}' in globals()}
