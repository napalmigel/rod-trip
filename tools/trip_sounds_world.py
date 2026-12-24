"""Trip mode's sounds of the world, gathered by make_sounds.py: a crow's call (two of them), its wings going up (beamngFishing/trip/crows.lua); the static of a place that is bad
for electronics and the hum in the middle of it (loops: trip/field.lua). All of it made here."""
import math
import random

from make_sounds import RATE, Noise, _resonate, env, highpass, looped, lowpass

TAU = 2 * math.pi


def _caw(seed, notes):
    """A crow: a rough reed, its breath in it, through a wide open bill; notes: (s, pitch, loud, gap s)."""
    out, n, r = [], Noise(seed), random.Random(seed)
    for long, high, loud, gap in notes:
        m, ph, sub, buzz = int(RATE * long), 0.0, 0.0, []
        shake = r.uniform(38, 52)
        for i in range(m):
            u = i / m
            f = (560 + 90 * math.sin(math.pi * min(1, u * 1.6)) - 170 * u * u) * high
            f *= 1 + 0.045 * math.sin(TAU * shake * i / RATE) + 0.05 * n()
            ph += f / RATE
            sub += f / 2 / RATE
            t, t2 = ph % 1, sub % 1
            pulse = (1 - t / 0.22) if t < 0.22 else -0.14
            half = 0.7 if t2 < 0.5 else 1.0                                 # (every other push weaker: that is the croak)
            a = min(1, u / 0.07) * (1 - max(0, (u - 0.62) / 0.38)) ** 1.2
            buzz.append((pulse * half + 0.34 * n()) * a)
        a, b, c = _resonate(buzz, 1180 * high, 240), _resonate(buzz, 1720 * high, 300), _resonate(buzz, 2900, 520)
        out += [loud * (x + 0.95 * y + 0.5 * z) for x, y, z in zip(a, b, c)] + [0.0] * int(RATE * gap)
    dry = highpass(out, 620)
    k = int(RATE * 0.17)                                                     # (a rock wall somewhere behind it)
    dry += [0.0] * (k * 3)
    return [x + 0.10 * (dry[i - k] if i >= k else 0) + 0.05 * (dry[i - 2 * k] if i >= 2 * k else 0) for i, x in enumerate(dry)]


def caw():
    return _caw(411, ((0.30, 1.0, 1.0, 0.16), (0.32, 0.97, 0.95, 0.20), (0.27, 0.93, 0.75, 0.05)))


def caw2():
    return _caw(427, ((0.42, 0.90, 1.0, 0.05),))


def wings():
    """A big bird getting up: seven beats, faster and farther."""
    n = Noise(433)
    out = [0.0] * int(RATE * 1.35)
    t0 = 0.02
    for k in range(7):
        m = int(RATE * 0.105)
        air = lowpass(highpass([n() for _ in range(m)], 170), 1500 + 180 * k)
        loud = 1.0 - 0.115 * k
        for i, x in enumerate(air):
            u = i / m
            j = int(RATE * t0) + i
            if j < len(out):
                out[j] += loud * x * math.sin(math.pi * u ** 0.6) ** 1.6
        t0 += 0.19 - 0.012 * k
    return out


def fieldnoise():
    """The noise on every wire (a loop, 4 s): a thin hiss, crackles in bursts, a carrier's whistle that wanders."""
    n, r, total = Noise(441), random.Random(441), int(RATE * 4.4)
    hiss = highpass(lowpass([n() for _ in range(total)], 6200), 1500)
    out = [0.22 * x for x in hiss]
    i = 0
    while i < total:
        burst = r.random() < 0.28
        for _ in range(r.randint(6, 26) if burst else 1):
            j = i + int(RATE * r.uniform(0, 0.16 if burst else 0.02))
            a, d = r.uniform(0.25, 1.0) * (1.0 if burst else 0.5), r.uniform(0.0006, 0.004)
            for k in range(int(RATE * d * 5)):
                if j + k < total:
                    out[j + k] += a * env(k / RATE, 0.0001, d) * n() * 1.6
        i += int(RATE * r.uniform(0.03, 0.22))
    ph = 0.0
    for i in range(total):
        u = i / RATE
        ph += (2350 + 420 * math.sin(TAU * u / 4.0) + 130 * math.sin(TAU * u * 1.75)) / RATE
        out[i] += 0.045 * math.sin(TAU * ph) * (0.5 + 0.5 * math.sin(TAU * u * 0.5))
    return looped(out, 0.4)


def fieldhum():
    """The middle of it (a loop, 3 s): a transformer that has had enough: 100 Hz and what rattles with it, beating."""
    total, n = int(RATE * 3.3), Noise(449)
    grit = lowpass([n() for _ in range(total)], 420)
    out = []
    for i in range(total):
        t = i / RATE
        beat = 0.72 + 0.28 * math.sin(TAU * t * 2 / 3 * 4)
        s = math.sin(TAU * 100 * t) + 0.62 * math.sin(TAU * 200 * t + 0.4) + 0.40 * math.sin(TAU * 300 * t + 1.1) + 0.26 * math.sin(TAU * 500 * t) + 0.18 * math.sin(TAU * 700 * t + 2)
        out.append(beat * math.tanh(1.5 * s) + 0.35 * grit[i])
    return looped(out, 0.3)


SOUNDS = {'caw': (caw, 0.8), 'caw2': (caw2, 0.8), 'wings': (wings, 0.7), 'fieldnoise': (fieldnoise, 0.7), 'fieldhum': (fieldhum, 0.6)}
