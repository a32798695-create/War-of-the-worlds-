"""Things that give way: trees, windows, masonry. All synthesised.

  make_breakage.py [tree] [glass] [debris]     writes audio/breakage/*.ogg

Each sound is a story of single small events (fibres, shards, stones) that come
thick at the moment of breaking and thin out afterwards, over a few large ones.
"""
import sys

import numpy as np

from synth import SR, add, bandpass, fade, highpass, level, lowpass, mode, save, seconds, shaped_noise, slope, soft_clip


def snap(rng, dull=1.0):
    """One bundle of wood fibres: a tick and the short ring of the stem."""
    n = seconds(0.09)
    t = np.arange(n) / SR
    low = rng.uniform(900, 2600) * dull
    tick = bandpass(rng.normal(size=n), low, low * rng.uniform(1.8, 3.2)) * np.exp(-t / rng.uniform(0.0012, 0.005))
    ring = sum(mode(rng.uniform(260, 1500) * dull, rng.uniform(0.006, 0.022), 0.09, rng.uniform(0.15, 0.6), rng.random() * 6) for _ in range(3))
    return tick * 2.2 + ring * 0.5


def crack(rng, size):
    """The stem itself goes: a hard edge, a wooden body, a little air."""
    n = seconds(0.4)
    t = np.arange(n) / SR
    edge = highpass(rng.normal(size=n), 700) * np.exp(-t / 0.006) * 1.6
    body = sum(mode(rng.uniform(75, 420) * (1.3 - 0.5 * size), rng.uniform(0.03, 0.09), 0.4, rng.uniform(0.4, 1.0), rng.random() * 6, 0.15) for _ in range(6))
    splinter = bandpass(rng.normal(size=n), 1200, 5200) * np.exp(-t / 0.045) * np.clip(lowpass(rng.normal(size=n), 90) * 9, 0, 1.5)
    return soft_clip(edge + body * 0.8 + splinter, 1.3)


def sprinkle(out, rng, event, rate, start, end, gain):
    """Scatter events with a changing rate per second."""
    at = start
    while at < end:
        at += rng.exponential(1.0 / max(rate(at), 0.2))
        if at < end:
            add(out, event(), seconds(at), gain(at) * rng.lognormal(-0.3, 0.6))


def thud(rng, low, life, length=0.7):
    n = seconds(length)
    t = np.arange(n) / SR
    body = mode(low, life, length, 1.0, 0.4, 0.5) + mode(low * 1.73, life * 0.6, length, 0.5, 1.0, 0.4)
    earth = lowpass(rng.normal(size=n), 260) * np.exp(-t / (life * 0.7)) * 2.4
    return (body + earth) * (1 - np.exp(-t / 0.002))


def tree(seed):
    rng = np.random.default_rng(seed)
    length = rng.uniform(3.6, 4.4)
    n = seconds(length)
    t = np.arange(n) / SR
    out = np.zeros(n)
    gives = rng.uniform(0.75, 1.05)
    lands = gives + rng.uniform(1.15, 1.5)
    # The stem groans under the load: it sticks and slips faster and faster.
    phase = np.cumsum(22 + 46 * np.clip(t / gives, 0, 1.2) ** 2 + 6 * lowpass(rng.normal(size=n), 6) * 40) / SR
    slip = np.diff(np.floor(phase), prepend=0) * rng.uniform(0.5, 1.4, n)
    groan = sum(bandpass(slip, f * 0.86, f * 1.16) * g for f, g in ((rng.uniform(170, 240), 1.0), (rng.uniform(430, 600), 0.9), (rng.uniform(950, 1300), 0.55)))
    out += groan / (np.max(np.abs(groan)) + 1e-9) * 0.42 * np.clip(t / gives, 0, 1) ** 1.6 * (t < gives + 0.05)
    sprinkle(out, rng, lambda: snap(rng), lambda s: 3 + 60 * np.exp(-abs(s - gives) / 0.16), 0.05, gives + 0.8, lambda s: 0.16 + 0.4 * np.exp(-abs(s - gives) / 0.2))
    for k in range(3):
        add(out, crack(rng, 1.0 - 0.2 * k), seconds(gives + [0.0, 0.07, 0.19][k] * rng.uniform(0.8, 1.3)), [1.0, 0.75, 0.6][k])
    # The crown rushes through the air, faster until it lands.
    rush = shaped_noise(n, seed + 7, slope(0.75, 500, 7000)) * np.clip((t - gives) / (lands - gives), 0, 1) ** 1.7 * (t < lands)
    flutter = 0.7 + 0.5 * lowpass(rng.normal(size=n), 14) * 30
    out += rush * np.clip(flutter, 0.2, 1.6) * 0.16
    add(out, thud(rng, rng.uniform(42, 58), 0.16, 0.9), seconds(lands), 0.95)
    add(out, thud(rng, rng.uniform(60, 80), 0.10, 0.6), seconds(lands + rng.uniform(0.12, 0.2)), 0.45)
    sprinkle(out, rng, lambda: snap(rng, 0.8), lambda s: 46 * np.exp(-(s - lands) / 0.22), lands, lands + 0.9, lambda s: 0.42 * np.exp(-(s - lands) / 0.4))
    settle = shaped_noise(n, seed + 9, slope(0.4, 1200, 9000)) * (t > lands) * np.exp(-np.clip(t - lands, 0, 9) / 0.34)
    out += settle * 0.15
    return fade(level(soft_clip(out, 0.9), -17, -1.5), 0.01, 0.5)


