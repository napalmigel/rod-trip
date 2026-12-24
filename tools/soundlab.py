"""What the road's sounds are built from (trip_sounds_workshop.py and the others; numpy): things that ring by their own modes when they
are struck, grains (gravel, spatter), bubbles, motors, and the open air round them. 44.1 kHz, seeded: the same bytes every run.

A Strip is a piece of sound that things are put into. A loop is a Strip with ring=True: what runs over its end goes on at its beginning,
so it has no seam and needs no crossfade.
A body (Body) is a thing that can be struck: a set of modes (Hz, s they ring, how strong). hit() strikes it: how hard, and how long the
contact lasts (ms): a short one is a steel click, a long one a dull knock.
"""
import numpy as np

RATE = 44100
TAU = 2 * np.pi


class Strip:
    def __init__(self, seconds, ring=False):
        self.x = np.zeros(int(RATE * seconds))
        self.ring = ring

    def __len__(self):
        return len(self.x)

    def add(self, at, y, gain=1.0):
        """y into it, at seconds."""
        n, i = len(self.x), int(round(at * RATE))
        if self.ring:
            while len(y):
                i %= n
                k = min(len(y), n - i)
                self.x[i:i + k] += gain * y[:k]
                y, i = y[k:], i + k
            return self
        if i < 0:
            y, i = y[-i:], 0
        k = min(len(y), n - i)
        if k > 0:
            self.x[i:i + k] += gain * y[:k]
        return self


def band(x, lo=None, hi=None, slope=2):
    """Only what lies between lo and hi (Hz), all round (the ends meet: right for loops), with soft edges."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    k = np.ones_like(f)
    if lo:
        k *= 1 / (1 + (lo / np.maximum(f, 1e-3)) ** (2 * slope)) ** 0.5
    if hi:
        k *= 1 / (1 + (f / hi) ** (2 * slope)) ** 0.5
    return np.fft.irfft(np.fft.rfft(x) * k, len(x))


def noise(r, seconds, lo=None, hi=None, slope=2):
    x = r.standard_normal(int(RATE * seconds))
    return band(x, lo, hi, slope) if lo or hi else x


def ease(n, rise, fall, power=1.0):
    """An envelope n samples long: up in rise s, down in the last fall s."""
    t = np.arange(n) / RATE
    up = np.clip(t / max(rise, 1e-5), 0, 1)
    down = np.clip((n / RATE - t) / max(fall, 1e-5), 0, 1)
    return (np.sin(up * np.pi / 2) * np.sin(down * np.pi / 2)) ** power


class Body:
    """A thing that rings. r: random source; f: its lowest and highest mode (Hz); n: how many; ring: s its lowest rings;
    dull: how much sooner the high ones die (0: all alike); tilt: how much weaker they are."""
    def __init__(self, r, f, n, ring, dull=0.7, tilt=0.5):
        self.f = f[0] * (f[1] / f[0]) ** np.sort(r.random(n) ** 0.9)
        self.f[0] = f[0]
        self.d = ring / (self.f / f[0]) ** dull * r.uniform(0.6, 1.3, n)
        self.a = r.uniform(0.35, 1.0, n) / (self.f / f[0]) ** tilt
        self.p = r.uniform(0, TAU, n)

    def hit(self, r, force=1.0, contact=0.3, bend=1.0):
        """One blow. contact: ms; bend: its pitch (1), a little other each time by itself. No two blows excite its modes alike."""
        d = self.d
        n = int(RATE * min(3.0, 7 * d.max()))
        t = np.arange(n) / RATE
        f = self.f * bend * r.uniform(0.996, 1.004)
        a = self.a * r.uniform(0.5, 1.0, len(f)) * np.exp(-(f * contact / 1000) ** 2 * 1.2)
        out = np.zeros(n)
        for fk, dk, ak, pk in zip(f, d, a, self.p):
            if ak > 1e-4 and fk < RATE * 0.46:
                k = min(n, int(RATE * 7 * dk))
                out[:k] += ak * np.exp(-t[:k] / dk) * np.sin(TAU * fk * t[:k] + pk)
        rise = max(2, int(RATE * contact / 2000))
        out[:rise] *= np.linspace(0, 1, rise)
        return force * out / max(1e-6, np.sqrt((self.a ** 2).sum()))


def grain(r, lo, hi, ms):
    """A pebble, a spark: a crack of a few ms, brightest somewhere between lo and hi Hz. Noise, no note in it: a stone with a note is a bubble."""
    n = max(8, int(RATE * ms * 6 / 1000))
    t = np.arange(n) / RATE
    f = lo * (hi / lo) ** r.random()
    k = max(1, int(RATE / (2.6 * f)))
    w = r.standard_normal(n + 2 * k)
    w = np.convolve(w, np.ones(k) / k, 'same')
    w = (w[k:] - w[:-k])[:n]                                     # (what is slower than f goes)
    return 0.7 * w / max(1e-6, np.abs(w).max()) * np.exp(-t / (ms / 1000)) * np.minimum(1, t / 0.0002)


def bubble(r, f, ms, rise=0.25):
    """A bubble that lets go: it rings at its size's pitch and climbs as it nears the surface."""
    n = int(RATE * ms * 5 / 1000)
    t = np.arange(n) / RATE
    g = f * (1 + rise * t / (n / RATE))
    return np.sin(TAU * np.cumsum(g) / RATE) * np.exp(-t / (ms / 1000)) * np.minimum(1, t / 0.0025)


def whine(f, parts, ring=False):
    """A motor or its gears: f: Hz, sample by sample; parts: { multiple: how strong }. ring: its turns are rounded so that the ends meet."""
    turns = np.cumsum(f) / RATE
    if ring:
        turns = turns * round(turns[-1]) / turns[-1]
    return sum(a * np.sin(TAU * (round(m * round(turns[-1])) / round(turns[-1]) if ring else m) * turns + 1.7 * i) for i, (m, a) in enumerate(parts.items()))


def outdoors(x, r, wet=0.12, ring=False):
    """The open air: the ground under it, a wall somewhere, a breath of a tail."""
    n = int(RATE * 0.22)
    t = np.arange(n) / RATE
    h = np.zeros(n)
    h[0] = 1
    for ms, g in ((2.7, -0.32), (4.9, 0.17), (11.3, 0.13), (19.7, 0.09), (31.1, 0.06)):
        h[int(RATE * ms * r.uniform(0.95, 1.05) / 1000)] += g * wet / 0.12
    h += wet * 0.10 * r.standard_normal(n) * np.exp(-t / 0.055) * np.minimum(1, t / 0.006)
    size = len(x) if ring else len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(np.pad(h, (0, max(0, size - n)))[:size], size), size)
    return y if ring else y[:len(x)]


def warm(x, k=1.4):
    """A little pressed together, as a microphone near a loud thing does."""
    m = np.abs(x).max() or 1
    return np.tanh(k * x / m) / np.tanh(k)


def fade(x, ms=8):
    n = int(RATE * ms / 1000)
    x = np.array(x)
    x[-n:] *= np.linspace(1, 0, n)
    return x


def source(seed):
    return np.random.Generator(np.random.PCG64(seed))


def takes(name, fn, seed, n, peak):
    """n takes of a sound for make_sounds.py: name1, name2 ... (sfx.lua plays them in turn: takes = n)."""
    return {f'{name}{k + 1}': ((lambda s=seed + 17 * k: fn(s)), peak, RATE) for k in range(n)}
