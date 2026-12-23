"""The camp furniture's cloth, bark, wood and steel (camp_shapes.py): photographs from Poly Haven (CC0), coloured, with a
normal map made from their light and dark; the logs' ends, the quilt and the grilled fish are painted here.
    .venv/Scripts/python.exe tools/assets/camp_textures.py        (needs: pip install pillow numpy)
"""
import pathlib

import numpy as np
from PIL import Image

from hands import _noise as noise, _normal as normal
from ui_textures import photo

OUT = pathlib.Path(__file__).resolve().parents[2] / 'mod/beamng_fishing/art/shapes/beamngFishing/camp'
N = 512


def rgb(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def save(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype('uint8')).save(OUT / name)


def grey(name, size=N):
    a = np.asarray(photo(name).resize((size, size), Image.LANCZOS)).astype(float) / 255
    return a, a.mean(axis=2)


def cloth(src, colour, name, contrast=0.8, stain=0.10, bump=2.2, seed=1):
    _, g = grey(src)
    marks = (g / g.mean()) ** contrast
    worn = 1 + stain * (noise(N, 4, seed) + 0.6 * noise(N, 9, seed + 1) - 0.8)
    save(rgb(colour) * (marks * worn)[..., None], f'{name}.color.png')
    save(normal(marks, bump), f'{name}.normal.png')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    cloth('hessian_230', '#85784f', 'canvas', 0.35, 0.12, 1.3, 3)
    cloth('denim_fabric_04', '#33503f', 'seat', 1.6, 0.16, 5.0, 5)
    # bark, as it is; the same charred
    a, g = grey('bark_brown_02')
    save(a * 0.92, 'bark.color.png')
    save(normal(g, 5.0), 'bark.normal.png')
    ash = np.clip((noise(N, 14, 31) - 0.62) * 4, 0, 1) * 0.5
    c = np.stack([g * 0.16 + 0.018] * 3, axis=-1)
    c = c * (1 - ash)[..., None] + rgb('#8d8983') * ash[..., None] * (0.6 + 0.6 * g)[..., None]
    crack = np.clip((0.23 - g) * 6, 0, 1) * np.clip((noise(N, 6, 33) - 0.45) * 4, 0, 1)
    save(c + rgb('#ff4a10') * crack[..., None] * 0.9, 'char.color.png')
    save(normal(g, 5.0), 'char.normal.png')
    # cut wood: along the grain below, a log's end with its rings above (left)
    y, x = np.mgrid[0:N, 0:N] / N
    grain = noise(N, 3, 41)[:, :1].repeat(N, 1) * 0
    lines = 0.5 + 0.5 * np.sin(2 * np.pi * (y * 46 + 0.8 * noise(N, 3, 42) + 0.25 * noise(N, 12, 43)))
    fibre = np.asarray(Image.fromarray((np.random.default_rng(5).random((N, 12)) * 255).astype('uint8')).resize((N, N), Image.BICUBIC)) / 255
    along = rgb('#c9a06a') * (0.80 + 0.13 * lines + 0.20 * (fibre - 0.5) + grain)[..., None]
    dx, dy = x - 0.25, y - 0.25                                  # (v runs up: the upper half of the texture is y < 0.5)
    r = np.hypot(dx, dy) / 0.25 * (1 + 0.03 * np.sin(5 * np.arctan2(dy, dx)))
    rings = 0.5 + 0.5 * np.sin(2 * np.pi * (r * 13 + 0.5 * noise(N, 4, 44)))
    end = rgb('#bd9560') * (0.72 + 0.26 * rings + 0.08 * noise(N, 60, 45))[..., None]
    split = np.exp(-(np.abs(np.arctan2(dy, dx) - 0.7) * r * 40) ** 2) * (r > 0.12)
    end *= (1 - 0.55 * split)[..., None]
    end = np.where((r > 0.93)[..., None], rgb('#4b3626') * (0.7 + 0.5 * noise(N, 40, 46))[..., None], end)
    save(np.where((y < 0.5)[..., None], end, along), 'cut.color.png')
    # the bowl's steel: burnt, rusting
    a, g = grey('rusty_metal_02')
    save(a * 0.52 * (0.75 + 0.5 * noise(N, 5, 51))[..., None], 'steel.color.png')
    save(normal(g, 2.2), 'steel.normal.png')
    # the sleeping bag: quilted, with a stitched pattern
    q = np.abs(np.sin(np.pi * (x * 6 + y * 5))) * np.abs(np.sin(np.pi * (x * 6 - y * 5)))
    puff = np.sqrt(np.clip(q, 0, 1))
    save(rgb('#7c3a22') * (0.55 + 0.55 * puff + 0.10 * noise(N, 70, 61))[..., None], 'quilt.color.png')
    save(normal(puff * 3.0, 3.0), 'quilt.normal.png')
    # a grilled fish: browned, darker at its edges, the bars' marks across it (u round the body, v along it)
    brown = 0.55 + 0.45 * noise(N, 7, 71) + 0.25 * (noise(N, 26, 72) - 0.5)
    c = rgb('#6d3d16') * (1 - brown)[..., None] + rgb('#c98a3c') * brown[..., None]
    bars = np.clip((0.16 - np.abs(((y * 11 + x * 1.5) % 1) - 0.5)) * 14, 0, 1) * (0.65 + 0.5 * noise(N, 16, 73))
    c = c * (1 - 0.82 * np.clip(bars, 0, 1))[..., None]
    c *= (1 - 0.6 * np.clip((noise(N, 11, 74) - 0.66) * 5, 0, 1))[..., None]
    save(c, 'grilled.color.png')
    print('the camp painted ->', OUT)


if __name__ == '__main__':
    main()
