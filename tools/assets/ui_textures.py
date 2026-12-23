"""What the inventory's panels are made of: photographs from Poly Haven (CC0), graded dark so that the things and the
numbers on them stay readable, and written small to mod/beamng_fishing/ui/modules/apps/BeamNGFishingHud/textures/
(TackleBox.vue: the backpack's canvas, a boot's carpet, a market's planks ...).
    .venv/Scripts/python.exe tools/assets/ui_textures.py        (needs: pip install pillow numpy)
"""
import pathlib
import subprocess

import numpy as np
from PIL import Image, ImageFilter

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'mod/beamng_fishing/ui/modules/apps/BeamNGFishingHud/textures'
CACHE = HERE / 'out/polyhaven/tex'
URL = 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{0}/{0}_diff_1k.jpg'

# name: the photograph, and how it's made: tint (its colour on average, 0..255), detail (how strongly its marks show),
# colour (how much of its own colours stays), size (px of the tile), crop (a part of it, 0..1, mirrored to tile), flat
# (0..1: its large light and dark patches taken out, so the tile doesn't show)
MADE = {
    'canvas': dict(src='hessian_230', tint=(40, 42, 35), detail=0.36, colour=0.05, size=768, flat=0.95),
    'lining': dict(src='denim_fabric_04', tint=(25, 26, 25), detail=1.2, colour=0.0, size=512, crop=(0, 0, 0.5, 0.5), flat=1.0),
    'carpet': dict(src='dirty_carpet', tint=(29, 29, 30), detail=0.45, colour=0.0, size=512, flat=0.95),
    'leather': dict(src='fabric_leather_02', tint=(39, 31, 26), detail=0.8, colour=0.15, size=768, flat=0.85),
    'tread': dict(src='metal_plate', tint=(33, 34, 34), detail=0.48, colour=0.1, size=512, flat=0.8),
    'planks': dict(src='dark_wooden_planks', tint=(41, 35, 29), detail=0.62, colour=0.35, size=768, flat=0.5),
    'ground': dict(src='forest_ground_04', tint=(37, 35, 30), detail=0.42, colour=0.3, size=768, flat=0.7),
    'tub': dict(src='blue_metal_plate', tint=(33, 39, 46), detail=0.8, colour=0.2, size=768, crop=(0.33, 0.05, 0.74, 0.46), flat=0.95),
    'steel': dict(src='green_metal_rust', tint=(35, 39, 38), detail=0.8, colour=0.4, size=768, flat=0.5),
    'plate': dict(src='metal_plate_02', tint=(26, 28, 29), detail=0.42, colour=0.1, size=768, flat=0.9),
    'paper': dict(src='dirt_floor', tint=(132, 125, 108), detail=0.20, colour=0.05, size=512, crop=(0, 0, 0.6, 0.6), flat=0.95),
}


def photo(name):
    p = CACHE / f'{name}.jpg'
    if not p.exists():
        p.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(['curl', '-sSf', '-A', 'beamng-fishing-build', '-o', str(p), URL.format(name)], check=True)
    return Image.open(p).convert('RGB')


def make(src, tint, detail, colour, size, flat, crop=None):
    im = photo(src)
    if crop:
        w, h = im.size
        im = im.crop((round(crop[0] * w), round(crop[1] * h), round(crop[2] * w), round(crop[3] * h)))
        half = size // 2
        im = im.resize((half, half), Image.LANCZOS)
        both = Image.new('RGB', (size, size))              # (mirrored both ways: any part tiles)
        both.paste(im, (0, 0))
        both.paste(im.transpose(Image.FLIP_LEFT_RIGHT), (half, 0))
        both.paste(both.crop((0, 0, size, half)).transpose(Image.FLIP_TOP_BOTTOM), (0, half))
        im = both
    else:
        im = im.resize((size, size), Image.LANCZOS)
    a = np.asarray(im).astype(float) / 255
    # its large patches, wrapped round so the edges still meet
    n = size // 4
    wide = np.pad(a, ((n, n), (n, n), (0, 0)), mode='wrap')
    low = Image.fromarray((wide * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(size / 14))
    low = np.asarray(low).astype(float)[n:-n, n:-n] / 255
    mean = a.mean(axis=(0, 1))
    a = np.clip(a - flat * (low - mean), 0.001, 1)
    grey = a.mean(axis=2, keepdims=True)
    marks = (grey / grey.mean()) ** detail                 # (1 on average: brighter, darker)
    own = (a / grey) / (mean / mean.mean())                # (its colours, about its own average)
    out = np.array(tint, float) * marks * (1 + colour * (own - 1))
    out *= np.array(tint, float).mean() / out.mean()
    return Image.fromarray(np.clip(out, 0, 255).astype('uint8'))


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    for name, how in MADE.items():
        im = make(**how)
        im.save(OUT / f'{name}.webp', quality=94, method=6)     # (less, and the dark marks are lost)
        print(f'{name:8} {im.size[0]} px, {(OUT / (name + ".webp")).stat().st_size // 1024} KB')
