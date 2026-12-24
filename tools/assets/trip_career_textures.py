"""What's on No. 7's lunchboxes (trip_career.py): a sun-bleached lid with two strips of masking tape and marker pen on them, the body's half-peeled sticker, the page in it. All of it our own.
    python tools/assets/trip_career_textures.py        (needs: pip install pillow numpy)
"""
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from workshop_textures import fit, font, rgb, scratches

OUT = pathlib.Path(__file__).resolve().parents[2] / 'mod/beamng_fishing/art/shapes/beamngFishing/trip'
PEN = (26, 28, 34)


def save(a, name):
    """Written with sides that are powers of two: the game loads no other (it says so in its log, and the thing is orange)."""
    OUT.mkdir(parents=True, exist_ok=True)
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype('uint8'))
    w, h = (2 ** round(np.log2(n)) for n in im.size)
    (im if im.size == (w, h) else im.resize((w, h), Image.LANCZOS)).save(OUT / name, optimize=True)


def tape(w, h, seed):
    """A strip of masking tape, torn at both ends: colour and cover (0 .. 1)."""
    r = np.random.default_rng(seed)
    crepe = fit((w, h), seed, 90)
    c = rgb('#cdb98a') * (0.86 + 0.16 * crepe[..., None])
    c *= 1 - 0.10 * np.clip(fit((w, h), seed + 1, 5)[..., None] - 0.8, 0, 1)
    a = np.ones((h, w))
    for side in (0, 1):
        e = np.cumsum(r.normal(0, 2.2, h))
        e = (e - e.min()) * 0.6 + 3
        for y in range(h):
            k = int(min(e[y], 34))
            if side:
                a[y, w - k:] = 0
            else:
                a[y, :k] = 0
    return c, a


def pen(im, at, s, size, tilt=0.0, name='segoeprb.ttf'):
    """Marker pen: a line of writing, a little uneven."""
    f = font(name, size)
    w = int(f.getlength(s)) + 40
    t = Image.new('L', (w, size * 2), 0)
    ImageDraw.Draw(t).text((20, size), s, font=f, fill=235, anchor='lm')
    t = t.rotate(tilt, expand=True, resample=Image.BICUBIC).filter(ImageFilter.GaussianBlur(0.7))
    im.paste(PEN, (int(at[0] - t.width / 2), int(at[1] - t.height / 2)), t)


def lid():
    W, H, w, h = 1024, 1024, 1440, 1000                # (drawn as the lid is, then pressed together)
    y, x = np.mgrid[0:h, 0:w] / np.array([h, w]).reshape(2, 1, 1)
    base = rgb('#5d87a6') * (0.90 + 0.14 * fit((w, h), 3, 4)[..., None])
    sun = np.clip(1.15 - np.hypot(x - 0.42, y - 0.4) * 1.3, 0, 1)[..., None]
    base = base * (1 - 0.30 * sun) + rgb('#a9bfca') * 0.30 * sun
    rim = np.minimum(np.minimum(x * w, (1 - x) * w), np.minimum(y * h, (1 - y) * h))
    base *= (0.93 + 0.07 * np.clip(np.abs(rim - 62) / 6, 0, 1))[..., None]        # (a groove round it)
    s = scratches(w, h, 420, 5, 120)[..., None]
    base = base * (1 - 0.35 * s) + rgb('#c6d3da') * 0.35 * s
    im = Image.fromarray((np.clip(base, 0, 1) * 255).astype('uint8'))
    for (tw, th, cx, cy, tilt, seed) in ((1180, 230, 690, 320, 1.6, 21), (860, 170, 560, 660, -2.2, 33), (230, 210, 1190, 690, 5.0, 47)):
        c, a = tape(tw, th, seed)
        t = Image.fromarray((np.clip(c, 0, 1) * 255).astype('uint8')).rotate(tilt, expand=True, resample=Image.BICUBIC)
        m = Image.fromarray((a * 255).astype('uint8')).rotate(tilt, expand=True, resample=Image.BICUBIC)
        shade = m.filter(ImageFilter.GaussianBlur(5)).point(lambda v: v * 0.35)
        at = (int(cx - t.width / 2), int(cy - t.height / 2))
        im.paste((20, 30, 38), (at[0] + 3, at[1] + 5), shade)
        im.paste(t, at, m)
    pen(im, (690, 318), 'take what you need', 104, 1.6)
    pen(im, (560, 662), 'leave what you can', 78, -2.2)
    d = ImageDraw.Draw(im)
    d.line([(1140, 636), (1240, 626), (1172, 764)], fill=PEN, width=20, joint='curve')          # (its 7, crossed)
    d.line([(1158, 702), (1238, 694)], fill=PEN, width=15)
    a = np.asarray(im.resize((W, H), Image.LANCZOS)).astype(float) / 255
    dust = np.clip(fit((W, H), 41, 7) - 0.75, 0, 1)[..., None] * 0.35
    save(a * (1 - dust) + rgb('#a5694a') * dust, 'box_lid.color.png')


