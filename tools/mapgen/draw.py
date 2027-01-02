"""A quick plan of a map for whoever tunes the recipes. The pictures for the lobby are made by the game."""
import numpy as np
from PIL import Image, ImageDraw
from .check import Raster, Net, LANE, BODY, ACROSS, THIRD, gate_of


def plan(data, file, facts=None):
    r = Raster(data)
    im = np.zeros((r.n, r.n, 3), np.uint8)
    im[:] = (96, 120, 50)
    im[r.high] = (150, 170, 80)
    im[np.kron(r.kind == THIRD, np.ones((4, 4), bool))] = (205, 205, 130)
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


# ground of every biome: low, high, road, water, wood, cliff
PAINT = dict(green=((92, 116, 58), (128, 150, 82), (160, 126, 82), (52, 124, 160), (44, 78, 38), (54, 52, 44)),
             sand=((176, 140, 88), (206, 172, 116), (128, 86, 54), (54, 140, 142), (98, 106, 52), (92, 62, 44)),
             snow=((158, 170, 184), (202, 212, 222), (104, 94, 86), (62, 112, 152), (70, 94, 88), (74, 80, 94)),
             ash=((74, 67, 65), (108, 98, 93), (134, 104, 76), (58, 122, 104), (44, 38, 38), (32, 28, 30)))
SIDES = {1: (86, 229, 87), 3: (188, 99, 255), 0: (0, 225, 239), 2: (255, 191, 22)}


def thumb(data, size=300):
    """A small picture of a map for the sheets and for the lobby until the game has made its own."""
    r = Raster(data)
    low, high, road, water, wood, cliff = PAINT[data['biome']]
    im = np.zeros((r.n, r.n, 3), float)
    im[:] = low
    im[r.high] = high
    im[np.kron(r.kind == THIRD, np.ones((4, 4), bool))] = [min(255, v * 1.32 + 14) for v in high]
    k = np.kron(r.kind, np.ones((4, 4), int))
    im[k >= 2] = [(a + b) / 2 for a, b in zip(high, road)]
    lone = np.clip(r.trees / 1.5 + .5, 0, 1)[..., None]
    im = im * lone + np.array(wood) * (1 - lone)
    im[r.road < 0] = road
    im[r.water < 0] = water
    im[(r.water < .8) & r.cross & (r.road < 5)] = [min(255, v + 62) for v in water]
    im[r.wall < 1.2] = cliff
    p = Image.fromarray(im.astype(np.uint8)).resize((size * 3, size * 3), Image.BILINEAR)
    d = ImageDraw.Draw(p)
    m = size * 3 / r.n
    at = lambda q: ((q[0] * 4 + r.half) * m, (q[1] * 4 + r.half) * m)
    for q in data['stones']:
        x, z = at(q)
        d.ellipse((x - q[2] * m, z - q[2] * m, x + q[2] * m, z + q[2] * m), fill=tuple(int(v * 1.35) for v in cliff))
    for q in data.get('objects', []):
        x, z = at(q['at'])
        w = 9 * m
        d.ellipse((x - w, z - w, x + w, z + w), outline=(255, 246, 214), width=max(3, int(2.2 * m)))
        d.ellipse((x - w * .35, z - w * .35, x + w * .35, z + w * .35), fill=(255, 246, 214))
    for q in data['ores']:
        x, z = at(q['at'])
        w = ACROSS[q['class']] * .62 * m
        ink = (255, 92, 160) if q.get('plug') else (122, 236, 255) if q['class'] != 'endless' else (255, 255, 255)
        d.polygon([(x, z - w), (x + w * .8, z), (x, z + w), (x - w * .8, z)], fill=ink, outline=(16, 60, 86))
        if q['class'] == 'endless':
            w *= .55
            d.polygon([(x, z - w), (x + w * .8, z), (x, z + w), (x - w * .8, z)], fill=(40, 190, 240))
    for s in data['seats']:
        x, z = at(s['at'])
        w = 8 * m
        d.rounded_rectangle((x - w, z - w, x + w, z + w), 3 * m, fill=SIDES[s['hq']], outline=(12, 16, 20), width=max(2, int(1.6 * m)))
    return p.resize((size, size), Image.LANCZOS)


def sheet(maps, file, cols=6, width=1920, head=''):
    """maps: [(label, data)]. Name, what it is about, the layers in words."""
    from PIL import ImageFont
    font = lambda s, bold=False: ImageFont.truetype('C:/Windows/Fonts/' + ('segoeuib.ttf' if bold else 'segoeui.ttf'), s)
    gap = 14
    w = (width - gap * (cols + 1)) // cols
    foot, top = 112, 78
    rows = -(-len(maps) // cols)
    im = Image.new('RGB', (width, top + rows * (w + foot + gap) + 6), (20, 24, 29))
    d = ImageDraw.Draw(im)
    d.text((gap, 8), head, font=font(24, True), fill=(240, 244, 248))
    x = gap
    for ink, text in (((86, 229, 87), 'штаб'), ((122, 236, 255), 'залежь'), ((255, 255, 255), 'бесконечная'), ((255, 92, 160), 'проход, заваленный кристаллами'), ((255, 246, 214), 'площадка объекта')):
        d.rectangle((x, 49, x + 13, 62), fill=ink)
        d.text((x + 19, 45), text, font=font(15), fill=(178, 188, 198))
        x += 44 + d.textlength(text, font=font(15))
    for i, (label, data) in enumerate(maps):
        x, y = gap + i % cols * (w + gap), top + i // cols * (w + foot + gap)
        im.paste(thumb(data, w), (x, y))
        d.text((x, y + w + 4), label, font=font(17, True), fill=(240, 244, 248))
        line, ty = '', y + w + 29
        for word in data['idea'].split(' ') + [None]:
            if word is None or d.textlength(line + word, font=font(14)) > w:
                d.text((x, ty), line, font=font(14), fill=(178, 188, 198))
                line, ty = '', ty + 18
            line += (word or '') + ' '
    im.save(file)
