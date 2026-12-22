"""From the game's HDR picture to an ordinary one. record.py --hdr stores the light (scRGB, 1.0 = 80 nits, up to 16) as a
log curve (log.glsl); curve() is what turns that into sRGB: near straight in the darks, rolling off to white, the UI's
white (~4.7 on the screen it was made on) staying bright. cube() writes it as a table for ffmpeg's lut1d.

    .venv/Scripts/python.exe tools/trailer/look.py out.png --ffmpeg PATH [--shoulder 4.5] [--crop x,y,w,h (0..1)] [--width 1920]
takes a still of the game's window that way (the game's own screenshots of an HDR screen come out grey)."""
import argparse
import subprocess

import numpy as np
from PIL import Image

TOP = 16.0                  # the brightest light log.glsl keeps
K = 50.0                    # its log's steepness
GRAB = "gfxcapture=window_exe='BeamNG.drive.x64':capture_cursor=0:output_fmt=rgbaf16"


def curve(light, shoulder=4.5, white=9.0):
    x = np.maximum(light, 0) / shoulder
    m = white / shoulder
    y = np.clip(x * (1 + x / (m * m)) / (1 + x), 0, 1)
    return np.where(y <= .0031308, 12.92 * y, 1.055 * y ** (1 / 2.4) - .055)


def cube(path, shoulder=4.5, white=9.0, gain=1.0, n=1024):
    light = (2 ** (np.linspace(0, 1, n) * np.log2(1 + K * TOP)) - 1) / K
    v = curve(light * gain, shoulder, white)
    with open(path, 'w', newline='\n') as f:
        f.write(f'LUT_1D_SIZE {n}\n' + ''.join(f'{x:.6f} {x:.6f} {x:.6f}\n' for x in v))


def still(ffmpeg):
    raw = subprocess.run([ffmpeg, '-v', 'error', '-f', 'lavfi', '-i', GRAB + ',hwdownload,format=rgbaf16le', '-frames:v', '1', '-f',
                          'rawvideo', '-'], capture_output=True, check=True).stdout
    size = subprocess.run([ffmpeg, '-hide_banner', '-f', 'lavfi', '-i', GRAB, '-frames:v', '1', '-f', 'null', '-'],
                          capture_output=True, text=True).stderr
    w, h = next(tuple(map(int, t.strip(',').split('x'))) for t in size.split()
                if t.strip(',').count('x') == 1 and t.strip(',').replace('x', '').isdigit() and not t.startswith('0x'))
    return np.frombuffer(raw, '<f2').reshape(h, w, 4)[..., :3].astype(np.float32)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('out')
    ap.add_argument('--ffmpeg', default='ffmpeg')
    ap.add_argument('--shoulder', type=float, default=4.5)
    ap.add_argument('--gain', type=float, default=1.0)
    ap.add_argument('--crop')
    ap.add_argument('--width', type=int)
    a = ap.parse_args()
    im = Image.fromarray((curve(still(a.ffmpeg) * a.gain, a.shoulder) * 255 + 0.5).astype(np.uint8))
    if a.crop:
        x, y, w, h = map(float, a.crop.split(','))
        im = im.crop((int(x * im.width), int(y * im.height), int((x + w) * im.width), int((y + h) * im.height)))
    if a.width:
        im = im.resize((a.width, round(im.height * a.width / im.width)), Image.LANCZOS)
    im.save(a.out)
    print(a.out, im.size)
