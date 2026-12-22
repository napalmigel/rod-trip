"""Draws the UI app's preview image (ui/modules/apps/BeamNGFishingHud/app.png, 256 x 128): a fish over water.
Standard library only: python tools/make_icon.py"""
import math
import pathlib
import struct
import zlib

W, H = 256, 128
OUT = pathlib.Path(__file__).resolve().parent.parent / 'mod/beamng_fishing/ui/modules/apps/BeamNGFishingHud/app.png'


def pixel(x, y):
    # water: a dark gradient with soft ripples
    t = y / H
    r, g, b = 12 + 10 * t, 40 + 30 * t, 58 + 40 * t
    if abs(math.sin(x * 0.09 + y * 0.35) * 3 + (y - 100)) < 1.2:
        r, g, b = r + 25, g + 35, b + 40
    # the fish: an ellipse body and a triangle tail
    cx, cy = 140, 60
    dx, dy = (x - cx) / 62, (y - cy) / 26
    body = dx * dx + dy * dy <= 1
    tx = x - 84
    tail = -34 <= tx <= 0 and abs(y - cy) <= (-tx) * 0.75 and tx > -34
    if body or tail:
        shade = 0.75 + 0.25 * (1 - (y - 34) / 52)
        r, g, b = 220 * shade, 160 * shade, 60 * shade
        if body and (x - 178) ** 2 + (y - 54) ** 2 <= 30:
            r, g, b = 20, 20, 24
    return int(max(0, min(255, r))), int(max(0, min(255, g))), int(max(0, min(255, b)))


def main():
    raw = b''.join(b'\x00' + bytes(c for x in range(W) for c in pixel(x, y)) for y in range(H))

    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)

    png = (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, H, 8, 2, 0, 0, 0))
           + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))
    OUT.write_bytes(png)
    print(OUT)


if __name__ == '__main__':
    main()
