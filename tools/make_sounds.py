"""Synthesises the mod's sound effects (mod/beamng_fishing/art/sound/beamngFishing/*.wav, 22 kHz mono): the cast's
whoosh, the float's plop, a nibble's blip, a splash, the reel's click, the line snapping, a fish's flap, the bite
bell, digging, a thing set down, a goal's chime, the boat's outboard (a loop); and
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
    # a profile each (as the game's own art/datablocks/sounds.datablocks.json does for a .wav): what an SFXEmitter's
    # track names (beamngFishing/sfx.lua's fallback when Engine.Audio.playOnce won't take a file)
    blocks = {}
    for name in ('whoosh', 'plop', 'blip', 'splash', 'click', 'snap', 'flap', 'bell', 'dig', 'thud', 'goal'):
        blocks['bfish_' + name] = {'name': 'bfish_' + name, 'class': 'SFXProfile', 'description': 'AudioMaster',
                                   'fileName': f'art/sound/beamngFishing/{name}.wav', 'preload': True}
    (OUT / 'beamngFishing.datablocks.json').write_text(json.dumps(blocks, indent=1) + '\n', newline='\n')
    print(f'sounds -> {OUT}')


if __name__ == '__main__':
    main()
