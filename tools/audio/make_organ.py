"""The organ of the carousel: a waltz of its own for this valley, 32 bars, played by ranks of pipes,
a glockenspiel and three drums like a book organ would. Loops without a seam."""
import re

import numpy as np

from synth import *

TEMPO = 174.0
BARS = 32
EIGHTH = 30.0 / TEMPO
LENGTH = BARS * 6 * EIGHTH

# One bar per entry: notes with their length in eighths, "-" is a rest.
MELODY = """
D5:2 C#5:1 D5:1 B4:2 | G4:2 A4:1 B4:1 D5:2 | C5:3 B4:1 A4:2 | F#4:2 A4:2 C5:2 | E5:2 D#5:1 E5:1 C5:2 | A4:2 B4:1 C5:1 E5:2 | D5:3 E5:1 D5:1 C5:1 | B4:3 D5:.75 G5:.75 B5:.75 D6:.75
D5:2 C#5:1 D5:1 B4:2 | G4:2 A4:1 B4:1 D5:2 | F5:3 E5:1 D5:2 | E5:2 G5:2 E5:2 | Eb5:2 G5:2 Eb5:2 | D5:2 B4:2 G4:2 | A4:1 B4:1 C5:1 D5:1 E5:1 F#5:1 | G5:3 G5:1 F#5:1 F5:1
E5:1 F#5:1 G5:2 B5:2 | A5:2 G5:2 E5:2 | D#5:1 E5:1 F#5:2 A5:2 | G5:1 F#5:1 D#5:2 B4:2 | C#5:1 D5:1 E5:2 G5:2 | F#5:1 E5:1 C#5:2 A4:2 | D5:2 F#5:2 A5:2 | C6:3 B5:1 A5:1 F#5:1
G5:2 F#5:1 G5:1 D5:2 | B4:2 C5:1 D5:1 G5:2 | F5:3 E5:1 D5:1 F5:1 | E5:2 C5:2 G5:2 | Eb5:2 C5:2 G5:2 | D5:2 B5:2 G5:2 | F#5:1 E5:1 D5:1 C5:1 A4:1 F#4:1 | G4:2 D5:1 G5:1 -:2
"""
CHORDS = "G G D7 D7 D7 D7 G G  G G G7 C Cm G D7 G  Em Em B7 B7 A7 A7 D D7  G G G7 C Cm G D7 G"
VOICES = {"G": "G3 B3 D4", "D7": "F#3 A3 C4 D4", "G7": "F3 B3 D4", "C": "G3 C4 E4", "Cm": "G3 C4 Eb4", "Em": "G3 B3 E4", "B7": "F#3 A3 B3 D#4", "A7": "G3 A3 C#4 E4", "D": "F#3 A3 D4"}
BASS = "G2 B2 A2 D2 F#2 D2 G2 G2  G2 D2 B2 C3 C3 D3 D2 G2  E2 B2 B2 F#2 A2 E2 D3 D2  G2 D2 B2 C3 Eb3 D3 D2 G2"
# Long notes that answer from the second half on.
ANSWER = "G3 B3 A3 F#3 G3 E3 F#3 A3  B4 G4 B4 C5 C5 B4 A4 B4"


def hertz(name):
    step, sharp, octave = re.match(r"([A-G])([#b]?)(\d)", name).groups()
    n = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[step] + {"#": 1, "b": -1, "": 0}[sharp] + 12 * int(octave)
    return 440.0 * 2 ** ((n - 57) / 12)


# Overtones of a rank, its tuning in cents, and how fast its pipes speak.
RANKS = {
    "flute": ([1, 0.16, 0.10, 0.03], 0.0, 0.020), "piccolo": ([1, 0.10, 0.04], 5.0, 0.012), "violin": ([1 / k ** 0.95 for k in range(1, 13)], -4.0, 0.034),
    "trumpet": ([(1 / k ** 0.75) * (1 + 1.4 * np.exp(-((k - 4) / 2.2) ** 2)) for k in range(1, 15)], 3.0, 0.028), "bourdon": ([1, 0.05, 0.42, 0.03, 0.16, 0.02, 0.06], 0.0, 0.030),
}