def shard(rng, low, high, life):
    """A piece of glass touches something: a few partials of a small plate."""
    base = np.exp(rng.uniform(np.log(low), np.log(high)))
    span = min(0.35, life * 6)
    ring = sum(mode(min(base * ratio * rng.uniform(0.97, 1.03), 17000), life / ratio ** 0.7, span, gain, rng.random() * 6)
               for ratio, gain in ((1.0, 1.0), (2.32, 0.6), (3.98, 0.32)))
    n = len(ring)
    tick = highpass(rng.normal(size=n), 5000) * np.exp(-np.arange(n) / SR / 0.0009) * 0.7
    return ring + tick


def glass(seed):
    rng = np.random.default_rng(seed)
    n = seconds(rng.uniform(1.7, 2.2))
    t = np.arange(n) / SR
    out = np.zeros(n)
    hit = 0.02
    burst = highpass(rng.normal(size=n), 1800) * np.exp(-np.clip(t - hit, 0, 9) / 0.014) * (t > hit)
    out += burst * 0.55
    add(out, thud(rng, rng.uniform(150, 210), 0.035, 0.25), seconds(hit), 0.35)
    sprinkle(out, rng, lambda: shard(rng, 2300, 9500, rng.uniform(0.010, 0.05)), lambda s: 900 * np.exp(-(s - hit) / 0.05), hit, hit + 0.28, lambda s: 0.22)
    # What stood in the frame a moment longer falls and rings on the ground.
    floor = rng.uniform(0.34, 0.5)
    sprinkle(out, rng, lambda: shard(rng, 1900, 7200, rng.uniform(0.025, 0.10)), lambda s: 70 * np.exp(-((s - floor) / 0.16) ** 2) + 26 * np.exp(-max(s - floor, 0) / 0.3) * (s > floor), 0.18, n / SR - 0.25, lambda s: 0.26 * np.exp(-max(s - floor, 0) / 0.6))
    return fade(level(out, -20, -2), 0.001, 0.25)


def stone(rng, size):
    """A lump of masonry lands: weight, crunch, and grit thrown off it."""
    length = 0.45
    n = seconds(length)
    t = np.arange(n) / SR
    low = rng.uniform(210, 330) * (1.15 - size)
    body = mode(low, 0.03 + 0.05 * size, length, 1.0, 0.3, 0.3) + mode(low * 2.4, 0.02 + 0.02 * size, length, 0.5, 1.2)
    crunch = bandpass(rng.normal(size=n), 320, 2600 - 900 * size) * np.exp(-t / (0.018 + 0.04 * size)) * np.clip(0.4 + lowpass(rng.normal(size=n), 160) * 6, 0, 2)
    return body * 0.9 + crunch * 1.5


def debris(seed):
    rng = np.random.default_rng(seed)
    n = seconds(rng.uniform(3.0, 3.8))
    t = np.arange(n) / SR
    out = np.zeros(n)
    peak = rng.uniform(0.25, 0.5)
    sprinkle(out, rng, lambda: stone(rng, rng.beta(1.6, 1.8)), lambda s: 17 * np.exp(-((s - peak) / 0.34) ** 2) + 5 * np.exp(-max(s - peak, 0) / 0.7), 0.02, n / SR - 0.9, lambda s: 0.62 * np.exp(-max(s - peak, 0) / 0.9))

    def grit():
        m = seconds(0.02)
        low = rng.uniform(1300, 4200)
        return bandpass(rng.normal(size=m), low, low * 1.9) * np.exp(-np.arange(m) / SR / rng.uniform(0.0008, 0.004))
    sprinkle(out, rng, grit, lambda s: 260 * np.exp(-max(s - peak, 0) / 0.75) * min(s / peak + 0.1, 1), 0.02, n / SR - 0.3, lambda s: 0.24 * np.exp(-max(s - peak, 0) / 1.1))
    dust = shaped_noise(n, seed + 3, slope(0.9, 240, 5200)) * np.clip(t / peak, 0, 1) * np.exp(-np.clip(t - peak, 0, 9) / 0.6)
    return fade(level(soft_clip(out + dust * 0.10, 0.9), -18, -1.5), 0.004, 0.5)


JOBS = {"tree": ("tree_break", tree, 5), "glass": ("glass_break", glass, 5), "debris": ("debris_fall", debris, 5)}

if __name__ == "__main__":
    for key, (name, make, count) in JOBS.items():
        if sys.argv[1:] and key not in sys.argv[1:]:
            continue
        for i in range(count):
            save(f"breakage/{name}_{i + 1}.ogg", make(700 + i * 31), 0.42)
        print("wrote", name, count)
