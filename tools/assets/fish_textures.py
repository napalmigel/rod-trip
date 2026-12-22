"""Paints the fish's skins: per species a body texture (u along the fish, nose .. tail stalk; v round it, belly 0 ..
back 1, both sides alike) and a fin texture (u along the fin's root, v out to its edge), and golden ones. The body:
a back-to-belly shading, scales, the lateral line, the gill cover's edge, and the species' markings (shapes.FISH's
'pattern' and colours). Written to mod/beamng_fishing/art/shapes/beamngFishing/fish/ (shapes.FISH_TEX), named as BeamNG
reads them: *.color.png, a colour (sRGB) map.

Needs numpy, so it runs in Blender (its Python has numpy; the images are saved through it):
    blender -b --factory-startup --python tools/assets/fish_textures.py
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import shapes  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
OUT = os.path.join(ROOT, 'mod', 'beamng_fishing', 'art', 'shapes', 'beamngFishing', 'fish')
BODY_W, BODY_H = 512, 256
FIN_W, FIN_H = 128, 128
GOLD = np.array((1.0, 0.76, 0.24))


def col(h):
    return np.array(shapes.rgb(h), dtype=np.float32)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a * (1 - t) + b * t


def noise(w, h, cells, seed):
    """Smooth value noise in 0..1, cells across."""
    rng = np.random.default_rng(seed)
    gw, gh = cells + 2, max(2, int(cells * h / w)) + 2
    g = rng.random((gh, gw))
    x = np.linspace(0, gw - 2, w, endpoint=False)
    y = np.linspace(0, gh - 2, h, endpoint=False)
    xi, yi = x.astype(int), y.astype(int)
    xf, yf = x - xi, y - yi
    xf, yf = xf * xf * (3 - 2 * xf), yf * yf * (3 - 2 * yf)
    a = g[yi][:, xi] * (1 - xf) + g[yi][:, xi + 1] * xf
    b = g[yi + 1][:, xi] * (1 - xf) + g[yi + 1][:, xi + 1] * xf
    return a * (1 - yf[:, None]) + b * yf[:, None]


def spots(u, v, n, r, seed, region, aspect=2.6):
    """n round spots (radius r in u; v stretched by aspect: the skin's v is shorter than its u) in a region
    (u0, u1, v0, v1): 0..1, soft-edged. Also returns each pixel's nearest spot's index (for two-colour spots)."""
    rng = np.random.default_rng(seed)
    u0, u1, v0, v1 = region
    su = rng.uniform(u0, u1, n)
    sv = rng.uniform(v0, v1, n)
    sr = r * rng.uniform(0.6, 1.25, n)
    best = np.zeros(u.shape)
    which = np.zeros(u.shape, dtype=int)
    for i in range(n):
        d = np.sqrt((u - su[i]) ** 2 + ((v - sv[i]) / aspect) ** 2) / sr[i]
        s = 1 - smooth(0.7, 1.0, d)
        take = s > best
        which = np.where(take, i, which)
        best = np.maximum(best, s)
    return best, which


def body(fid, p):
    u = np.linspace(0, 1, BODY_W)[None, :].repeat(BODY_H, 0)
    v = np.linspace(0, 1, BODY_H)[:, None].repeat(BODY_W, 1)
    back, side, belly, fin, pat = (col(c) for c in p['colors'])
    pattern = p['pattern']
    seed = sum(ord(ch) for ch in fid)
    # back to belly, a little noise in it (no two scales alike)
    c = mix(belly[None, None], side[None, None], smooth(0.16, 0.42, v))
    c = mix(c, back[None, None], smooth(0.62, 0.92, v))
    c *= (0.94 + 0.12 * noise(BODY_W, BODY_H, 24, seed))[..., None]
    # scales: rows of arcs, darker rims, not on the head; bigger on a carp
    big = 26 if fid in ('carp', 'chub', 'tench') else (70 if fid in ('wels', 'conger', 'garfish') else 44)
    x = u * big
    y = v * big * 0.32 + 0.5 * (np.floor(x) % 2)
    fx, fy = x - np.floor(x), y - np.floor(y)
    r = np.sqrt((fx - 0.15) ** 2 + (fy - 0.5) ** 2 * 1.6)
    rim = smooth(0.42, 0.5, r) * (1 - smooth(0.5, 0.6, r))
    scaly = 0.0 if fid in ('wels', 'conger') else (0.22 if fid in ('carp', 'chub') else 0.12)
    c *= (1 - scaly * rim * smooth(0.17, 0.22, u) * smooth(0.08, 0.2, v))[..., None]
    # the lateral line, and the belly's sheen
    lat = np.abs(v - (0.58 + 0.04 * np.sin(np.pi * u))) < 0.006
    c = np.where((lat & (u > 0.2) & (u < 0.98))[..., None], c * 0.72, c)
    c += (0.08 * smooth(0.35, 0.05, v) * smooth(0.1, 0.3, u))[..., None]
    # the head: the gill cover's edge, darker lips
    gill = np.abs(u - (0.165 + 0.03 * np.sin(np.pi * np.clip((v - 0.15) / 0.7, 0, 1)))) < 0.004
    c = np.where((gill & (v > 0.15) & (v < 0.85))[..., None], c * 0.6, c)
    c = np.where((u < 0.025)[..., None], c * 0.75, c)
    up = smooth(0.25, 0.55, v)                             # (the markings fade toward the belly)
    if pattern == 'bars':                                   # perch, zander: dark bands across the back
        n = 6
        b = smooth(0.55, 0.85, 0.5 + 0.5 * np.cos(2 * np.pi * (u - 0.22) * n / 0.68))
        b *= smooth(0.18, 0.25, u) * (1 - smooth(0.88, 0.94, u)) * up
        c = mix(c, pat[None, None], b * 0.8)
    elif pattern == 'spots':
        if fid == 'pike':                                   # pale bean-shaped spots in rows
            s, _ = spots(u, v, 140, 0.012, seed, (0.18, 0.97, 0.3, 0.92), aspect=1.4)
            c = mix(c, pat[None, None], s * 0.85)
        elif fid == 'btrout':                               # black spots above, red ones with pale halos along the side
            s, _ = spots(u, v, 90, 0.008, seed, (0.12, 0.95, 0.5, 0.97))
            c = mix(c, np.array((0.08, 0.06, 0.05))[None, None], s * 0.9)
            halo, _ = spots(u, v, 26, 0.014, seed + 1, (0.25, 0.9, 0.38, 0.62))
            red, _ = spots(u, v, 26, 0.008, seed + 1, (0.25, 0.9, 0.38, 0.62))
            c = mix(c, np.array((0.93, 0.88, 0.75))[None, None], (halo - red).clip(0, 1) * 0.8)
            c = mix(c, pat[None, None], red * 0.95)
        elif fid == 'flounder':                             # orange spots on the brown top
            s, _ = spots(u, v, 40, 0.02, seed, (0.1, 0.95, 0.15, 0.95), aspect=1.0)
            c = mix(c, pat[None, None], s * 0.9)
        else:                                               # salmon, grayling: small dark spots, the upper half
            s, _ = spots(u, v, 70, 0.006, seed, (0.12, 0.9, 0.55, 0.97))
            c = mix(c, pat[None, None], s * 0.85)
    elif pattern == 'stripe':                               # rainbow trout: a pink band, black specks
        band = smooth(0.1, 0.0, np.abs(v - 0.52)) * smooth(0.12, 0.2, u) * (1 - smooth(0.94, 1.0, u))
        c = mix(c, pat[None, None], band * 0.75)
        s, _ = spots(u, v, 140, 0.004, seed, (0.12, 0.99, 0.45, 0.99))
        c = mix(c, np.array((0.07, 0.07, 0.07))[None, None], s * 0.9)
    elif pattern == 'mottled':                              # wels, cod: blotches
        m = smooth(0.55, 0.68, noise(BODY_W, BODY_H, 14, seed)) * smooth(0.25, 0.5, v)
        c = mix(c, pat[None, None], m * 0.7)
    elif pattern == 'waves':                                # mackerel: dark wavy bars over the back
        w = np.sin(2 * np.pi * (u * 13 + 0.35 * np.sin(2 * np.pi * v * 2.2)))
        b = smooth(0.4, 0.75, w) * smooth(0.62, 0.72, v) * smooth(0.15, 0.22, u)
        c = mix(c, pat[None, None], b * 0.9)
    elif pattern == 'band':                                 # gilt-head bream: the gold band between the eyes
        b = smooth(0.03, 0.0, np.abs(u - 0.1)) * smooth(0.55, 0.7, v)
        c = mix(c, pat[None, None], b)
    elif pattern == 'lines':                                # carp, chub, mullet, pollock: lines along the body
        if fid in ('mullet', 'pollock'):
            ln = smooth(0.12, 0.0, np.abs(np.sin(np.pi * v * 7))) * smooth(0.35, 0.45, v) * smooth(0.18, 0.25, u)
            c = mix(c, pat[None, None], ln * 0.6)
        else:
            c *= (1 - 0.18 * rim * smooth(0.18, 0.22, u) * smooth(0.12, 0.3, v))[..., None]
    return np.clip(c, 0, 1)


def fins(fid, p):
    u = np.linspace(0, 1, FIN_W)[None, :].repeat(FIN_H, 0)
    v = np.linspace(0, 1, FIN_H)[:, None].repeat(FIN_W, 1)
    back, side, belly, fin, pat = (col(c) for c in p['colors'])
    c = mix(mix(fin, side, 0.25)[None, None], (fin * 0.75)[None, None], smooth(0.1, 0.95, v))
    rays = smooth(0.9, 1.0, np.abs(np.cos(np.pi * u * 8)))
    c *= (1 - 0.14 * rays * smooth(0.05, 0.3, v))[..., None]
    c *= (1 - 0.25 * smooth(0.85, 1.0, v))[..., None]                 # (a darker edge)
    if p['pattern'] in ('spots', 'stripe') and fid not in ('flounder',):
        s, _ = spots(u, v, 18, 0.03, sum(map(ord, fid)) + 7, (0.05, 0.95, 0.2, 0.95), aspect=1.0)
        c = mix(c, np.array((0.07, 0.07, 0.07))[None, None], s * 0.7)
    return np.clip(c, 0, 1)


def golden(c):
    """The same skin in gold: its light and dark kept, a metal's sheen."""
    lum = (0.3 * c[..., 0] + 0.59 * c[..., 1] + 0.11 * c[..., 2])[..., None]
    return np.clip(GOLD[None, None] * (0.28 + 1.05 * lum) + 0.06, 0, 1)


def save(c, path):
    import bpy
    h, w = c.shape[:2]
    rgba = np.concatenate([c, np.ones((h, w, 1))], axis=2).astype(np.float32)
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=False)
    img.pixels[:] = rgba.reshape(-1)
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)


def main():
    os.makedirs(OUT, exist_ok=True)
    for fid in shapes.FISH:
        p = dict(shapes.FISH_DEFAULTS)
        p.update(shapes.FISH[fid])
        b, f = body(fid, p), fins(fid, p)
        save(b, os.path.join(OUT, f'{fid}_body.color.png'))
        save(f, os.path.join(OUT, f'{fid}_fin.color.png'))
        save(golden(b), os.path.join(OUT, f'{fid}_gold_body.color.png'))
        save(golden(f), os.path.join(OUT, f'{fid}_gold_fin.color.png'))
    print(f'{len(shapes.FISH)} species painted -> {OUT}')


if __name__ == '__main__':
    main()
