"""A machine that is led by the player: what its horn can say, the scan, stamping, strides, and the
small answers of its weapon.

The horn is the same crown of seven pipes that every machine carries (tools/tripod/make_sounds.py):
open fifths with a ninth, no slide, no blare. The signals differ by what the pipes play, not by their
sound: a question that rises, three calls to come, two hard clusters, and all of them at once.
"""
import sys

import numpy as np

from make_houses import IRON, bump, knock, t_of
from synth import *

VALLEY = space(5.5, 72, decay=4.6, damp=700.0, predelay=0.06, echoes=((0.7, 0.16, 0.2, 600), (1.7, 0.12, 0.32, 430), (2.9, 0.08, 0.45, 320)), width=0.2)
OPEN = space(3.2, 71, decay=1.9, damp=900.0, predelay=0.03, echoes=((0.38, 0.12, 0.09, 700), (0.83, 0.08, 0.15, 500), (1.4, 0.05, 0.2, 380)), width=0.2)
FAR = space(6.0, 74, decay=5.2, damp=480.0, predelay=0.12, echoes=((1.1, 0.35, 0.3, 480), (2.4, 0.25, 0.42, 340)), width=0.2)
BELL = ((55.1, 5.0, 0.7), (110.3, 4.0, 1.0), (131.8, 2.8, 0.75), (165.4, 2.3, 0.5), (221.0, 2.0, 0.55), (276.0, 1.4, 0.3), (331.5, 1.1, 0.28), (442.0, 0.8, 0.2), (589.0, 0.5, 0.12))


