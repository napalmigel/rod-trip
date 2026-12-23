"""Synthesises the mod's sound effects (mod/beamng_fishing/art/sound/beamngFishing/*.wav, 22 kHz mono): the cast's
whoosh, the float's plop, a nibble's blip, a splash, the reel's click, the line snapping, a fish's flap, the bite
bell, digging, a thing set down, a goal's chime, the boat's outboard (a loop); the reel's purr and the drag's scream, a
campfire, a pan's sizzle, a tent's zip, a match; the evening: crickets, frogs, an owl, a loon, water at the bank; and
beamngFishing.datablocks.json, their SFXProfiles.
Standard library only, the same bytes every run (seeded noise):
    python tools/make_sounds.py"""
import json
import math
import pathlib
import random
import struct
import wave

RATE = 22050
OUT = pathlib.Path(__file__).resolve().parent.parent / 'mod/beamng_fishing/art/sound/beamngFishing'


def env(t, attack, decay):
    """An attack-decay envelope at t seconds."""
    if t < attack:
        return t / attack
    return math.exp(-(t - attack) / decay)


class Noise:
    def __init__(self, seed):
        self.r = random.Random(seed)

    def __call__(self):
        return self.r.uniform(-1, 1)


def lowpass(xs, cutoff):
    """One-pole low-pass; cutoff in Hz (a number or a function of the sample index)."""
    out, y = [], 0.0
    for i, x in enumerate(xs):
        c = cutoff(i) if callable(cutoff) else cutoff
        a = 1 - math.exp(-2 * math.pi * c / RATE)
        y += a * (x - y)
        out.append(y)
    return out


def highpass(xs, cutoff):
    lo = lowpass(xs, cutoff)
    return [x - l for x, l in zip(xs, lo)]


def normalize(xs, peak=0.9):
    m = max(1e-9, max(abs(x) for x in xs))
    return [x * peak / m for x in xs]


def write(name, xs, peak=0.9):
    OUT.mkdir(parents=True, exist_ok=True)
    xs = normalize(xs, peak)
    with wave.open(str(OUT / (name + '.wav')), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, x)) * 32767)) for x in xs))


def whoosh():
    n, d = Noise(1), 0.42
    xs = [n() for _ in range(int(RATE * d))]
    # a band of noise sweeping up then down, swelling and fading
    xs = lowpass(xs, lambda i: 300 + 2600 * math.sin(math.pi * i / (RATE * d)))
    xs = highpass(xs, 180)
    return [x * math.sin(math.pi * i / (RATE * d)) ** 1.5 for i, x in enumerate(xs)]


def plop(f0=520, f1=140, d=0.22, seed=2, noise=0.25):
    n = Noise(seed)
    out, ph = [], 0.0
    for i in range(int(RATE * d)):
        t = i / RATE
        f = f1 + (f0 - f1) * math.exp(-t * 28)
        ph += 2 * math.pi * f / RATE
        out.append(math.sin(ph) * env(t, 0.004, 0.06) + noise * n() * env(t, 0.001, 0.015))
    return lowpass(out, 3500)


def splash(d=0.7, seed=3):
    n = Noise(seed)
    xs = [n() for _ in range(int(RATE * d))]
    xs = lowpass(xs, lambda i: 4000 * math.exp(-i / RATE * 3) + 400)
    body = [x * env(i / RATE, 0.01, 0.18) for i, x in enumerate(xs)]
    p = plop(380, 110, d, seed + 1, 0.0)
    return [a + 0.6 * b for a, b in zip(body, p)]


def click():
    n = Noise(4)
    out = []
    for i in range(int(RATE * 0.03)):
        t = i / RATE
        out.append((0.6 * n() + math.sin(2 * math.pi * 2400 * t)) * env(t, 0.0005, 0.004))
    return highpass(out, 900)


def snap():
    n = Noise(5)
    out, ph = [], 0.0
    for i in range(int(RATE * 0.55)):
        t = i / RATE
        crack = n() * env(t, 0.0005, 0.012)
        f = 300 + 500 * math.exp(-t * 10)
        ph += 2 * math.pi * f / RATE
        twang = math.sin(ph) * env(t, 0.002, 0.15) * 0.5
        out.append(crack + twang)
    return out


def flap():
    n = Noise(6)
    out = []
    for k in range(3):
        burst = [n() for _ in range(int(RATE * 0.09))]
        burst = lowpass(burst, 1800)
        out += [x * env(i / RATE, 0.003, 0.025) for i, x in enumerate(burst)]
        out += [0.0] * int(RATE * 0.03 * (1 + k % 2))
    return out


