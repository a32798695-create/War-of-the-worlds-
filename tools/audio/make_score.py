"""The score of Hollow Ground, written and played by this file.

One idea runs through it: two rising fifths, D-A-E, that want to open out and
are pulled back by a half step, F-E. In the valley it is a slow tune on felted
strings. Under the storm the fifths sink and rub against E flat. While the player
is hunted they become a seven-beat figure. Afterwards only the falling half step
is left.

Every stem is a seamless loop. The game fades between them (AudioScore).
"""
import sys

import numba as nb
import numpy as np

from synth import *

NAMES = {"c": 0, "db": 1, "d": 2, "eb": 3, "e": 4, "f": 5, "gb": 6, "g": 7, "ab": 8, "a": 9, "bb": 10, "b": 11}


def hz(name):
    """'eb3' to Hz, A4 = 440."""
    return 440.0 * 2 ** ((NAMES[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


@nb.njit(cache=True)
def _partials(freq, amps, wander):
    out = np.zeros(len(freq))
    phase = wander
    for i in range(len(freq)):
        phase += 2 * np.pi * freq[i] / 48000.0
        c, s0, s1 = 2 * np.cos(phase), 0.0, np.sin(phase)
        total = amps[0] * s1
        for k in range(1, len(amps)):
            s0, s1 = s1, c * s1 - s0
            total += amps[k] * s1
        out[i] = total
    return out


def body(f):
    """Wooden body of a low string instrument."""
    return 0.55 + 0.9 * np.exp(-((np.log2(f / 210)) / 0.35) ** 2) + 0.8 * np.exp(-((np.log2(f / 460)) / 0.30) ** 2) + 0.4 * np.exp(-((np.log2(f / 1500)) / 0.5) ** 2)


def bowed(freq, length, seed, bright=1400.0, players=5, attack=2.2, release=2.6, spread=5.0, slide=0.0, air=0.10):
    """A few strings together. slide: semitones moved over the note."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.arange(n) / SR
    count = int(np.clip(9500 / freq, 3, 26))
    k = np.arange(1, count + 1)
    amps = 1 / k * np.exp(-k * freq / bright) * body(k * freq)
    out = np.zeros((n, 2))
    for p in range(players):
        cents = rng.normal() * spread + 5 * np.interp(t, np.linspace(0, length, 8), rng.normal(size=8))
        shake = 6 * np.sin(2 * np.pi * rng.uniform(4.2, 5.4) * t + rng.random() * 6) * np.clip((t - attack) / 2.5, 0, 1) * rng.uniform(0.2, 1)
        f = freq * 2 ** ((cents + shake + slide * 100 * np.linspace(0, 1, n) ** 1.3) / 1200)
        one = _partials(f, amps * rng.uniform(0.85, 1.15, count), rng.random() * 6)
        hair = shaped_noise(n, seed * 31 + p, lambda x: np.exp(-0.5 * (np.log2(x / (freq * 3)) / 0.9) ** 2)) * air * 0.2
        out += pan(one + hair, rng.uniform(-0.75, 0.75))[:n] * rng.uniform(0.7, 1)
    env = np.clip(t / attack, 0, 1) ** 1.6 * np.clip((length - t) / release, 0, 1) ** 1.4
    return out / players * env[:, None]


def felt(freq, seed, length=7.0, force=0.6):
    """A felted string struck softly: mostly wood and fundamental."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k in range(1, 13):
        f = freq * k * np.sqrt(1 + 0.00042 * k * k)
        if f > 9000:
            break
        life = 3.6 * (220 / freq) ** 0.5 / (1 + 0.42 * (k - 1))
        gain = np.exp(-(k - 1) * (1.15 - 0.45 * force)) * (1 + 0.15 * rng.normal())
        for cents in (-0.8, 0.9):
            out += gain * 0.5 * np.sin(2 * np.pi * f * 2 ** (cents / 1200) * t + rng.random() * 0.4) * (0.72 * np.exp(-t / life * 2.4) + 0.28 * np.exp(-t / life * 0.6))
    out *= 1 - np.exp(-t / 0.0045)
    knock = lowpass(rng.normal(size=seconds(0.09)), 420, 2) * np.exp(-np.arange(seconds(0.09)) / SR / 0.018)
    add(out, knock, 0, 0.35)
    return pan(fade(out, 0.0005, 1.5) * force, np.clip((np.log2(freq / 330)) * 0.4, -0.6, 0.6))[:n]


def glass(freq, length, seed, attack=1.2, release=2.0):
    """A rubbed rim: almost pure, trembling a little."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.arange(n) / SR
    sway = 1 + 0.18 * np.sin(2 * np.pi * rng.uniform(3.0, 4.6) * t + rng.random() * 6) * np.interp(t, np.linspace(0, length, 6), rng.random(6))
    f = freq * (1 + 0.0012 * np.interp(t, np.linspace(0, length, 7), rng.normal(size=7)))
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.16 * np.sin(2.003 * ph) + 0.05 * np.sin(3.01 * ph)
    rub = shaped_noise(n, seed + 5, hump(freq, 0.03)) * 0.10
    env = np.clip(t / attack, 0, 1) ** 1.5 * np.clip((length - t) / release, 0, 1) ** 1.5
    return pan((tone + rub) * sway * env, rng.uniform(-0.6, 0.6))[:n]


def pipe(freq, length, seed, swell=0.4, slide=0.0):
    """Very large pipe or low metal: slow to speak, rough at full pressure."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.linspace(0, 1, n)
    push = np.clip(t / swell, 0, 1) ** 1.7 * np.clip((1 - t) / (1 - swell), 0, 1) ** 1.1
    out = np.zeros((n, 2))
    for p in range(4):
        cents = rng.normal() * 9 + 12 * np.interp(t, np.linspace(0, 1, 6), rng.normal(size=6))
        f = freq * 2 ** ((cents + slide * 100 * t ** 1.5) / 1200)
        k = np.arange(1, 25)
        saw = _partials(f, 1.0 / k ** 0.85, rng.random() * 6)
        out += pan(sweep(saw, 90 + 1100 * push ** 1.6 * (freq / 60) ** 0.4, 0.9, "low"), rng.uniform(-0.7, 0.7))[:n]
    growl = 1 + 0.25 * push * np.sin(2 * np.pi * np.cumsum(np.full(n, 21.0) + rng.normal() * 2) / SR)
    return out / 4 * (push * growl)[:, None]


def drum(pitch, seed, length=2.6, skin=0.5):
    """A deep, slack drum struck with something soft."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, life, gain in [(1.0, 0.62, 1.0), (1.593, 0.30, 0.45), (2.135, 0.20, 0.28), (2.917, 0.12, 0.15)]:
        f = pitch * ratio * (1 + 0.35 * np.exp(-t / 0.035))
        out += gain * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / life)
    out += lowpass(rng.normal(size=n), 260 + 900 * skin, 2) * np.exp(-t / 0.022) * 1.4 * skin
    return fade(out * (1 - np.exp(-t / 0.002)), 0.0005, 0.5)


def knock(seed, pitch):
    """Dry wood, far away."""
    return modes([(pitch, 0.030, 1), (pitch * 2.41, 0.014, 0.5), (pitch * 4.3, 0.006, 0.25)], 0.2, 2600, seed)


HALL = space(6.5, 77, 5.2, 1500, 0.03, [(0.09, 0.3, 0.03, 2500)])


def mix(length):
    return np.zeros((seconds(length), 2)), np.zeros((seconds(length), 2))


def finish(dry, wet, amount=0.7, loud=-24.0, top=9000.0):
    out = dry + reverb(wet, HALL, amount, 0.45, True)
    out = circular_filter(out, lambda f: 1 / (1 + (26 / f) ** 4) / (1 + (f / top) ** 2))
    return level(out, loud, -3)


def chord(buffer, notes, at, length, seed, gain=0.5, **how):
    for i, name in enumerate(notes):
        late = 0.12 * i
        add(buffer, bowed(hz(name), length - late, seed * 17 + i, **how), seconds(at + late), gain * (0.8 if hz(name) > 400 else 1.0), True)


def valley():
    """Four slow harmonies under a tune that is never in a hurry."""
    length = 96.0
    dry, wet = mix(length)
    for i, notes in enumerate([["d2", "a2", "e3", "gb3"], ["g2", "d3", "a3", "b3"], ["b2", "gb2", "d3", "a3"], ["a2", "e3", "g3", "d4"],
                               ["d2", "a2", "e3", "a3"], ["g2", "d3", "gb3", "b3"], ["e2", "b2", "g3", "d4"], ["a2", "e3", "a3", "d4"]]):
        chord(wet, notes, i * 12.0, 14.5, 10 + i, 0.42, bright=900, attack=4.0, release=4.5)
    tune = [("d4", 0, .5), ("a4", 1.6, .6), ("e5", 3.4, .7), ("gb5", 8.0, .5), ("e5", 9.4, .55), ("b4", 13.2, .55), ("a4", 15.6, .5), ("d5", 20.4, .45),
            ("gb4", 26.2, .5), ("a4", 27.8, .55), ("d5", 30.6, .6), ("b4", 37.4, .5), ("g4", 39.0, .5), ("e4", 43.2, .5),
            ("d4", 48.6, .55), ("a4", 50.2, .6), ("e5", 52.0, .7), ("a5", 56.4, .5), ("gb5", 61.0, .55), ("d5", 63.4, .5), ("b4", 68.0, .5),
            ("g4", 74.0, .5), ("b4", 75.5, .5), ("d5", 77.4, .55), ("a4", 85.0, .55), ("e4", 88.8, .4)]
    for i, (name, at, force) in enumerate(tune):
        add(wet, felt(hz(name), 300 + i, 7.0, force), seconds(at + 0.6), 0.62, True)
    for i, (name, at) in enumerate([("a5", 18), ("e6", 42), ("d6", 66), ("b5", 82)]):
        add(wet, glass(hz(name), 9, 60 + i, 3.0, 4.0), seconds(at), 0.045, True)
    return finish(dry, wet, 0.75, -25)


def unease():
    """The same fifth, but something leans on it."""
    length = 64.0
    dry, wet = mix(length)
    for i in range(4):
        chord(wet, ["d2", "a2"], i * 16.0, 19.0, 40 + i, 0.6, bright=520, attack=5, release=5, players=4)
        add(wet, bowed(hz("eb3"), 11, 90 + i, 650, 3, 5, 5, 9), seconds(i * 16 + 5.5), 0.30, True)
        add(wet, glass(hz("ab5") * 2 ** (i % 2 / 12), 10, 70 + i, 4, 5), seconds(i * 16 + 9), 0.040, True)
    rng = np.random.default_rng(4)
    for i in range(13):
        add(wet, pan(knock(i, rng.uniform(260, 430)), rng.uniform(-0.8, 0.8)), int(rng.integers(len(wet))), rng.uniform(0.06, 0.20), True)
    add(wet, felt(hz("f4"), 3, 7, 0.4), seconds(23), 0.4, True)
    add(wet, felt(hz("e4"), 4, 7, 0.35), seconds(24.4), 0.4, True)
    add(wet, felt(hz("eb4"), 5, 7, 0.3), seconds(55), 0.35, True)
    return finish(dry, wet, 0.8, -26, 6500)


def storm():
    """Weight gathering: each wave comes a little sooner than the last."""
    length = 64.0
    dry, wet = mix(length)
    for i in range(4):
        add(dry, bowed(hz("d2") / 2, 19.5, 120 + i, 420, 4, 4, 4, 7), seconds(i * 16), 0.55, True)
    at, gap, i = 1.0, 11.0, 0
    while at < length - 4:
        size = gap + 3
        notes = [["d3", "eb3", "ab3"], ["db3", "d3", "a3"], ["d3", "eb3", "bb3", "e4"], ["c3", "db3", "g3", "ab3"], ["d3", "eb3", "ab3", "a3"]][i % 5]
        for k, name in enumerate(notes):
            add(wet, bowed(hz(name), size, 140 + i * 9 + k, 1500, 5, size * 0.62, size * 0.25, 11, slide=0.6 * (k % 2)), seconds(at), 0.34, True)
        add(wet, pan(drum(47, i, 3.0, 0.35), 0), seconds(at + size * 0.62), 0.85, True)
        roll = int(size * 0.35 * 11)
        for r in range(roll):
            add(wet, pan(drum(52 + (r % 2) * 3, 60 + r, 0.9, 0.3), 0.2 * (-1) ** r), seconds(at + size * 0.62 - (roll - r) / 11), 0.30 * (r / roll) ** 2, True)
        at += gap
        gap *= 0.86
        i += 1
    return finish(dry, wet, 0.7, -22, 7000)


def wait():
    """Almost nothing. A rim of glass, a slow low breath."""
    length = 60.0
    dry, wet = mix(length)
    for i in range(5):
        add(wet, glass(hz("a5") * (1 + 0.0009 * i), 16, 200 + i, 6, 7), seconds(i * 12), 0.05, True)
        add(wet, glass(hz("bb5"), 7, 220 + i, 3, 3.6), seconds(i * 12 + 7.5), 0.016, True)
    for i in range(10):
        n = seconds(3.4)
        breath = shaped_noise(n, 240 + i, slope(1.2, 38, 210)) * np.sin(np.pi * np.linspace(0, 1, n)) ** 2
        add(dry, pan(breath, 0), seconds(i * 6.0), 0.055, True)
        add(dry, pan(drum(38, i, 1.8, 0.05), 0), seconds(i * 6.0 + 3.1), 0.10, True)
    back = modes([(hz("d3") * r, d, g) for r, d, g in [(1, 3.5, 1), (2.02, 2.4, 0.5), (2.41, 2.0, 0.4), (3.03, 1.2, 0.3)]], 7.0, 1800, 9)[::-1]
    add(wet, pan(fade(back, 1.5, 0.05), -0.4), seconds(31), 0.05, True)
    return finish(dry, wet, 0.8, -33, 8000)


def emergence():
    """Something the size of a church takes its first breath."""
    length = 72.0
    dry, wet = mix(length)
    for i, (at, notes, size) in enumerate([(0, ["d2", "ab2"], 13), (11, ["db2", "g2", "c3"], 13), (22.5, ["d2", "a2", "eb3"], 14), (35, ["bb1", "e2", "a2"], 13),
                                           (46.5, ["d2", "ab2", "db3"], 14), (59, ["c2", "gb2", "b2", "f3"], 14)]):
        for k, name in enumerate(notes):
            add(wet, pipe(hz(name) / (2 if k == 0 else 1), size, 400 + i * 7 + k, 0.45, -0.5 if k else 0.0), seconds(at + 0.3 * k), 0.75 if k == 0 else 0.5, True)
    rng = np.random.default_rng(12)
    at = 2.0
    while at < length - 1:
        add(wet, pan(drum(40, int(at * 10), 3.2, 0.7), 0), seconds(at), 1.0, True)
        if rng.random() < 0.55:
            add(wet, pan(drum(44, int(at * 10) + 1, 2.4, 0.4), 0.15), seconds(at + rng.choice([0.62, 0.93])), 0.55, True)
        at += rng.uniform(4.3, 6.9)
    for i in range(6):
        add(wet, bowed(hz(["a4", "bb4", "eb5", "a4", "b4", "e5"][i]), 11.5, 470 + i, 2600, 6, 7, 2.5, 16, slide=[1.5, -1, 2, 1, -1.5, 2][i], air=0.2), seconds(i * 12 + 2), 0.13, True)
    return finish(dry, wet, 0.62, -19, 7500)


def pursuit():
    """Seven quick beats, 3+2+2, that never let the foot settle."""
    beat = 60.0 / 304.0  # eighth notes, 152 crotchets a minute
    bars = 16
    length = bars * 7 * beat
    dry, wet = mix(length)
    figure = ["d2", "d2", "a2", "e3", "d2", "eb3", "d2"]
    lift = [0, 0, 0, 0, -2, -2, 1, 1, 0, 0, 0, 0, -4, -4, -2, 1]
    rng = np.random.default_rng(21)
    for bar in range(bars):
        for b in range(7):
            t = (bar * 7 + b) * beat
            strong = b in (0, 3, 5)
            f = hz(figure[b]) * 2 ** (lift[bar] / 12)
            n = seconds(0.42)
            pulse = _partials(np.full(n, f * (1 + rng.normal() * 0.0012)), 1 / np.arange(1, 18) ** 1.0 * body(np.arange(1, 18) * f), rng.random())
            decay = np.exp(-np.arange(n) / SR / (0.11 if strong else 0.075)) * (1 - np.exp(-np.arange(n) / SR / 0.003))
            bite = highpass(rng.normal(size=n), 1200) * np.exp(-np.arange(n) / SR / 0.012) * 0.10
            note = fade(sweep(pulse, 260 + (900 if strong else 420) * decay, 0.9, "low") * decay + bite, 0.0005, 0.05)
            add(dry, pan(note, -0.15 + 0.3 * (b % 2)), seconds(t), 0.75 if strong else 0.42, True)
            if strong and bar % 4 != 3:
                add(wet, pan(drum(54 if b == 0 else 71, bar * 7 + b, 1.1, 0.45), 0.1 * (b - 3)), seconds(t), 0.62 if b == 0 else 0.34, True)
            if bar % 2 and b in (2, 6):
                add(wet, pan(knock(bar * 7 + b, 390 + 60 * b), 0.5 if b == 2 else -0.5), seconds(t), 0.28, True)
    for i, notes in enumerate([["d3", "eb4"], ["c3", "db4"], ["d3", "a3", "bb3"], ["bb2", "a3", "e4"]]):
        chord(wet, notes, i * length / 4, length / 4 + 2.5, 510 + i, 0.30, bright=1700, attack=4, release=2.5, spread=10)
    return finish(dry, wet, 0.42, -20, 8000)


def aftermath():
    """The fifth is hollow now, and only the falling half step is left."""
    length = 88.0
    dry, wet = mix(length)
    for i, notes in enumerate([["d2", "a2"], ["bb1", "f2", "d3"], ["g2", "d3"], ["a2", "e3"]] * 2):
        chord(wet, notes, i * 11.0, 14.0, 610 + i, 0.5, bright=620, attack=4.5, release=5, players=4)
    for i, (name, at, size) in enumerate([("f5", 3, 6), ("e5", 8, 8), ("d5", 19, 6), ("a4", 24, 9), ("f5", 36, 5), ("e5", 40.5, 9), ("c5", 53, 6), ("bb4", 58, 5), ("a4", 62.5, 10), ("e5", 76, 9)]):
        add(wet, glass(hz(name), size, 640 + i, 1.6, 3.2), seconds(at), 0.13, True)
        add(wet, bowed(hz(name) / 2, size + 1, 660 + i, 1100, 2, 2.2, 3.0, 5), seconds(at), 0.20, True)
    for i, (name, at) in enumerate([("d4", 14), ("a3", 15.4), ("f4", 47), ("e4", 48.6), ("d4", 70), ("a3", 72)]):
        add(wet, felt(hz(name), 690 + i, 7, 0.4), seconds(at), 0.42, True)
    return finish(dry, wet, 0.85, -26, 7000)


def title():
    """Menu: the tune alone, far apart, with weather underneath."""
    length = 80.0
    dry, wet = mix(length)
    for i, notes in enumerate([["d2", "a2", "e3"], ["d2", "bb2", "f3"], ["g2", "d3", "a3"], ["a2", "e3", "bb3"], ["d2", "a2", "e3"]]):
        chord(wet, notes, i * 16.0, 19.5, 710 + i, 0.42, bright=640, attack=6, release=6, players=4)
    for i, (name, at, force) in enumerate([("d3", 2, .6), ("a3", 4.2, .6), ("e4", 6.8, .75), ("f4", 18, .6), ("e4", 20.6, .6), ("c4", 26, .45), ("d4", 34, .55), ("a4", 36.2, .6),
                                           ("e5", 39, .7), ("d5", 45.2, .5), ("bb4", 50.5, .5), ("a4", 53.4, .55), ("e4", 60, .45), ("d3", 66, .6), ("a3", 68.2, .55), ("f4", 71, .6), ("e4", 74.5, .5)]):
        add(wet, felt(hz(name), 740 + i, 7.5, force), seconds(at), 0.60, True)
    for i, (name, at) in enumerate([("a5", 11), ("bb5", 29), ("e6", 47), ("d6", 63)]):
        add(wet, glass(hz(name), 11, 780 + i, 4, 5), seconds(at), 0.035, True)
    return finish(dry, wet, 0.85, -25, 7500)


def stinger(kind):
    """Short punctuation: caught, and away."""
    n = 9.0
    wet = np.zeros((seconds(n), 2))
    if kind == "captured":
        for i, name in enumerate(["a5", "e6", "b6", "eb6"]):
            add(wet, glass(hz(name), 7, 800 + i, 1.0, 4), seconds(0.15 * i), 0.16)
        add(wet, bowed(hz("d3"), 6, 810, 700, 5, 0.6, 4, 8, slide=5), 0, 0.4)
    else:
        for i, name in enumerate(["d3", "a3", "e4", "a4"]):
            add(wet, felt(hz(name), 820 + i, 7.5, 0.7), seconds(0.5 * i), 0.6)
        for i, name in enumerate(["d2", "a2", "gb3"]):
            add(wet, bowed(hz(name), 8, 830 + i, 900, 5, 2.4, 4), 0, 0.42)
    out = reverb(wet, HALL, 0.7, 0.5)[:seconds(12)]
    return fade(level(out, -22, -3), 0.003, 3.5)


def main():
    stems = {f.__name__: f for f in (valley, unease, storm, wait, emergence, pursuit, aftermath, title)}
    for name, make in stems.items():
        if sys.argv[1:] and name not in sys.argv[1:]:
            continue
        save(f"music/{name}.ogg", make(), 0.45)
        print("wrote", name)
    for kind in ("captured", "escaped"):
        if not sys.argv[1:] or kind in sys.argv[1:]:
            save(f"music/{kind}.ogg", stinger(kind), 0.45)


if __name__ == "__main__":
    main()
