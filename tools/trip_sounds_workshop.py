"""The road's workshop (beamngFishing/trip/workshop.lua, jack.lua, stitch.lua, fluids.lua), gathered by make_sounds.py and built
from soundlab.py: the impact gun hammering and spinning free (loops), a nut that drops, a part that comes loose, a ratchet, the jack's
stroke and its way down, the welder (a loop), hands at work on an
engine (a loop), a can poured out (a loop) and tipped up once, a thing set down. What is heard often has several takes (bolt1, bolt2 ...:
sfx.lua plays them in turn). All of it made here."""
import numpy as np

import soundlab as lab
from soundlab import RATE, TAU, Body, Strip, bubble, ease, grain, noise, outdoors, warm, whine


def _steel(r, low=1750, ring=0.022):                            # a socket on a nut, an anvil
    return Body(r, (low, 13500), 16, ring, 0.45, 0.35)


def impactgun():
    """A cordless impact gun with a tight nut in it, a loop (4 s): its hammer some 38 times a second, never twice alike, the motor under it
    that sags at each blow and catches up, the wheel and the hub that hum along."""
    r, out = lab.source(401), Strip(4.0, True)
    anvil, nut, hub = _steel(r), _steel(r, 3100, 0.012), Body(r, (131, 1900), 16, 0.045, 0.7, 0.5)
    n, blows = len(out), 152
    at = (np.arange(blows) + r.uniform(-0.055, 0.055, blows)) * 4.0 / blows
    slow = 1 + 0.10 * np.sin(TAU * np.arange(blows) / blows * 3 + 1) + r.uniform(-0.12, 0.12, blows)
    sag = np.zeros(n)
    t = np.arange(int(RATE * 0.03)) / RATE
    for k in range(blows):
        out.add(at[k], anvil.hit(r, 0.95 * slow[k], 0.035), 1.0)
        out.add(at[k] + 0.0004, nut.hit(r, 0.5 * slow[k], 0.03), 1.0)
        out.add(at[k] + r.uniform(0.0055, 0.0085), anvil.hit(r, 0.28 * r.random(), 0.05), 1.0)     # (the hammer bounces)
        out.add(at[k], hub.hit(r, 0.58 * slow[k], 0.4), 1.0)
        out.add(at[k], noise(r, 0.006, 1800, 9000) * ease(int(RATE * 0.006), 0.0002, 0.005), 0.10)
        i = (int(at[k] * RATE) + np.arange(len(t))) % n
        sag[i] += 0.13 * np.exp(-t / 0.009)
    motor = whine(610 * (1 - sag), {0.5: 0.25, 1: 0.55, 2: 0.30, 3: 0.22, 6: 0.16, 11: 0.05}, True)
    air = noise(r, 4.0, 700, 5200) * 0.10
    return outdoors(warm(out.x, 1.6) + 0.13 * lab.band(motor, 250, 6500) * (1 - sag) + 0.10 * air, r, 0.12, True)


def gunspin():
    """The same gun when the nut has let go and spins off its thread, a loop (2.4 s): the motor free, a tick of the thread now and then."""
    r, out = lab.source(421), Strip(2.4, True)
    n = len(out)
    t = np.arange(n) / RATE
    f = 1180 * (1 + 0.012 * np.sin(TAU * 5 * t / 2.4) + 0.006 * np.sin(TAU * 31 * t / 2.4))
    out.x += 0.5 * lab.band(whine(f, {0.5: 0.18, 1: 0.6, 2: 0.28, 3: 0.2, 4: 0.1, 7: 0.06}, True), 300, 8500)
    out.x += 0.22 * noise(r, 2.4, 900, 7000) * (1 + 0.35 * np.sin(TAU * 63 * t / 2.4))
    nut = _steel(r, 3300, 0.008)
    for k in range(66):
        out.add((k + r.uniform(-0.2, 0.2)) * 2.4 / 66, nut.hit(r, 0.35 * r.random() ** 2, 0.03))
    return outdoors(out.x, r, 0.10, True)