def bell():
    """A small brass bite bell: a bright strike and its inharmonic partials ringing out, the clapper's second tap."""
    out = []
    partials = ((2350, 1.0, 0.35), (3870, 0.55, 0.22), (5410, 0.3, 0.12), (1180, 0.25, 0.5))
    for i in range(int(RATE * 0.7)):
        t = i / RATE
        x = 0.0
        for f, a, d in partials:
            x += a * math.sin(2 * math.pi * f * t) * env(t, 0.001, d)
            if t > 0.09:                            # (the clapper again, softer)
                x += 0.45 * a * math.sin(2 * math.pi * f * (t - 0.09)) * env(t - 0.09, 0.001, d * 0.8)
        out.append(x)
    return out


def dig():
    """Hands digging into damp soil: a crunchy scrape, a soft thud of earth falling."""
    n = Noise(8)
    xs = [n() for _ in range(int(RATE * 0.32))]
    scrape = lowpass(highpass(xs, 250), 2200)
    out = [x * env(i / RATE, 0.015, 0.07) for i, x in enumerate(scrape)]
    thud = plop(160, 70, 0.32, 9, 0.6)
    return [a + 0.5 * b * (1 if i > RATE * 0.12 else 0) for i, (a, b) in enumerate(zip(out, thud))]


def outboard():
    """A small outboard at a middling speed, a seamless loop (bfishBoat.lua pitches it): 24 firings a loop, each a soft
    thump with its exhaust's rasp, every other one a little stronger, water gurgling round the leg."""
    beat, per = 24, RATE * 5 // 144                         # (28.8 Hz)
    total = beat * per
    n = Noise(10)
    rasp = lowpass(highpass([n() for _ in range(total)], 200), 1500)
    gurgle = lowpass([n() for _ in range(total)], 260)
    out = []
    for i in range(total):
        k, j = divmod(i, per)
        t = j / RATE
        hit = (1.0 if k % 2 == 0 else 0.78) * (1 + 0.06 * math.sin(2 * math.pi * 3 * k / beat))
        x = math.sin(2 * math.pi * 88 * t) * env(t, 0.0015, 0.010) + 0.55 * math.sin(2 * math.pi * 176 * t) * env(t, 0.001, 0.006)
        x += 0.9 * rasp[i] * env(t, 0.001, 0.009)
        out.append(hit * x + 0.8 * gurgle[i] * (0.7 + 0.3 * math.sin(2 * math.pi * 5 * i / total)))
    fade = per                                              # (the loop's end crossed into its start: no click)
    for i in range(fade):
        u = i / fade
        out[i] = out[i] * u + out[total - fade + i] * (1 - u)
    return out[:total - fade]


def thud():
    """Something set down on a boot's carpet or a boat's deck: a dull knock."""
    n = Noise(11)
    out = []
    for i in range(int(RATE * 0.2)):
        t = i / RATE
        out.append(math.sin(2 * math.pi * (95 + 60 * math.exp(-t * 40)) * t) * env(t, 0.002, 0.045) + 0.35 * n() * env(t, 0.001, 0.008))
    return lowpass(out, 900)


def goal():
    """A goal reached: two soft notes up, like a glass tapped twice."""
    out = [0.0] * int(RATE * 0.9)
    for at, f in ((0.0, 659.3), (0.13, 987.8)):
        for i in range(int(at * RATE), len(out)):
            t = i / RATE - at
            out[i] += (math.sin(2 * math.pi * f * t) + 0.3 * math.sin(2 * math.pi * 2 * f * t) * math.exp(-t * 9)) * env(t, 0.004, 0.22)
    return out


# ---------------------------------------------------------------------------------------------------------------
# the reel, the camp, the evening

def looped(xs, fade_s):
    """xs made to loop: its end crossed into its start."""
    f = int(RATE * fade_s)
    n = len(xs) - f
    return [xs[i] * (i / f) ** 0.5 + xs[n + i] * (1 - i / f) ** 0.5 if i < f else xs[i] for i in range(n)]


def reel():
    """The reel wound in, a loop (1 s: angler.lua pitches it by the handle): the gears' soft purr, a tick a tooth."""
    n, total, teeth = Noise(20), RATE, 28
    hiss = lowpass(highpass([n() for _ in range(total)], 700), 2600)
    out = []
    for i in range(total):
        j = (i * teeth) % total
        t = j / teeth / RATE
        tick = (math.sin(2 * math.pi * 1900 * t) + 0.5 * math.sin(2 * math.pi * 3150 * t)) * math.exp(-t / 0.0022)
        purr = 0.5 + 0.5 * math.cos(2 * math.pi * teeth * i / total)
        out.append(0.55 * tick * (0.8 + 0.2 * math.sin(2 * math.pi * 3 * i / total)) + hiss[i] * (0.10 + 0.22 * purr))
    return out


