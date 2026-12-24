"""The bioreactor's textures (trip_robot.py): its beer keg, dented stainless with a faded band and a warning sticker, the pressure gauge's
face, the gaffer tape somebody wrote on with a marker, the e-bike battery's label; the diner's ketchup bottle that holds oil now. All
painted here, all of it our own (the maker's names are nobody's).
    <venv>/python.exe tools/assets/robot_textures.py        (needs: pip install pillow numpy)
"""
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import workshop_textures as wt
from workshop_textures import fit, font, noise, normal, rgb, scratches, text

wt.OUT = OUT = pathlib.Path(__file__).resolve().parents[2] / 'mod/beamng_fishing/art/shapes/beamngFishing/robot'
save = wt.save


def blur(a, r):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(r))).astype(float) / 255


def paste(c, im, at, wear):
    """An RGBA picture laid on c with its middle at (u, v from the top, 0..1), worn off by wear (0..1, the size of c)."""
    H, W = c.shape[:2]
    full = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    full.paste(im, (int(at[0] * W - im.width / 2), int(at[1] * H - im.height / 2)))
    a = np.asarray(full).astype(float) / 255
    k = (a[..., 3] * wear)[..., None]
    return c * (1 - k) + a[..., :3] * k


def keg():
    """Round the keg (x: 1.08 m, the face at 0.25, what's to the right of it further right), up it (y: 0.40 m): brushed steel, dents,
    a sun-bleached red band, dried runs, a yellow sticker, the volume stamped in."""
    W, H = 1024, 512
    r = np.random.default_rng(201)
    grain = np.asarray(Image.fromarray((r.random((H, W)) * 255).astype('uint8')).resize((W, H))).astype(float) / 255
    grain = np.asarray(Image.fromarray((grain * 255).astype('uint8')).filter(ImageFilter.BoxBlur(0)).resize((W // 16, H)).resize((W, H), Image.BICUBIC)).astype(float) / 255
    n1, n2, n3 = fit((W, H), 202, 5), fit((W, H), 203, 22), fit((W, H), 204, 60)
    c = rgb('#a6a9aa') * (0.90 + 0.10 * (grain - 0.5) + 0.10 * (n1 - 0.8))[..., None]
    y = np.linspace(0, 1, H)[:, None]                    # (0 at the top)
    # the brewery's band, mostly gone
    band = ((y > 0.60) & (y < 0.86)).astype(float) * np.ones((1, W))
    worn = np.clip((1.05 - 0.55 * n2 - 0.45 * n3 - 0.25 * (1 - n1)) * 4.0, 0, 1) * (1 - 0.7 * np.clip(scratches(W, H, 420, 205, 130) * 1.4, 0, 1))
    k = (band * worn * 0.92)[..., None]
    c = c * (1 - k) + rgb('#a4503f') * (0.92 + 0.12 * (n1 - 0.8))[..., None] * k
    im = Image.new('RGBA', (W, 120), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for x in (70, 560, 900):
        text(d, (x, 60), '30 L', font('bahnschrift.ttf', 62), (232, 226, 214, 255), 2)
    c = paste(c, im, (0.5, 0.73), worn * 0.8)
    # the sticker: hot, under pressure
    s = Image.new('RGBA', (128, 150), (0, 0, 0, 0))
    d = ImageDraw.Draw(s)
    d.rounded_rectangle([2, 2, 125, 147], 8, fill=(232, 190, 40, 255), outline=(24, 24, 22, 255), width=4)
    d.polygon([(64, 14), (112, 94), (16, 94)], outline=(24, 24, 22, 255), fill=(240, 202, 60, 255), width=7)
    d.line([(64, 40), (64, 68)], fill=(24, 24, 22, 255), width=9)
    d.ellipse([58, 75, 70, 87], fill=(24, 24, 22, 255))
    d.text((64, 110), 'HOT. HISSES.', font=font('bahnschrift.ttf', 17), fill=(24, 24, 22, 255), anchor='mm')
    d.text((64, 130), 'NOT AT YOU', font=font('bahnschrift.ttf', 17), fill=(24, 24, 22, 255), anchor='mm')
    c = paste(c, s, (0.122, 0.36), np.clip(1.6 - n3 * 0.75, 0, 1))
    # grime: runs, dust low down, fingerprints of broth round the hatch
    run = Image.new('L', (W, H), 0)
    d = ImageDraw.Draw(run)
    for _ in range(46):
        x, y0, ln = r.random() * W, H * 0.9 * r.random() ** 1.6, H * (0.08 + 0.35 * r.random() ** 2)
        d.line([(x, y0), (x + r.normal(0, 2), y0 + ln)], fill=int(50 + 120 * r.random()), width=int(2 + 4 * r.random()))
    run = blur(np.asarray(run).astype(float) / 255, 2.4)
    c = c * (1 - 0.30 * run)[..., None] + rgb('#6b5a38') * (0.20 * run)[..., None]
    dust = np.clip((y - 0.62) / 0.38, 0, 1) ** 1.4 * (0.5 + 0.5 * n1)
    c = c * (1 - 0.34 * dust)[..., None] + rgb('#b08a62') * (0.34 * dust)[..., None]
    fine = scratches(W, H, 700, 206, 90, 0.6)
    c = c * (1 - 0.20 * fine)[..., None] + 0.05 * np.roll(fine, 1, axis=0)[..., None]
    save(c, 'keg.color.png')
    dents = Image.new('L', (W, H), 128)
    d = ImageDraw.Draw(dents)
    for _ in range(26):
        x, y0, a, b = r.random() * W, r.random() * H, r.uniform(10, 46), r.uniform(8, 26)
        d.ellipse([x - a, y0 - b, x + a, y0 + b], fill=int(128 - r.uniform(30, 95)))
    dents = blur(np.asarray(dents).astype(float) / 255, 9)
    save(normal(6.0 * dents - 0.5 * fine + 0.10 * grain, 0.9), 'keg.normal.png')


def gauge():
    """A plain 63 mm pressure gauge of today: white, sans serif, a green and a red sector. Its needle sweeps 240 degrees, upright at 5."""
    N = 512
    im = Image.new('RGB', (N, N), (240, 241, 238))
    d = ImageDraw.Draw(im)
    c, R = N / 2, N / 2
    box, a0 = [58, 58, N - 58, N - 58], 150
    for u0, u1, col in ((0.0, 0.62, (58, 150, 84)), (0.62, 0.82, (242, 178, 34)), (0.82, 1.0, (214, 44, 40))):
        d.arc(box, a0 + 240 * u0, a0 + 240 * u1, fill=col, width=20)
    for i in range(51):
        a = np.radians(a0 + 240 * i / 50)
        big, mid = i % 10 == 0, i % 5 == 0
        r0, r1 = R * (0.66 if big else 0.71 if mid else 0.745), R * 0.80
        d.line([(c + np.cos(a) * r0, c + np.sin(a) * r0), (c + np.cos(a) * r1, c + np.sin(a) * r1)], fill=(20, 20, 22), width=9 if big else 5 if mid else 3)
        if big:
            d.text((c + np.cos(a) * R * 0.52, c + np.sin(a) * R * 0.52), str(i // 5), font=font('arialbd.ttf', 50), fill=(20, 20, 22), anchor='mm')
    d.text((c, c - R * 0.22), 'bar', font=font('arial.ttf', 40), fill=(20, 20, 22), anchor='mm')
    d.text((c, c + R * 0.56), 'CL. 2.5', font=font('arial.ttf', 26), fill=(70, 70, 74), anchor='mm')
    d.text((c, c + R * 0.70), 'NOT FOR FISH', font=font('arial.ttf', 26), fill=(70, 70, 74), anchor='mm')
    a = np.asarray(im).astype(float) / 255
    stain = np.clip(fit((N, N), 81, 4) - 0.80, 0, 1)
    y, x = np.mgrid[0:N, 0:N] / N - 0.5
    a = a * (1 - 0.30 * np.clip((np.hypot(x, y) - 0.40) * 7, 0, 1))[..., None] * (1 - 0.18 * stain)[..., None]
    save(a, 'gauge.color.png')


def tape():
    """Two strips of gaffer tape written on with a marker: the upper half and the lower half of the picture."""
    W, H = 512, 256
    base = np.zeros((H, W, 3))
    n1, n3 = fit((W, H), 211, 5), fit((W, H), 212, 70)
    weave = 0.5 + 0.5 * np.sin(np.arange(W) * 1.6)[None, :] * np.sin(np.arange(H) * 1.6)[:, None]
    base[:] = rgb('#c9c7be')
    c = base * (0.90 + 0.10 * (n1 - 0.8) + 0.05 * (weave - 0.5) + 0.05 * (n3 - 0.8))[..., None]
    ink = Image.new('L', (W, H), 0)
    d = ImageDraw.Draw(ink)
    d.text((W / 2, 64), 'FISH ONLY', font=font('segoeprb.ttf', 76), fill=255, anchor='mm')
    d.text((W / 2, 190), 'NO BOOTS!!', font=font('segoeprb.ttf', 72), fill=255, anchor='mm')
    d.line([(70, 236), (440, 230)], fill=255, width=7)
    k = blur(np.asarray(ink).astype(float) / 255, 0.8) * np.clip(1.5 - 0.6 * n3, 0, 1)
    c = c * (1 - 0.90 * k)[..., None] + rgb('#1b1c22') * (0.90 * k)[..., None]
    edge = np.clip(1 - np.minimum(np.arange(W), W - 1 - np.arange(W)) / 14, 0, 1)[None, :]
    c = c * (1 - 0.25 * edge)[..., None]
    save(c, 'tape.color.png')


def pack():
    """The e-bike battery's label."""
    W, H = 256, 512
    im = Image.new('RGB', (W, H), (38, 40, 44))
    d = ImageDraw.Draw(im)
    d.rectangle([26, 40, W - 26, H - 40], fill=(46, 49, 54), outline=(78, 82, 88), width=3)
    d.text((W / 2, 96), '36 V', font=font('bahnschrift.ttf', 66), fill=(226, 228, 230), anchor='mm')
    d.text((W / 2, 150), 'Li-ion 14 Ah', font=font('bahnschrift.ttf', 30), fill=(170, 174, 180), anchor='mm')
    d.rectangle([26, 190, W - 26, 236], fill=(224, 112, 30))
    d.text((W / 2, 213), 'CITY BIKE 07', font=font('bahnschrift.ttf', 30), fill=(28, 28, 30), anchor='mm')
    for i, s in enumerate(('DO NOT OPEN', 'DO NOT WET', 'DO NOT FEED FISH')):
        d.text((W / 2, 286 + 34 * i), s, font=font('bahnschrift.ttf', 21), fill=(150, 154, 160), anchor='mm')
    for i in range(34):
        x = 52 + i * 4.6
        d.line([(x, 398), (x, 440)], fill=(200, 202, 204), width=1 + (i * 7) % 3)
    a = np.asarray(im).astype(float) / 255
    a = a * (0.92 + 0.12 * (fit((W, H), 221, 6) - 0.8))[..., None] + 0.10 * scratches(W, H, 160, 222, 60)[..., None]
    save(a, 'pack.color.png')


def bottle():
    """The ketchup bottle: red squeeze plastic gone a little chalky, a strip of tape on it (once in front, once behind)."""
    W, H = 512, 256
    n1, n3 = fit((W, H), 231, 5), fit((W, H), 232, 50)
    c = rgb('#b3271e') * (0.92 + 0.14 * (n1 - 0.8) + 0.04 * (n3 - 0.8))[..., None]
    c = c + 0.07 * scratches(W, H, 160, 233, 50)[..., None]
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for x in (W * 0.25, W * 0.75):
        d.rectangle([x - 104, 74, x + 104, 186], fill=(206, 203, 192, 255))
        d.text((x, 106), 'OIL', font=font('segoeprb.ttf', 52), fill=(26, 27, 34, 255), anchor='mm')
        d.text((x, 156), 'not ketchup', font=font('segoeprb.ttf', 30), fill=(26, 27, 34, 255), anchor='mm')
    a = np.asarray(im).astype(float) / 255
    k = (a[..., 3] * np.clip(1.7 - 0.8 * n3, 0, 1))[..., None]
    c = c * (1 - k) + a[..., :3] * k
    drip = np.clip(fit((W, H), 234, 9) - 1.02, 0, 1) * 2
    c = c * (1 - 0.4 * np.clip(drip, 0, 1))[..., None]
    save(c, 'bottle.color.png')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob('*.png'):
        old.unlink()
    keg()
    gauge()
    tape()
    pack()
    bottle()
    print(f'textures -> {OUT}')


if __name__ == '__main__':
    main()
