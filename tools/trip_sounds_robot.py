"""Trip mode's sounds of you as a machine and of the bioreactor (beamngFishing/trip/robot.lua, boiler.lua, joints.lua), gathered by
make_sounds.py: dry joints, shutting down and booting, the plug, the hum of a charge (a loop); the reactor's chug and its kettle's whistle
(loops), its hatch, gag, bones, valve and burp; the oil bottle and the wire brush. All of it made here."""
import math
import random

import numpy as np

import soundlab as lab
from make_sounds import RATE, Noise, _resonate, env, highpass, looped, lowpass

TAU = 2 * math.pi


def _creak(f0, f1, d, seed):
    """A dry hinge: metal that sticks and slips, faster in the middle of the stroke."""
    r, n, ph, out = random.Random(seed), Noise(seed), 0.0, []
    grab = 0.0
    for i in range(int(RATE * d)):
        u = i / RATE / d
        f = f0 + (f1 - f0) * math.sin(math.pi * u) ** 0.8 + 24 * n()
        ph += f / RATE
        if r.random() < 0.004:
            grab = r.uniform(0.3, 0.9)                   # (it sticks a moment)
        grab *= 0.996
        s = (ph % 1) * 2 - 1
        out.append((0.6 * s + 0.4 * math.sin(TAU * ph * 2.01)) * (1 - grab) * math.sin(math.pi * u) ** 0.6)
    a, b = _resonate(out, 1650, 260), _resonate(out, 3100, 420)
    return highpass([x + 0.8 * y + 0.12 * z for x, y, z in zip(a, b, out)], 500)


def _saw(ph):
    return (ph % 1) * 2 - 1


def off():
    """Shutting down: the motors run down, a relay lets go, then another."""
    d, ph, ph2, out, n = 2.1, 0.0, 0.0, [], Noise(303)
    for i in range(int(RATE * d)):
        t = i / RATE
        u = min(1, t / 1.75)
        f = 38 + 470 * (1 - u) ** 2.2
        ph += f / RATE
        ph2 += f * 1.505 / RATE
        whirr = (0.5 * _saw(ph) + 0.3 * _saw(ph2)) * (1 - u) ** 0.7 * min(1, t / 0.05)
        out.append(whirr + 0.05 * n() * (1 - u))
    out = lowpass(out, lambda i: 300 + 2600 * (1 - min(1, i / RATE / 1.75)) ** 1.5)
    for at, f, loud in ((0.02, 1900, 0.5), (1.62, 900, 0.8), (1.93, 640, 0.6)):
        for i in range(int(RATE * 0.05)):
            t = i / RATE
            if int(at * RATE) + i < len(out):
                out[int(at * RATE) + i] += loud * env(t, 0.0004, 0.007) * (math.sin(TAU * f * t) + 0.5 * n())
    return out


def on():
    """Coming to: relays, the motors up, three notes that mean it well."""
    d, ph, out, n = 1.9, 0.0, [], Noise(304)
    for i in range(int(RATE * d)):
        t = i / RATE
        u = min(1, t / 1.1)
        ph += (45 + 260 * u ** 1.6) / RATE
        out.append(0.42 * _saw(ph) * min(1, t / 0.1) * (1 - 0.94 * min(1, max(0, t - 1.0) / 0.6)))
    out = lowpass(out, lambda i: 250 + 1500 * min(1, i / RATE / 1.1))
    for at, f, loud in ((0.0, 1500, 0.9), (0.16, 1100, 0.6), (0.27, 1300, 0.5)):
        for i in range(int(RATE * 0.04)):
            t = i / RATE
            out[int(at * RATE) + i] += loud * env(t, 0.0004, 0.006) * (math.sin(TAU * f * t) + 0.5 * n())
    for at, f in ((0.95, 523.3), (1.10, 659.3), (1.25, 880.0)):
        for i in range(int(RATE * 0.5)):
            t = i / RATE
            if int(at * RATE) + i < len(out):
                sq = math.copysign(1, math.sin(TAU * f * t))
                out[int(at * RATE) + i] += 0.26 * env(t, 0.004, 0.11) * (0.5 * sq + math.sin(TAU * f * t))
    return out