def _drop(seed):
    """A wheel nut lets go with a crack and falls: stones, steel, a few bounces, a roll."""
    r, out = lab.source(seed), Strip(0.95)
    nut, socket = Body(r, (3600, 15000), 9, 0.055, 0.35, 0.2), _steel(r, 1500, 0.02)
    out.add(0, socket.hit(r, 0.9, 0.05)).add(0.003, Body(r, (160, 900), 8, 0.03).hit(r, 0.7, 0.6))
    at, gap, loud = 0.19 + 0.05 * r.random(), 0.15 + 0.03 * r.random(), 0.55
    while gap > 0.012 and at < 0.85:
        out.add(at, nut.hit(r, loud, 0.035, r.uniform(0.97, 1.03)))
        for _ in range(4):
            out.add(at + 0.004 * r.random(), grain(r, 1500, 5200, 1.6), 0.20 * loud * r.random())
        at, gap, loud = at + gap, gap * r.uniform(0.52, 0.66), loud * r.uniform(0.55, 0.72)
    return lab.fade(outdoors(out.x, r, 0.14))


def _loose(seed):
    """Something heavy comes free: the joint cracks, the metal knocks against the car and the car answers, small things settle."""
    r, out = lab.source(seed), Strip(1.05)
    car = Body(r, (74, 2400), 34, 0.10, 0.75, 0.55)               # (its sheet metal)
    part = Body(r, (260, 6400), 22, 0.075, 0.6, 0.45)
    out.add(0, car.hit(r, 1.15, 1.1)).add(0.002, part.hit(r, 0.7, 0.25))
    out.add(0.045 + 0.03 * r.random(), part.hit(r, 0.55, 0.35)).add(0.05, car.hit(r, 0.45, 1.4))
    out.add(0.15 + 0.05 * r.random(), part.hit(r, 0.28, 0.4))
    small = _steel(r, 2100, 0.03)
    at = 0.12
    for k in range(5):
        at += r.uniform(0.03, 0.09)
        out.add(at, small.hit(r, 0.12 * 0.75 ** k, 0.05, r.uniform(0.8, 1.2)))
    out.add(0, noise(r, 0.35, 120, 900) * ease(int(RATE * 0.35), 0.002, 0.33, 2), 0.05)
    return lab.fade(outdoors(warm(out.x, 1.5), r, 0.13))


def _teeth(r, out, at, clicks, gap, loud, pawl, handle):
    for k in range(clicks):
        g = loud * r.uniform(0.75, 1.0)
        out.add(at, pawl.hit(r, g, 0.03, r.uniform(0.98, 1.02))).add(at, handle.hit(r, 0.45 * g, 0.2))
        out.add(at + 0.0018, pawl.hit(r, 0.35 * g, 0.03, 1.21))
        at += gap * r.uniform(0.9, 1.1) * (1 + 0.5 * (k / clicks) ** 2)
    return at


def _pull(seed):
    """A pull of a ratchet, for a moment of 0.45 s: back over its teeth, then the nut a bit tighter."""
    r, out = lab.source(seed), Strip(0.55)
    pawl, handle = _steel(r, 2350, 0.010), Body(r, (420, 5200), 12, 0.030, 0.6, 0.5)
    at = _teeth(r, out, 0.0, 6 + int(r.random() * 3), 0.021, 0.8, pawl, handle)
    out.add(at + 0.035, handle.hit(r, 0.75, 0.25)).add(at + 0.035, pawl.hit(r, 0.35, 0.05))
    creak = noise(r, 0.12, 500, 2100) * ease(int(RATE * 0.12), 0.03, 0.08)
    out.add(at + 0.05, creak, 0.05)
    return lab.fade(outdoors(out.x, r, 0.10))


def _stroke(seed):
    """A stroke of a trolley jack, 0.85 s: the handle taken up, oil pressed under load, the end of its way knocked on, the way back. All
    of it low and thick: a heavy cast thing, nothing that rings."""
    r, out = lab.source(seed), Strip(0.85)
    handle, frame = Body(r, (260, 2300), 16, 0.020, 0.7, 0.7), Body(r, (105, 1300), 18, 0.040, 0.7, 0.6)
    out.add(0.0, handle.hit(r, 0.40, 0.45)).add(0.022 + 0.006 * r.random(), handle.hit(r, 0.18, 0.5)).add(0.002, frame.hit(r, 0.40, 0.9))
    n = int(RATE * 0.38)
    u = np.arange(n) / n
    out.add(0.05, noise(r, 0.38, 180, 900, 1) * ease(n, 0.14, 0.05) * (0.4 + 0.6 * u), 0.055)
    end = 0.44 + 0.02 * r.random()
    out.add(end, frame.hit(r, 1.0, 0.8)).add(end, handle.hit(r, 0.45, 0.4)).add(end + 0.05, handle.hit(r, 0.12, 0.5))
    m = int(RATE * 0.20)
    out.add(end + 0.07, noise(r, 0.20, 300, 1400, 1) * ease(m, 0.04, 0.13), 0.040)
    out.add(end + 0.28, handle.hit(r, 0.22, 0.5, 0.94))
    return lab.fade(outdoors(lab.band(warm(out.x, 1.3), None, 2500, 2), r, 0.08))


