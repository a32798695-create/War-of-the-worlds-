"""Birds, night insects, owls, running water: everything alive in the valley.

Bird calls are drawn as pitch curves with their own small irregularities. The
species are types of voice (a warbler, a thrush, a finch, a dove, a crow), not
copies of any recording.
"""
import sys

import numba as nb
import numpy as np

from synth import *


def whistle(points, length, bright=0.10, rough=0.0, seed=0, attack=0.006, release=0.02):
    """A tone gliding through (time 0..1, Hz, loudness 0..1) points."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.linspace(0, 1, n)
    p = np.array(points, float)
    from scipy.interpolate import PchipInterpolator
    pitch = np.exp(PchipInterpolator(p[:, 0], np.log(p[:, 1]))(t))
    loud = PchipInterpolator(p[:, 0], p[:, 2])(t)
    pitch *= 1 + 0.004 * np.interp(t, np.linspace(0, 1, 9), rng.normal(size=9))
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    if rough > 0:
        phase += rough * np.sin(phase * 0.5 + 0.7) + rough * 0.6 * lowpass(rng.normal(size=n), 900) * 6
    x = np.sin(phase) + bright * np.sin(2 * phase + 0.4) + bright * 0.35 * np.sin(3 * phase)
    return fade(x * np.clip(loud, 0, 1), attack, release)


def warbler(seed):
    """Thin quick phrase that tumbles down and ends in a flourish."""
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(3.4))
    at, pitch, step = 0.05, rng.uniform(5200, 6400), rng.uniform(0.085, 0.11)
    for i in range(rng.integers(11, 16)):
        pitch *= rng.uniform(0.94, 0.985)
        length = step * rng.uniform(0.62, 0.8)
        note = whistle([(0, pitch * 1.22, 0.1), (0.25, pitch * 1.05, 1), (1, pitch * 0.82, 0.2)], length, 0.05, seed=seed + i)
        add(out, note, seconds(at), 0.35 + 0.05 * i)
        at += step * rng.uniform(0.92, 1.06)
    for k in range(3):
        note = whistle([(0, pitch * 0.9, 0.2), (0.4, pitch * 1.45, 1), (1, pitch * 1.1, 0.1)], 0.12, 0.05, seed=seed + 40 + k)
        add(out, note, seconds(at), 0.9)
        at += 0.13
    return out[:seconds(at + 0.15)]


def thrush(seed):
    """Fluted, unhurried phrases: a few clear notes, then a scratchy tail."""
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(3.2))
    at = 0.05
    scale = np.array([1600, 1790, 2010, 2130, 2390, 2680, 3010])
    for i in range(rng.integers(4, 7)):
        a, b = rng.choice(scale, 2)
        length = rng.uniform(0.13, 0.30)
        add(out, whistle([(0, a * 0.97, 0.3), (0.3, a, 1), (0.7, b, 0.9), (1, b * rng.uniform(0.9, 1.08), 0.1)], length, 0.06, seed=seed + i, attack=0.015, release=0.04), seconds(at), rng.uniform(0.7, 1))
        at += length + rng.uniform(0.02, 0.08)
    for i in range(rng.integers(5, 10)):
        pitch = rng.uniform(3300, 5600)
        add(out, whistle([(0, pitch, 0.6), (0.5, pitch * rng.uniform(0.8, 1.3), 1), (1, pitch, 0.1)], 0.045, 0.2, 0.5, seed + 60 + i), seconds(at), 0.32)
        at += rng.uniform(0.04, 0.065)
    return out[:seconds(at + 0.15)]


def finch(seed):
    """Two or three bright chirps."""
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(1.6))
    at, pitch = 0.03, rng.uniform(3400, 4400)
    for i in range(rng.integers(2, 6)):
        length = rng.uniform(0.05, 0.10)
        add(out, whistle([(0, pitch * 0.85, 0.2), (0.3, pitch * 1.25, 1), (0.6, pitch * 0.95, 0.8), (1, pitch * 1.1, 0.1)], length, 0.18, 0.12, seed + i), seconds(at))
        at += length + rng.uniform(0.06, 0.16)
    return out[:seconds(at + 0.1)]


def dove(seed):
    """Low, breathy, five-beat coo."""
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(3.4))
    base = rng.uniform(435, 480)
    at = 0.05
    for length, bend, loud in [(0.28, 0.98, 0.6), (0.62, 1.06, 1.0), (0.42, 1.0, 0.8), (0.24, 0.97, 0.55), (0.30, 0.96, 0.6)]:
        note = whistle([(0, base * bend * 0.95, 0.1), (0.3, base * bend, 1), (0.8, base * bend * 0.98, 0.8), (1, base * bend * 0.92, 0)], length, 0.22, seed=seed + int(at * 10), attack=0.05, release=0.10)
        breath = bandpass(rng.normal(size=len(note)), 350, 900) * np.hanning(len(note)) * 0.25
        add(out, note + breath, seconds(at), loud)
        at += length + rng.uniform(0.05, 0.10)
    return out[:seconds(at + 0.2)]


def crow(seed):
    """Hoarse caws, two to four."""
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(3.6))
    at = 0.05
    for i in range(rng.integers(2, 5)):
        length = rng.uniform(0.26, 0.42)
        n = seconds(length)
        t = np.linspace(0, 1, n)
        f0 = rng.uniform(270, 310) * (1 + 0.18 * np.sin(np.pi * t ** 0.7)) * (1 + 0.035 * lowpass(rng.normal(size=n), 90) * 12)
        source = 2 * ((np.cumsum(f0) / SR) % 1) - 1 + 0.55 * rng.normal(size=n)
        voice = sum(sweep(source, f * (1 + 0.12 * np.sin(np.pi * t)), q) * g for f, q, g in [(1150, 5, 1.0), (1650, 6, 0.8), (2900, 6, 0.35)])
        add(out, voice * np.sin(np.pi * t ** 0.55) ** 0.8, seconds(at), rng.uniform(0.75, 1))
        at += length + rng.uniform(0.10, 0.34)
    return out[:seconds(at + 0.1)]


def owl(seed):
    """Long soft hoot, a pause, then a wavering one."""
    rng = np.random.default_rng(seed)
    base = rng.uniform(720, 820)
    out = np.zeros(seconds(4.6))
    first = whistle([(0, base * 0.93, 0.1), (0.25, base * 1.03, 1), (0.8, base, 0.8), (1, base * 0.9, 0)], 0.75, 0.05, seed=seed, attack=0.08, release=0.2)
    add(out, first, seconds(0.05), 0.8)
    n = seconds(1.25)
    t = np.arange(n) / SR
    shake = 0.5 + 0.5 * np.sin(2 * np.pi * (11.5 * t + 1.2 * t ** 2))
    second = whistle([(0, base * 0.9, 0.3), (0.3, base * 0.97, 0.7), (0.7, base * 1.05, 1), (1, base * 0.88, 0)], 1.25, 0.05, seed=seed + 1, attack=0.05, release=0.35)
    add(out, second * (1 - 0.75 * shake * np.clip(1.4 - t * 1.6, 0, 1)), seconds(rng.uniform(2.2, 2.8)))
    return out


WOOD = lambda seed: space(2.4, seed, 1.5, 1500, 0.02, [(0.16, 0.5, 0.03, 2600), (0.31, 0.35, 0.06, 1800)])
OPEN = lambda seed: space(2.8, seed, 2.0, 1100, 0.05, [(0.42, 0.4, 0.05, 1500)])


def dawn_chorus(length, seed):
    """Birds near and far on an autumn afternoon: never crowded."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    dry = np.zeros((n, 2))
    far = np.zeros((n, 2))
    singers = [(warbler, 5, 0.16), (thrush, 7, 0.30), (finch, 14, 0.18), (dove, 4, 0.30), (crow, 3, 0.11)]
    for kind, count, gain in singers:
        homes = [(rng.uniform(-0.95, 0.95), rng.uniform(0.1, 1.0)) for _ in range(3)]
        for k in range(count):
            side, near = homes[rng.integers(3)]
            call = kind(int(rng.integers(1 << 30)))
            call = call / np.max(np.abs(call))
            call = lowpass(call, 2500 + 9000 * near, 1)
            at = int(n * ((k + rng.uniform(0.1, 0.9)) / count))
            add(dry, pan(call, side), at, gain * near ** 1.3, True)
            add(far, pan(call, side * 0.6), at, gain * (1.1 - near * 0.6), True)
    air = np.stack([shaped_noise(n, seed * 3 + c, slope(1.0, 150, 3000)) for c in range(2)], 1) * 0.010
    return dry * 0.8 + reverb(far, OPEN(seed), 0.75, 0.05, True) + air