def side():
    W, H = 2048, 256
    a = rgb('#c9ccc6') * (0.93 + 0.08 * fit((W, H), 8, 5)[..., None])
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype('uint8'))
    d = ImageDraw.Draw(im)
    for k in range(5):                                 # (what's printed on such a box: how full it is)
        y = 214 - k * 38
        d.line([(1330, y), (1330 + (46 if k % 2 == 0 else 28), y)], fill=(150, 158, 158), width=3)
    f = font('arial.ttf', 22)
    d.text((1386, 62), '1.2 L', font=f, fill=(150, 158, 158), anchor='lm')
    d.text((1386, 138), '0.6 L', font=f, fill=(150, 158, 158), anchor='lm')
    # a shop's sticker, half of it peeled off
    r = np.random.default_rng(6)
    pts = [(300, 70), (560, 62)] + [(560 - i * 22 + int(r.normal(0, 7)), 90 + i * 13) for i in range(9)] + [(312, 206)]
    d.polygon(pts, fill=(226, 222, 206))
    d.rectangle((318, 84, 470, 112), fill=(196, 74, 48))
    d.text((326, 98), 'REDUCED', font=font('arialbd.ttf', 24), fill=(240, 234, 220), anchor='lm')
    for i in range(16):
        d.line([(324 + i * 7, 128), (324 + i * 7, 172)], fill=(60, 60, 60), width=1 + (i * 5) % 4)
    b = np.asarray(im).astype(float) / 255
    s = scratches(W, H, 300, 12, 70)[..., None]
    b = b * (1 - 0.22 * s) + 0.22 * s * rgb('#eef0ec')
    dirt = (np.clip(np.linspace(-0.25, 1, H), 0, 1) ** 2)[:, None, None] * (0.35 + 0.4 * fit((W, H), 13, 14)[..., None])
    save(b * (1 - dirt) + rgb('#8f5f48') * dirt, 'box_side.color.png')


