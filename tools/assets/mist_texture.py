"""The mist on the water at dawn (motes.lua's 'mist'): one sheet of it, low and wide, thick at the water and torn above,
fading to nothing long before the picture's edge. The game's own smoke pictures are round puffs: on a lake they look like
cotton. Made here from smooth noise.
    .venv/Scripts/python.exe tools/assets/mist_texture.py"""
import pathlib

import numpy as np
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parents[2] / 'mod/beamng_fishing/art/shapes/beamngFishing/mist.png'
N = 512


def noise(rng, cells_x, cells_y):
    """Smooth noise, 0..1, so many cells across and down."""
    g = Image.fromarray((rng.random((cells_y + 3, cells_x + 3)) * 255).astype(np.uint8))
    return np.asarray(g.resize((N, N), Image.BICUBIC), dtype=np.float32) / 255


def main():
    rng = np.random.default_rng(7)
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / (N - 1)
    wisps = 0.5 * noise(rng, 4, 9) + 0.3 * noise(rng, 9, 22) + 0.2 * noise(rng, 18, 40)
    # the water is at the middle of the picture (the particle's own place): a little under it, a longer fade above
    up = (0.5 - y) + 0.02 * (noise(rng, 5, 2) - 0.5)
    band = np.where(up > 0, np.exp(-(np.abs(up) / 0.085) ** 1.4), np.exp(-(up / 0.035) ** 2))
    side = np.clip(1 - np.abs(x - 0.5) / 0.48, 0, 1)
    side = side * side * (3 - 2 * side)
    a = band * side * np.clip(0.45 + 0.9 * (wisps - 0.3), 0, 1)
    a = np.clip(a / a.max(), 0, 1)
    a[0, :] = a[-1, :] = a[:, 0] = a[:, -1] = 0
    rgba = np.full((N, N, 4), 255, np.uint8)
    rgba[..., 3] = (a * 255 + 0.5).astype(np.uint8)
    Image.fromarray(rgba, 'RGBA').save(OUT, optimize=True)
    print(OUT)


if __name__ == '__main__':
    main()