def drag():
    """The drag slipping, a loop (1 s: pitched by the line running off): the clicker's teeth so fast that they sing."""
    n, total, teeth = Noise(21), RATE, 92
    grit = highpass([n() for _ in range(total)], 1500)
    out = []
    for i in range(total):
        j = (i * teeth) % total
        t = j / teeth / RATE
        k = (i * teeth) // total
        hit = 0.82 + 0.18 * math.sin(k * 2.399)
        out.append(hit * (math.sin(2 * math.pi * 2650 * t) + 0.6 * math.sin(2 * math.pi * 4120 * t) + 0.35 * grit[i]) * math.exp(-t / 0.0016))
    return out


def fire():
    """A campfire, a loop: its low breath, crackles, a pop now and then."""
    n, r, total = Noise(22), random.Random(23), int(RATE * 8.5)
    roar = lowpass([n() for _ in range(total)], 160)
    air = lowpass(highpass([n() for _ in range(total)], 500), 2400)
    out = [3.2 * roar[i] * (0.8 + 0.2 * math.sin(2 * math.pi * i / total * 5)) + 0.05 * air[i] for i in range(total)]
    at = 0
    while at < total - RATE // 4:
        at += int(RATE * r.expovariate(13))
        big = r.random() < 0.06
        a, d, f = (0.9, 0.012, 900) if big else (0.12 + 0.35 * r.random() ** 2, 0.0015 + 0.003 * r.random(), 1800 + 2600 * r.random())
        for i in range(int(RATE * d * 7)):
            if at + i < total:
                t = i / RATE
                out[at + i] += a * (0.75 * n() + 0.5 * math.sin(2 * math.pi * f * t)) * math.exp(-t / d)
    return looped(out, 0.5)


def sizzle():
    """A fish on a hot grate, a loop: hiss and spatter."""
    n, r, total = Noise(24), random.Random(25), int(RATE * 4.4)
    hiss = highpass([n() for _ in range(total)], 2600)
    swell = lowpass([n() for _ in range(total)], 6)
    m = max(abs(x) for x in swell)
    out = [hiss[i] * (0.35 + 0.35 * swell[i] / m) for i in range(total)]
    at = 0
    while at < total - RATE // 8:
        at += int(RATE * r.expovariate(26))
        a, d = 0.3 + 0.9 * r.random() ** 3, 0.0012 + 0.002 * r.random()
        for i in range(int(RATE * d * 6)):
            if at + i < total:
                out[at + i] += a * n() * math.exp(-i / RATE / d)
    return looped(out, 0.4)


def match():
    """A match struck and the fire catching."""
    n, d = Noise(26), 1.5
    xs = [n() for _ in range(int(RATE * d))]
    scratch = highpass(xs, 2200)
    whoof = lowpass(xs, lambda i: 200 + 900 * math.exp(-((i / RATE - 0.55) / 0.25) ** 2))
    return [0.6 * s * env(max(0, i / RATE - 0.02), 0.03, 0.10) + 1.8 * w * math.exp(-((i / RATE - 0.62) / 0.28) ** 2)
            for i, (s, w) in enumerate(zip(scratch, whoof))]


def zipper():
    """A tent's zip run down."""
    n, d = Noise(27), 0.95
    out = []
    ph = 0.0
    for i in range(int(RATE * d)):
        u = i / (RATE * d)
        ph += (95 + 150 * math.sin(math.pi * u) ** 0.7) / RATE
        out.append(n() * (1 - (ph % 1)) ** 3 * math.sin(math.pi * min(1, u * 1.05)) ** 0.4)
    return lowpass(highpass(out, 900), 5200)


def creak():
    """A canvas chair sat down in: cloth taking the weight, a frame's creak."""
    n, d = Noise(28), 0.65
    cloth = lowpass(highpass([n() for _ in range(int(RATE * d))], 180), 1100)
    out, ph = [], 0.0
    for i in range(int(RATE * d)):
        t = i / RATE
        ph += (210 + 70 * math.sin(t * 9) + 25 * math.sin(t * 41)) / RATE
        out.append(1.1 * cloth[i] * math.exp(-((t - 0.16) / 0.12) ** 2) + 0.16 * (1 - 2 * (ph % 1)) * math.exp(-((t - 0.34) / 0.10) ** 2))
    return lowpass(out, 2600)