def _notes(list_, d, decay=0.12, soft=0.7):
    out = [0.0] * int(RATE * d)
    for at, f, loud in list_:
        for i in range(int(RATE * decay * 6)):
            t = i / RATE
            k = int(at * RATE) + i
            if k < len(out):
                out[k] += loud * env(t, 0.006, decay) * (soft * math.sin(TAU * f * t) + (1 - soft) * math.copysign(1, math.sin(TAU * f * t)))
    return lowpass(out, 3800)


def low():
    return _notes([(0.0, 660, 1.0), (0.18, 494, 1.0), (0.62, 494, 0.35)], 1.1)


def full():
    return _notes([(0.0, 784, 0.8), (0.09, 1047, 1.0)], 0.8, 0.16, 0.85)


def tick():
    """A line of the self-test: a teleprinter's head."""
    n, r, out = Noise(305), random.Random(305), [0.0] * int(RATE * 0.26)
    for k in range(6):
        at = int(RATE * (0.036 * k + r.uniform(0, 0.006)))
        for i in range(int(RATE * 0.02)):
            t = i / RATE
            out[at + i] += r.uniform(0.6, 1) * 0.4 * env(t, 0.0003, 0.003) * (math.sin(TAU * 2300 * t) + 0.8 * n())
    return out


def lick():
    """A tongue on a nine-volt battery, sixteen times over."""
    n, r = Noise(308), random.Random(308)
    d = 0.95
    wet = lowpass(highpass([n() for _ in range(int(RATE * d))], 400), lambda i: 700 + 2400 * abs(math.sin(math.pi * 2.2 * i / RATE)))
    out = [x * 0.9 * math.sin(math.pi * min(1, i / RATE / 0.6)) ** 1.2 for i, x in enumerate(wet)]
    for _ in range(26):
        at, ln = r.uniform(0.32, 0.86), r.uniform(0.002, 0.012)
        for i in range(int(RATE * ln)):
            k = int(at * RATE) + i
            if k < len(out):
                out[k] += 0.55 * n() * math.copysign(1, math.sin(TAU * 120 * i / RATE))
    return out


def hum():
    """The charge going over, a loop (1 s): mains, a transformer's lamination singing along."""
    out, n = [], lowpass(highpass([Noise(309)() for _ in range(RATE)], 1500), 4000)
    nz = Noise(310)
    n = lowpass(highpass([nz() for _ in range(RATE + 2000)], 1500), 4000)
    for i in range(RATE + 2000):
        t = i / RATE
        x = 0.5 * math.sin(TAU * 50 * t) + math.sin(TAU * 100 * t) + 0.5 * math.sin(TAU * 200 * t + 0.4) + 0.28 * math.sin(TAU * 300 * t) + 0.2 * math.sin(TAU * 700 * t) * (0.6 + 0.4 * math.sin(TAU * 3 * t))
        out.append(math.tanh(1.2 * x) + 0.5 * n[i] * (math.sin(TAU * 100 * t) > 0.6))
    return looped(out, 2000 / RATE)


def chug():
    """The reactor on the boil, a loop (3 s): thick bubbles, a small motor turning them, the lid's clatter, a puff from the pipe now and then."""
    r, n = random.Random(311), Noise(311)
    total = RATE * 3 + RATE // 4
    low_ = lowpass([n() for _ in range(total)], 240)
    out = [1.6 * x + 0.10 * math.tanh(2 * math.sin(TAU * 100 * i / RATE)) * (0.75 + 0.25 * math.sin(TAU * (i / RATE) / 1.5)) for i, x in enumerate(low_)]
    for _ in range(64):                                  # (bubbles: a tone rising as each one bursts)
        at, f, ln = int(r.uniform(0, total - RATE * 0.12)), r.uniform(120, 420), r.uniform(0.03, 0.085)
        loud, ph = r.uniform(0.25, 0.9), 0.0
        for i in range(int(RATE * ln)):
            u = i / (RATE * ln)
            ph += f * (1 + 0.9 * u ** 2) / RATE
            out[at + i] += loud * math.sin(math.pi * u) ** 0.7 * math.sin(TAU * ph)
    for k in range(27):                                  # (the lid)
        at = int((k + r.uniform(-0.2, 0.2)) * total / 27) % (total - 1500)
        f, loud = r.choice((1240, 1730, 2090)), r.uniform(0.05, 0.22)
        for i in range(int(RATE * 0.05)):
            t = i / RATE
            out[at + i] += loud * env(t, 0.0004, 0.009) * (math.sin(TAU * f * t) + 0.6 * math.sin(TAU * f * 2.41 * t))
    puff = lowpass(highpass([n() for _ in range(total)], 300), 1500)
    for k in range(6):
        at = int((k + 0.5) * total / 6)
        for i in range(int(RATE * 0.22)):
            if at + i < total:
                out[at + i] += 0.55 * puff[at + i] * env(i / RATE, 0.02, 0.06)
    return looped(out, 0.25)


