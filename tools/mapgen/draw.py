"""A quick plan of a map for whoever tunes the recipes. The pictures for the lobby are made by the game."""
import numpy as np
from PIL import Image, ImageDraw
from .check import Raster, Net, LANE, BODY, gate_of


def plan(data, file, facts=None):
    r = Raster(data)
    im = np.zeros((r.n, r.n, 3), np.uint8)
    im[:] = (96, 120, 50)
    im[r.high] = (150, 170, 80)
    k = np.kron(r.kind, np.ones((4, 4), int))
    im[k >= 2] = (190, 150, 100)
    im[r.road < 0] = (170, 130, 80)
    im[r.water < 0] = (40, 120, 160)
    im[(r.water < .8) & r.cross] = (110, 200, 210)
    im[r.shut(True)] = im[r.shut(True)] // 2
    im[r.wall < 1] = (60, 50, 60)
    im[(r.trees < 0)] = (30, 90, 30)
    im[r.stuff < 0] = (120, 220, 255)
    for trees, least, ink in ((True, LANE, (255, 60, 60)), (False, BODY, (255, 255, 0))):
        net = Net(r, r.room(trees), least)
        for s in data['seats'][1:]:
            t = net.from_place(gate_of(data['seats'][0]))
            for x, z in (net.path(t, net.node(gate_of(s))) if t else None) or []:
                im[z * 2:z * 2 + 2, x * 2:x * 2 + 2] = ink
    p = Image.fromarray(im).resize((r.n * 2, r.n * 2), 0)
    d = ImageDraw.Draw(p)
    for s in data['seats']:
        x, z = (s['at'][0] * 4 + r.half) * 2, (s['at'][1] * 4 + r.half) * 2
        d.rectangle((x - 12, z - 12, x + 12, z + 12), fill=(230, 60, 200))
    if facts:
        d.text((8, 8), str(facts), fill=(255, 255, 255))
    p.save(file)