def speak(rank, freq, length, rng):
    """One pipe: a puff of air, then the tone, which trembles with the wind in the chest."""
    tones, cents, attack = RANKS[rank]
    n = seconds(length + 0.05)
    t = np.arange(n) / SR
    tremble = np.sin(2 * np.pi * (5.9 * t + rng.random()))
    f = freq * 2 ** ((cents + rng.normal() * 2.0 + 3.0 * tremble) / 1200)
    # The pipe starts a little flat and comes up.
    phase = 2 * np.pi * np.cumsum(f * (1 - 0.018 * np.exp(-t / 0.012))) / SR
    out = sum(a * np.sin(k * phase + rng.random() * 0.4) for k, a in enumerate(tones, 1) if k * freq < 11000)
    puff = bandpass(rng.normal(size=n), min(freq * 2.5, 6000), min(freq * 7, 15000)) * np.exp(-t / 0.016) * 0.55
    air = np.clip(t / attack, 0, 1) ** 1.3 * np.clip((length + 0.03 - t) / 0.035, 0, 1)
    return (out / np.sqrt(np.sum(np.square(tones))) * (1 + 0.10 * tremble) + puff) * air


def organ(seed=5):
    rng = np.random.default_rng(seed)
    n = seconds(LENGTH)
    out, drums = np.zeros(n), np.zeros(n)
    at = lambda eighths: seconds(eighths * EIGHTH + rng.uniform(0.0, 0.006))
    bars = [b.split() for b in re.split(r"[|\n]", MELODY.strip())]
    assert len(bars) == BARS
    chords, bass, answer = CHORDS.split(), BASS.split(), ANSWER.split()
    strike = lambda f: modes([(f, 0.30, 1), (f * 2.76, 0.12, 0.5), (f * 5.4, 0.05, 0.25)], 0.9, 9000, int(f))
    for b, bar in enumerate(bars):
        t = 6.0 * b
        for item in bar:
            name, long = item.split(":")
            if name != "-":
                f, l = hertz(name), float(long) * EIGHTH * 0.90
                add(out, speak("flute", f, l, rng), at(t), 0.50, True)
                add(out, speak("piccolo", 2 * f, l, rng), at(t), 0.24, True)
                add(out, speak("violin", f, l, rng), at(t), 0.30 if b < 16 else 0.18, True)
                if b >= 24:
                    add(out, strike(2 * f), at(t), 0.16, True)
            t += float(long)
        assert abs(t - 6.0 * (b + 1)) < 1e-6, (b, t)
        low = hertz(bass[b])
        add(out, speak("bourdon", low, EIGHTH * 1.7, rng), at(6 * b), 0.62, True)
        add(out, speak("bourdon", 2 * low, EIGHTH * 1.6, rng), at(6 * b), 0.40, True)
        for beat in (2, 4):
            for name in VOICES[chords[b]].split():
                add(out, speak("violin", hertz(name), EIGHTH * 0.95, rng), at(6 * b + beat), 0.15, True)
                add(out, speak("flute", hertz(name), EIGHTH * 0.95, rng), at(6 * b + beat), 0.13, True)
        if b >= 16:
            add(out, speak("trumpet", hertz(answer[b - 16]), EIGHTH * (5.2 if b < 31 else 1.8), rng), at(6 * b), 0.23, True)
        # Drums: the big one on one, the small one on two and three, a roll before each new part.
        m = seconds(0.35)
        s = np.arange(m) / SR
        thump = np.sin(2 * np.pi * np.cumsum(58 + 60 * np.exp(-s / 0.02)) / SR) * np.exp(-s / 0.085) + 0.4 * lowpass(rng.normal(size=m), 700) * np.exp(-s / 0.012)
        add(drums, thump, at(6 * b), 0.80, True)
        snap = lambda: (bandpass(rng.normal(size=m), 1400, 7500) * np.exp(-s / 0.045) + 0.5 * np.sin(2 * np.pi * 196 * s) * np.exp(-s / 0.03))
        for beat in (2, 4) if b % 8 != 7 else (2, 3, 3.5, 4, 4.5, 5, 5.5):
            add(drums, snap(), at(6 * b + beat), 0.17, True)
        if b % 8 == 0:
            c = seconds(1.3)
            add(drums, highpass(rng.normal(size=c), 4800) * np.exp(-np.arange(c) / SR / 0.32), at(6 * b), 0.13, True)
    x = out + drums
    # The wooden case and the open meadow round it: hardly any room.
    x = circular_filter(x, lambda f: 1 / (1 + (f / 9000) ** 2) / (1 + (55 / f) ** 2))
    return np.mean(reverb(x, space(0.5, 9, 0.35, 2600, 0.012), 0.16, 1.0, True), 1)


if __name__ == "__main__":
    save("places/fair_organ.ogg", level(soft_clip(organ() * 0.45, 1.2), -19, -2), 0.36)
    print("organ done, %.2f s" % LENGTH)
