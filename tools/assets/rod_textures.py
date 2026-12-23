"""Paints the rods' textures (shapes.rod_materials): per rod its blank (fibreglass streaks, or a carbon twill weave),
its grips (cork with pits and ring joins, or EVA foam, plain or ribbed) and its thread wraps (silk threads with metallic
trim); and the reels' (reels.materials): each one's paint and its spool of line. u runs round a part, v along it (shapes.lathe's UVs). Written to
mod/beamng_fishing/art/shapes/beamngFishing/rod/ (shapes.ROD_TEX) as *.color.png.

Needs numpy, so it runs in Blender (fish_textures.py's helpers save through it):
    blender -b --factory-startup --python tools/assets/rod_textures.py
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import reels  # noqa: E402
import shapes  # noqa: E402
from fish_textures import col, mix, noise, save, smooth  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
OUT = os.path.join(ROOT, 'mod', 'beamng_fishing', 'art', 'shapes', 'beamngFishing', 'rod')
W, H = 128, 256                 # u round a part, v along it


def grid(w=W, h=H):
    u = np.linspace(0, 1, w, endpoint=False)[None, :].repeat(h, 0)
    v = np.linspace(0, 1, h, endpoint=False)[:, None].repeat(w, 1)
    return u, v


def flat(c, w=W, h=H):
    return np.ones((h, w, 3)) * c[None, None]


def blank(kind, base, seed):
    u, v = grid()
    c = flat(base)
    if kind == 'carbon':
        # a 2 x 2 twill: tows crossing at right angles, each a little shaded across its width
        n = 16
        cu, cv = u * n, v * n * 2
        tow = (np.floor(cu) + np.floor(cv)) % 4 < 2
        across = np.where(tow, cu - np.floor(cu), cv - np.floor(cv))
        shade = 0.72 + 0.5 * np.sin(np.pi * across) * np.where(tow, 1.0, 0.75)
        c = c * shade[..., None]
    else:
        streak = noise(W, H, 40, seed)            # fibres along the blank
        streak = np.repeat(streak[:1], H, 0) * 0.7 + noise(W, H, 6, seed + 1) * 0.3
        c = c * (0.9 + 0.16 * streak)[..., None]
    return np.clip(c, 0, 1)


def grip(kind, seed):
    u, v = grid()
    if kind == 'cork':
        c = mix(col('#b98a57')[None, None], col('#d8b27c')[None, None], noise(W, H, 18, seed))
        pits = noise(W, H, 60, seed + 2)
        c = c * (1 - 0.55 * smooth(0.72, 0.86, pits))[..., None]           # dark pits
        c = c * (1 - 0.25 * smooth(0.55, 0.7, noise(W, H, 90, seed + 3)) * 0.5)[..., None]
        rings = smooth(0.012, 0.0, np.abs((v * 6) % 1 - 0.5) - 0.488)       # the joins between cork rings
        c = c * (1 - 0.35 * rings)[..., None]
        return np.clip(c, 0, 1)
    base = col('#26272a')
    c = flat(base) * (0.85 + 0.3 * noise(W, H, 70, seed))[..., None]        # foam grain
    if kind == 'eva_ribbed':
        rib = 0.5 + 0.5 * np.cos(2 * np.pi * v * 10)
        c = c * (0.7 + 0.45 * rib)[..., None]
    return np.clip(c, 0, 1)


def wrap(thread, trim):
    u, v = grid()
    c = flat(thread) * (0.82 + 0.2 * (0.5 + 0.5 * np.cos(2 * np.pi * v * 46)))[..., None]   # the threads, round
    band = (smooth(0.06, 0.1, v) - smooth(0.12, 0.16, v)) + (smooth(0.84, 0.88, v) - smooth(0.9, 0.94, v))
    c = mix(c, trim[None, None], np.clip(band, 0, 1))
    edge = smooth(0.03, 0.0, v) + smooth(0.97, 1.0, v)                       # (darker where the wrap ends)
    return np.clip(c * (1 - 0.3 * np.clip(edge, 0, 1))[..., None], 0, 1)


def reel(paint, seed):
    u, v = grid()
    brushed = np.repeat(noise(W, H, 50, seed)[:, :1], W, 1) * 0.5 + noise(W, H, 80, seed + 1) * 0.5
    c = flat(paint) * (0.88 + 0.2 * brushed)[..., None]
    return np.clip(c, 0, 1)


def spool(line, braid, seed, marks=False):
    """marks: the line dyed every few metres (a drum's: you see it turn)."""
    u, v = grid()
    turns = 0.5 + 0.5 * np.cos(2 * np.pi * v * 64)                          # the line, wound round
    c = flat(line) * (0.72 + 0.32 * turns)[..., None]
    if braid:                                                                # a braid: woven, it crosses
        cross = 0.5 + 0.5 * np.cos(2 * np.pi * (v * 64 + u * 8))
        c = c * (0.85 + 0.2 * cross)[..., None]
    c = c * (0.9 + 0.15 * noise(W, H, 30, seed))[..., None]
    if marks:
        band = 0.5 + 0.5 * np.cos(2 * np.pi * (u * 3 + v * 0.6))
        c = mix(c, c * 0.45, smooth(0.80, 0.95, band))
    return np.clip(c, 0, 1)


def main():
    os.makedirs(OUT, exist_ok=True)
    for i, (rid, r) in enumerate(shapes.RODS.items()):
        look = shapes.ROD_LOOK[rid]
        seed = 101 + i * 17
        save(blank(look['blank'], col(r['blank']), seed), os.path.join(OUT, f'{rid}_blank.color.png'))
        save(grip(look['grip'], seed), os.path.join(OUT, f'{rid}_grip.color.png'))
        save(wrap(col(r['wrap']), col(r['trim'])), os.path.join(OUT, f'{rid}_wrap.color.png'))
    for i, (rid, r) in enumerate(reels.REELS.items()):
        seed = 301 + i * 17
        save(reel(col(r['paint']), seed), os.path.join(OUT, f'reel_{rid}_paint.color.png'))
        save(spool(col(r['line']), r['kind'] == 'drum', seed, r['kind'] == 'drum'), os.path.join(OUT, f'reel_{rid}_line.color.png'))
    print(f'{len(shapes.RODS)} rods, {len(reels.REELS)} reels painted -> {OUT}')


if __name__ == '__main__':
    main()
