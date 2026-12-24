"""What's printed on the world's things (trip_world.py): the warning sign round a place that is bad for electronics (a real one's looks: a yellow triangle, a plate
with words, marker pen under it), and the label on the battery module out of an electric bus. All of it our own.
    python tools/assets/trip_world_textures.py        (needs: pip install pillow numpy)
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from trip_career_textures import pen, save
from workshop_textures import fit, font, rgb, scratches

S = 1024


def worn(im, seed, sun=0.32, rust=True):
    """Years outside: bleached, scratched, rust from the bolts and the edge."""
    a = np.asarray(im.convert('RGB')).astype(float) / 255
    h, w = a.shape[:2]
    y, x = np.mgrid[0:h, 0:w] / np.array([h, w]).reshape(2, 1, 1)
    k = sun * (0.55 + 0.45 * fit((w, h), seed, 3))[..., None]
    grey = a.mean(axis=2, keepdims=True)
    a = a * (1 - k) + (0.45 * grey + 0.42) * k
    s = scratches(w, h, 260, seed + 1, 90)[..., None]
    a = a * (1 - 0.4 * s) + rgb('#b9b6ac') * 0.4 * s
    a *= (0.92 + 0.10 * fit((w, h), seed + 2, 60))[..., None]
    if rust:
        spots = np.zeros((h, w))
        for cx, cy, r in ((0.5, 0.045, 0.05), (0.5, 0.955, 0.05), (0.03, 0.75, 0.05), (0.98, 0.3, 0.06), (0.93, 0.98, 0.07)):
            d = np.hypot((x - cx), (y - cy))
            spots += np.clip(1 - d / r, 0, 1)
            spots += 0.55 * np.clip(1 - np.abs(x - cx) / 0.012, 0, 1) * np.clip(1 - (y - cy) / 0.24, 0, 1) * (y > cy)       # (it runs down)
        spots = np.clip(spots * (0.4 + 1.1 * fit((w, h), seed + 3, 40)), 0, 1)[..., None]
        a = a * (1 - spots) + rgb('#6b3a1e') * (0.8 + 0.4 * fit((w, h), seed + 4, 90))[..., None] * spots
    return a


def text(d, at, s, size, fill, name='arialbd.ttf', anchor='mm'):
    d.text(at, s, font=font(name, size), fill=fill, anchor=anchor)


def sign():
    im = Image.new('RGB', (S, S), (226, 224, 214))
    d = ImageDraw.Draw(im)
    d.rectangle((14, 14, S - 14, S - 14), outline=(40, 40, 40), width=8)
    # the triangle and its bolt
    d.polygon([(512, 60), (838, 624), (186, 624)], fill=(28, 28, 26))
    d.polygon([(512, 126), (780, 590), (244, 590)], fill=(240, 186, 12))
    d.polygon([(548, 240), (420, 430), (500, 430), (452, 556), (612, 372), (524, 372), (590, 240)], fill=(28, 28, 26))
    text(d, (512, 694), 'STRONG INTERFERENCE', 72, (28, 28, 26))
    text(d, (512, 766), 'Electronic devices will fail', 50, (28, 28, 26), 'arial.ttf')
    text(d, (512, 826), 'beyond this point', 50, (28, 28, 26), 'arial.ttf')
    im = im.filter(ImageFilter.GaussianBlur(0.6))
    a = worn(im, 61)
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype('uint8'))
    pen(im, (520, 925), 'they mean you', 74, -3.0)
    save(np.asarray(im).astype(float) / 255, 'field_sign.color.png')


def label():
    W, H = 1024, 512
    im = Image.new('RGB', (W, H), (232, 230, 224))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W, 118), fill=(232, 98, 20))
    text(d, (36, 60), 'DANGER  HIGH VOLTAGE', 70, (250, 248, 240), anchor='lm')
    d.polygon([(140, 160), (244, 340), (36, 340)], fill=(28, 28, 26))
    d.polygon([(140, 186), (224, 330), (56, 330)], fill=(240, 186, 12))
    d.polygon([(150, 212), (112, 270), (138, 270), (122, 318), (172, 254), (144, 254), (164, 212)], fill=(28, 28, 26))
    for i, s in enumerate(('Traction battery module', '48 V  -  120 Ah  -  5.8 kWh', 'Do not open. Do not drop. Do not', 'store near anything you like.')):
        text(d, (280, 172 + 48 * i), s, 40 if i else 44, (30, 30, 30), 'arialbd.ttf' if i == 0 else 'arial.ttf', 'lm')
    for i in range(46):                                    # a barcode
        r = np.random.default_rng(90 + i)
        x = 40 + i * 9
        d.rectangle((x, 384, x + int(r.integers(2, 7)), 470), fill=(25, 25, 25))
    text(d, (500, 428), 'S/N  BUS-07-114  /  REV C', 38, (30, 30, 30), 'consola.ttf', 'lm')
    save(worn(im, 71, 0.16, False), 'cell_label.color.png')


def scrap():
    """Half a page, in a hurry: squared paper gone yellow, a fold, lines of handwriting one can't quite read from here."""
    W, H = 512, 1024
    a = np.ones((H, W, 3)) * rgb('#e6dfc6') * (0.93 + 0.09 * fit((W, H), 81, 9))[..., None]
    y, x = np.mgrid[0:H, 0:W]
    grid = np.minimum(np.abs((x + 6) % 26 - 13), np.abs((y + 4) % 26 - 13)) < 0.9
    a[grid] = a[grid] * 0.90 + rgb('#8fa7c4') * 0.10
    a *= (1 - 0.16 * np.exp(-((y - H / 2 + 3 * np.sin(x / 40)) / 5.0) ** 2))[..., None]
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype('uint8'))
    r = np.random.default_rng(83)
    words = 'if it still starts take it the good one is up the road I left the key and half a beer mind the wasps it was fine until here'.split()
    at, y0 = 0, 120
    while y0 < 860:
        line = ''
        while len(line) < 20:
            line += words[at % len(words)] + ' '
            at += 1
        pen(im, (W / 2 + float(r.uniform(-14, 14)), y0), line.strip(), 34, float(r.uniform(-1.6, 1.6)))
        y0 += 74
    save(np.asarray(im).astype(float) / 255, 'scrap.color.png')


if __name__ == '__main__':
    scrap()
    sign()
    label()
    print('painted')