def hiss():
    """The jack let down, 4 s, as long as jack.lua takes: a twist of the valve, oil that rushes back and slackens, the car comes down (landed, and the game's own
    springs: jack.lua)."""
    r, d = lab.source(410), 4.1
    out = Strip(d)
    n = len(out)
    t = np.arange(n) / RATE
    go = np.minimum(1, t / 0.05) * np.maximum(0, 1 - t / 3.95) ** 0.6
    out.x += go * (0.115 * noise(r, d, 900, 5200, 1) * np.exp(-t / 1.6) + 0.10 * noise(r, d, 260, 1300, 1) * (0.35 + 0.65 * t / d))
    valve, handle = _steel(r, 1700, 0.010), Body(r, (520, 5200), 14, 0.022, 0.5, 0.4)
    out.add(0.0, handle.hit(r, 0.45, 0.12)).add(0.035, valve.hit(r, 0.35, 0.05)).add(0.06, valve.hit(r, 0.18, 0.06))
    return lab.fade(outdoors(warm(out.x, 1.2), r, 0.10), 60)


def landed():
    """The wheels take the ground: the car's own weight, twice, the jack's handle after it."""
    r, out = lab.source(423), Strip(0.8)
    ground, handle = Body(r, (82, 1300), 20, 0.075, 0.6, 0.5), Body(r, (520, 5200), 14, 0.022, 0.5, 0.4)
    out.add(0, ground.hit(r, 0.9, 1.0)).add(0.002, grain(r, 700, 2600, 8), 0.10).add(0.09, ground.hit(r, 0.35, 1.2)).add(0.18, handle.hit(r, 0.20, 0.15))
    return lab.fade(outdoors(warm(out.x, 1.2), r, 0.10), 40)


def weld():
    """Flux core wire at work, a loop (5 s): the arc shorts a hundred times a second, never evenly, a hum of the machine, spatter that
    hisses off and rings on the sheet."""
    r, out = lab.source(412), Strip(5.0, True)
    n = len(out)
    t = np.arange(n) / RATE
    level, at = np.zeros(n), 0
    while at < n:                                                # (each short: a snap, then the arc burns on)
        k = min(n - at, int(RATE * r.gamma(5.0, 0.0019)))
        g = 0.25 + 0.75 * r.random() ** 1.6
        level[at:at + k] = g * (0.45 + 0.55 * np.exp(-np.arange(k) / RATE / 0.0012))
        at += k
    slow = lab.band(r.standard_normal(n), None, 5)
    fry = noise(r, 5.0, 1300, 11000, 1) * level * (1 + 0.35 * slow / np.abs(slow).max())
    out.x += 0.30 * fry + 0.05 * np.sin(TAU * 100 * t) + 0.035 * np.sin(TAU * 200 * t + 1) + 0.02 * np.sin(TAU * 300 * t)
    sheet = Body(r, (900, 9000), 14, 0.03, 0.5, 0.4)
    for _ in range(70):
        a = r.uniform(0, 5)
        out.add(a, grain(r, 2500, 9000, r.uniform(1.0, 5.0)), 0.55 * r.random() ** 2)
        if r.random() < 0.35:
            out.add(a + r.uniform(0.03, 0.12), sheet.hit(r, 0.10 * r.random(), 0.04))
    return outdoors(warm(out.x, 1.5), r, 0.10, True)


def spanner():
    """Hands at work on an engine, a loop (7 s): a ratchet back and forth, a tool put down on metal, a rummage, breath between."""
    r, out = lab.source(420), Strip(7.0, True)
    pawl, handle, block = _steel(r, 2250, 0.010), Body(r, (380, 5000), 12, 0.035, 0.6, 0.5), Body(r, (170, 2300), 18, 0.05, 0.7, 0.55)
    at = 0.1
    for _ in range(3):
        at = _teeth(r, out, at, 9, 0.034, 0.55, pawl, handle)
        at = _teeth(r, out, at + 0.10, 11, 0.019, 0.35, pawl, handle) + 0.13
    out.add(at + 0.25, block.hit(r, 0.7, 0.4)).add(at + 0.25, handle.hit(r, 0.45, 0.12)).add(at + 0.36, handle.hit(r, 0.2, 0.15))
    at += 0.85
    for _ in range(9):
        out.add(at, handle.hit(r, r.uniform(0.05, 0.25), 0.12, r.uniform(0.8, 1.3)))
        at += r.uniform(0.03, 0.12)
    at += 0.45
    for _ in range(2):
        at = _teeth(r, out, at, 8, 0.040, 0.60, pawl, handle)
        at = _teeth(r, out, at + 0.09, 10, 0.018, 0.33, pawl, handle) + 0.16
    out.add(min(6.7, at + 0.2), block.hit(r, 0.45, 0.5))
    return outdoors(out.x, r, 0.10, True)