@nb.njit(cache=True)
def _chirps(out, start, pitch, pulse_rate, pulses_n, every, gain, left, right, wobble):
    n = len(out)
    t = start
    k = 0
    while t < n:
        for p in range(pulses_n):
            size = int(48000 / pulse_rate * 0.62)
            begin = int(t + p * 48000 / pulse_rate)
            loud = gain * (0.55 + 0.45 * (p + 1) / pulses_n) * (0.8 + 0.2 * np.sin(k * 1.7))
            for i in range(size):
                env = np.sin(np.pi * i / size) ** 1.5
                v = env * loud * np.sin(2 * np.pi * pitch * (1 + 0.012 * i / size) * i / 48000)
                j = (begin + i) % n
                out[j, 0] += v * left
                out[j, 1] += v * right
        k += 1
        t += every * (1 + wobble[k % len(wobble)])


def night_insects(length, seed):
    """Field crickets in chorus with a bush cricket's dry rattle behind."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    near, far = np.zeros((n, 2)), np.zeros((n, 2))
    for k in range(34):
        side = rng.uniform(-0.95, 0.95)
        close = rng.random() ** 2.6
        l, r = np.cos((side + 1) * np.pi / 4), np.sin((side + 1) * np.pi / 4)
        # A whole number of chirps fits the loop, so everyone stays in time.
        per_loop = max(int(length / rng.uniform(0.36, 0.62)), 1)
        layer = near if close > 0.25 else far
        _chirps(layer, int(rng.integers(0, SR)), rng.uniform(4150, 4900), rng.uniform(27, 33), int(rng.integers(3, 5)), n / per_loop, 0.03 + 0.20 * close, l, r, rng.normal(size=64) * 0.0)
    rattle = np.zeros((n, 2))
    for k in range(3):
        hiss = shaped_noise(n, seed + 70 + k, hump(rng.uniform(7600, 9800), 0.12))
        beat = 0.5 + 0.5 * np.sin(2 * np.pi * np.arange(n) / n * int(length * rng.uniform(11, 14)))
        rattle += pan(hiss * beat ** 3 * (drift(n, seed + 80 + k, 0.10, 0, 1) > 0.35), rng.uniform(-0.8, 0.8))[:n]
    x = near + reverb(far, OPEN(seed + 1), 0.55, 0.45, True) + circular_filter(rattle, lambda f: 1 / (1 + (12 / np.maximum(f, 1)) ** 2)) * 0.012
    air = np.stack([shaped_noise(n, seed * 3 + c, slope(1.1, 100, 1800)) for c in range(2)], 1) * 0.012
    return x + air


@nb.njit(cache=True)
def _bubbles(out, at, freq, rise, gain, side):
    n = len(out)
    for k in range(len(at)):
        # Small bubbles ring high and die fast (Minnaert); most rise in pitch.
        damp = 0.13 * freq[k] / 3.0 + 0.0072 * (freq[k] / 3.0) ** 1.5 * 0.35
        size = min(int(5.0 / damp * 48000), 24000)
        l, r = np.cos((side[k] + 1) * np.pi / 4), np.sin((side[k] + 1) * np.pi / 4)
        phase = 0.0
        for i in range(size):
            t = i / 48000.0
            f = freq[k] * (1 + rise[k] * damp * t)
            phase += 2 * np.pi * min(f, 15000.0) / 48000
            v = gain[k] * np.sin(phase) * np.exp(-damp * t) * min(1.0, i / 12.0)
            j = (at[k] + i) % n
            out[j, 0] += v * l
            out[j, 1] += v * r


def water(length, seed, rate, low, high, rush, body):
    """Running water: bubbles over a soft rush."""
    rng = np.random.default_rng(seed)
    n, count = seconds(length), int(rate * length)
    out = np.zeros((n, 2))
    freq = low * (high / low) ** rng.beta(1.6, 1.9, count)
    size = (freq / low) ** -0.9
    gain = size * rng.uniform(0.05, 1.0, count) ** 2.4
    flow = drift(n, seed + 1, 0.7, 0.35, 1.0)
    at = rng.integers(0, n, count)
    gain *= flow[at]
    _bubbles(out, at, freq, rng.uniform(0.0, 0.13, count) * (rng.random(count) < 0.6), gain, np.clip(rng.normal(0, 0.45, count), -1, 1))
    out /= np.std(out)
    hiss = np.stack([shaped_noise(n, seed * 5 + c, slope(0.8, 350, 6500, 1.2)) for c in range(2)], 1)
    deep = np.stack([shaped_noise(n, seed * 5 + 9 + c, slope(1.1, 70, 600, 1.2)) for c in range(2)], 1)
    return out * 0.6 + hiss * rush * flow[:, None] ** 0.6 + deep * body


def flock_rise(seed):
    """Thirty rooks leave a field at once. Each beats hard at first, then evenly, and is soon too far
    away to be told from the others."""
    rng = np.random.default_rng(seed)
    x = np.zeros(seconds(3.2))
    for bird in range(32):
        at = 0.02 + rng.exponential(0.16)
        pace = rng.uniform(7.2, 9.4)
        near = rng.uniform(0.35, 1.0)
        tone = rng.uniform(0.75, 1.3)
        beats = int(rng.integers(9, 19))
        for k in range(beats):
            away = k / beats
            n = seconds(rng.uniform(0.045, 0.075))
            u = np.linspace(0, 1, n)
            flap = bandpass(rng.normal(size=n + 400), 170 * tone, (2600 - 1700 * away) * tone, 1)[400:] * np.sin(np.pi * u ** 0.55) ** 1.5
            add(x, flap, seconds(at), near * (1 - away) ** 1.5)
            if rng.random() < 0.5:  # feathers click at the top of the stroke
                add(x, bandpass(rng.normal(size=600), 1500, 5200, 1) * np.exp(-np.arange(600) / 110), seconds(at + 0.035), 0.4 * near * (1 - away) ** 2)
            at += 1 / pace * rng.uniform(0.94, 1.06)
            pace = max(pace * 0.985, 5.4)
    return fade(level(reverb(x / np.max(np.abs(x)), WOOD(60 + seed % 7), 0.18, 0.95).mean(axis=1)[:seconds(3.2)], -20, -2), 0.002, 0.7)


def main():
    jobs = {f"nature/flock_rise_{i + 1}": (lambda i=i: flock_rise(1301 + i * 17)) for i in range(3)} | {
        "nature/birds_day": lambda: level(dawn_chorus(64, 5), -30, -6),
        "nature/insects_night": lambda: level(night_insects(30, 9), -31, -9),
        "nature/river": lambda: level(water(30, 14, 900, 220, 3200, 0.75, 0.75), -22, -4),
        "nature/stream": lambda: level(water(26, 17, 620, 420, 5200, 0.22, 0.14), -24, -4),
        "nature/lake": lambda: level(water(28, 19, 60, 260, 1500, 0.05, 0.22) * drift(seconds(28), 77, 0.35, 0.15, 1.0, 1.5)[:, None], -29, -7),
    }
    for kind, count, damp in [(warbler, 3, 9000), (thrush, 4, 7500), (finch, 3, 9000), (dove, 2, 5000), (crow, 3, 6000), (owl, 3, 4500)]:
        for i in range(count):
            def make(kind=kind, i=i, damp=damp):
                x = kind(900 + i * 37)
                x = lowpass(x / np.max(np.abs(x)), damp, 1)
                wet = reverb(x, WOOD(33 + i), 0.35, 0.9).mean(axis=1)
                return fade(level(wet, -20, -3), 0.002, 0.5)
            jobs[f"nature/{kind.__name__}_{i + 1}"] = make
    for name, job in jobs.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(name + ".ogg", job(), 0.42)
        print("wrote", name)


if __name__ == "__main__":
    main()