def munch():
    """Three bites of a crisp skin."""
    n, out = Noise(29), []
    for k in range(3):
        xs = lowpass(highpass([n() for _ in range(int(RATE * 0.26))], 300), 2600 - 500 * k)
        out += [x * (env(i / RATE, 0.006, 0.030) + 0.5 * env(max(0, i / RATE - 0.075), 0.004, 0.025)) for i, x in enumerate(xs)]
    return out


def crickets():
    """Three field crickets, a loop: near, farther, far."""
    total = int(RATE * 6.0)
    out = [0.0] * total
    for f, every, start, a, pulses in ((4350, 0.60, 0.05, 1.0, 3), (4720, 0.75, 0.31, 0.45, 4), (4080, 1.00, 0.52, 0.28, 3)):
        at = start
        while at < 6.0 - 0.2:
            for p in range(pulses):
                i0 = int((at + p * 0.034) * RATE)
                for i in range(int(0.024 * RATE)):
                    if i0 + i < total:
                        t = i / RATE
                        out[i0 + i] += a * math.sin(2 * math.pi * f * t) * math.sin(math.pi * t / 0.024) ** 1.4
            at += every
    return out


def frog():
    """A marsh frog's croak."""
    out = []
    for i in range(int(RATE * 0.62)):
        t = i / RATE
        beat = (t * (38 + 10 * t)) % 1
        body = math.sin(2 * math.pi * 780 * t) + 0.7 * math.sin(2 * math.pi * 1240 * t) + 0.35 * math.sin(2 * math.pi * 2380 * t)
        out.append(body * math.exp(-beat * 5) * math.sin(math.pi * min(1, t / 0.6)) ** 0.6)
    return out


def _resonate(xs, freq, width):
    """A two-pole resonance at freq Hz, width Hz wide."""
    r = math.exp(-math.pi * width / RATE)
    c = 2 * r * math.cos(2 * math.pi * freq / RATE)
    out, y1, y2 = [], 0.0, 0.0
    for x in xs:
        y = x * (1 - r) + c * y1 - r * r * y2
        y1, y2 = y, y1
        out.append(y)
    return out


def quack():
    """A mallard hen: a loud quack and two or three after it, each shorter and lower."""
    out, n = [], Noise(40)
    for long, high, loud, gap in ((0.24, 1.0, 1.0, 0.07), (0.17, 0.94, 0.8, 0.07), (0.15, 0.90, 0.6, 0.08), (0.13, 0.86, 0.4, 0.05)):
        m, ph, buzz = int(RATE * long), 0.0, []
        for i in range(m):
            u = i / m
            ph += (235 - 70 * u) * high / RATE
            t = ph % 1
            pulse = (1 - t / 0.16) if t < 0.16 else -0.12               # (a reed's buzz: a short push every turn)
            buzz.append((pulse + 0.22 * n()) * math.sin(math.pi * min(1, u * 1.02)) ** 0.45)
        a, b, c = _resonate(buzz, 1150 * high, 190), _resonate(buzz, 2050 * high, 260), _resonate(buzz, 3100, 420)
        out += [loud * (x + 1.1 * y + 0.6 * z) for x, y, z in zip(a, b, c)] + [0.0] * int(RATE * gap)
    return highpass(highpass(out, 750), 750)                             # (nasal: next to nothing low in it)


def _echo(xs, taps, tail):
    out = xs + [0.0] * int(RATE * tail)
    dry = list(out)
    for d, a in taps:
        k = int(RATE * d)
        for i in range(k, len(out)):
            out[i] += a * dry[i - k]
    return lowpass(out, 2400)


def _call(d, freq, loud, breath=0.02, second=0.12):
    """A bird's call: freq(u) Hz and loud(u) over its length (u 0..1), with a breath of noise and a soft second harmonic."""
    n, out, ph = Noise(30), [], 0.0
    for i in range(int(RATE * d)):
        u = i / (RATE * d)
        ph += 2 * math.pi * freq(u) / RATE
        out.append((math.sin(ph) + second * math.sin(2 * ph) + breath * n()) * loud(u))
    return out


