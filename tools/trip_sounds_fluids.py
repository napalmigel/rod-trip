"""Trip mode's sounds of cans and engines (make_sounds.py writes them): a can poured or filled (a loop), a swallow of it, a hot radiator opened, and somebody at
work on an engine with a spanner (a loop)."""
import math

from make_sounds import RATE, Noise, _resonate, env, highpass, lowpass


def spit():
    """A radiator's cap lifted too soon: a hiss that bursts and dies away, water rattling in it."""
    n, r = Noise(211), Noise(212)
    total = int(RATE * 1.5)
    hiss = highpass([n() for _ in range(total)], 1700)
    low = lowpass([r() for _ in range(total)], 420)
    out = []
    for i in range(total):
        t = i / RATE
        gurgle = 0.65 + 0.35 * math.sin(2 * math.pi * (13 + 5 * math.sin(t * 7)) * t)
        out.append(hiss[i] * env(t, 0.02, 0.42) * gurgle + 1.4 * low[i] * env(t, 0.01, 0.20))
    return out


SOUNDS = {'spit': (spit, 0.7)}
