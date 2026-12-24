"""The workshop kit's textures (trip_workshop.py): sun-bleached orange plastic, red and yellow powder coat chipped to the steel, and the
labels: what a tool of today has printed and stuck on it, plus a line in marker pen. All painted here, all of it our own.
    .venv/Scripts/python.exe tools/assets/trip_workshop_textures.py        (needs: pip install pillow numpy)"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from hands import _noise as noise, _normal as normal
from workshop_textures import font, rgb, save, scratches, text


def coat(name, colour, under, wear, seed, bleach=0.0):
    """Paint or plastic: worn through at the edges and in spots, scratched, paler where the sun was on it."""
    N = 512
    n1, n2, n3 = noise(N, 4, seed), noise(N, 20, seed + 1), noise(N, 58, seed + 2)
    y = np.linspace(0, 1, N)[:, None]
    edge = np.clip(1 - np.minimum(y, 1 - y) / 0.08, 0, 1)
    chip = np.clip((0.55 * n2 + 0.45 * n3 + 0.5 * edge - 1.06 + wear) * 9, 0, 1)
    c = rgb(colour) * (0.92 + 0.13 * (n1 - 0.8) + 0.05 * (n3 - 0.8))[..., None]
    pale = np.clip(bleach * (0.4 + 0.9 * (n1 - 0.5)), 0, 0.6)[..., None]
    c = c * (1 - pale) + (0.55 * c + 0.45 * np.array([0.86, 0.82, 0.76])) * pale
    c = c * (1 - chip)[..., None] + rgb(under) * (0.8 + 0.25 * n3)[..., None] * chip[..., None]
    fine = scratches(N, N, 170, seed + 3, 70)
    c = c * (1 - 0.20 * fine)[..., None] + 0.05 * np.roll(fine, 1, axis=0)[..., None]
    dust = np.clip(noise(N, 9, seed + 4) - 0.85, 0, 1)[..., None] * 0.5
    c = c * (1 - dust) + rgb('#b59f83') * dust
    save(c, name + '.color.png')
    save(normal(1 - 0.7 * chip + 0.05 * n3 - 0.3 * fine, 1.8), name + '.normal.png')


def label(name, w, h, ground, draw, wear=0.05, seed=1):
    im = Image.new('RGB', (w * 2, h * 2), tuple(int(255 * v) for v in rgb(ground)))
    d = ImageDraw.Draw(im)
    draw(d, w * 2, h * 2)
    a = np.asarray(im.resize((w, h), Image.LANCZOS)).astype(float) / 255
    big = max(w, h)
    n = noise(512, 26, seed)
    n = np.asarray(Image.fromarray((np.clip(n, 0, 1.6) / 1.6 * 255).astype('uint8')).resize((big, big))).astype(float)[:h, :w] / 255 * 1.6
    rub = np.clip((n - 1.12 + wear) * 7, 0, 1)[..., None]
    a = a * (1 - rub) + rgb('#8d8982') * rub
    a = a * (1 - 0.25 * scratches(w, h, 60, seed + 5, 60))[..., None]
    save(a, name + '.color.png')


def pen(d, at, s, size, fill=(24, 26, 34)):
    """Marker pen, by a hand in a hurry."""
    r, x = np.random.default_rng(len(s)), at[0]
    f = font('segoepr.ttf', size)
    for c in s:
        d.text((x, at[1] + r.normal(0, size * 0.03)), c, font=f, fill=fill, anchor='lm')
        x += d.textlength(c, font=f) * 0.98


def gun(d, w, h):
    d.rectangle([0, 0, w, h * 0.13], fill=(25, 27, 30))
    text(d, (w * 0.42, h * 0.47), 'UNBOLTER', font('impact.ttf', int(h * 0.56)), (25, 27, 30), 6)
    text(d, (w * 0.42, h * 0.86), '1700 Nm   REVERSE ONLY, REALLY', font('bahnschrift.ttf', int(h * 0.15)), (25, 27, 30), 2)
    d.rectangle([w * 0.80, h * 0.24, w * 0.98, h * 0.94], fill=(25, 27, 30))
    text(d, (w * 0.89, h * 0.60), '20V', font('impact.ttf', int(h * 0.40)), (214, 104, 34))


def pack(d, w, h):
    text(d, (w * 0.30, h * 0.5), '20 V  5.0 Ah', font('bahnschrift.ttf', int(h * 0.62)), (226, 226, 220), 2)
    d.rectangle([w * 0.60, h * 0.16, w * 0.97, h * 0.84], fill=(222, 214, 190))
    pen(d, (w * 0.63, h * 0.48), 'NOT YOURS', int(h * 0.46))


def weld(d, w, h):
    d.rectangle([0, h * 0.80, w, h], fill=(25, 27, 30))
    for i in range(14):                                                                      # (hazard stripes)
        x = i * w / 13
        d.polygon([(x, h), (x + w / 26, h), (x + w / 13, h * 0.80), (x + w / 26, h * 0.80)], fill=(232, 176, 32))
    text(d, (w * 0.50, h * 0.30), 'STITCHER 140', font('impact.ttf', int(h * 0.38)), (25, 27, 30), 4)
    text(d, (w * 0.50, h * 0.63), 'FLUX CORE   DO NOT LOOK   YOU LOOKED', font('bahnschrift.ttf', int(h * 0.14)), (25, 27, 30), 1)


def jack(d, w, h):
    d.rectangle([w * 0.02, h * 0.10, w * 0.64, h * 0.90], fill=(228, 226, 216))
    text(d, (w * 0.33, h * 0.38), '2.5 t', font('impact.ttf', int(h * 0.52)), (30, 32, 35))
    text(d, (w * 0.33, h * 0.75), 'NEVER WORK UNDER A CAR ON A JACK ALONE', font('bahnschrift.ttf', int(h * 0.105)), (170, 34, 30))
    pen(d, (w * 0.68, h * 0.50), 'mine. - 7', int(h * 0.34), (235, 232, 220))


def screen(d, w, h):
    d.rectangle([0, 0, w, h], fill=(12, 20, 22))
    text(d, (w * 0.40, h * 0.42), '140', font('consolab.ttf', int(h * 0.62)), (120, 240, 190))
    text(d, (w * 0.82, h * 0.46), 'A', font('consolab.ttf', int(h * 0.30)), (120, 240, 190))
    text(d, (w * 0.5, h * 0.84), 'WIRE LOW', font('consola.ttf', int(h * 0.16)), (90, 180, 150))


if __name__ == '__main__':
    coat('orange', '#c8692c', '#4a4845', 0.02, 201, 0.55)
    coat('coat', '#93332a', '#7d7f80', 0.10, 221, 0.35)
    coat('yellow', '#c49a35', '#6f7172', 0.07, 241, 0.40)
    label('label_gun', 512, 256, '#c8692c', gun, 0.10, 11)
    label('label_pack', 512, 128, '#1f2224', pack, 0.04, 12)
    label('label_weld', 512, 256, '#c49a35', weld, 0.08, 13)
    label('label_jack', 512, 128, '#93332a', jack, 0.10, 14)
    label('screen', 128, 128, '#0c1416', screen, -0.3, 15)
