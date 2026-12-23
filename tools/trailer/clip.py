"""A moving picture for the release notes or the README: moments of record.py's clips, one after another, without sound, in
true colours (look.py's curve), as an animated WebP.
    .venv/Scripts/python.exe tools/trailer/clip.py OUT.webp CLIP.mp4:FROM:TO[:SPEED] ... --ffmpeg PATH [--width 800] [--fps 15]
                                                   [--quality 55] [--top 0.034]
top: how much of the picture's top is cut off, with as much of its sides (a frame counter lives there)."""
import argparse
import pathlib
import subprocess
import tempfile

import look


def moment(text):
    """CLIP:FROM:TO[:SPEED] (a drive's colon is part of the name)."""
    parts = text.rsplit(':', 3)
    try:
        path, a, b, speed = parts[0], float(parts[1]), float(parts[2]), float(parts[3])
    except (ValueError, IndexError):
        path, a, b = text.rsplit(':', 2)
        a, b, speed = float(a), float(b), 1.0
    return path, a, b, speed


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('out')
    ap.add_argument('moments', nargs='+', type=moment)
    ap.add_argument('--ffmpeg', default='ffmpeg')
    ap.add_argument('--width', type=int, default=800)
    ap.add_argument('--fps', type=int, default=15)
    ap.add_argument('--quality', type=int, default=55)
    ap.add_argument('--top', type=float, default=0.034)
    a = ap.parse_args()
    out = pathlib.Path(a.out).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    keep = 1 - a.top
    with tempfile.TemporaryDirectory() as t:
        look.cube(pathlib.Path(t) / 'l.cube')
        inputs, chain = [], ''
        for k, (path, s, e, x) in enumerate(a.moments):
            inputs += ['-ss', str(s), '-t', str(e - s), '-i', str(pathlib.Path(path).resolve())]
            chain += (f'[{k}:v]setpts=(PTS-STARTPTS)/{x},fps={a.fps},crop=iw*{keep}:ih*{keep}:iw*{a.top / 2}:ih*{a.top},'
                      f'scale={a.width}:-2:flags=lanczos:in_color_matrix=bt709:in_range=tv,format=gbrp10le,lut1d=file=l.cube,'
                      f'format=yuv420p,setsar=1[o{k}];')
        n = len(a.moments)
        chain += ''.join(f'[o{k}]' for k in range(n)) + f'concat=n={n}'
        subprocess.run([a.ffmpeg, '-hide_banner', '-loglevel', 'error', '-y', *inputs, '-filter_complex', chain, '-an', '-c:v',
                        'libwebp_anim', '-quality', str(a.quality), '-compression_level', '6', '-loop', '0', str(out)], cwd=t,
                       check=True)
    print(f'{out.name}: {sum((e - s) / x for _, s, e, x in a.moments):.1f} s, {out.stat().st_size / 1e6:.1f} MB')


if __name__ == '__main__':
    main()
