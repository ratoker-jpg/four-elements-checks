"""Where a tank can lie in wait on a map (brief 462): python -m tools.mapgen.ambush <map.json> <trees_map.json> <picture.png> [title]
The trees are those of the game itself (auto/run.ps1 check_map_dump <map>), for the groves are planted when the map is put up.
For every place of 2 m where a tank can stand not further than 20 m from a road: from how far is it seen from that road at the most.
The rules of sight are those of rts/shade.gd and rts/vision_rules.json: a tree 0.9 m to each side, six squares of nine seen."""
import json
import math
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from .check import ACROSS, BODY, Net, Raster, gate_of, spline

SIGHT, WIDE, BEHIND, OVER, TOLERANCE = 20., .9, .8, 2.5, 1.5
NEVER, TEN, FAR = 'never', 'ten', 'far'


def hiding(data, dump):
    """[(x, z, how far off it is seen at the most, the nearest road)], metres."""
    r = Raster(data)
    net = Net(r, r.room(False), BODY)
    tree = net.from_place(gate_of(data['seats'][0]))
    half, high = dump['half'], np.array(dump['ground'])
    hide = np.array([t[:2] for t in dump['trees'] if t[2] < 16])
    stand = np.array([t[:2] for t in dump['trees']])
    at = lambda x, z: high[min(len(high) - 1, max(0, int((z + half) // 2))), min(len(high) - 1, max(0, int((x + half) // 2)))]
    foot = np.array([at(*t) for t in hide])
    road = []
    for q in data['roads']:
        last = None
        for c in spline(q['points'], .25):
            p = (c[0] * 4, c[1] * 4)
            if last is None or math.dist(p, last) >= 2:
                road.append(p)
                last = p
    road = np.array(road)
    level = np.array([at(*q) for q in road])
    nine = [(i, j) for i in (-1, 0, 1) for j in (-1, 0, 1)]
    out = []
    for k in np.flatnonzero(np.isfinite(tree[0])):
        x, z = (k % net.size + .5) * 2 - r.half, (k // net.size + .5) * 2 - r.half
        if np.hypot(stand[:, 0] - x, stand[:, 1] - z).min() < 2.3:
            continue
        d = np.hypot(road[:, 0] - x, road[:, 1] - z)
        near = d.min()
        if near > SIGHT or near < 4.5:
            continue
        mine, seen = at(x, z), 0.
        for i in np.flatnonzero(d < SIGHT):
            if d[i] <= seen or mine > level[i] + TOLERANCE:
                continue
            a = road[i]
            rel = hide - a
            close = (np.hypot(rel[:, 0], rel[:, 1]) < d[i] + 2) & (foot >= level[i] - OVER)
            rel = rel[close]
            lit = 0
            for u, v in nine:
                way = np.array((x + u - a[0], z + v - a[1]))
                long = math.hypot(*way)
                way = way / long
                s = rel @ way
                off = np.abs(rel[:, 0] * way[1] - rel[:, 1] * way[0])
                lit += not ((s > 0) & (s < long - BEHIND) & (off < WIDE)).any()
            if lit >= 6:
                seen = d[i]
        out.append((x, z, seen, near, mine))
    return out


def picture(data, dump, file, title='', size=1100):
    spots = hiding(data, dump)
    half = dump['half']
    m = size / half / 2
    r = Raster(data)
    im = np.zeros((r.n, r.n, 3), np.uint8)
    k = np.kron(r.kind, np.ones((4, 4), int))
    for level, ink in ((0, (104, 124, 70)), (1, (142, 158, 92)), (2, (188, 180, 118))):
        im[k == level] = ink
    im[k >= 3] = (178, 150, 104)
    im[r.road < 0] = (176, 142, 96)
    im[r.water < 0] = (52, 124, 160)
    im[r.wall < 1] = (58, 52, 50)
    p = Image.fromarray(im).resize((size, size), Image.BILINEAR)
    d = ImageDraw.Draw(p, 'RGBA')
    at = lambda x, z: ((x + half) * m, (z + half) * m)
    for q in data['stones']:
        x, z = at(q[0] * 4, q[1] * 4)
        d.ellipse((x - q[2] * m, z - q[2] * m, x + q[2] * m, z + q[2] * m), fill=(120, 112, 108, 255))
    for q in data['ores']:
        x, z = at(q['at'][0] * 4, q['at'][1] * 4)
        w = ACROSS[q['class']] * .53 * m
        d.ellipse((x - w, z - w, x + w, z + w), fill=(110, 220, 250, 255))
    never = ten = 0
    for x, z, seen, near, _ in spots:
        if seen > 10:
            continue
        never, ten = never + (seen == 0), ten + (seen > 0)
        a, b = at(x, z)
        d.rectangle((a - m, b - m, a + m, b + m), fill=(226, 44, 44, 190) if seen == 0 else (255, 168, 30, 190))
    for x, z, kind in dump['trees']:
        a, b = at(x, z)
        w = 1.25 * m
        d.ellipse((a - w, b - w, a + w, b + w), fill=(24, 74, 34, 255) if kind < 16 else (122, 96, 66, 255))
    font = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', size // 36)
    for s in data['seats']:
        a, b = at(s['at'][0] * 4, s['at'][1] * 4)
        w = 8 * m
        d.rectangle((a - w, b - w, a + w, b + w), fill=(40, 60, 90, 255))
        d.text((a, b), 'Штаб', font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', size // 60), fill=(255, 255, 255), anchor='mm')
    if title:
        d.rectangle((0, 0, size, size // 22), fill=(20, 24, 20, 215))
        d.text((10, size // 44), title, font=font, fill=(255, 255, 255), anchor='lm')
    if file:
        p.save(file)
    return dict(never=never * 4, ten=ten * 4, trees=sum(t[2] < 16 for t in dump['trees']), image=p, spots=spots)


if __name__ == '__main__':
    q = [json.loads(open(f, encoding='utf8').read()) for f in sys.argv[1:3]]
    got = picture(*q, sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else '')
    print({k: got[k] for k in ('never', 'ten', 'trees')})