def page():
    W, H = 512, 512
    a = rgb('#e4dfcd') * (0.94 + 0.07 * fit((W, H), 17, 5)[..., None])
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype('uint8'))
    d = ImageDraw.Draw(im)
    for y in range(52, H, 34):
        d.line([(0, y), (W, y)], fill=(170, 186, 200), width=2)
    d.line([(64, 0), (64, H)], fill=(208, 140, 130), width=2)
    r = np.random.default_rng(9)
    for i, y in enumerate(range(44, 452, 34)):         # (handwriting as it looks from standing: joined strokes)
        x, end = 80 + int(r.random() * 10), 470 - int(r.random() * (180 if i % 4 == 3 else 40))
        while x < end:
            n = int(20 + r.random() * 52)
            pts = [(x + k * 5, y - 6 + (-1) ** k * (3 + 5 * r.random())) for k in range(max(2, n // 5))]
            d.line(pts, fill=(38, 44, 78), width=3)
            x += n + 12
    d.line([(388, 462), (430, 458), (402, 502)], fill=(38, 44, 78), width=5)
    b = np.asarray(im).astype(float) / 255
    fold = np.exp(-((np.arange(H) - H / 2) / 5.0) ** 2)[:, None, None] * 0.16
    save(b * (1 - fold), 'box_page.color.png')


def sealant():
    """Round a spray can: a big plain label, the kind that shouts from a petrol station's shelf, sun on it for years."""
    W, H = 512, 512
    im = Image.new('RGB', (W, H), (196, 62, 38))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 360, W, H), fill=(34, 37, 42))
    d.rectangle((0, 350, W, 360), fill=(232, 226, 208))
    d.rectangle((0, 0, W, 26), fill=(34, 37, 42))
    for x0 in (0, 256):
        d.text((x0 + 128, 92), 'TYRE', font=font('ariblk.ttf', 62), fill=(240, 234, 218), anchor='mm')
        d.text((x0 + 128, 150), 'FIX', font=font('ariblk.ttf', 62), fill=(246, 206, 62), anchor='mm')
        d.ellipse((x0 + 74, 200, x0 + 182, 308), outline=(20, 20, 22), width=22)
        d.ellipse((x0 + 108, 234, x0 + 148, 274), outline=(240, 234, 218), width=7)
        d.text((x0 + 128, 400), 'SEALS + INFLATES', font=font('arialbd.ttf', 22), fill=(240, 234, 218), anchor='mm')
        d.text((x0 + 128, 432), '400 ml  -  one tyre', font=font('arial.ttf', 19), fill=(190, 188, 178), anchor='mm')
        for i in range(18):
            d.line([(x0 + 82 + i * 5, 456), (x0 + 82 + i * 5, 488)], fill=(226, 222, 206), width=1 + (i * 7) % 3)
    a = np.asarray(im.transpose(Image.FLIP_TOP_BOTTOM).transpose(Image.FLIP_TOP_BOTTOM)).astype(float) / 255
    s = scratches(W, H, 240, 31, 50)[..., None]
    a = a * (0.88 + 0.12 * fit((W, H), 27, 6)[..., None])
    a = a * (1 - 0.4 * s) + 0.4 * s * rgb('#b5b8b8')
    fade = 0.24 * (0.5 + 0.5 * np.cos(np.linspace(0, 2 * np.pi, W)))[None, :, None]
    save(a * (1 - fade) + fade * rgb('#d8c8b4'), 'sealant.color.png')


def _car(d, x, y, s, ink, width=7):
    """A saloon of about 1990 seen from its side, in outline, 100 units long: nobody's in particular."""
    P = lambda l: [(x + px * s, y - py * s) for px, py in l]  # noqa: E731
    d.line(P([(2, 9), (1, 16), (4, 21), (24, 23), (36, 34), (62, 34.5), (77, 23.5), (97, 21), (99, 13), (98, 8), (91, 7)]), fill=ink, width=width, joint='curve')
    d.line(P([(73, 7), (30, 7)]), fill=ink, width=width)
    d.line(P([(12, 7), (2, 9)]), fill=ink, width=width)
    d.line(P([(29, 23.5), (37.5, 31.8), (48, 32), (48, 23.5), (29, 23.5)]), fill=ink, width=width // 2, joint='curve')
    d.line(P([(51, 23.5), (51, 32), (61, 32), (71, 23.8), (51, 23.5)]), fill=ink, width=width // 2, joint='curve')
    d.line(P([(3, 15), (97, 15)]), fill=ink, width=width // 2)
    for wx in (21, 82):
        for r, w in ((9.2, width), (4.6, width // 2)):
            d.ellipse((x + (wx - r) * s, y - (7 + r) * s, x + (wx + r) * s, y - (7 - r) * s), outline=ink, width=w)


def catalogue():
    """Its cover (the left half) and its back: two inks on cheap card, a mug has stood on it, its corners are worn to the paper."""
    W, H = 512, 720
    ink, red, card = (40, 36, 32), (170, 58, 32), (222, 212, 184)
    im = Image.new('RGB', (2 * W, H), card)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W, 236), fill=red)
    d.text((44, 84), 'PARTS', font=font('ariblk.ttf', 104), fill=(238, 228, 202), anchor='lm')
    d.text((48, 172), 'catalogue', font=font('arialbd.ttf', 62), fill=(238, 228, 202), anchor='lm')
    d.line([(44, 268), (W - 44, 268)], fill=ink, width=5)
    _car(d, 40, 486, 4.35, ink)
    d.line([(44, 540), (W - 44, 540)], fill=ink, width=5)
    for i, t in enumerate(('Engine', 'Drive', 'Chassis', 'Cabin', 'Outside')):
        d.text((44, 568 + i * 27), f'{i + 1}   {t}', font=font('arial.ttf', 23), fill=ink, anchor='lm')
    d.text((W - 44, 676), 'one car, every part', font=font('ariali.ttf', 22), fill=red, anchor='rm')
    d.rectangle((W + 60, 560, W + 60 + 190, 660), fill=(238, 232, 214))
    for i in range(34):
        d.line([(W + 70 + i * 5, 572), (W + 70 + i * 5, 636)], fill=ink, width=1 + (i * 7) % 4)
    d.text((W + 256, 92), 'Genuine parts fit.', font=font('arialbd.ttf', 30), fill=ink, anchor='mm')
    ring = Image.new('L', im.size, 0)
    r = ImageDraw.Draw(ring)
    r.arc((250, 300, 470, 520), 20, 350, fill=150, width=9)
    r.arc((W + 120, 200, W + 340, 420), 190, 500, fill=120, width=8)
    ring = np.asarray(ring.filter(ImageFilter.GaussianBlur(2.2))).astype(float)[..., None] / 255
    a = np.asarray(im).astype(float) / 255
    a = a * (0.90 + 0.12 * fit((2 * W, H), 61, 5)[..., None])
    a = a * (1 - 0.45 * ring) + 0.45 * ring * rgb('#6a4a2a')
    # worn: at the edges and corners, along a crease down its middle, scratches all over
    y, x = np.mgrid[0:H, 0:2 * W]
    xx = x % W
    e = np.minimum(np.minimum(xx, W - xx), np.minimum(y, H - y)).astype(float)
    corner = np.minimum(np.hypot(W - xx, H - y), np.hypot(W - xx, y))
    wear = np.clip(1 - e / (5 + 12 * fit((2 * W, H), 63, 16)), 0, 1) + np.clip(1 - corner / (46 + 40 * fit((2 * W, H), 64, 9)), 0, 1)
    crease = np.exp(-((xx - 0.70 * W - 0.10 * y + 9 * np.sin(y / 60)) / 2.2) ** 2) * 0.75
    s = scratches(2 * W, H, 500, 65, 60)
    k = np.clip(wear * 0.8 + crease + 0.45 * s, 0, 1)[..., None]
    a = a * (1 - k) + k * rgb('#e6dcc4')
    a *= (0.80 + 0.20 * np.clip(e / 40, 0, 1))[..., None] ** 0.5
    save(a, 'catalogue.color.png')


def carton():
    """A box a car part comes in: brown board, its sides (left) with a stripe and a word, its lid (right) taped shut, a white label with a cog on it."""
    W, H = 512, 512
    board = np.ones((H, 2 * W, 3)) * rgb('#a98258')
    x = np.mgrid[0:H, 0:2 * W][1]
    board *= (0.90 + 0.13 * fit((2 * W, H), 81, 6))[..., None] * (0.985 + 0.015 * np.sin(x * 0.9))[..., None]
    im = Image.fromarray((np.clip(board, 0, 1) * 255).astype('uint8'))
    d = ImageDraw.Draw(im)
    red, ink = (150, 52, 32), (52, 42, 34)
    d.rectangle((0, 330, W, 400), fill=red)
    d.text((30, 366), 'GENUINE PART', font=font('ariblk.ttf', 50), fill=(214, 190, 152), anchor='lm')
    d.text((30, 268), 'handle with care', font=font('ariali.ttf', 34), fill=ink, anchor='lm')
    for i in range(3):                                     # (this way up)
        ax = 400 + i * 34 - 34
        d.polygon([(ax, 240), (ax + 12, 262), (ax - 12, 262)], fill=ink)
        d.rectangle((ax - 4, 262, ax + 4, 290), fill=ink)
    tape_ = Image.new('RGBA', (2 * W, 84), (196, 164, 112, 200))
    im.paste(tape_.crop((0, 0, W, 84)), (W, 214), tape_.crop((0, 0, W, 84)))
    d.rectangle((W + 60, 40, W + 330, 196), fill=(226, 222, 208))
    d.text((W + 76, 66), 'PART No.', font=font('arialbd.ttf', 20), fill=ink, anchor='lm')
    d.text((W + 76, 100), '0417-88-91', font=font('arialbd.ttf', 34), fill=ink, anchor='lm')
    for i in range(30):
        d.line([(W + 78 + i * 5, 130), (W + 78 + i * 5, 182)], fill=ink, width=1 + (i * 7) % 4)
    cx, cy = W + 284, 150
    for k in range(8):
        a = k * np.pi / 4
        d.line([(cx, cy), (cx + 34 * np.cos(a), cy + 34 * np.sin(a))], fill=red, width=11)
    d.ellipse((cx - 24, cy - 24, cx + 24, cy + 24), fill=red)
    d.ellipse((cx - 10, cy - 10, cx + 10, cy + 10), fill=(226, 222, 208))
    a = np.asarray(im).astype(float) / 255
    y = np.mgrid[0:H, 0:2 * W][0]
    e = np.minimum(np.minimum(x % W, W - x % W), np.minimum(y, H - y))
    s = scratches(2 * W, H, 260, 83, 60)[..., None]
    a = a * (1 - 0.25 * s) + 0.25 * s * rgb('#cfae80')
    save(a * (0.74 + 0.26 * np.clip(e / 16, 0, 1))[..., None], 'carton.color.png')


def tarp():
    """A tarpaulin that was blue: woven, sun-bleached along its folds, eyelets round its hem, red dust in it."""
    W, H = 1024, 452
    y, x = np.mgrid[0:H, 0:W]
    a = np.ones((H, W, 3)) * rgb('#3f6076')
    a *= (0.95 + 0.05 * np.sign(np.sin(x * 1.05) * np.sin(y * 1.05)))[..., None]
    a *= (0.84 + 0.24 * fit((W, H), 71, 5))[..., None]
    folds = np.maximum(np.exp(-(((x / W * 4) % 1 - 0.5) / 0.018) ** 2), np.exp(-(((y / H * 2) % 1 - 0.5) / 0.03) ** 2))[..., None]
    a = a * (1 - 0.35 * folds) + 0.35 * folds * rgb('#9fb2ba')
    dirt = np.clip(fit((W, H), 72, 4) * 1.6 - 0.75, 0, 1)[..., None] * 0.5
    a = a * (1 - dirt) + dirt * rgb('#8a6a50')
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype('uint8'))
    d = ImageDraw.Draw(im)
    for ex in list(range(18, W, 110)):
        for ey in (16, H - 16):
            d.ellipse((ex - 6, ey - 6, ex + 6, ey + 6), fill=(24, 26, 28), outline=(168, 168, 160), width=3)
    save(np.asarray(im).astype(float) / 255, 'tarp.color.png')


if __name__ == '__main__':
    catalogue()
    tarp()
    carton()
    sealant()
    lid()
    side()
    page()
    print('box_lid, box_side, box_page')