def pipes(notes, length, seed, flutter=0.0):
    """notes: (Hz, loudness, begin, end, seconds to fill the pipe)."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for k, (f, g, begin, stop, rise) in enumerate(notes):
        begin += rng.uniform(0, 0.03)
        env = np.clip((t - begin) / rise, 0, 1)
        env = env * env * (3 - 2 * env) * (1 - np.clip((t - stop) / 0.5, 0, 1)) ** 1.6
        if flutter:
            env *= 1 - flutter * (0.5 + 0.5 * np.sin(2 * np.pi * (7.3 + 0.21 * k) * t + k))
        wind = 1 - 0.012 * np.exp(-np.clip(t - begin, 0, None) / 0.18) + 0.0016 * drift(n, seed + 9 + k, 3, -1, 1)
        for side, detune in ((0, 1.0), (1, 1 + rng.uniform(0.0035, 0.0062))):
            phase = 2 * np.pi * np.cumsum(f * detune * wind) / SR + rng.random() * 6
            pipe = np.zeros(n)
            for h in range(1, 15):
                if f * h > 5200:
                    break
                tone = (1.0 if h % 2 else 0.62) / h ** 1.05 * np.exp(-f * h / 1500)
                pipe += tone * np.sin(phase * h + h * 0.7) * env ** (0.8 + 0.12 * h)
            x += pipe * g * (0.62 if side == 0 else 0.5)
        x += bandpass(rng.normal(size=n), max(f * 2, 90), min(f * 14, 6000)) * env * 0.05 * g
        x += bandpass(rng.normal(size=n), 300, 2600) * np.exp(-((t - begin - 0.05) / 0.045) ** 2) * 0.12 * g
    return x


def sounded(x, seed, bell=0.38, where=VALLEY, wet=0.5, rms=-15.5, top=-0.8, end=1.6):
    n = len(x)
    ring = modes(BELL, n / SR, 1500, seed)
    x = soft_clip(peak(x, -1) + bell * np.pad(ring, (0, max(n - len(ring), 0)))[:n], 1.25)
    return trimmed(reverb(peak(x), where, wet, 0.95).mean(axis=1), rms, top, end)


def trimmed(x, rms, top, end):
    env = np.abs(x)
    loud = np.nonzero(env > db(-56) * env.max())[0]
    return level(fade(x[: min(loud[-1] + seconds(0.1), len(x))], 0.002, end), rms, top)


def horn_call():
    """A question: a fifth, and the answer to it left open an octave higher."""
    low, high = (0.1, 3.1), (1.35, 3.4)
    return sounded(pipes([(73.42, 1.0, *low, 0.4), (110.0, 0.9, 0.22, 3.0, 0.35), (164.81, 0.35, 0.4, 1.2, 0.3), (146.83, 0.75, *high, 0.3), (220.0, 0.55, 1.45, 3.5, 0.28), (329.63, 0.26, 1.6, 3.2, 0.25)], 6.0, 2700), 2701, 0.3)


def horn_gather():
    """Come: three calls, each a step higher, over a ground that stays."""
    notes = [(36.71, 0.9, 0.05, 4.4, 0.5), (73.42, 0.55, 0.1, 4.3, 0.5)]
    for at, chord in ((0.35, ((110.0, 1.0), (164.81, 0.5))), (1.55, ((123.47, 1.0), (185.0, 0.5))), (2.75, ((146.83, 1.05), (220.0, 0.6), (293.66, 0.24)))):
        notes += [(f, g, at, at + (0.72 if at < 2.5 else 1.4), 0.16) for f, g in chord]
    return sounded(pipes(notes, 6.4, 2710), 2711, 0.26)


def horn_warning():
    """Away: two hard clusters that beat against themselves, and a third that does not stop at once."""
    notes = []
    for at, stop in ((0.05, 0.62), (0.98, 1.55), (1.91, 3.0)):
        notes += [(f, g, at, stop, 0.09) for f, g in ((73.42, 1.0), (77.78, 0.85), (110.0, 0.8), (116.54, 0.7), (233.08, 0.32), (220.0, 0.3))]
    return sounded(pipes(notes, 5.0, 2720, 0.45), 2721, 0.5, wet=0.42, rms=-14.5)


def horn_long():
    """All seven, and what the ground adds."""
    notes = [(36.71, 1.1, 0.05, 5.7, 1.3), (55.0, 0.9, 0.5, 5.6, 1.1), (73.42, 1.0, 0.9, 5.8, 1.0), (87.31, 0.45, 1.5, 5.3, 0.9), (110.0, 0.7, 1.9, 5.5, 0.8), (164.81, 0.5, 2.4, 5.4, 0.8), (246.94, 0.26, 2.9, 5.0, 0.8)]
    x = pipes(notes, 8.2, 2730)
    t = np.arange(len(x)) / SR
    under = shaped_noise(len(x), 2731, slope(1.6, 28, 160)) * np.clip(t / 2.5, 0, 1) ** 2 * np.clip((6.2 - t) / 0.8, 0, 1)
    return sounded(peak(x, -1) + 0.3 * under / np.std(under) * 0.3, 2732, 0.45, wet=0.55, rms=-14)


def horn_answer(i):
    """Another one, kilometres away: the hills keep most of it."""
    chord = (((65.41, 1.0), (98.0, 0.9), (130.81, 0.5)), ((55.0, 1.0), (82.41, 0.9), (110.0, 0.45)))[i]
    x = pipes([(f, g, 0.1 + 0.15 * k, 2.6 - 0.2 * k, 0.5) for k, (f, g) in enumerate(chord)], 5.0, 2740 + i * 7)
    return sounded(lowpass(x, 900), 2741 + i, 0.2, FAR, 0.9, -17, -1.5, 2.0)


# --- Feeling its way ------------------------------------------------------------------------------

def scan_pulse():
    """Blue light runs out over the ground: glass that rings downwards, and a breath behind it."""
    n = seconds(2.2)
    t = np.arange(n) / SR
    fall = 520 * np.exp(-t / 0.55) + 130
    x = sum(g * np.sin(2 * np.pi * np.cumsum(fall * r) / SR + r) * np.exp(-t / d) for r, d, g in ((1.0, 0.62, 1.0), (1.503, 0.5, 0.7), (2.31, 0.36, 0.45), (3.71, 0.22, 0.28), (5.4, 0.12, 0.16)))
    x *= 1 - np.exp(-t / 0.018)
    air = sweep(shaped_noise(n, 2751, slope(0.4, 200, 7000)), 2600 * np.exp(-t / 0.5) + 320, 1.4) * (1 - np.exp(-t / 0.05)) * np.exp(-t / 0.7)
    push = np.sin(2 * np.pi * np.cumsum(44 + 40 * np.exp(-t / 0.08)) / SR) * np.exp(-t / 0.3)
    return trimmed(reverb(peak(peak(x, -1) + 0.55 * peak(air, -1) + 0.8 * push), OPEN, 0.4, 0.95).mean(axis=1), -19, -2, 0.8)


def scan_hit():
    x = modes(((784, 0.16, 1.0), (1178, 0.11, 0.6), (1764, 0.07, 0.35), (2630, 0.04, 0.2)), 0.7, 5200, 2760)
    return trimmed(reverb(x, OPEN, 0.22, 0.95).mean(axis=1), -25, -8, 0.3)


def lamp_switch(i):
    """A relay as large as a fist, and the arc behind it."""
    rng = np.random.default_rng(2770 + i)
    x = np.zeros(seconds(1.3))
    add(x, peak(knock(IRON, 2771 + i, 0.32, 2600), -1), 0, 0.7)
    add(x, bump(96, 0.035, 2773 + i, 0.25), 0, 0.6)
    t = t_of(1.1)
    buzz = sum(np.sin(2 * np.pi * 100 * h * t + h) / h ** 0.8 for h in range(1, 18)) * np.exp(-t / 0.3)
    crackle = highpass(rng.normal(size=len(t)) * (rng.random(len(t)) > 0.996), 1500) * np.exp(-t / 0.12) * 9
    add(x, 0.13 * buzz + 0.7 * crackle, seconds(0.05), 1.0)
    return trimmed(reverb(peak(x), OPEN, 0.22, 1.0).mean(axis=1), -23, -4, 0.3)


# --- Weight ---------------------------------------------------------------------------------------

def stomp(i):
    """The whole weight on one foot: the ground gives, stones jump, and the leg rings."""
    rng = np.random.default_rng(2780 + i)
    x = np.zeros(seconds(3.4))
    t = t_of(1.6)
    x_low = np.sin(2 * np.pi * np.cumsum(27 + (74, 66)[i] * np.exp(-t / 0.06)) / SR) * np.exp(-t / 0.42) * (1 - np.exp(-t / 0.003))
    add(x, x_low, 0, 1.0)
    add(x, peak(shaped_noise(seconds(1.2), 2781 + i, slope(1.1, 50, 3200)) * np.exp(-t_of(1.2) / 0.16), -1), 0, 0.8)
    roll = shaped_noise(seconds(2.6), 2784 + i, slope(1.5, 35, 700)) * np.exp(-t_of(2.6) / 0.7) * drift(seconds(2.6), 2786 + i, 7, 0.4, 1.0)
    add(x, peak(roll, -1), seconds(0.05), 0.55)
    for _ in range(170):  # clods and stones come down again
        at = 0.12 + 1.6 * rng.random() ** 1.6
        d = rng.uniform(0.002, 0.012)
        f = 180 * 16 ** rng.random()
        m = np.arange(seconds(d * 6)) / SR
        add(x, (np.sin(2 * np.pi * f * m) + 0.8 * rng.normal(size=len(m))) * np.exp(-m / d), seconds(at), 0.16 * rng.random() ** 2.5)
    leg = modes([(f * (1.0, 0.94)[i], life, g) for f, life, g in ((61, 1.6, 0.8), (97, 1.2, 1.0), (143, 0.9, 0.7), (211, 0.6, 0.5), (318, 0.4, 0.32), (470, 0.25, 0.2))], 3.0, 900, 2788 + i)
    add(x, peak(leg, -1), seconds(0.01), 0.4)
    return trimmed(reverb(soft_clip(peak(x), 1.5), OPEN, 0.42, 0.95).mean(axis=1), -13.5, -0.8, 0.9)


def stride_wind():
    """Fifty metres of leg begin to swing: air that has to get out of the way."""
    n = seconds(3.8)
    t = np.arange(n) / SR
    swing = 0.35 + 0.65 * np.clip(np.sin(2 * np.pi * (0.55 * t + 0.10 * t * t) - 1.2), 0, 1) ** 1.3
    x = sweep(shaped_noise(n, 2790, slope(0.9, 70, 2600)), 170 + 420 * np.clip(t / 2.6, 0, 1) * swing, 1.3) * swing
    x += 0.5 * shaped_noise(n, 2791, slope(1.5, 30, 240)) * swing
    x *= np.sin(np.pi * np.clip(t / 3.8, 0, 1) ** 0.75) ** 0.8
    iron = modes(((74, 1.4, 1.0), (111, 1.1, 0.7), (183, 0.7, 0.45), (290, 0.4, 0.3)), 3.0, 700, 2792)
    y = peak(x, -1)
    add(y, peak(iron, -1), seconds(0.05), 0.35)
    return trimmed(reverb(y, OPEN, 0.35, 0.95).mean(axis=1), -20, -3, 0.7)


# --- The weapon says whether it can ---------------------------------------------------------------

def weapon_ready():
    """The petals close behind the last of the heat, and two pipes agree."""
    x = np.zeros(seconds(2.4))
    for k in range(4):
        add(x, peak(knock(IRON, 2800 + k, 0.22 + 0.01 * k, 1800), -1), seconds(0.02 + 0.055 * k), 0.34)
    tone = pipes([(146.83, 0.8, 0.10, 0.75, 0.16), (220.0, 0.7, 0.28, 1.05, 0.16), (440.0, 0.16, 0.34, 0.9, 0.16)], 1.9, 2805)
    add(x, peak(tone, -1), 0, 0.55)
    return trimmed(reverb(peak(x), OPEN, 0.3, 0.95).mean(axis=1), -23, -5, 0.6)


def weapon_refused():
    """A valve that stays shut."""
    x = np.zeros(seconds(0.7))
    add(x, bump(82, 0.05, 2810, 0.3), 0, 0.9)
    add(x, peak(knock(IRON, 2811, 0.2, 900), -1), 0, 0.5)
    add(x, bump(70, 0.05, 2812, 0.3), seconds(0.13), 0.7)
    return fade(level(reverb(x, OPEN, 0.12, 1.0).mean(axis=1)[:seconds(0.9)], -23, -4), 0.001, 0.3)


def machine_wake():
    """Fire in the furnace, oil in the joints, light: it opens its eyes."""
    n = seconds(6.5)
    t = np.arange(n) / SR
    x = np.zeros(n)
    fire = shaped_noise(n, 2820, slope(1.2, 38, 900)) * np.clip((t - 0.6) / 2.6, 0, 1) ** 1.5 * drift(n, 2821, 6, 0.6, 1.0) * np.clip((6.4 - t) / 2.0, 0, 1)
    add(x, peak(fire, -1), 0, 0.6)
    whoomp = shaped_noise(seconds(1.4), 2822, slope(1.0, 45, 1600)) * (1 - np.exp(-t_of(1.4) / 0.06)) * np.exp(-t_of(1.4) / 0.35)
    add(x, peak(whoomp, -1), seconds(0.6), 0.7)
    turn = np.clip((t - 1.5) / 2.2, 0, 1)
    f = 58 + 62 * turn ** 1.5
    servo = sum(np.sin(2 * np.pi * np.cumsum(f * h) / SR + h) / h ** 1.1 for h in (1, 2, 3, 5, 8)) * np.clip((t - 1.4) / 0.6, 0, 1) * np.clip((5.6 - t) / 1.6, 0, 1)
    add(x, peak(servo, -1), 0, 0.30)
    for at, by, g in ((0.05, 0.16, 0.8), (0.42, 0.2, 0.55), (1.45, 0.14, 0.75), (2.35, 0.18, 0.6), (3.5, 0.13, 0.9)):
        add(x, peak(knock(IRON, int(2830 + at * 100), by, 1500), -1), seconds(at), 0.5 * g)
        add(x, bump(62, 0.09, int(2840 + at * 100), 0.5), seconds(at), 0.5 * g)
    steam = shaped_noise(seconds(1.8), 2850, slope(0.1, 900, 7500)) * (1 - np.exp(-t_of(1.8) / 0.04)) * np.exp(-t_of(1.8) / 0.5)
    add(x, peak(steam, -1), seconds(3.55), 0.24)
    hum = pipes([(36.71, 1.0, 2.6, 5.4, 1.2), (73.42, 0.7, 3.0, 5.3, 1.0), (110.0, 0.4, 3.3, 5.2, 0.9)], 6.5, 2860)
    add(x, peak(hum, -1), 0, 0.35)
    return trimmed(reverb(peak(x), OPEN, 0.35, 0.95).mean(axis=1), -17, -1.5, 1.2)


def main():
    jobs = {}
    for make in (horn_call, horn_gather, horn_warning, horn_long, scan_pulse, scan_hit, stride_wind, weapon_ready, weapon_refused, machine_wake):
        jobs[f"machine/{make.__name__}"] = make
    for make, count in ((horn_answer, 2), (lamp_switch, 2), (stomp, 2)):
        for i in range(count):
            jobs[f"machine/{make.__name__}_{i + 1}"] = lambda make=make, i=i: make(i)
    for name, job in jobs.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(name + ".ogg", job(), 0.45)
    print("signals done")


if __name__ == "__main__":
    main()