def whistle():
    """The kettle's, a loop (2 s): two pipes a little apart, breath in them, never quite steady."""
    n = Noise(312)
    total = RATE * 2 + RATE // 5
    air = highpass([n() for _ in range(total)], 1800)
    out, a, b = [], 0.0, 0.0
    for i in range(total):
        t = i / RATE
        w = 1 + 0.006 * math.sin(TAU * 6.5 * t) + 0.004 * math.sin(TAU * 1.5 * t + 1)
        a += 2080 * w / RATE
        b += 2467 * w / RATE
        out.append((math.sin(TAU * a) + 0.7 * math.sin(TAU * b) + 0.16 * math.sin(TAU * 2 * a)) * (0.88 + 0.12 * math.sin(TAU * 11 * t)) + 0.32 * air[i])
    return looped(out, 0.2)


def _clank(out, at, freqs, ring, loud, n):
    for f, k in freqs:
        for i in range(int(RATE * ring * 6)):
            t = i / RATE
            j = int(at * RATE) + i
            if j < len(out):
                out[j] += loud * k * env(t, 0.0005, ring) * math.sin(TAU * f * t)
    for i in range(int(RATE * 0.02)):
        j = int(at * RATE) + i
        if j < len(out):
            out[j] += loud * 0.7 * env(i / RATE, 0.0005, 0.004) * n()


IRON = ((210, 1.0), (467, 0.6), (803, 0.45), (1390, 0.3), (2210, 0.15))


def hatch():
    """A washing machine's door: its latch, a gulp, the door pushed to till it clicks."""
    n, out = Noise(313), [0.0] * int(RATE * 1.0)

    def click(at, f, loud):
        for i in range(int(RATE * 0.04)):
            t = i / RATE
            out[int(at * RATE) + i] += loud * (env(t, 0.0004, 0.006) * (math.sin(TAU * f * t) + 0.6 * n()) + 0.5 * env(t, 0.001, 0.012) * math.sin(TAU * f * 0.31 * t))
    click(0.0, 1450, 0.7)
    click(0.035, 980, 0.45)
    ph = 0.0
    for i in range(int(RATE * 0.26)):                    # (the gulp)
        u = i / (RATE * 0.26)
        ph += (330 - 215 * math.sin(math.pi * 0.62 * u)) / RATE
        out[int(RATE * 0.20) + i] += 0.8 * math.sin(math.pi * u) ** 0.8 * math.sin(TAU * ph)
    thump = lowpass([n() for _ in range(int(RATE * 0.12))], 420)
    for i, x in enumerate(thump):
        t = i / RATE
        out[int(RATE * 0.62) + i] += 2.2 * x * env(t, 0.002, 0.028) + 0.7 * env(t, 0.001, 0.030) * math.sin(TAU * 118 * t)
    click(0.655, 1650, 0.8)
    return out