def owl():
    """A tawny owl far off: one long hoot, a pause, a wavering one."""
    a = _call(0.62, lambda u: 395 + 28 * math.sin(math.pi * u), lambda u: math.sin(math.pi * u) ** 0.8)
    b = _call(0.16, lambda u: 380, lambda u: math.sin(math.pi * u) * 0.5)
    c = _call(1.15, lambda u: 402 - 26 * u + 13 * math.sin(2 * math.pi * 7 * u) * (1 - u), lambda u: math.sin(math.pi * u ** 0.7) * (0.8 + 0.2 * math.cos(2 * math.pi * 7 * u)))
    return _echo(a + [0.0] * int(RATE * 1.1) + b + [0.0] * int(RATE * 0.12) + c, ((0.19, 0.30), (0.34, 0.20), (0.57, 0.11)), 0.9)


def loon():
    """A loon's wail over a lake: up, held, and down again."""
    def f(u):
        s = lambda a, b: min(1, max(0, (u - a) / (b - a))) ** 2 * (3 - 2 * min(1, max(0, (u - a) / (b - a))))
        return 560 + 330 * s(0.16, 0.26) + 260 * s(0.44, 0.50) - 330 * s(0.74, 0.88)
    w = _call(2.7, f, lambda u: min(1, u * 9) * min(1, (1 - u) * 5) * (0.72 + 0.28 * math.sin(math.pi * u)), 0.012, 0.22)
    return _echo(w, ((0.23, 0.34), (0.41, 0.24), (0.68, 0.16), (1.02, 0.09)), 1.6)


def lapping():
    """Small waves at the bank, a loop: a wash, a gurgle among the stones."""
    n, r, total = Noise(31), random.Random(32), int(RATE * 9.6)
    low = lowpass([n() for _ in range(total)], 420)
    mid = lowpass(highpass([n() for _ in range(total)], 380), 1500)
    out = [0.10 * low[i] for i in range(total)]
    for k in range(6):
        c, w, a = 0.9 + 1.5 * k + 0.35 * r.random(), 0.26 + 0.12 * r.random(), 0.6 + 0.4 * r.random()
        for i in range(max(0, int((c - 1.2) * RATE)), min(total, int((c + 1.6) * RATE))):
            t = i / RATE - c
            e = math.exp(-(t / w) ** 2) if t < 0 else math.exp(-t / (w * 1.5))
            out[i] += a * e * (0.9 * low[i] + 0.55 * mid[i])
        for _ in range(5):                                      # (the gurgles after it)
            g0, f0 = c + 0.25 + 0.8 * r.random(), 240 + 420 * r.random()
            for i in range(int(0.07 * RATE)):
                q = int(g0 * RATE) + i
                if q < total:
                    t = i / RATE
                    out[q] += 0.16 * a * math.sin(2 * math.pi * (f0 + 2600 * t) * t) * math.sin(math.pi * t / 0.07)
    return looped(out, 0.8)


def main():
    write('whoosh', whoosh(), 0.7)
    write('plop', plop(), 0.85)
    write('blip', plop(900, 420, 0.12, 7, 0.1), 0.5)
    write('splash', splash(), 0.85)
    write('click', click(), 0.45)
    write('snap', snap(), 0.9)
    write('flap', flap(), 0.6)
    write('bell', bell(), 0.7)
    write('dig', dig(), 0.6)
    write('outboard', outboard(), 0.8)
    write('thud', thud(), 0.7)
    write('goal', goal(), 0.5)
    more = {'reel': 0.5, 'drag': 0.55, 'fire': 0.8, 'sizzle': 0.5, 'match': 0.7, 'zipper': 0.5, 'creak': 0.6, 'munch': 0.6,
            'crickets': 0.35, 'frog': 0.5, 'owl': 0.6, 'loon': 0.6, 'lapping': 0.7, 'quack': 0.95}
    for name, peak in more.items():
        write(name, globals()[name](), peak)
    # a profile each (as the game's own art/datablocks/sounds.datablocks.json does for a .wav): what an SFXEmitter's
    # track names (beamngFishing/sfx.lua's fallback when Engine.Audio.playOnce won't take a file)
    blocks = {}
    for name in ('whoosh', 'plop', 'blip', 'splash', 'click', 'snap', 'flap', 'bell', 'dig', 'thud', 'goal', *more):
        blocks['bfish_' + name] = {'name': 'bfish_' + name, 'class': 'SFXProfile', 'description': 'AudioMaster',
                                   'fileName': f'art/sound/beamngFishing/{name}.wav', 'preload': True}
    (OUT / 'beamngFishing.datablocks.json').write_text(json.dumps(blocks, indent=1) + '\n', newline='\n')
    print(f'sounds -> {OUT}')


if __name__ == '__main__':
    main()
