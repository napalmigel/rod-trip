"""Cuts the trailer: the shots of shots.json, each a clip of record.py's from a time in it for so many bars of music.py's
music (a bar is 2.5 s, so every cut is on the beat), with their captions, the game's own sound under the music.
    .venv/Scripts/python.exe tools/trailer/cut.py CLIPS_DIR OUT.mp4 --ffmpeg PATH [--only 3] [--preview]

shots.json: { "size": [w, h], "shots": [ { "clip": "drive.mp4", "at": 2.0, "bars": 2, "caption": "...", "sound": 0.5,
"speed": 1, "zoom": [1, 1.06], "card": "title" | "end", "gain": 1, "shoulder": 4.5 } ... ], "top": 0.02 }. caption: a
line, or [big, small]. gain and shoulder: the light's (look.py). top: how much of the picture's top is cut off, with as
much of its sides (a frame counter lives there); crop: [x, y, w, h] of it instead (0..1; w = h keeps its shape). A part of a
bar is fine: 0.5 is a cut on its third beat. A card: blur (1; 0 none), dark and cardtop (where its words begin)."""
import argparse
import json
import pathlib
import subprocess

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import look

HERE = pathlib.Path(__file__).resolve().parent
BAR = 2.5
FPS = 60
ORANGE = (255, 102, 0)


def font(path, size, weight=None):
    f = ImageFont.truetype(str(path), size)
    if weight:
        try:
            f.set_variation_by_axes([weight])
        except OSError:
            pass
    return f