def gag():
    """Something in it that isn't fish: it coughs, its hatch rattling."""
    n, out = Noise(314), [0.0] * int(RATE * 1.0)
    for at, d, f in ((0.02, 0.17, 88), (0.27, 0.14, 97), (0.47, 0.26, 72)):
        src, ph = [], 0.0
        for i in range(int(RATE * d)):
            u = i / (RATE * d)
            ph += (f + 20 * n()) / RATE
            src.append(((1 if ph % 1 < 0.3 else -0.4) + 0.9 * n()) * math.sin(math.pi * min(1, u * 1.4)) ** 0.5 * (1 - u) ** 0.5)
        a, b = _resonate(src, 520, 130), _resonate(src, 1180, 200)
        for i, (x, y) in enumerate(zip(a, b)):
            out[int(at * RATE) + i] += math.tanh(1.8 * (x + 0.6 * y))
        _clank(out, at + 0.03, IRON, 0.04, 0.3, n)
    return out


def bones():
    n, r, out = Noise(315), random.Random(315), [0.0] * int(RATE * 1.0)
    for k in range(30):
        at, f = 0.75 * (r.random() ** 1.5), r.uniform(900, 2600)
        for i in range(int(RATE * 0.035)):
            t = i / RATE
            out[int(at * RATE) + i] += r.uniform(0.75, 1) * 0.35 * env(t, 0.0004, 0.006) * (math.sin(TAU * f * t) + 0.35 * n())
    _clank(out, 0.80, IRON, 0.06, 0.7, n)
    return highpass(out, 150)


def lever():
    n, out = Noise(316), [0.0] * int(RATE * 0.36)
    for i, x in enumerate(_creak(700, 980, 0.13, 316)):
        out[i] += 0.35 * x
    _clank(out, 0.14, ((390, 0.8), (930, 0.6), (1870, 0.4)), 0.028, 0.9, n)
    return out


def vent():
    """What it held, let go."""
    n, d = Noise(317), 1.7
    xs = lowpass(highpass([n() for _ in range(int(RATE * d))], 900), lambda i: 7000 - 4200 * min(1, i / RATE / d))
    ph, out = 0.0, []
    for i, x in enumerate(xs):
        t = i / RATE
        ph += (2300 - 700 * t) / RATE
        out.append((x + 0.10 * math.sin(TAU * ph) * math.exp(-t * 3)) * min(1, t / 0.02) * math.exp(-t * 1.9) * (1 + 0.15 * math.sin(TAU * 23 * t)))
    return out


def rburp():
    """Supper done: a burp with a tank round it."""
    n, d, ph, src = Noise(318), 0.85, 0.0, []
    for i in range(int(RATE * d)):
        u = i / RATE / d
        ph += (46 + 26 * math.sin(math.pi * u) + 10 * math.sin(TAU * 7 * u) + 7 * n()) / RATE
        src.append((1 if ph % 1 < 0.25 else -0.35) * math.sin(math.pi * min(1, u * 1.05)) ** 0.5)
    src += [0.0] * int(RATE * 0.45)
    a, b, c = _resonate(src, 212, 26), _resonate(src, 470, 60), _resonate(src, 1390, 60)
    out = lowpass([math.tanh(1.9 * (x + 0.8 * y + 0.22 * z)) for x, y, z in zip(a, b, c)], 2600)
    _clank(out, 0.80, IRON, 0.05, 0.28, n)
    return out


def static():
    """A solar storm in your head, a loop (3 s): hiss that comes and goes, a carrier whistling through it."""
    n = Noise(321)
    total = RATE * 3 + RATE // 3
    xs = lowpass(highpass([n() for _ in range(total)], 700), 6000)
    slow = lowpass([n() for _ in range(total)], 3)
    k = max(1e-9, max(abs(x) for x in slow))
    out, ph = [], 0.0
    for i, x in enumerate(xs):
        t = i / RATE
        swell = 0.55 + 0.45 * slow[i] / k
        ph += (1100 + 420 * slow[i] / k) / RATE
        out.append(x * swell + 0.10 * math.sin(TAU * ph) * (0.4 + 0.6 * swell) + 0.05 * math.sin(TAU * 50 * t))
    return looped(out, 1 / 3)


