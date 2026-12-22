"""The trailer's music, played by this script: a plucked guitar, a bass, brushes and a pad, 96 BPM, so a bar is 2.5 s and
the cuts (cut.py) fall on the bars. Nothing is sampled, so nobody's licence is needed.
    .venv/Scripts/python.exe tools/trailer/music.py [out.wav]"""
import pathlib
import sys
import wave

import numpy as np

SR = 48000
BPM = 96
BEAT = 60 / BPM
BAR = 4 * BEAT
BARS = 30                   # the trailer's length: 75 s
RNG = np.random.default_rng(7)

N = int((BARS * BAR + 3) * SR)
dry = np.zeros((N, 2))
wet = np.zeros((N, 2))      # (what goes to the reverb)

NOTE = {n: i for i, n in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'])}


def hz(name):
    return 440 * 2 ** ((NOTE[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


def put(t, sig, gain, pan=0.0, send=0.25):
    """A sound at t s, panned -1..1, some of it to the reverb."""
    i = int(t * SR)
    sig = sig[:max(0, N - i)]
    lr = np.stack([sig * np.cos((pan + 1) * np.pi / 4), sig * np.sin((pan + 1) * np.pi / 4)], 1) * gain
    dry[i:i + len(sig)] += lr
    wet[i:i + len(sig)] += lr * send


def lowpass(x, fc):
    """One pole, applied in blocks of the spectrum (fast)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / (1 + 1j * f / fc), len(x))


def highpass(x, fc):
    return x - lowpass(x, fc)


_plucks = {}


def pluck(name, dur=2.6, bright=0.5):
    """A string (Karplus-Strong): a burst of noise going round a loop that dulls it."""
    key = (name, dur, bright)
    if key in _plucks:
        return _plucks[key]
    f = hz(name)
    period = SR / f
    n = int(period - 0.5)
    frac = period - 0.5 - n
    buf = RNG.uniform(-1, 1, n)
    for _ in range(int(1 + 3 * (1 - bright))):                      # (a softer finger)
        buf = 0.5 * (buf + np.roll(buf, 1))
    pick = max(1, int(n * 0.18))
    buf = buf - np.roll(buf, pick)                                  # (plucked near the bridge)
    total = int(dur * SR)
    out = np.empty(total + n + 2)
    out[:n] = buf
    out[n:n + 2] = 0
    loss = 0.5 ** (1 / (f * (0.9 + 160 / f)))
    # a block of one period at a time, each from the one before: the loop's average and its tuning in one filter
    a, b = (1 - frac) * 0.5, 0.5
    c = frac * 0.5
    i = n
    while i < total:
        m = min(n - 2, total - i)
        s = out[i - n:i - n + m]
        s1 = out[i - n - 1:i - n - 1 + m] if i - n >= 1 else np.concatenate([[0], out[0:m - 1]])
        s2 = out[i - n - 2:i - n - 2 + m] if i - n >= 2 else np.concatenate([[0, 0], out[0:m - 2]])
        out[i:i + m] = loss * (a * s + b * s1 + c * s2)
        i += m
    sig = out[:total]
    t = np.arange(total) / SR
    sig = sig * np.minimum(1, t / 0.002) * np.minimum(1, (dur - t) / 0.12)
    body = lowpass(sig, 2600 + 3000 * bright) + 0.35 * (lowpass(sig, 260) - lowpass(sig, 90))
    sig = body / (np.abs(body).max() + 1e-9)
    _plucks[key] = sig
    return sig


def bass(name, dur):
    t = np.arange(int(dur * SR)) / SR
    f = hz(name)
    s = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) * np.exp(-t * 5) + 0.1 * np.sin(6 * np.pi * f * t) * np.exp(-t * 9)
    return s * np.minimum(1, t / 0.006) * np.exp(-t * 1.1) * np.minimum(1, (dur - t) / 0.05)


def kick():
    t = np.arange(int(0.34 * SR)) / SR
    f = 46 + 90 * np.exp(-t * 38)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11) + 0.12 * RNG.normal(size=len(t)) * np.exp(-t * 300)


def brush(dur=0.2, hp=1800, decay=20):
    t = np.arange(int(dur * SR)) / SR
    return highpass(RNG.normal(size=len(t)), hp) * np.minimum(1, t / 0.004) * np.exp(-t * decay) * 0.4


def shaker():
    t = np.arange(int(0.09 * SR)) / SR
    return highpass(RNG.normal(size=len(t)), 6000) * np.minimum(1, t / 0.018) * np.exp(-t * 48) * 0.4


def pad(names, dur):
    t = np.arange(int(dur * SR)) / SR
    s = np.zeros(len(t))
    for n in names:
        for det in (-0.12, 0.0, 0.11):
            f = hz(n) * 2 ** (det / 12)
            ph = RNG.uniform(0, 6.28)
            for h, a in ((1, 1), (2, 0.4), (3, 0.16), (4, 0.06)):
                s += a * np.sin(2 * np.pi * f * h * t + ph * h)
    s *= np.minimum(1, t / 1.1) * np.minimum(1, (dur - t) / 1.1)
    return lowpass(s, 1300) / (3 * len(names))


def bell(name, dur=2.2):
    t = np.arange(int(dur * SR)) / SR
    f = hz(name)
    return (np.sin(2 * np.pi * f * t) * np.exp(-t * 2.6) + 0.3 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 6)) * np.minimum(1, t / 0.004)


# the chords: the notes the guitar picks (low to high), the bass, the pad's
D = (['D3', 'A3', 'D4', 'F#4', 'A4'], 'D2', ['D4', 'F#4', 'A4'])
A_C = (['C#3', 'A3', 'C#4', 'E4', 'A4'], 'C#2', ['C#4', 'E4', 'A4'])
Bm = (['B2', 'F#3', 'B3', 'D4', 'F#4'], 'B1', ['D4', 'F#4', 'B4'])
G = (['G2', 'D3', 'B3', 'D4', 'G4'], 'G1', ['D4', 'G4', 'B4'])
Em = (['E3', 'B3', 'E4', 'G4', 'B4'], 'E2', ['E4', 'G4', 'B4'])
A = (['A2', 'E3', 'A3', 'C#4', 'E4'], 'A1', ['C#4', 'E4', 'A4'])
VERSE = [D, A_C, Bm, G]
LIFT = [G, A, Bm, G]
NIGHT = [Bm, G, D, A]
SONG = VERSE + VERSE + LIFT + VERSE + VERSE + NIGHT + LIFT + [G, D]
assert len(SONG) == BARS, len(SONG)

PICK = [0, 2, 3, 2, 4, 2, 3, 1]                     # eighths: which string
PICK2 = [0, 2, 4, 3, 1, 3, 4, 2]
LEAD = {                                            # bar: (beat, note, length in beats)
    8: [(0, 'B4', 1.5), (1.5, 'A4', .5), (2, 'G4', 1), (3, 'A4', 1)],
    9: [(0, 'C#5', 1.5), (1.5, 'B4', .5), (2, 'A4', 2)],
    10: [(0, 'D5', 1.5), (1.5, 'C#5', .5), (2, 'B4', 1), (3, 'F#4', 1)],
    11: [(0, 'G4', 1), (1, 'A4', 1), (2, 'B4', 2)],
    12: [(0, 'A4', 1), (1, 'D5', 1), (2, 'F#5', 1.5), (3.5, 'E5', .5)],
    13: [(0, 'E5', 1.5), (1.5, 'C#5', .5), (2, 'A4', 2)],
    14: [(0, 'D5', 1), (1, 'F#5', 1), (2, 'E5', 1), (3, 'D5', 1)],
    15: [(0, 'B4', 1.5), (1.5, 'D5', .5), (2, 'B4', 2)],
    16: [(0, 'A4', 1), (1, 'D5', 1), (2, 'F#5', 1), (3, 'A5', 1)],
    17: [(0, 'E5', 2), (2, 'C#5', 1), (3, 'E5', 1)],
    18: [(0, 'D5', 1), (1, 'F#5', 1), (2, 'B5', 1.5), (3.5, 'A5', .5)],
    19: [(0, 'G5', 1.5), (1.5, 'F#5', .5), (2, 'D5', 2)],
    24: [(0, 'B4', 1), (1, 'D5', 1), (2, 'G5', 1.5), (3.5, 'F#5', .5)],
    25: [(0, 'E5', 1.5), (1.5, 'C#5', .5), (2, 'E5', 2)],
    26: [(0, 'F#5', 1.5), (1.5, 'D5', .5), (2, 'F#5', 1), (3, 'A5', 1)],
    27: [(0, 'B5', 2), (2, 'A5', 1), (3, 'F#5', 1)],
    28: [(0, 'G5', 1.5), (1.5, 'F#5', .5), (2, 'E5', 2)],
}


def main(out):
    for bar, (strings, root, notes) in enumerate(SONG):
        t0 = bar * BAR
        night = 20 <= bar < 24
        last = bar == BARS - 1
        full = 8 <= bar < 20 or 24 <= bar < 28
        # the guitar: picked in eighths, a little late or early, the first of the bar the loudest
        if last:
            for i, s in enumerate(strings):
                put(t0 + i * 0.05, pluck(s, 5.0, 0.6), 0.2, -0.2 + 0.1 * i, 0.5)
        else:
            order = PICK2 if bar % 2 else PICK
            for i, k in enumerate(order):
                if night and i % 2:
                    continue
                late = RNG.normal(0, 0.004)
                gain = (0.2 if i == 0 else 0.13 + 0.03 * (i % 2 == 0)) * (0.8 if night else 1)
                put(max(0, t0 + i * BEAT / 2 + late), pluck(strings[k], 2.6, 0.55), gain, -0.25, 0.3)
            if full:                                # (a second guitar, high, answering on the off-beats)
                for i in (1, 3, 6):
                    put(t0 + i * BEAT / 2 + 0.006, pluck(strings[4], 1.6, 0.8), 0.07, 0.5, 0.35)
        # the bass: from the second round
        if bar >= 4 and not night and not last:
            put(t0, bass(root, BEAT * 1.4), 0.24, 0, 0.02)
            put(t0 + 1.5 * BEAT, bass(root, BEAT * 0.45), 0.17, 0, 0.02)
            put(t0 + 2 * BEAT, bass(root, BEAT * 1.6), 0.22, 0, 0.02)
        elif night or last:
            put(t0, bass(root, BAR), 0.2, 0, 0.05)
        # the pad: the opening, the lifts and the night
        if bar < 4 or bar >= 8:
            put(t0 - (0.3 if bar else 0), pad(notes, BAR + 0.9), 0.05 if not night else 0.085, 0, 0.6)
        # the drums: a kick, brushes on 2 and 4, a shaker
        if 4 <= bar < 20 or 24 <= bar < 28:
            for b in (0, 2):
                put(t0 + b * BEAT, kick(), 0.42 if full else 0.3, 0, 0.02)
            if full:
                put(t0 + 2.5 * BEAT, kick(), 0.24, 0, 0.02)
                for b in (1, 3):
                    put(t0 + b * BEAT, brush(), 0.3, 0.1, 0.25)
            for i in range(8 if full else 4):
                step = BEAT / 2 if full else BEAT
                put(t0 + i * step + RNG.normal(0, 0.003), shaker(), 0.16 if i % 2 else 0.1, 0.4, 0.1)
        if bar in (7, 23, 27):                      # (a brushed roll into the next part)
            for i in range(8):
                put(t0 + (2 + i / 4) * BEAT, brush(0.12, 1500, 30), 0.05 + 0.025 * i, 0.1, 0.25)
        for beat, note, length in LEAD.get(bar, []):
            put(t0 + beat * BEAT, bell(note, 0.6 + length * BEAT), 0.085, 0.2, 0.55)
        if night:                                   # (a few high notes over the water)
            for beat, note in ((0.5, 'F#5'), (2.5, notes[-1][:-1] + '5')):
                put(t0 + beat * BEAT, bell(note, 2.6), 0.05, 0.35, 0.9)
    # the room: noise dying away, a different one each side
    t = np.arange(int(2.2 * SR)) / SR
    mix = dry.copy()
    for ch in range(2):
        ir = lowpass(RNG.normal(size=len(t)), 4200) * np.exp(-t * 3.1) * np.minimum(1, t / 0.012)
        ir /= np.sqrt((ir ** 2).sum())
        n = N + len(ir)
        mix[:, ch] += 0.55 * np.fft.irfft(np.fft.rfft(wet[:, ch], n) * np.fft.rfft(ir, n), n)[:N]
    mix = np.stack([highpass(mix[:, 0], 28), highpass(mix[:, 1], 28)], 1)
    mix = np.tanh(mix / np.percentile(np.abs(mix), 99.9) * 0.85) * 0.9
    k = int(2.5 * SR)
    mix[-k:] *= np.linspace(1, 0, k)[:, None] ** 1.5
    with wave.open(str(out), 'wb') as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((mix * 32767).astype('<i2').tobytes())
    rms = np.sqrt((mix ** 2).reshape(BARS and -1, 2).mean())
    print(f'{out}: {N / SR:.1f} s, rms {20 * np.log10(rms):.1f} dB')
    for a in range(0, BARS, 4):
        seg = mix[int(a * BAR * SR):int((a + 4) * BAR * SR)]
        print(f'  bars {a + 1}-{a + 4}: {20 * np.log10(np.sqrt((seg ** 2).mean()) + 1e-9):.1f} dB')


if __name__ == '__main__':
    path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).parent / 'out' / 'music.wav'
    path.parent.mkdir(parents=True, exist_ok=True)
    main(path)
