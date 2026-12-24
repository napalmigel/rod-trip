"""The car radio's stations (beamngFishing/trip/radio.lua), gathered by make_sounds.py: a guitar by itself, a small dance band that plays
for nobody, an announcer too far off to be understood, and the knob between them. Each station is a loop of about a minute whose
end runs into its beginning. All of it is played by this file: no samples, no tune of anybody else's.
    <python with numpy> tools/trip_sounds_career.py DIR     the stations alone, as .wav, to listen to"""
import math

import numpy as np

from make_sounds import RATE

TAU = 2 * math.pi
NOTE = {n: i for i, n in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'])}


def hz(name):
    return 440 * 2 ** ((NOTE[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


def band(x, lo=None, hi=None, order=2):
    """The part of x between lo and hi Hz."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    g = np.ones(len(f))
    if hi:
        g = g / np.sqrt(1 + (f / hi) ** (2 * order))
    if lo:
        g = g / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


class Tape:
    """A loop of so many seconds: what sounds over its end sounds at its beginning."""
    def __init__(self, seconds, seed):
        self.n = int(round(seconds * RATE))
        self.dry, self.wet = np.zeros(self.n), np.zeros(self.n)
        self.rng = np.random.default_rng(seed)

    def put(self, t, sig, gain, send=0.2):
        at = (int(t * RATE) + np.arange(len(sig))) % self.n
        np.add.at(self.dry, at, sig * gain)
        np.add.at(self.wet, at, sig * gain * send)

    def noise(self, n):
        return self.rng.normal(size=n)

    def room(self, seconds, lo=200, hi=3200):
        """What was sent to the room, with the room round it."""
        t = np.arange(self.n) / RATE
        tail = self.noise(self.n) * np.exp(-t * 6.9 / seconds) * (t > 0.012)
        tail = band(tail, lo, hi)
        tail /= np.sqrt((tail ** 2).sum()) + 1e-9
        return np.fft.irfft(np.fft.rfft(self.wet) * np.fft.rfft(tail), self.n)

    def air(self, x, lo, hi, drive=1.4, hiss=0.012, wow=0.0011):
        """Through a transmitter and a small speaker: its band, its bite, a tape that isn't quite even, a little hiss."""
        x = band(x, lo, hi, 3)
        x = x / (np.sqrt((x ** 2).mean()) + 1e-9) * 0.16
        x = np.tanh(x * drive) / drive
        t = np.arange(self.n) / self.n
        shift = wow * RATE * (np.sin(TAU * 17 * t) + 0.4 * np.sin(TAU * 41 * t + 1)) * 0.35
        x = np.interp((np.arange(self.n) + shift) % self.n, np.arange(self.n + 1), np.append(x, x[0]))
        h = band(self.noise(self.n), 300, hi)
        return x + h / (np.abs(h).max() + 1e-9) * hiss


# ----------------------------------------------------------------------------------------------------------------------
# the instruments

def string(rng, f, dur, bright=0.5, bend=0.0, shake=0.0):
    """A plucked string: a burst of noise going round a loop that dulls it. bend: it's reached from so many semitones below (a slide); shake: a slow
    vibrato, in semitones."""
    period = RATE / f
    n = int(period - 0.5)
    frac = period - 0.5 - n
    buf = rng.uniform(-1, 1, n)
    for _ in range(int(1 + 4 * (1 - bright))):               # (a softer finger)
        buf = 0.5 * (buf + np.roll(buf, 1))
    buf = buf - np.roll(buf, max(1, int(n * 0.21)))          # (where it's plucked)
    total = int((dur + 0.1) * RATE)
    out = np.zeros(total + n + 2)
    out[:n] = buf
    loss = 0.5 ** (1 / (f * (0.8 + 190 / f)))
    a, b, c = (1 - frac) * 0.5, 0.5, frac * 0.5
    i = n
    while i < total:
        m = min(max(1, n - 2), total - i)
        k = np.arange(i - n, i - n + m)
        out[i:i + m] = loss * (a * out[k] + b * np.where(k >= 1, out[k - 1], 0) + c * np.where(k >= 2, out[k - 2], 0))
        i += m
    t = np.arange(int(dur * RATE)) / RATE
    if bend or shake:
        semis = -bend * np.exp(-t * 22) + shake * np.sin(TAU * 5.1 * t) * np.minimum(1, t / 0.5)
        at = np.cumsum(2 ** (semis / 12)) - 1
        sig = np.interp(at, np.arange(total), out[:total])
    else:
        sig = out[:len(t)]
    sig = sig * np.minimum(1, t / 0.0025) * np.minimum(1, (dur - t) / 0.12)
    body = band(sig, None, 1900 + 2600 * bright, 1) + 0.5 * band(sig, 85, 240, 1)
    return body / (np.abs(body).max() + 1e-9)


def upright(f, dur):
    """A double bass, pizzicato."""
    t = np.arange(int(dur * RATE)) / RATE
    g = f * (1 + 0.012 * np.exp(-t * 30))
    ph = TAU * np.cumsum(g) / RATE
    s = np.sin(ph) + 0.55 * np.sin(2 * ph) * np.exp(-t * 4) + 0.28 * np.sin(3 * ph) * np.exp(-t * 7) + 0.12 * np.sin(5 * ph) * np.exp(-t * 14)
    return s * np.minimum(1, t / 0.007) * np.exp(-t * 2.2) * np.minimum(1, (dur - t) / 0.06)


def reed(rng, f, dur, last=False):
    """Something like a clarinet, a little tired: odd partials, breath, a vibrato that comes late."""
    t = np.arange(int(dur * RATE)) / RATE
    semis = 0.16 * np.sin(TAU * 5.3 * t) * np.clip((t - 0.22) / 0.3, 0, 1) - 0.5 * np.exp(-t * 28)
    ph = TAU * np.cumsum(f * 2 ** (semis / 12)) / RATE
    swell = 0.75 + 0.25 * np.sin(np.pi * np.clip(t / dur, 0, 1))
    s = np.zeros(len(t))
    for h, a in ((1, 1), (2, 0.10), (3, 0.42), (4, 0.06), (5, 0.20), (7, 0.09), (9, 0.04)):
        if f * h < RATE * 0.45:
            s += a * np.sin(ph * h + h) * swell ** (0.5 * h)
    breath = band(rng.normal(size=len(t)), 900, 3800) * 0.035
    end = 0.35 if last else 0.05
    return (s * 0.55 + breath) * np.minimum(1, t / 0.035) * np.clip((dur - t) / end, 0, 1)


def vibes(f, dur=1.6):
    """A vibraphone's bar, its motor slow."""
    t = np.arange(int(dur * RATE)) / RATE
    s = np.sin(TAU * f * t) * np.exp(-t * 2.4) + 0.22 * np.sin(TAU * f * 3.98 * t) * np.exp(-t * 9)
    return s * (1 + 0.25 * np.sin(TAU * 4.2 * t)) * np.minimum(1, t / 0.003) * np.minimum(1, (dur - t) / 0.1)


def brush(rng, dur, sweep):
    """A brush on a snare: a tap, or a sweep round the skin."""
    t = np.arange(int(dur * RATE)) / RATE
    n = band(rng.normal(size=len(t)), 1500, 7000)
    e = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.5 * 0.5 if sweep else np.exp(-t * 26) * np.minimum(1, t / 0.002)
    return n / (np.abs(n).max() + 1e-9) * e


# ----------------------------------------------------------------------------------------------------------------------
# a guitar by itself, 66 beats a minute, sixteen bars in E minor

CHORDS = {'Em': ['E2', 'B2', 'E3', 'G3', 'B3', 'E4'], 'G': ['G2', 'D3', 'G3', 'B3', 'D4', 'G4'], 'D': ['D3', 'A3', 'D4', 'F#4'], 'C': ['C3', 'G3', 'C4', 'E4'],
          'Am': ['A2', 'E3', 'A3', 'C4', 'E4'], 'B7': ['B2', 'F#3', 'A3', 'D#4', 'F#4']}
GUITAR = ['Em', 'Em', 'G', 'D', 'Em', 'Em', 'C', 'D', 'Am', 'Am', 'Em', 'Em', 'C', 'B7', 'Em', 'Em']
# the tune: bar -> (beat, note, beats it rings, slid into from so many semitones below)
TUNE = {0: [(1, 'E4', 1, 0), (2, 'G4', .5, 0), (2.5, 'A4', 1.5, 2)], 1: [(0, 'B4', 2.5, 0), (3, 'A4', .5, 0), (3.5, 'G4', .5, 0)],
        2: [(0, 'D4', 1.5, 0), (2, 'G4', 2, 1)], 3: [(0, 'F#4', 1, 0), (1, 'E4', .5, 0), (1.5, 'D4', 2.5, 0)],
        4: [(1, 'E4', 1, 0), (2, 'G4', .5, 0), (2.5, 'A4', 1.5, 2)], 5: [(0, 'B4', 1, 0), (1, 'D5', 2, 2), (3.5, 'B4', .5, 0)],
        6: [(0, 'C5', 1.5, 1), (2, 'G4', 2, 0)], 7: [(0, 'A4', 1, 0), (1, 'F#4', 3, 0)],
        8: [(0.5, 'A4', .5, 0), (1, 'C5', 1, 0), (2, 'E5', 2, 2)], 9: [(0, 'D5', 1, 0), (1, 'C5', 1, 0), (2, 'A4', 2, 0)],
        10: [(0.5, 'B4', .5, 0), (1, 'G4', 1, 0), (2, 'E4', 2, 0)], 11: [(2, 'G4', 1, 0), (3, 'A4', 1, 2)],
        12: [(0, 'G4', 1.5, 1), (1.5, 'E4', .5, 0), (2, 'C4', 2, 0)], 13: [(0, 'D#4', 1, 0), (1, 'F#4', 1, 0), (2, 'A4', 2, 0)],
        14: [(0, 'G4', 1, 1), (1, 'F#4', .5, 0), (1.5, 'E4', 2.5, 0)]}


def guitar():
    beat = 60 / 66
    tape = Tape(len(GUITAR) * 4 * beat, 88)
    r = tape.rng
    for bar, name in enumerate(GUITAR):
        c, t0 = CHORDS[name], bar * 4 * beat
        calm = bar in (7, 11, 15)
        # the thumb: the low string on one, the next one on three; the fingers between, softly, never quite in time
        for b, k, g in ((0, 0, 0.40), (2, 1, 0.30)):
            tape.put(t0 + b * beat + r.normal(0.012, 0.006), string(r, hz(c[k]), 3.0, 0.30), g * r.uniform(0.9, 1.05), 0.25)
        for b, k in ((0.5, 2), (1, 3), (1.5, 2), (2.5, 3), (3, 2), (3.5, 3)):
            if calm and b > 1 or r.random() < 0.12:
                continue
            swing = 0.05 * beat if b % 1 else 0
            tape.put(t0 + b * beat + swing + r.normal(0.01, 0.008), string(r, hz(c[min(k, len(c) - 1)]), 1.9, 0.34), 0.13 * r.uniform(0.7, 1.1), 0.3)
        for b, note, ring, slide in TUNE.get(bar, []):
            tape.put(t0 + b * beat + r.normal(0.016, 0.01), string(r, hz(note), min(3.2, ring * beat + 0.7), 0.62, slide, 0.10 if ring >= 1.5 else 0), 0.36 * r.uniform(0.86, 1.06), 0.35)
    # (the last bar: the chord rolled, and left alone)
    for i, n in enumerate(CHORDS['Em']):
        tape.put((len(GUITAR) - 1) * 4 * beat + i * 0.045, string(r, hz(n), 3.6, 0.42), 0.2, 0.45)
    return tape.air(tape.dry + 0.9 * tape.room(1.1), 150, 4600)


# ----------------------------------------------------------------------------------------------------------------------
# the dance band: 118 beats a minute, thirty-two bars, swung

BAND_A = [('C', 'C6'), ('A', 'A7'), ('D', 'Dm7'), ('G', 'G7'), ('C', 'C6'), ('A', 'A7'), ('D', 'Dm7'), ('C', 'C6')]
BAND_B = [('F', 'F6'), ('F', 'Fm6'), ('C', 'C6'), ('C', 'C6'), ('D', 'D7'), ('D', 'D7'), ('G', 'G7'), ('G', 'G7')]
VOICES = {'C6': ['E4', 'G4', 'A4'], 'A7': ['C#4', 'G4', 'A4'], 'Dm7': ['F4', 'A4', 'C5'], 'G7': ['F4', 'G4', 'B4'], 'F6': ['A4', 'C5', 'D5'], 'Fm6': ['G#4', 'C5', 'D5'], 'D7': ['F#4', 'A4', 'C5']}
WALK = {'C6': ['C2', 'E2', 'G2', 'A2'], 'A7': ['A1', 'C#2', 'E2', 'G2'], 'Dm7': ['D2', 'F2', 'A2', 'C3'], 'G7': ['G1', 'B1', 'D2', 'F2'], 'F6': ['F2', 'A2', 'C3', 'D3'], 'Fm6': ['F2', 'G#2', 'C3', 'D3'],
        'D7': ['D2', 'F#2', 'A2', 'C3']}
LEAD_A = [[(0, 'E4', 1.5), (1.5, 'G4', .5), (2, 'A4', 1), (3, 'G4', 1)], [(0, 'E4', 1), (1, 'G4', 1), (2, 'C#5', 1.5), (3.5, 'A4', .5)], [(0, 'D5', 2), (2, 'A4', 1), (3, 'F4', 1)],
          [(0, 'F4', 1.5), (1.5, 'E4', .5), (2, 'D4', 2)], [(0, 'E4', 1.5), (1.5, 'G4', .5), (2, 'A4', 1), (3, 'G4', 1)], [(0, 'A4', 1), (1, 'C#5', 1), (2, 'E5', 1.5), (3.5, 'C#5', .5)],
          [(0, 'D5', 1), (1, 'C5', 1), (2, 'B4', 1), (3, 'G4', 1)], [(0, 'C5', 3)]]
LEAD_B = [[(0, 'A4', 3), (3, 'C5', 1)], [(0, 'G#4', 3), (3, 'C5', 1)], [(0, 'G4', 2), (2, 'E5', 2)], [(0, 'D5', 1), (1, 'C5', 1), (2, 'A4', 2)], [(0, 'F#4', 1.5), (1.5, 'A4', .5), (2, 'C5', 2)],
          [(0, 'E5', 1), (1, 'D5', 1), (2, 'A4', 2)], [(0, 'B4', 1.5), (1.5, 'D5', .5), (2, 'F5', 1), (3, 'E5', 1)], [(0, 'D5', 3)]]


def dance():
    beat = 60 / 118
    song = BAND_A + BAND_A + BAND_B + BAND_A
    tune = LEAD_A + [None] * 8 + LEAD_B + LEAD_A              # (the second round is the vibraphone's)
    tape = Tape(len(song) * 4 * beat, 95)
    r = tape.rng

    def when(b):                                              # (the off-beats come late: swung)
        return b + (0.16 if abs(b % 1 - 0.5) < 0.01 else 0)
    for bar, (_, chord) in enumerate(song):
        t0, solo = bar * 4 * beat, 8 <= bar < 16
        steps = WALK[chord] if bar % 2 == 0 else [WALK[chord][0], WALK[chord][2], WALK[chord][1], WALK[chord][3]]
        for i, n in enumerate(steps):
            tape.put(t0 + i * beat + r.normal(0, 0.006), upright(hz(n), beat * 1.05), 0.34 * r.uniform(0.9, 1.05), 0.08)
        # the brushes: round the skin all the time, a tap on two and four, the skip before them
        for b in range(4):
            tape.put(t0 + b * beat, brush(r, beat * 0.95, True), 0.05, 0.1)
        for b, g in ((1, 0.12), (3, 0.13), (1.5, 0.045), (3.5, 0.05)):
            tape.put(t0 + when(b) * beat + r.normal(0, 0.005), brush(r, 0.16, False), g, 0.2)
        # the vibraphone: chords off the beat; in its own round broken up into a tune
        notes = VOICES[chord]
        if solo:
            line = [notes[0], notes[1], notes[2], notes[1], notes[2]] if bar % 2 == 0 else [notes[2], notes[1], notes[0], notes[2], notes[1]]
            for b, n in zip((0, 1, 1.5, 2.5, 3), line):
                if r.random() > 0.1:
                    tape.put(t0 + when(b) * beat + r.normal(0, 0.008), vibes(hz(n) * 2, 1.5), 0.15 * r.uniform(0.8, 1.1), 0.35)
        else:
            for b in ((0.5, 2) if bar % 2 == 0 else (1, 2.5)):
                for n in notes:
                    tape.put(t0 + when(b) * beat + r.normal(0, 0.005), vibes(hz(n), 1.1), 0.05, 0.35)
        for b, n, ring in (tune[bar] or []):
            tape.put(t0 + when(b) * beat + r.normal(0.012, 0.008), reed(r, hz(n), ring * beat * 0.97, ring >= 2), 0.17 * r.uniform(0.9, 1.05), 0.4)
    return tape.air(tape.dry + 1.0 * tape.room(1.5, 250, 2800), 210, 3900, 1.7, 0.016, 0.0016)


# ----------------------------------------------------------------------------------------------------------------------
# the announcer: a voice too far off for words, with the pips before it

VOWELS = [(730, 1090, 2440), (530, 1840, 2480), (270, 2290, 3010), (570, 840, 2410), (300, 870, 2240), (640, 1190, 2390), (490, 1350, 1690)]


def speech(r, seconds):
    """Somebody (something) reading aloud: syllables with an accent now and then, a breath between the sentences. No words in it."""
    n = int(seconds * RATE)
    f0, amp, puff = np.zeros(n), np.zeros(n), np.zeros(n)
    form = np.zeros((3, n))
    i, last = 0, VOWELS[5]
    while i < n:
        length = int(r.integers(6, 13))
        start = i
        for s in range(length):
            d = int(RATE * r.uniform(0.13, 0.23) * (1.5 if s == length - 1 else 1))
            if i + d >= n:
                i = n
                break
            u = np.arange(d) / d
            stress = 1.0 if r.random() < 0.3 else 0.0
            v = VOWELS[int(r.integers(len(VOWELS)))]
            f0[i:i + d] = (118 - 24 * (i - start) / (RATE * 2.4)) * (1 + 0.13 * stress * np.sin(np.pi * u))
            amp[i:i + d] = np.sin(np.pi * u) ** 0.55 * (0.7 + 0.3 * stress)
            for k in range(3):
                form[k, i:i + d] = last[k] + (v[k] - last[k]) * np.clip(u / 0.45, 0, 1)
            if r.random() < 0.6:                              # (a t, an s, a k)
                c = int(RATE * r.uniform(0.02, 0.07))
                puff[i:i + c] = r.uniform(0.25, 0.6) * np.hanning(c)
                amp[i:i + c] *= 0.2
            last = v
            i += d
        gap = int(RATE * r.uniform(0.45, 1.1))
        for k in range(3):
            form[k, i:min(n, i + gap)] = last[k]
        i += gap
    ph = np.cumsum(np.maximum(f0, 70)) / RATE
    src = (ph % 1 < 0.42) * np.sin(np.pi * np.clip((ph % 1) / 0.42, 0, 1)) ** 2          # (the throat's puffs)
    src = np.diff(src, prepend=0) * 6 * amp
    out = np.zeros(n)
    for k, (width, gain) in enumerate(((70, 1.0), (95, 0.55), (140, 0.28))):              # (a resonance each, as the mouth moves)
        rr = math.exp(-math.pi * width / RATE)
        c1 = 2 * rr * np.cos(TAU * np.maximum(form[k], 150) / RATE)
        c2, y1, y2 = -rr * rr, 0.0, 0.0
        y = [0.0] * n
        for j, (x, a) in enumerate(zip(src.tolist(), c1.tolist())):
            y0 = x + a * y1 + c2 * y2
            y[j] = y0
            y2, y1 = y1, y0
        y = np.array(y)
        out += gain * y / (np.abs(y).max() + 1e-9)
    hiss = band(r.normal(size=n), 2200, 6500)
    return out * 0.8 + hiss / (np.abs(hiss).max() + 1e-9) * puff * 0.5


def announcer():
    tape = Tape(62, 104)
    r = tape.rng
    for i in range(6):                                        # the pips
        d = 0.5 if i == 5 else 0.1
        t = np.arange(int(d * RATE)) / RATE
        tape.put(0.6 + i, np.sin(TAU * 1000 * t) * np.minimum(1, np.minimum(t, d - t) / 0.004), 0.16, 0.15)
    for at, d in ((7.6, 17), (27.5, 13), (43.5, 15.5)):
        tape.put(at, speech(r, d), 0.42, 0.35)
    # (under it, very low, another station that never goes away: two chords that breathe)
    for k in range(4):
        for f in ((196, 246.9, 293.7), (174.6, 220, 261.6))[k % 2]:
            d = 17.0
            t = np.arange(int(d * RATE)) / RATE
            tape.put(k * 15.5, np.sin(TAU * f * t + 0.5 * np.sin(TAU * 0.21 * t)) * np.sin(np.pi * t / d) ** 2, 0.022, 0.5)
    return tape.air(tape.dry + 0.8 * tape.room(0.7, 300, 2400), 330, 2900, 2.0, 0.03, 0.0009)


def tune():
    """The knob, from one station to the next: whistles that slide by, scraps of what's between."""
    r = np.random.default_rng(3)
    d = 0.62
    t = np.arange(int(d * RATE)) / RATE
    n = band(r.normal(size=len(t)), 500, 5200)
    n = n / np.abs(n).max() * (0.35 + 0.3 * np.abs(np.sin(TAU * 3.7 * t)))
    whistle = sum(np.sin(TAU * np.cumsum(np.abs(f0 + k * (t - at) * 9000)) / RATE) * np.exp(-((t - at) / 0.07) ** 2) for f0, k, at in ((200, 1, 0.16), (300, -1, 0.40)))
    return (n + 0.45 * whistle) * np.minimum(1, t / 0.01) * np.minimum(1, (d - t) / 0.08)


SOUNDS = {'radio_guitar': (guitar, 0.8), 'radio_dance': (dance, 0.8), 'radio_voice': (announcer, 0.8), 'radio_tune': (tune, 0.5)}

if __name__ == '__main__':
    import pathlib
    import sys
    import make_sounds
    make_sounds.OUT = pathlib.Path(sys.argv[1])
    make_sounds.OUT.mkdir(parents=True, exist_ok=True)
    for name, (fn, peak) in SOUNDS.items():
        make_sounds.write(name, fn(), peak)