def shadowed(size, draw):
    """What draw(d, white) puts down, over a soft shadow of itself, on nothing."""
    ink = Image.new('RGBA', size, (0, 0, 0, 0))
    draw(ImageDraw.Draw(ink))
    dark = Image.new('RGBA', size, (0, 0, 0, 0))
    a = ink.getchannel('A')
    for r, k in ((size[1] // 40, 0.55), (size[1] // 270, 0.75)):
        s = a.filter(ImageFilter.GaussianBlur(r)).point(lambda v, k=k: int(min(255, v * k * 1.6)))
        dark = Image.alpha_composite(dark, Image.merge('RGBA', [Image.new('L', size, 0)] * 3 + [s]))
    return Image.alpha_composite(dark, ink)


def caption(text, size, fonts, out):
    """A caption at the lower left: a big line, a small one under it."""
    w, h = size
    big, small = (text + [''])[:2] if isinstance(text, list) else (text, '')
    fb, fs = font(fonts[0], int(h * 0.062), 800), font(fonts[1], int(h * 0.03), 500)
    x, y = int(w * 0.055), int(h * (0.80 if small else 0.835))

    def draw(d):
        d.rectangle([x, y + int(h * 0.012), x + int(h * 0.007), y + int(h * (0.118 if small else 0.068))], fill=ORANGE)
        d.text((x + int(h * 0.026), y), big, font=fb, fill=(255, 255, 255))
        if small:
            d.text((x + int(h * 0.027), y + int(h * 0.081)), small, font=fs, fill=(255, 255, 255, 235))
    shadowed(size, draw).save(out)


def card(lines, size, fonts, out, top=None):
    """A card's words, centred (or from `top` down): [text, height as a part of the screen's, 'big' | 'small', the orange
    or not]."""
    w, h = size
    rows = [(t, font(fonts[0 if k == 'big' else 1], int(h * s), 800 if k == 'big' else 500), int(h * s * 1.25), o)
            for t, s, k, o in lines]
    y0 = int(h * top) if top is not None else (h - sum(r[2] for r in rows)) // 2

    def draw(d):
        y = y0
        for t, f, step, o in rows:
            d.text((w // 2, y), t, font=f, fill=ORANGE if o else (255, 255, 255), anchor='ma')
            y += step
    shadowed(size, draw).save(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('clips')
    ap.add_argument('out')
    ap.add_argument('--ffmpeg', default='ffmpeg')
    ap.add_argument('--fonts', nargs=2, required=True, help='a bold one for the big lines, a plain one')
    ap.add_argument('--only', type=int)
    ap.add_argument('--preview', action='store_true')
    ap.add_argument('--shots', default=str(HERE / 'shots.json'))
    a = ap.parse_args()
    plan = json.loads(pathlib.Path(a.shots).read_text(encoding='utf-8'))
    w, h = size = (1280, 720) if a.preview else tuple(plan.get('size', [1920, 1080]))
    work = HERE / 'out' / ('preview' if a.preview else 'full')
    work.mkdir(parents=True, exist_ok=True)
    parts = []
    bar = 0
    for i, s in enumerate(plan['shots']):
        length = s['bars'] * BAR
        out = s.get('fadeout')
        part = work / f'{i:02d}.mkv'
        parts.append(part)
        print(f"{bar * BAR:5.1f} s  {i:2d}  {s['clip']} @ {s.get('at', 0)}  {length} s  {s.get('caption') or s.get('card') or ''}")
        bar += s['bars']
        if a.only is not None and a.only != i:
            continue
        speed = s.get('speed', 1)
        n = round(length * FPS)
        z0, z1 = s.get('zoom', [1, 1])
        top = s.get('top', plan.get('top', 0))
        v = f'[0:v]setpts=(PTS-STARTPTS)/{speed},fps={FPS}'
        if plan.get('hdr', True):
            look.cube(work / f'{i:02d}.cube', s.get('shoulder', 4.5), s.get('white', 9.0), s.get('gain', 1.0))
            v += f',scale=in_color_matrix=bt709:in_range=tv,format=gbrp10le,lut1d=file={i:02d}.cube'
        if s.get('crop'):
            x, y, cw, ch = s['crop']
            v += f',crop=iw*{cw}:ih*{ch}:iw*{x}:ih*{y}'
        elif top:
            v += f',crop=iw*{1 - top}:ih*{1 - top}:iw*{top / 2}:ih*{top}'
        v += f',scale={w * 2}:{h * 2}:flags=lanczos:out_color_matrix=bt709:out_range=tv,format=yuv444p10le' if s.get('zoom') else ''
        if z0 != 1 or z1 != 1:
            v += f",zoompan=z='{z0}+({z1 - z0})*on/{n}':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:s={w}x{h}:fps={FPS}"
        else:
            v += f',scale={w}:{h}:flags=lanczos:out_color_matrix=bt709:out_range=tv,format=yuv444p10le'
        v += ',setsar=1' + (',' + s['grade'] if s.get('grade') else '')
        if s.get('card'):
            blur, dark = s.get('blur', 1.0), s.get('dark', 0.10)
            v += (f",gblur=sigma={h / 90 * blur}" if blur else '') + f",eq=brightness={-dark}:saturation=0.9"
        v += '[v0]'
        inputs = ['-ss', str(s.get('at', 0)), '-t', str(length * speed + 0.5), '-i', str(pathlib.Path(a.clips).resolve() / s['clip'])]
        text = None
        if s.get('caption'):
            text = work / f'{i:02d}.png'
            caption(s['caption'], size, a.fonts, text)
        elif s.get('card'):
            text = work / f'{i:02d}.png'
            card(plan['cards'][s['card']], size, a.fonts, text, s.get('cardtop'))
        if text:
            inputs += ['-loop', '1', '-framerate', str(FPS), '-t', str(length), '-i', str(text)]
            quick = length < 2                          # (a place's name, over one of a few shots in a row)
            fade = f'fade=in:st={0.05 if quick else 0.25 if s.get("caption") else 0.1}:d={0.12 if quick else 0.35}:alpha=1'
            if not (s.get('card') == 'end' or quick):
                fade += f',fade=out:st={length - 0.4}:d=0.35:alpha=1'
            v += f';[1:v]format=rgba,{fade}[t];[v0][t]overlay=0:0:shortest=0[v1]'
        else:
            v += ';[v0]null[v1]'
        end = '[v1]' + (f'fade=in:d={s["fadein"]},' if s.get('fadein') else '') + \
              (f'fade=out:st={length - out}:d={out},' if out else '') + \
              'format=yuv420p,tpad=stop_mode=clone:stop_duration=1[v]'
        tempo = f'atempo={speed},' if speed != 1 else ''
        au = f'[0:a]asetpts=PTS-STARTPTS,{tempo}volume={s.get("sound", 0.5)},afade=in:d=0.12,afade=out:st={length - 0.15}:d=0.15,apad[a]'
        subprocess.run([a.ffmpeg, '-hide_banner', '-loglevel', 'error', '-y', *inputs, '-filter_complex', f'{v};{end};{au}',
                        '-map', '[v]', '-map', '[a]', '-frames:v', str(n), '-t', str(length), '-c:v', 'libx264', '-preset',
                        'ultrafast' if a.preview else 'fast', '-crf', '20' if a.preview else '12', '-c:a', 'pcm_s16le', '-ar',
                        '48000', '-ac', '2', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range',
                        'tv', str(part)], check=True, cwd=work)
    if a.only is not None:
        print(parts[a.only])
        return
    lst = work / 'parts.txt'
    lst.write_text(''.join(f"file '{p.as_posix()}'\n" for p in parts), encoding='utf-8')
    total = bar * BAR
    mix = f'[1:a]atrim=0:{total + 2}[m];[0:a]alimiter=limit=0.5[g];[g][m]amix=inputs=2:duration=first:normalize=0,' \
          f'loudnorm=I=-14:TP=-1.5:LRA=9,aresample=48000[a]'
    subprocess.run([a.ffmpeg, '-hide_banner', '-loglevel', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', str(lst), '-i',
                    str(HERE / 'out' / 'music.wav'), '-filter_complex', mix, '-map', '0:v', '-map', '[a]', '-t', str(total),
                    '-c:v', 'libx264', '-preset', 'veryfast' if a.preview else 'slow', '-crf', '24' if a.preview else '17',
                    '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '256k', '-movflags', '+faststart', a.out], check=True)
    print(f'{a.out}: {total} s')


if __name__ == '__main__':
    main()
