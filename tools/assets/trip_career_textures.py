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
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype('uint8')).save(OUT / name, optimize=True)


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


if __name__ == '__main__':
    sealant()
    lid()
    side()
    page()
    print('box_lid, box_side, box_page')
