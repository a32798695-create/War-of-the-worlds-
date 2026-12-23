"""Every sound of the machine and of the ground it breaks, made from scratch.

  /opt/art/bin/python tools/tripod/make_sounds.py [name ...]

Struck metal is a sum of ringing partials with the uneven spacing of cast plates,
soil and rubble are clouds of many small impacts, steam and hydraulics are shaped
noise, the horn is seven organ pipes over a bronze bell. Nothing is sampled. Writes
audio/tripod/*.ogg and the bank audio/banks/tripod.tres.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio"))
from synth import (AUDIO, ROOT, SR, add, bandpass, db, drift, fade, highpass, hump, level, lowpass, mode, modes, peak,  # noqa: E402
                   reverb, save, seconds, shaped_noise, slope, soft_clip, space, sweep)

ONLY = sys.argv[1:]
OPEN = space(3.2, 71, decay=1.9, damp=900.0, predelay=0.03, echoes=((0.38, 0.12, 0.09, 700), (0.83, 0.08, 0.15, 500), (1.4, 0.05, 0.2, 380)), width=0.2)
VALLEY = space(5.5, 72, decay=4.6, damp=700.0, predelay=0.06, echoes=((0.7, 0.16, 0.2, 600), (1.7, 0.12, 0.32, 430), (2.9, 0.08, 0.45, 320)), width=0.2)
SHAFT = space(3.6, 73, decay=2.8, damp=420.0, predelay=0.02, echoes=((0.12, 0.2, 0.05, 500), (0.26, 0.15, 0.07, 400)), width=0.2)


def wants(name):
    return not ONLY or any(name.startswith(o) for o in ONLY)


def mono(x):
    return x.mean(axis=1) if x.ndim == 2 else x


def out(name, x, rms, top=-1.5, end=0.12, start=0.002, quality=0.45, loop=False):
    x = mono(x)
    if not loop:
        # Cut silence at the end, a phone keeps every second in memory or on disk.
        env = np.abs(x)
        loud = np.nonzero(env > db(-58) * env.max())[0]
        x = fade(x[: min(loud[-1] + seconds(0.1), len(x))], start, end)
    save("tripod/%s.ogg" % name, level(x, rms, top), quality)


def t_of(length):
    return np.arange(seconds(length)) / SR


def thud(f0, f1, life, length, seed=0, click=0.15):
    """A heavy mass meets the ground: a falling low tone and a soft slap."""
    t = t_of(length)
    f = f1 + (f0 - f1) * np.exp(-t / 0.045)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / life) * (1 - np.exp(-t / 0.002))
    slap = lowpass(np.random.default_rng(seed).normal(size=len(t)), 420) * np.exp(-t / 0.05)
    return x + slap * click * 4


def iron(base, length, rng, hard=2600, bright=1.0, life=0.8):
    """Thick cast plate: partials that do not belong together."""
    ratios = np.array([1.0, 1.52, 2.23, 2.31, 3.17, 4.08, 4.94, 6.31, 7.72, 9.6])
    table = []
    for k, r in enumerate(ratios):
        f = base * r * rng.uniform(0.97, 1.03)
        table.append((f, life / (1 + 0.45 * k) * rng.uniform(0.8, 1.2), bright ** k * rng.uniform(0.5, 1.0) / (1 + 0.3 * k)))
        table.append((f * rng.uniform(1.002, 1.007), life / (1 + 0.45 * k), bright ** k * 0.4 / (1 + 0.3 * k)))
    return modes(table, length, hard, int(rng.integers(1e6)))


def crumbs(length, rng, count, first, last, size, spread=1.0, at=None):
    """Falling earth and stones: many small knocks, the rate dying away."""
    x = np.zeros(seconds(length + 0.6))
    for k in range(count):
        when = first + (last - first) * (rng.random() ** 1.9 if at is None else at(rng))
        big = rng.random() ** 2.2
        f = (420 - 300 * big) * rng.uniform(0.7, 1.4) * size
        n = seconds(0.03 + 0.13 * big)
        t = np.arange(n) / SR
        hit = np.sin(2 * np.pi * f * t * (1 + 0.4 * np.exp(-t / 0.01))) * np.exp(-t / (0.008 + 0.035 * big))
        hit += lowpass(rng.normal(size=n), 900 + 2800 * (1 - big)) * np.exp(-t / (0.006 + 0.02 * big)) * 0.8
        add(x, hit, seconds(when), (0.12 + 0.9 * big) * spread * (1 - 0.7 * (when - first) / max(last - first, 0.01)))
    return x


def dirt(length, seed, low, high, attack, life):
    n = seconds(length)
    t = np.arange(n) / SR
    return shaped_noise(n, seed, slope(0.9, low, high)) * (1 - np.exp(-t / attack)) * np.exp(-t / life)


# --- Walking -----------------------------------------------------------------------------
def steps():
    for i in range(6):
        rng = np.random.default_rng(100 + i)
        x = np.zeros(seconds(3.4))
        add(x, thud(rng.uniform(74, 92), rng.uniform(27, 33), 0.42, 2.0, i), 0, 1.5)
        # Three blades bite within a twentieth of a second, then the shin takes the load.
        for k in range(3):
            add(x, thud(150, 58, 0.09, 0.5, i * 7 + k, 0.3), seconds(rng.uniform(0.0, 0.07)), 0.5)
            add(x, iron(rng.uniform(150, 215), 1.2, rng, 1900, 0.86, 0.34), seconds(rng.uniform(0.0, 0.08)), 0.10)
        add(x, iron(rng.uniform(58, 74), 3.0, rng, 700, 0.8, 1.2), seconds(0.03), 0.22)
        add(x, dirt(1.8, 200 + i, 60, 1500, 0.004, 0.22), 0, 0.42)
        add(x, crumbs(2.2, rng, 90, 0.05, 2.1, 1.0), 0, 0.30)
        out("step_%d" % (i + 1), soft_clip(reverb(peak(x), OPEN, 0.32, 1.0), 1.3), -17, -0.8)
    for i in range(3):
        rng = np.random.default_rng(140 + i)
        x = np.zeros(seconds(3.0))
        add(x, thud(62, rng.uniform(26, 31), 0.5, 2.4, i, 0.05), 0, 1.0)
        add(x, iron(rng.uniform(60, 72), 2.6, rng, 320, 0.7, 1.1), seconds(0.04), 0.16)
        out("step_far_%d" % (i + 1), reverb(lowpass(x, 210), VALLEY, 0.55, 0.9), -18, -1.0, end=0.8)


def servos():
    for i in range(4):
        rng = np.random.default_rng(300 + i)
        length = rng.uniform(1.9, 2.8)
        n = seconds(length)
        t = np.arange(n) / SR
        u = t / length
        effort = np.sin(np.pi * np.clip(u * 1.04, 0, 1)) ** 0.6
        # Pump: teeth meshing, faster under way than at either end.
        speed = rng.uniform(52, 70) * (0.55 + 0.75 * effort) * (1 + 0.01 * drift(n, i, 9, -1, 1))
        phase = 2 * np.pi * np.cumsum(speed) / SR
        gear = sum(np.sin(phase * k + k * 1.3) / k ** 1.15 for k in (1, 2, 3, 5, 8, 11, 16))
        gear = lowpass(gear * (1 + 0.35 * np.sin(phase / 7.0)), 1500)
        fluid = sweep(shaped_noise(n, 310 + i, slope(0.6, 120, 5000)), 500 + 900 * effort, 1.4)
        x = (0.55 * gear * effort + 1.3 * fluid * effort) * np.clip(t / 0.06, 0, 1)
        end = np.zeros(seconds(length + 1.2))
        add(end, x, 0)
        add(end, iron(rng.uniform(130, 170), 0.9, rng, 1600, 0.85, 0.22), seconds(length - 0.05), 0.55)
        hiss = shaped_noise(seconds(0.8), 320 + i, slope(-0.1, 900, 9000))
        add(end, hiss * np.exp(-t_of(0.8) / 0.16), seconds(length - 0.02), 0.20)
        out("servo_%d" % (i + 1), reverb(peak(end), OPEN, 0.16, 1.0), -20, -2.0)


def groans():
    for i in range(4):
        rng = np.random.default_rng(400 + i)
        length = rng.uniform(2.8, 4.2)
        n = seconds(length)
        t = np.arange(n) / SR
        u = t / length
        # Stick and slip: plates grip and let go at a rate that wanders.
        rate = (rng.uniform(16, 24) + 26 * drift(n, 410 + i, 1.1)) * (0.7 + 0.5 * np.sin(np.pi * u))
        phase = np.cumsum(rate) / SR
        ticks = np.diff(np.floor(phase), prepend=0.0) * (0.5 + 0.8 * rng.random(n))
        rub = ticks * 14 + 0.05 * rng.normal(size=n) * (0.4 + drift(n, 420 + i, 6))
        x = np.zeros(n)
        bend = 1 + rng.uniform(-0.16, 0.16) * u + 0.05 * drift(n, 430 + i, 1.6, -1, 1)
        base = rng.uniform(74, 108)
        for k, r in enumerate((1.0, 1.47, 2.09, 2.56, 3.39, 4.63, 6.1)):
            x += sweep(rub, base * r * bend, 38 + 10 * k) * (0.86 ** k)
        x *= np.sin(np.pi * np.clip(u, 0, 1)) ** 0.55
        out("groan_%d" % (i + 1), reverb(peak(x), VALLEY, 0.42, 1.0), -19, -1.5, end=0.6)


def vents():
    for i in range(3):
        rng = np.random.default_rng(500 + i)
        length = rng.uniform(1.4, 2.1)
        n = seconds(length)
        t = np.arange(n) / SR
        env = (1 - np.exp(-t / 0.012)) * np.exp(-t / (length * 0.27))
        hiss = shaped_noise(n, 510 + i, slope(0.15, 700, 11000))
        x = sweep(hiss, 5200 * np.exp(-t / length * 1.1) + 900, 0.8) + 0.4 * sweep(hiss, 2100 * np.exp(-t / length * 0.7), 5.0)
        puff = thud(120, 60, 0.05, 0.4, i, 0.4)
        x = x * env
        add(x, puff, 0, 0.5)
        out("vent_%d" % (i + 1), reverb(peak(x), OPEN, 0.18, 1.0), -21, -3.0)


def idle():
    """The furnace and the slow clockwork behind it. Circular over 9 seconds."""
    length = 9.0
    n = seconds(length)
    t = np.arange(n) / SR
    whole = lambda f: round(f * length) / length  # a whole number of waves fits the loop
    hum = np.zeros(n)
    for f, g in ((41.0, 1.0), (41.45, 0.7), (61.6, 0.55), (82.2, 0.42), (123.1, 0.22), (164.7, 0.12), (246.5, 0.05)):
        hum += g * np.sin(2 * np.pi * whole(f) * t + f)
    hum *= 0.75 + 0.25 * np.sin(2 * np.pi * t * 2 / length)
    fire = shaped_noise(n, 600, slope(1.1, 45, 900)) * drift(n, 601, 3.0, 0.45, 1.0)
    x = 0.55 * hum + 0.55 * fire
    rng = np.random.default_rng(602)
    for k in range(12):
        tick = iron(118 if k % 2 else 93, 1.0, rng, 700, 0.75, 0.16)
        add(x, tick, seconds(length * k / 12), 0.16 if k % 2 else 0.24, wrap=True)
    out("idle", x, -21, -4, loop=True)


# --- Voice --------------------------------------------------------------------------------
def horns():
    """Seven pipes speak one after another over a struck bell: open fifths with a ninth,
    slowly beating. They fall silent one by one and leave the bell. No slide, no blare."""
    chords = (
        ((36.71, 1.0), (55.0, 0.9), (73.42, 0.95), (87.31, 0.5), (110.0, 0.62), (164.81, 0.42), (220.0, 0.2)),
        ((36.71, 1.0), (55.0, 0.85), (73.42, 0.9), (98.0, 0.55), (110.0, 0.55), (146.83, 0.42), (164.81, 0.26)),
        ((41.2, 1.0), (61.74, 0.9), (82.41, 0.9), (92.5, 0.42), (123.47, 0.6), (164.81, 0.38), (246.94, 0.18)),
    )
    for i, chord in enumerate(chords):
        rng = np.random.default_rng(700 + i)
        length = (6.6, 7.4, 5.6)[i]
        n = seconds(length + 2.0)
        t = np.arange(n) / SR
        x = np.zeros(n)
        order = rng.permutation(len(chord))
        for k, (f, g) in enumerate(chord):
            begin = 0.10 + 0.17 * k + rng.uniform(0, 0.05)
            stop = length - 0.16 * order[k] - 0.3
            rise = 0.42 - 0.03 * k
            env = np.clip((t - begin) / rise, 0, 1)
            env = env * env * (3 - 2 * env) * (1 - np.clip((t - stop) / 0.55, 0, 1)) ** 1.6
            # The wind sags while the pipe fills, and never stands quite still.
            wind = 1 - 0.012 * np.exp(-np.clip(t - begin, 0, None) / 0.18) + 0.0016 * drift(n, 710 + i * 9 + k, 3, -1, 1)
            for side, detune in ((0, 1.0), (1, 1 + rng.uniform(0.0035, 0.0062))):
                phase = 2 * np.pi * np.cumsum(f * detune * wind) / SR + rng.random() * 6
                pipe = np.zeros(n)
                for h in range(1, 15):
                    if f * h > 5200:
                        break
                    # Reedy: odd partials lead, brighter when the pipe is fully blown.
                    tone = (1.0 if h % 2 else 0.62) / h ** 1.05 * np.exp(-f * h / 1500)
                    pipe += tone * np.sin(phase * h + h * 0.7) * env ** (0.8 + 0.12 * h)
                x += pipe * g * (0.62 if side == 0 else 0.5)
            breath = bandpass(rng.normal(size=n), max(f * 2, 90), min(f * 14, 6000)) * env * 0.05 * g
            chiff = bandpass(rng.normal(size=n), 300, 2600) * np.exp(-((t - begin - 0.05) / 0.045) ** 2) * 0.12 * g
            x += breath + chiff
        bell = modes(((55.1, 5.0, 0.7), (110.3, 4.0, 1.0), (131.8, 2.8, 0.75), (165.4, 2.3, 0.5), (221.0, 2.0, 0.55), (276.0, 1.4, 0.3), (331.5, 1.1, 0.28), (442.0, 0.8, 0.2), (589.0, 0.5, 0.12)), length + 2.0, 1500, 720 + i)
        x = peak(x, -1) + 0.38 * np.pad(bell, (0, max(n - len(bell), 0)))[:n]
        x = soft_clip(x, 1.25)
        out("horn_%d" % (i + 1), reverb(peak(x), VALLEY, 0.5, 0.95), -15.5, -0.8, end=1.6, quality=0.55)


def small_works():
    for i in range(2):  # a slit takes fire
        rng = np.random.default_rng(800 + i)
        x = np.zeros(seconds(1.8))
        add(x, iron(rng.uniform(170, 210), 0.8, rng, 1700, 0.86, 0.2), 0, 0.5)
        t = t_of(1.5)
        whoomp = shaped_noise(len(t), 810 + i, slope(1.0, 50, 1800)) * (1 - np.exp(-t / 0.05)) * np.exp(-t / 0.33)
        add(x, whoomp, seconds(0.12), 0.75)
        add(x, thud(95, 48, 0.2, 0.9, i, 0.05), seconds(0.12), 0.6)
        out("slit_%d" % (i + 1), reverb(peak(x), OPEN, 0.25, 1.0), -20, -2.0)
    rng = np.random.default_rng(830)  # an arc lamp strikes
    x = np.zeros(seconds(2.2))
    add(x, iron(240, 0.8, rng, 3000, 0.9, 0.18), 0, 0.6)
    t = t_of(2.0)
    buzz = sum(np.sin(2 * np.pi * 100 * h * t + h) / h ** 0.8 for h in range(1, 18)) * (0.25 + 0.75 * np.exp(-t / 0.25)) * np.exp(-t / 0.9)
    crackle = highpass(rng.normal(size=len(t)) * (rng.random(len(t)) > 0.996), 1500) * np.exp(-t / 0.2) * 9
    add(x, 0.18 * buzz + crackle, seconds(0.08), 1.0)
    out("lamp", reverb(peak(x), OPEN, 0.2, 1.0), -22, -3.0)
    for i in range(2):  # the petals of the bell open or shut
        rng = np.random.default_rng(840 + i)
        x = np.zeros(seconds(3.0))
        for k in range(9):
            add(x, iron(rng.uniform(105, 125) * (1 + 0.02 * k), 0.9, rng, 1500, 0.84, 0.17), seconds(0.10 + 1.25 * (k / 9) ** 0.85), 0.5 + 0.03 * k)
        add(x, iron(82, 1.8, rng, 1100, 0.82, 0.6), seconds(1.42), 1.0)
        add(x, thud(110, 50, 0.16, 0.8, i, 0.2), seconds(1.42), 0.8)
        n = seconds(1.5)
        add(x, sweep(shaped_noise(n, 845 + i, slope(0.7, 150, 4000)), np.linspace(400, 1100, n), 1.5) * np.sin(np.pi * np.arange(n) / n), 0, 0.5)
        out("shutters_%d" % (i + 1), reverb(peak(x), OPEN, 0.28, 1.0), -19, -1.5)


# --- The ray -------------------------------------------------------------------------------------
def ray():
    length = 3.4
    n = seconds(length)
    t = np.arange(n) / SR
    u = t / length
    rng = np.random.default_rng(900)
    x = np.zeros(n)
    for k, (a, b) in enumerate(((46, 184), (69, 277), (92.3, 371), (138.6, 556), (185, 744), (277.5, 1114))):
        f = a * (b / a) ** (u ** 1.5) * (1 + 0.004 * np.sin(2 * np.pi * (3 + 9 * u) * t + k))
        x += np.sin(2 * np.pi * np.cumsum(f) / SR + k) * u ** (0.7 + 0.35 * k) / (1 + 0.42 * k)
    x *= 1 + 0.35 * u * np.sin(2 * np.pi * np.cumsum(9 + 34 * u ** 2) / SR)
    spark = np.zeros(n)
    for when in np.sort(rng.random(420) ** 0.45) * (length - 0.06):
        m = seconds(0.012)
        add(spark, highpass(rng.normal(size=m), 1800) * np.exp(-np.arange(m) / SR / 0.0016), seconds(when), rng.uniform(0.1, 0.5) * (when / length) ** 1.5)
    air = sweep(shaped_noise(n, 901, slope(0.5, 100, 9000)), 220 * (18 ** u), 1.3) * u ** 2.2
    x = 0.5 * x + 0.55 * air + 0.6 * spark
    x *= 1 - np.clip((t - (length - 0.07)) / 0.05, 0, 1)  # one held breath before it breaks out
    out("beam_charge", x, -18, -1.5, end=0.01)

    length = 4.0  # loop
    n = seconds(length)
    t = np.arange(n) / SR
    roar = shaped_noise(n, 910, slope(0.55, 90, 7000)) * (0.62 + 0.38 * np.sin(2 * np.pi * 50 * t) * drift(n, 911, 5, 0.3, 1))
    body = sum(g * np.sin(2 * np.pi * f * t + f) for f, g in ((55, 1.0), (55.25, 0.8), (110, 0.7), (165.25, 0.45), (220.5, 0.35), (330, 0.25), (440.5, 0.16), (661, 0.1)))
    tear = shaped_noise(n, 912, hump(2300, 0.35)) * drift(n, 913, 11, 0.0, 1.0, 2.5)
    x = 0.5 * roar + 0.34 * body + 0.35 * tear
    rng = np.random.default_rng(914)
    for k in range(90):
        m = seconds(0.02)
        add(x, highpass(rng.normal(size=m), 1200) * np.exp(-np.arange(m) / SR / 0.003), int(rng.integers(n)), rng.uniform(0.2, 1.1), wrap=True)
    out("beam_loop", soft_clip(peak(x), 1.4), -16, -2, loop=True)

    length = 2.4
    n = seconds(length)
    t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * np.cumsum(a * np.exp(-t * 1.5) + 22) / SR) / (1 + k) for k, a in enumerate((330, 497, 662))) * np.exp(-t / 0.5)
    x += sweep(shaped_noise(n, 920, slope(0.6, 80, 8000)), 5200 * np.exp(-t * 3.0) + 180, 1.0) * np.exp(-t / 0.28) * 1.2
    out("beam_stop", reverb(peak(x), VALLEY, 0.4, 1.0), -19, -1.5, end=0.6)
    for i in range(4):
        rng = np.random.default_rng(930 + i)
        x = np.zeros(seconds(1.9))
        add(x, thud(rng.uniform(110, 150), 44, 0.16, 0.9, i, 0.5), 0, 1.0)
        n = seconds(1.7)
        t = np.arange(n) / SR
        fizz = highpass(rng.normal(size=n) * (rng.random(n) > 0.93), 1400) * np.exp(-t / 0.4)
        add(x, fizz, seconds(0.02), 0.9)
        add(x, bandpass(rng.normal(size=n), 260, 4200) * np.exp(-t / 0.09), 0, 0.5)
        add(x, crumbs(1.0, rng, 24, 0.08, 1.0, 1.7), 0, 0.35)
        out("beam_impact_%d" % (i + 1), reverb(peak(x), OPEN, 0.25, 1.0), -19, -1.5)


# --- The ground ----------------------------------------------------------------------------------
def ground():
    length = 11.0  # loop
    n = seconds(length)
    deep = shaped_noise(n, 1000, slope(0.6, 18, 95, 3)) * drift(n, 1001, 1.2, 0.35, 1.0)
    grit = shaped_noise(n, 1002, slope(1.0, 90, 1100)) * drift(n, 1003, 2.6, 0.0, 1.0, 2.0)
    x = deep + 0.30 * grit
    rng = np.random.default_rng(1004)
    stones = crumbs(length - 0.7, rng, 240, 0.0, length - 0.7, 0.9, at=lambda r: r.random())
    add(x, stones, 0, 0.5, wrap=True)
    out("rumble", x, -17, -2, loop=True)
    for i in range(3):  # a single tremor
        rng = np.random.default_rng(1010 + i)
        length = rng.uniform(3.6, 5.0)
        n = seconds(length)
        t = np.arange(n) / SR
        env = np.clip(t / 0.7, 0, 1) ** 1.4 * np.exp(-np.clip(t - 0.7, 0, None) / 1.1)
        x = shaped_noise(n, 1020 + i, slope(0.5, 20, 120, 3)) * env + 0.25 * shaped_noise(n, 1030 + i, slope(1.0, 120, 1400)) * env ** 2
        add(x, crumbs(length - 0.8, rng, 60, 0.5, length - 0.8, 1.0), 0, 0.5)
        out("tremor_%d" % (i + 1), x, -18, -1.5, end=0.5)
    for i in range(4):  # soil and roots tear
        rng = np.random.default_rng(1040 + i)
        x = np.zeros(seconds(2.2))
        at = 0.0
        for k in range(rng.integers(5, 9)):
            m = seconds(0.25)
            snap = sweep(rng.normal(size=m) * np.exp(-np.arange(m) / SR / rng.uniform(0.004, 0.02)), rng.uniform(280, 1500), 3.0)
            add(x, snap, seconds(at), rng.uniform(0.6, 1.6))
            at += rng.exponential(0.09)
        add(x, thud(120, 46, 0.2, 1.0, i, 0.3), seconds(0.02), 0.8)
        add(x, dirt(1.6, 1050 + i, 80, 2600, 0.01, 0.3), 0, 0.4)
        add(x, crumbs(1.8, rng, 60, 0.1, 1.8, 1.2), 0, 0.5)
        out("crack_%d" % (i + 1), reverb(peak(x), OPEN, 0.2, 1.0), -19, -1.2)
    for i in range(4):  # a slab goes down the shaft
        rng = np.random.default_rng(1060 + i)
        x = np.zeros(seconds(4.6))
        add(x, dirt(3.0, 1070 + i, 40, 900, 0.09, 0.65), 0, 0.9)
        for k in range(rng.integers(4, 7)):
            add(x, thud(rng.uniform(70, 120), rng.uniform(30, 44), 0.25, 1.2, i * 9 + k, 0.35), seconds(0.15 + 1.7 * rng.random() ** 1.3), rng.uniform(0.4, 1.0))
        add(x, crumbs(3.6, rng, 210, 0.02, 3.6, 0.8), 0, 0.55)
        out("collapse_%d" % (i + 1), soft_clip(reverb(peak(x), SHAFT, 0.35, 1.0), 1.2), -17, -1.0, end=0.5)
    for i in range(3):  # clods rain down
        rng = np.random.default_rng(1080 + i)
        x = crumbs(3.4, rng, 230, 0.0, 3.4, rng.uniform(0.8, 1.1), at=lambda r: r.random() ** 1.4)
        add(x, dirt(3.0, 1090 + i, 200, 3500, 0.15, 0.9), 0, 0.12)
        out("debris_%d" % (i + 1), x, -21, -2.0, end=0.4)
    for i in range(4):  # something strikes iron, deep below
        rng = np.random.default_rng(1100 + i)
        x = np.zeros(seconds(3.4))
        base = rng.uniform(56, 71)
        for k, when in enumerate((0.0, rng.uniform(0.34, 0.5), rng.uniform(1.0, 1.3))[: 2 + i % 2]):
            add(x, iron(base, 3.0, rng, 380, 0.72, 1.5), seconds(when), (1.0, 0.55, 0.8)[k])
            add(x, thud(60, 34, 0.14, 0.6, i + k, 0.1), seconds(when), 0.6)
        out("knock_%d" % (i + 1), reverb(lowpass(peak(x), 330), SHAFT, 0.6, 0.8), -20, -2.0, end=0.8)


# id: (files, volume dB, unit size m, max distance m, other fields)
BANK = {
    "machine_step": ("step_?", 5, 56, 900, {"travel_delay": True, "distance_cutoff_hz": 3200, "max_voices": 5, "priority": 8, "pitch_jitter": 0.06}),
    "machine_step_far": ("step_far_?", 3, 180, 3400, {"travel_delay": True, "distance_cutoff_hz": 1200, "max_voices": 4, "priority": 6, "pitch_jitter": 0.06, "caption": "[something heavy walks in the distance]"}),
    "machine_horn": ("horn_?", 6, 330, 8000, {"travel_delay": True, "distance_cutoff_hz": 2400, "max_voices": 3, "priority": 10, "volume_jitter_db": 0.0, "pitch_jitter": 0.0, "caption": "[a deep call of seven pipes rolls over the valley]"}),
    "machine_servo": ("servo_?", -4, 26, 380, {"distance_cutoff_hz": 3600, "max_voices": 5, "priority": 4, "pitch_jitter": 0.09}),
    "machine_groan": ("groan_?", -3, 52, 900, {"distance_cutoff_hz": 2600, "max_voices": 3, "priority": 6, "pitch_jitter": 0.07, "caption": "[metal groans]"}),
    "machine_idle": ("idle", -3, 26, 330, {"distance_cutoff_hz": 1600, "max_voices": 3, "priority": 5, "volume_jitter_db": 0.0, "pitch_jitter": 0.0}),
    "machine_vent": ("vent_?", -5, 24, 330, {"distance_cutoff_hz": 6000, "max_voices": 3, "priority": 3}),
    "machine_slit": ("slit_?", 1, 46, 700, {"distance_cutoff_hz": 2800, "max_voices": 3, "priority": 6}),
    "machine_lamp": ("lamp", 0, 40, 600, {"distance_cutoff_hz": 4500, "max_voices": 2, "priority": 6, "caption": "[a lamp strikes]"}),
    "machine_shutters": ("shutters_?", 2, 48, 700, {"distance_cutoff_hz": 3400, "max_voices": 2, "priority": 8, "caption": "[iron petals open]"}),
    "machine_knock": ("knock_?", 2, 60, 900, {"distance_cutoff_hz": 700, "max_voices": 3, "priority": 7, "caption": "[knocking far below]"}),
    "beam_charge": ("beam_charge", 3, 62, 1100, {"distance_cutoff_hz": 5200, "max_voices": 2, "priority": 9, "volume_jitter_db": 0.0, "pitch_jitter": 0.0, "caption": "[a rising hum]"}),
    "beam_loop": ("beam_loop", 4, 72, 1500, {"distance_cutoff_hz": 4200, "max_voices": 2, "priority": 9, "volume_jitter_db": 0.0, "pitch_jitter": 0.0, "caption": "[the ray roars]"}),
    "beam_stop": ("beam_stop", 1, 60, 1100, {"distance_cutoff_hz": 4200, "max_voices": 2, "priority": 7}),
    "beam_impact": ("beam_impact_?", 0, 34, 700, {"distance_cutoff_hz": 4200, "max_voices": 4, "priority": 6, "pitch_jitter": 0.1}),
    "ground_rumble": ("rumble", 2, 60, 1100, {"distance_cutoff_hz": 700, "max_voices": 3, "priority": 8, "volume_jitter_db": 0.0, "pitch_jitter": 0.0, "caption": "[the ground rumbles]"}),
    "ground_rumble_hit": ("tremor_?", 2, 60, 1000, {"distance_cutoff_hz": 900, "max_voices": 2, "priority": 7, "caption": "[a tremor]"}),
    "ground_crack": ("crack_?", 1, 38, 700, {"travel_delay": True, "distance_cutoff_hz": 3600, "max_voices": 5, "priority": 6, "pitch_jitter": 0.1, "caption": "[the ground cracks]"}),
    "ground_collapse": ("collapse_?", 3, 48, 900, {"travel_delay": True, "distance_cutoff_hz": 2600, "max_voices": 5, "priority": 7, "pitch_jitter": 0.1}),
    "debris_fall": ("debris_?", -2, 26, 420, {"distance_cutoff_hz": 4200, "max_voices": 4, "priority": 4, "pitch_jitter": 0.08}),
}
LOOPS = ("idle", "beam_loop", "rumble")


def bank():
    import glob
    ids, external, entries = {}, [], []
    for name, (pattern, volume, unit, reach, extra) in BANK.items():
        streams = []
        for path in sorted(glob.glob(os.path.join(AUDIO, "tripod", pattern + ".ogg"))):
            ids[path] = "s%d" % (len(ids) + 1)
            external.append('[ext_resource type="AudioStream" path="res://%s" id="%s"]' % (os.path.relpath(path, ROOT), ids[path]))
            streams.append('ExtResource("%s")' % ids[path])
        assert streams, name
        lines = ['[sub_resource type="Resource" id="%s"]' % name, 'script = ExtResource("entry")', "streams = Array[AudioStream]([%s])" % ", ".join(streams),
                 "volume_db = %.1f" % volume, 'bus = &"Machines"', "unit_size = %.1f" % unit, "near_db = 5.0", "max_distance = %.1f" % reach]
        for key, value in extra.items():
            text = '"%s"' % value if isinstance(value, str) else str(value).lower() if isinstance(value, bool) else str(value if key in ("max_voices", "priority") else float(value))
            lines.append("%s = %s" % (key, text))
        entries.append("\n".join(lines))
    head = ['[gd_resource type="Resource" script_class="SoundBank" load_steps=%d format=3]' % (len(external) + len(entries) + 3), "",
            '[ext_resource type="Script" path="res://scripts/systems/sound_bank.gd" id="bank"]', '[ext_resource type="Script" path="res://scripts/systems/sound_entry.gd" id="entry"]'] + external
    body = ",\n".join('&"%s": SubResource("%s")' % (name, name) for name in BANK)
    with open(os.path.join(AUDIO, "banks", "tripod.tres"), "w") as f:
        f.write("\n".join(head) + "\n\n" + "\n\n".join(entries) + '\n\n[resource]\nscript = ExtResource("bank")\nentries = Dictionary[StringName, ExtResource("entry")]({\n' + body + "\n})\n")
    for name in LOOPS:
        path = os.path.join(AUDIO, "tripod", name + ".ogg")
        target = path + ".import"
        if os.path.exists(target):
            text = open(target).read().replace("loop=false", "loop=true")
        else:
            text = '[remap]\n\nimporter="oggvorbisstr"\ntype="AudioStreamOggVorbis"\n\n[deps]\n\nsource_file="res://%s"\n\n[params]\n\nloop=true\nloop_offset=0.0\nbpm=0.0\nbeat_count=0\nbar_beats=4\n' % os.path.relpath(path, ROOT)
        open(target, "w").write(text)
    size = sum(os.path.getsize(p) for p in glob.glob(os.path.join(AUDIO, "tripod", "*.ogg")))
    print("bank: %d ids, %d files, %.2f MB" % (len(BANK), len(external), size / 1e6))


for group in (steps, servos, groans, vents, idle, horns, small_works, ray, ground):
    if wants(group.__name__):
        group()
        print(group.__name__)
bank()
