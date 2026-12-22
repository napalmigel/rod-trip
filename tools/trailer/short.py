"""The short trailer for the README: moments of the finished one, without sound, as a moving picture (GitHub plays no video
file in a README, but shows an animated WebP).
    python tools/trailer/short.py TRAILER.mp4 OUT.webp --ffmpeg PATH [--width 720] [--fps 12] [--quality 45]"""
import argparse
import subprocess

# (from, to: s in the trailer; speed)
CUTS = [(12.9, 14.9, 1.6), (15.5, 17.1, 1.0), (20.4, 21.6, 1.1), (25.05, 26.15, 1.0), (31.4, 32.4, 1.0), (33.0, 34.6, 1.3),
        (36.3, 38.3, 1.6), (41.1, 42.1, 1.0), (42.8, 44.7, 1.0), (51.0, 57.0, 3.0), (60.6, 61.9, 1.1), (71.2, 72.7, 1.0)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('trailer')
    ap.add_argument('out')
    ap.add_argument('--ffmpeg', default='ffmpeg')
    ap.add_argument('--width', type=int, default=720)
    ap.add_argument('--fps', type=int, default=12)
    ap.add_argument('--quality', type=int, default=45)
    a = ap.parse_args()
    n = len(CUTS)
    v = f'[0:v]split={n}' + ''.join(f'[i{k}]' for k in range(n)) + ';'
    v += ''.join(f'[i{k}]trim={s}:{e},setpts=(PTS-STARTPTS)/{x}[o{k}];' for k, (s, e, x) in enumerate(CUTS))
    v += ''.join(f'[o{k}]' for k in range(n)) + f'concat=n={n},fps={a.fps},scale={a.width}:-2:flags=lanczos'
    subprocess.run([a.ffmpeg, '-hide_banner', '-loglevel', 'error', '-y', '-i', a.trailer, '-filter_complex', v, '-an', '-c:v',
                    'libwebp_anim', '-quality', str(a.quality), '-compression_level', '6', '-loop', '0', a.out], check=True)
    print(f'{a.out}: {sum((e - s) / x for s, e, x in CUTS):.1f} s')


if __name__ == '__main__':
    main()
