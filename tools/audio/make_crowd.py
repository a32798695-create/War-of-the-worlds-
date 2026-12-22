"""Crowd beds, gasps, shouts, and the sound of someone turning to light."""
import sys

import numpy as np

from synth import *
from voice import Voice

SQUARE = lambda seed: space(1.6, seed, 1.1, 2100, 0.018, [(0.07, 0.7, 0.02, 3500), (0.13, 0.5, 0.03, 2600), (0.24, 0.3, 0.05, 1600)])


def crowd(length, seed, people, talk, shout, cry, urgency, footsteps):
    """people voices standing in a circle round the ear; talk/shout/cry are events
    per person and second."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    near, far = np.zeros((n, 2)), np.zeros((n, 2))
    for k in range(people):
        who = Voice(seed * 100 + k)
        side = rng.uniform(-0.95, 0.95)
        close = rng.random() ** 2.2
        effort = np.clip(0.18 + 0.55 * urgency + rng.normal() * 0.08, 0.05, 0.95)

        def put(x, gain):
            at = int(rng.integers(n))
            x = lowpass(x, 1100 + 6500 * close ** 1.2, 1)
            add(near, pan(x, side), at, gain * (0.10 + close), True)
            add(far, pan(x, side * 0.5), at, gain * (1.05 - 0.6 * close), True)

        for _ in range(rng.poisson(talk * length)):
            put(who.sentence(int(rng.integers(4, 13)), effort, urgency), 0.30 + 0.25 * urgency)
        for _ in range(rng.poisson(shout * length)):
            put(who.call(rng.uniform(0.7, 1.0)), 0.55)
        for _ in range(rng.poisson(cry * length)):
            put(who.cry(rng.uniform(0.6, 1.5)), 0.40)
    out = near * 0.8 + reverb(far, SQUARE(seed), 0.85, 0.35, True)
    out /= np.std(out)
    if footsteps > 0:  # many feet: soft irregular thuds and scuffs
        steps = np.zeros((n, 2))
        for _ in range(int(footsteps * length)):
            m = seconds(rng.uniform(0.03, 0.08))
            scuff = lowpass(rng.normal(size=m), rng.uniform(350, 1900), 1) * np.exp(-np.arange(m) / SR / rng.uniform(0.008, 0.024))
            add(steps, pan(scuff, rng.uniform(-1, 1)), int(rng.integers(n)), rng.uniform(0.2, 1.0) ** 2, True)
        out += steps / np.std(steps) * 0.34
    murk = np.stack([shaped_noise(n, seed * 7 + c, slope(1.0, 120, 900)) for c in range(2)], 1)
    return circular_filter(out + murk * 0.12, lambda f: 1 / (1 + (90 / f) ** 4) / (1 + (f / 7500) ** 2))


def dissolve(seed):
    """Not pain: glassy grains drifting upwards and out of hearing."""
    rng = np.random.default_rng(seed)
    n = seconds(2.6)
    out = np.zeros((n, 2))
    base = 392.0 * 2 ** (rng.integers(0, 4) / 12)
    for k in range(150):
        t = rng.random() ** 0.8
        ratio = rng.choice([1, 1.5, 2, 2.25, 3, 4, 4.5, 6, 8])
        f = base * ratio * (1 + 0.55 * t) * rng.uniform(0.995, 1.005)
        size = rng.uniform(0.08, 0.5)
        grain = mode(min(f, 13000), size * 0.35, size, 1.0, rng.random() * 6) * (1 - np.exp(-np.arange(seconds(size)) / SR / 0.004))
        add(out, pan(grain, rng.uniform(-0.8, 0.8) * t), seconds(t * 1.7), 0.5 * (1 - t) ** 0.7 / ratio ** 0.45)
    breath = shaped_noise(n, seed + 3, slope(0.1, 900, 9000)) * np.sin(np.pi * np.linspace(0, 1, n) ** 0.45) ** 2
    rise = np.stack([sweep(breath, 700 * 9 ** (np.linspace(0, 1, n)), 1.6)] * 2, 1)
    ir = space(2.2, seed + 9, 2.0, 5200, 0.012)
    return fade(level(reverb(out / np.std(out) * 0.7 + rise / np.std(rise) * 0.35, ir, 0.5)[:seconds(3.6)], -20, -3).mean(axis=1), 0.004, 1.2)


def one(x, seed, wet=0.28):
    return fade(level(reverb(x, SQUARE(seed), wet, 0.9).mean(axis=1), -17, -2), 0.002, 0.35)


def main():
    jobs = {
        "crowd/murmur": lambda: level(crowd(32, 3, 34, 0.24, 0.0, 0.0, 0.0, 6), -24, -5),
        "crowd/uneasy": lambda: level(crowd(32, 5, 40, 0.30, 0.012, 0.0, 0.42, 22), -21, -4),
        "crowd/panic": lambda: level(crowd(34, 8, 52, 0.20, 0.085, 0.022, 0.95, 95), -17, -2),
    }
    for i in range(6):
        jobs[f"crowd/gasp_{i + 1}"] = lambda i=i: one(Voice(700 + i * 3, ["woman", "man", "child", "woman", "man", "woman"][i]).gasp(), i, 0.18)
    for i in range(10):
        kind = ["man", "woman", "man", "woman", "child", "man", "woman", "man", "woman", "man"][i]
        jobs[f"crowd/shout_{i + 1}"] = lambda i=i, kind=kind: one(Voice(760 + i * 5, kind).call(0.8 + 0.02 * i) if i % 5 != 3 else Voice(760 + i * 5, kind).cry(0.9), i)
    for i in range(4):
        jobs[f"crowd/dissolve_{i + 1}"] = lambda i=i: dissolve(820 + i)
    for name, job in jobs.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(name + ".ogg", job(), 0.42)
        print("wrote", name)


if __name__ == "__main__":
    main()