def _gulp(r, out, at, f, loud):
    """Air goes up into the can and fuel comes down: a low, round gulp and the small ones it breaks into."""
    out.add(at, bubble(r, f, 42, 0.55), 0.85 * loud).add(at + 0.012, bubble(r, 1.93 * f, 22, 0.5), 0.30 * loud)
    for _ in range(7):
        out.add(at + r.uniform(0.02, 0.16), bubble(r, r.uniform(420, 1500), r.uniform(3, 9), 0.3), 0.34 * loud * r.random())
    n = int(RATE * 0.16)
    out.add(at + 0.03, noise(r, 0.16, 350, 2600) * ease(n, 0.03, 0.12), 0.16 * loud)


def glug():
    """A can poured out, a loop (6 s): gulp after gulp, not quite in step, and the stream between them."""
    r, out = lab.source(301), Strip(6.0, True)
    n = len(out)
    t = np.arange(n) / RATE
    gulps = 21
    for k in range(gulps):
        _gulp(r, out, (k + r.uniform(-0.17, 0.17)) * 6.0 / gulps, r.uniform(185, 275), r.uniform(0.6, 1.0))
    stream = noise(r, 6.0, 500, 5200, 1) * (1 + 0.45 * np.sin(TAU * gulps * t / 6.0 + 2.2))
    out.x += 0.085 * stream
    for _ in range(260):
        out.add(r.uniform(0, 6), bubble(r, r.uniform(600, 2600), r.uniform(2, 6), 0.2), 0.16 * r.random() ** 2)
    return outdoors(out.x, r, 0.07, True)


def _tip(seed):
    """Tipped up once: a gulp, a smaller one, drops."""
    r, out = lab.source(seed), Strip(0.95)
    _gulp(r, out, 0.03, r.uniform(185, 235), 1.0)
    _gulp(r, out, 0.30 + 0.05 * r.random(), r.uniform(240, 310), 0.55)
    for _ in range(7):
        out.add(r.uniform(0.35, 0.85), bubble(r, r.uniform(900, 2400), 4, 0.4), 0.10 * r.random())
    return lab.fade(outdoors(out.x, r, 0.07), 40)


def _down(seed):
    """A thing set down: its weight on the ground, a little earth under it, something in it shifts."""
    r, out = lab.source(seed), Strip(0.42)
    out.add(0, Body(r, (r.uniform(72, 92), 900), 14, 0.040, 0.45, 0.45).hit(r, 1.0, 1.5))
    out.add(0.001, noise(r, 0.09, 200, 2600) * ease(int(RATE * 0.09), 0.001, 0.085, 2.2), 0.34)
    for _ in range(9):
        out.add(0.05 * r.random() ** 1.5, grain(r, 900, 3800, 1.4), 0.24 * r.random())
    out.add(0.045 + 0.03 * r.random(), Body(r, (520, 3600), 8, 0.02, 0.5, 0.5).hit(r, 0.26, 0.3))
    return lab.fade(outdoors(out.x, r, 0.10))


SOUNDS = {
    'impactgun': (impactgun, 0.80, RATE), 'gunspin': (gunspin, 0.55, RATE), 'hiss': (hiss, 0.50, RATE), 'landed': (landed, 0.65, RATE),
    'weld': (weld, 0.65, RATE), 'spanner': (spanner, 0.55, RATE), 'glug': (glug, 0.65, RATE),
    **lab.takes('bolt', _drop, 402, 4, 0.55), **lab.takes('clunk', _loose, 404, 4, 0.85), **lab.takes('ratchet', _pull, 406, 3, 0.60),
    **lab.takes('pump', _stroke, 407, 3, 0.65), **lab.takes('glug_once', _tip, 305, 3, 0.60), **lab.takes('thud', _down, 430, 4, 0.75),
}