def crackle():
    """Relays closing where nobody asked them to, a loop (2.5 s): dry clicks, in bursts."""
    n, r = Noise(322), random.Random(322)
    total = int(RATE * 2.5)
    out, at = [0.0] * total, 0.0
    while at < 2.45:
        for _ in range(r.randrange(1, 7)):
            f, loud = r.uniform(1400, 4200), r.uniform(0.25, 1.0)
            for i in range(int(RATE * 0.008)):
                j = int(at * RATE) + i
                if j < total:
                    out[j] += loud * env(i / RATE, 0.0002, 0.0014) * (n() + 0.6 * math.sin(TAU * f * i / RATE))
            at += r.uniform(0.008, 0.045)
        at += r.uniform(0.03, 0.22)
    return out


def radio_warn():
    """The radio finding a voice nobody sent for: squelch open, three pips, a voice behind the noise, squelch shut."""
    n, r, d = Noise(323), random.Random(323), 2.6
    hiss = lowpass(highpass([n() for _ in range(int(RATE * d))], 500), 3200)
    out = [0.38 * x * min(1, i / RATE / 0.02) for i, x in enumerate(hiss)]
    for at in (0.30, 0.52, 0.74):
        for i in range(int(RATE * 0.12)):
            u = i / (RATE * 0.12)
            out[int(at * RATE) + i] += 0.55 * math.sin(math.pi * u) ** 0.3 * math.sin(TAU * 1000 * i / RATE)
    src, ph, f, amp, left = [], 0.0, 120, 0.0, 0
    for i in range(int(RATE * 1.35)):                    # (syllables: a buzz through formants that wander)
        if left <= 0:
            left, f, amp = int(RATE * r.uniform(0.07, 0.19)), r.uniform(95, 150), r.choice((0, 1, 1, 1, 0.7))
        left -= 1
        ph += f / RATE
        src.append((1 if ph % 1 < 0.3 else -0.4) * amp)
    src = lowpass(src, 2600)
    a, b = _resonate(src, 620, 140), _resonate(src, 1650, 220)
    voice = highpass([math.tanh(1.6 * (x + 0.7 * y)) for x, y in zip(a, b)], 400)
    for i, x in enumerate(voice):
        out[int(RATE * 1.02) + i] += 0.5 * x * (0.7 + 0.3 * math.sin(TAU * 3.1 * i / RATE))
    for i in range(int(RATE * 0.10)):
        out[len(out) - int(RATE * 0.10) + i] *= 1 - i / (RATE * 0.10)
    return out


# what is heard at every step, at every plug: built from soundlab.py, several takes of each

def _joint(seed):
    """A step of a dry leg: its small gear motor takes the load and lets it go, a pivot squeaks now and then, the foot's dull tap."""
    r, out = lab.source(seed), lab.Strip(0.34)
    d = r.uniform(0.17, 0.23)
    n = int(lab.RATE * d)
    u = np.arange(n) / n
    f = r.uniform(205, 235) * (0.72 + 0.62 * np.sin(np.pi * u ** 0.8))
    motor = lab.whine(f, {1: 0.35, 2: 0.5, 3: 0.35, 5: 0.22, 8: 0.16, 13: 0.10})
    out.add(0, lab.band(motor * (1 + 0.12 * r.standard_normal(n)), 280, 4200) * lab.ease(n, 0.035, 0.09), 0.36)
    out.add(0, lab.noise(r, d, 1100, 5200) * lab.ease(n, 0.03, 0.09), 0.035)
    pivot = lab.Body(r, (1300, 5200), 8, 0.012, 0.5, 0.4)
    at = 0.03
    while at < d * r.uniform(0.5, 0.9):                      # (stick and slip)
        out.add(at, pivot.hit(r, 0.16 * r.random(), 0.12, 0.85 + 0.5 * at / d))
        at += r.uniform(0.006, 0.011)
    out.add(d - 0.02, lab.Body(r, (95, 900), 8, 0.022, 0.6, 0.7).hit(r, 0.55, 1.6))
    return lab.fade(lab.outdoors(out.x, r, 0.08))


