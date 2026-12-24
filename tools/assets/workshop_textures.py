"""The debender's textures (workshop_shapes.py): its turned and scratched barrel with the maker's print, its chipped paint,
the grip's rubber, the two gauges' faces, the bit's heat-blued steel, the beer's label, the cigar's leaf and band. All
painted here, all of it our own.
    .venv/Scripts/python.exe tools/assets/workshop_textures.py        (needs: pip install pillow numpy)
"""
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from hands import _noise as noise, _normal as normal

OUT = pathlib.Path(__file__).resolve().parents[2] / 'mod/beamng_fishing/art/shapes/beamngFishing/workshop'
FONTS = pathlib.Path('C:/Windows/Fonts')


def rgb(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def save(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype('uint8')).save(OUT / name, optimize=True)


def font(name, size):
    return ImageFont.truetype(str(FONTS / name), size)


def fit(size, seed, cells):
    """noise() at any size."""
    a = noise(512, cells, seed)
    return np.asarray(Image.fromarray((np.clip(a, 0, 1.6) / 1.6 * 255).astype('uint8')).resize(size, Image.BICUBIC)).astype(float) / 255 * 1.6


def scratches(w, h, count, seed, long, straight=0.0):
    """Fine lines, 0 .. 1."""
    r, im = np.random.default_rng(seed), Image.new('L', (w, h), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y, a = r.random() * w, r.random() * h, (r.normal(0, 0.25) if r.random() < straight else r.random() * np.pi)
        ln = long * (0.2 + r.random() ** 2)
        d.line([(x, y), (x + np.cos(a) * ln, y + np.sin(a) * ln)], fill=int(60 + 195 * r.random() ** 2), width=1)
    return np.asarray(im).astype(float) / 255


def text(d, at, s, f, fill, spacing=0):
    """A line of text about its middle, its letters spaced out."""
    w = sum(d.textlength(c, font=f) for c in s) + spacing * (len(s) - 1)
    x = at[0] - w / 2
    for c in s:
        d.text((x, at[1]), c, font=f, fill=fill, anchor='lm')
        x += d.textlength(c, font=f) + spacing


def barrel():
    """Round the barrel along x (0.27 m), along it up (0.14 m): turned aluminium, the print on both sides."""
    W, H = 1024, 1024
    r = np.random.default_rng(3)
    turned = np.repeat(np.asarray(Image.fromarray((r.random((H, 1)) * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(0.8))).astype(float) / 255, W, 1)
    base = 0.63 + 0.07 * (turned - 0.5) + 0.05 * (fit((W, H), 5, 5) - 0.8)
    y = np.linspace(0, 1, H)[:, None]
    grime = np.clip(1 - np.minimum(y, 1 - y) / 0.07, 0, 1) ** 1.5 * (0.45 + 0.4 * fit((W, H), 9, 11))
    fine = scratches(W, H, 520, 7, 120, 0.5)
    c = base[..., None] * np.array([1.0, 1.01, 1.03])
    # the print: drawn in millimetres x 8, then laid along the barrel (seen from outside the picture is mirrored)
    s, w, h = 8, 128 * 8, 44 * 8
    ink = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(ink)
    d.rectangle([0, 13 * s, 7 * s, 31 * s], fill=(173, 42, 44, 255))
    d.rectangle([w - 7 * s, 13 * s, w, 31 * s], fill=(173, 42, 44, 255))
    text(d, (w / 2, 19.5 * s), 'DEBENDER', font('impact.ttf', 21 * s), (150, 30, 33, 255), 2.0 * s)
    text(d, (w / 2, 33.5 * s), 'UNBENDING TOOL  No. 22   6 BAR   RUNS ON BEER', font('bahnschrift.ttf', int(4.0 * s)), (32, 35, 39, 255), 0.35 * s)
    d.rectangle([9 * s, 29.6 * s, w - 9 * s, 30.2 * s], fill=(32, 35, 39, 255))
    d.rectangle([9 * s, 8.2 * s, w - 9 * s, 8.8 * s], fill=(32, 35, 39, 255))
    ink = ink.resize((int(128 / 140 * H), int(44 / 270 * W)), Image.LANCZOS)
    worn = np.clip((fit((W, H), 21, 34) - 0.24) * 7, 0, 1) * (1 - 0.8 * np.clip(scratches(W, H, 260, 8, 90) * 1.5, 0, 1))
    for flip, u in ((Image.Transpose.TRANSPOSE, 0.545), (Image.Transpose.TRANSVERSE, 0.0)):
        im = ink.transpose(flip)
        full = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        full.paste(im, (W // 2 - im.width // 2, H // 2 - im.height // 2))
        a = np.roll(np.asarray(full).astype(float) / 255, int((u - 0.5) * W), axis=1)
        k = (a[..., 3] * worn)[..., None] * 0.94
        c = c * (1 - k) + a[..., :3] * k
    c = c * (1 - 0.75 * np.clip(grime, 0, 1))[..., None] + rgb('#2b2722') * (0.25 * np.clip(grime, 0, 1))[..., None]
    c = c * (1 - 0.28 * fine)[..., None] + 0.10 * np.roll(fine, 1, axis=0)[..., None]
    save(c, 'barrel.color.png')
    save(normal(0.35 * turned - 0.9 * fine, 0.9), 'barrel.normal.png')


def paint():
    """Chipped machine paint: grey-blue, primer and bare metal at the chips."""
    N = 512
    n1, n2, n3 = noise(N, 6, 11), noise(N, 22, 12), noise(N, 60, 13)
    y = np.linspace(0, 1, N)[:, None]
    edge = np.clip(1 - np.minimum(y, 1 - y) / 0.10, 0, 1)
    chip = np.clip((0.55 * n2 + 0.45 * n3 + 0.50 * edge - 1.02) * 9, 0, 1)
    ring = np.clip(np.asarray(Image.fromarray((chip * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(2.2))).astype(float) / 255 * 2.2, 0, 1) - chip
    c = rgb('#465a6b') * (0.90 + 0.14 * (n1 - 0.8) + 0.05 * (n3 - 0.8))[..., None]
    c = c * (1 - 0.55 * np.clip(ring, 0, 1))[..., None]
    c = c * (1 - chip)[..., None] + (rgb('#a7a9aa') * (0.8 + 0.25 * n3)[..., None]) * chip[..., None]
    fine = scratches(N, N, 150, 17, 60)
    c = c * (1 - 0.22 * fine)[..., None]
    save(c, 'paint.color.png')
    save(normal(1 - 0.7 * chip + 0.05 * n3, 2.0), 'paint.normal.png')


def grip():
    """Soft black-grey rubber, stippled."""
    N = 512
    r = np.random.default_rng(23)
    dots = np.asarray(Image.fromarray((r.random((N // 3, N // 3)) * 255).astype('uint8')).resize((N, N), Image.BICUBIC)).astype(float) / 255
    c = rgb('#34393f') * (0.86 + 0.18 * (noise(N, 5, 24) - 0.8) + 0.22 * (dots - 0.5))[..., None]
    save(c, 'grip.color.png')
    save(normal(dots, 2.4), 'grip.normal.png')


def dial(name, title, colour, marks):
    N = 512
    im = Image.new('RGB', (N, N), (236, 229, 208))
    d = ImageDraw.Draw(im)
    c, R = N / 2, N / 2
    d.ellipse([6, 6, N - 6, N - 6], outline=(40, 38, 34), width=8)
    d.arc([54, 54, N - 54, N - 54], 150, 200, fill=(173, 42, 44), width=30)          # (nearly empty)
    d.arc([54, 54, N - 54, N - 54], 200, 390, fill=colour, width=14)
    for i in range(13):
        a = np.radians(150 + 240 * i / 12)
        big = i % 3 == 0
        r0, r1 = R * (0.62 if big else 0.72), R * 0.86
        d.line([(c + np.cos(a) * r0, c + np.sin(a) * r0), (c + np.cos(a) * r1, c + np.sin(a) * r1)], fill=(30, 28, 26), width=12 if big else 6)
    f = font('bahnschrift.ttf', 62)
    for s, deg in marks:
        a = np.radians(deg)
        d.text((c + np.cos(a) * R * 0.44, c + np.sin(a) * R * 0.44), s, font=f, fill=(30, 28, 26), anchor='mm')
    d.text((c, c + R * 0.62), title, font=font('impact.ttf', 78), fill=(30, 28, 26), anchor='mm')
    a = np.asarray(im).astype(float) / 255
    y, x = np.mgrid[0:N, 0:N] / N - 0.5
    a = a * (1 - 0.35 * np.clip((np.hypot(x, y) - 0.36) * 6, 0, 1))[..., None] * (0.95 + 0.08 * (noise(N, 5, 31) - 0.8))[..., None]
    save(a, name)


def bit():
    """Tool steel along v: bright at the shank, straw, purple and blue where it got hot, ground bright at its edge."""
    N = 256
    v = np.linspace(1, 0, N)
    stops = [(0.0, '#6d7072'), (0.35, '#7b7a74'), (0.52, '#a58a4e'), (0.62, '#7d4d6d'), (0.72, '#3b5a92'), (0.84, '#5f7480'), (0.93, '#9a9c9c'), (1.0, '#c4c6c6')]
    cols = np.stack([np.interp(v, [s[0] for s in stops], [rgb(s[1])[k] for s in stops]) for k in range(3)], axis=-1)
    c = np.repeat(cols[:, None, :], N, 1) * (0.88 + 0.2 * (noise(N, 12, 41) - 0.7))[..., None]
    c *= (1 - 0.3 * scratches(N, N, 90, 42, 50))[..., None]
    save(c, 'bit.color.png')


def label():
    """The beer's: round the bottle, twice the same."""
    W, H = 1024, 300
    im = Image.new('RGB', (W, H), (226, 211, 168))
    d = ImageDraw.Draw(im)
    for k in (0, 1):
        x = W * (0.25 + 0.5 * k)
        d.rectangle([x - 252, 10, x + 252, H - 10], outline=(38, 62, 48), width=7)
        d.rectangle([x - 240, 22, x + 240, H - 22], outline=(176, 138, 53), width=3)
        d.ellipse([x - 118, 30, x + 118, 176], fill=(38, 62, 48))
        # a car's bumper: bent above, straight below
        d.line([(x - 76, 86), (x - 40, 86), (x - 14, 116), (x + 12, 70), (x + 40, 92), (x + 76, 84)], fill=(226, 211, 168), width=11, joint='curve')
        d.line([(x - 76, 138), (x + 76, 138)], fill=(214, 168, 64), width=11)
        text(d, (x, 206), 'STRAIGHT LAGER', font('impact.ttf', 58), (160, 38, 34), 3)
        text(d, (x, 254), 'BREWED FOR MACHINES', font('bahnschrift.ttf', 25), (38, 62, 48), 3)
    H = 256                                                     # (the game cooks powers of two only: 1024 x 300 failed)
    a = np.asarray(im.resize((W, H), Image.LANCZOS)).astype(float) / 255
    n = fit((W, H), 51, 9)
    a = a * (0.93 + 0.12 * (n - 0.8))[..., None] * (1 - 0.12 * scratches(W, H, 60, 52, 70))[..., None]
    save(a, 'label.color.png')


def cigar():
    N = 512
    y, x = np.mgrid[0:N, 0:N] / N
    vein = np.abs(((x * 5 + y * 2.2 + 0.05 * noise(N, 5, 61)) % 1) - 0.5)
    c = rgb('#5e3a20') * (0.80 + 0.28 * (noise(N, 9, 62) - 0.6) + 0.16 * (noise(N, 40, 63) - 0.8))[..., None]
    c = c * (1 - 0.28 * np.exp(-(vein / 0.02) ** 2))[..., None]
    wrap = (y * 6 + x) % 1                                       # (the leaf's edge winding round)
    c = c * (1 - 0.45 * np.exp(-((wrap - 0.5) / 0.02) ** 2))[..., None]
    save(c, 'cigar.color.png')
    save(normal(1 - np.exp(-((wrap - 0.5) / 0.03) ** 2) - 0.4 * np.exp(-(vein / 0.02) ** 2), 1.6), 'cigar.normal.png')
    W, H = 512, 128
    im = Image.new('RGB', (W, H), (140, 28, 30))
    d = ImageDraw.Draw(im)
    for yy in (0, H - 16):
        d.rectangle([0, yy, W, yy + 16], fill=(196, 158, 66))
    for k in range(4):
        xx = W * (k + 0.5) / 4
        d.ellipse([xx - 34, 30, xx + 34, 98], fill=(196, 158, 66))
        d.text((xx, 64), 'D', font=font('georgiab.ttf', 56), fill=(120, 22, 26), anchor='mm')
    save(np.asarray(im).astype(float) / 255, 'band.color.png')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    barrel()
    paint()
    grip()
    dial('dial_beer.color.png', 'BEER', (196, 146, 40), (('E', 158), ('F', 382)))
    dial('dial_cigar.color.png', 'SMOKE', (110, 112, 114), (('E', 158), ('F', 382)))
    bit()
    label()
    cigar()
    print(f'textures -> {OUT}')


if __name__ == '__main__':
    main()