def _plug(seed, inward):
    """In: brass slides into a socket and the spring takes it. Out: the spring lets go."""
    r, out = lab.source(seed), lab.Strip(0.40)
    shell, spring = lab.Body(r, (310, 3200), 14, 0.022, 0.6, 0.5), lab.Body(r, (2300, 10500), 9, 0.016, 0.4, 0.3)
    slide = lab.noise(r, 0.07, 1500, 7000) * lab.ease(int(lab.RATE * 0.07), 0.02, 0.03)
    if inward:
        out.add(0, spring.hit(r, 0.22, 0.05)).add(0.006, slide, 0.10).add(0.082, shell.hit(r, 0.95, 0.5)).add(0.082, spring.hit(r, 0.40, 0.04))
        out.add(0.094, spring.hit(r, 0.18, 0.04, 1.08)).add(0.13, shell.hit(r, 0.16, 0.6))
    else:
        out.add(0, spring.hit(r, 0.45, 0.04)).add(0.004, shell.hit(r, 0.5, 0.4)).add(0.010, slide, 0.09).add(0.085, spring.hit(r, 0.12, 0.06, 0.9))
    return lab.fade(lab.outdoors(out.x, r, 0.08))


def _squirt(seed):
    """A squeeze of an oil bottle: the plastic gives, a thread of oil, the bottle draws its breath."""
    r, out = lab.source(seed), lab.Strip(0.52)
    wall = lab.Body(r, (240, 2600), 12, 0.012, 0.6, 0.5)
    out.add(0, wall.hit(r, 0.5, 0.7)).add(0.03, wall.hit(r, 0.2, 0.5, 1.3))
    n = int(lab.RATE * 0.16)
    out.add(0.03, lab.noise(r, 0.16, 1700, 7500, 1) * lab.ease(n, 0.02, 0.10), 0.075)
    for _ in range(9):
        out.add(0.04 + 0.16 * r.random(), lab.bubble(r, r.uniform(700, 1900), 4, 0.5), 0.16 * r.random())
    m = int(lab.RATE * 0.17)
    out.add(0.27, lab.noise(r, 0.17, 500, 2400) * lab.ease(m, 0.07, 0.07), 0.05).add(0.33, wall.hit(r, 0.22, 0.8, 0.9))
    return lab.fade(lab.outdoors(out.x, r, 0.05))


def _bristles(seed):
    """A stroke of a wire brush over rust: hundreds of wires, each its own tick, quickest in the middle."""
    r, out = lab.source(seed), lab.Strip(0.36)
    d = r.uniform(0.24, 0.29)
    n = int(lab.RATE * d)
    out.add(0, lab.noise(r, d, 1900, 9500, 1) * lab.ease(n, 0.09, 0.11, 1.3), 0.16)
    plate = lab.Body(r, (420, 5200), 14, 0.02, 0.5, 0.5)
    for _ in range(170):
        at = d * (0.5 + 0.5 * np.tanh(1.1 * r.standard_normal()))
        out.add(at, lab.grain(r, 2600, 10500, r.uniform(0.3, 1.1)), 0.20 * r.random() ** 1.5)
    for _ in range(12):
        out.add(d * r.random(), plate.hit(r, 0.10 * r.random(), 0.08))
    return lab.fade(lab.outdoors(out.x, r, 0.06))


SOUNDS = {
    'static': (static, 0.5), 'crackle': (crackle, 0.6), 'radio_warn': (radio_warn, 0.7),
    'robot_off': (off, 0.8), 'robot_on': (on, 0.7), 'robot_low': (low, 0.45),
    'robot_full': (full, 0.45), 'robot_tick': (tick, 0.45), 'robot_lick': (lick, 0.65),
    'hum': (hum, 0.5), 'reactor_chug': (chug, 0.8), 'reactor_whistle': (whistle, 0.6), 'reactor_hatch': (hatch, 0.85), 'reactor_gag': (gag, 0.8),
    'reactor_bones': (bones, 0.7), 'reactor_lever': (lever, 0.7), 'reactor_vent': (vent, 0.8), 'reactor_burp': (rburp, 0.85),
    **lab.takes('robot_joint', _joint, 301, 6, 0.42), **lab.takes('robot_plug', lambda k: _plug(k, True), 306, 2, 0.65),
    **lab.takes('robot_unplug', lambda k: _plug(k, False), 316, 2, 0.55), **lab.takes('oil_pump', _squirt, 341, 3, 0.55),
    **lab.takes('wire_brush', _bristles, 351, 4, 0.50),
}
