"""Cars: engines, tyres, doors, horns, blows.

An engine is a row of pressure pulses, one for each cylinder that fires, sent through the pipes of its
exhaust. No cylinder is quite like the next, so the row limps a little; that is what makes an engine of
an old small car. With the pedal down the pulses are sharper and the intake roars in their rhythm. The
loops turn at 2000 revolutions a minute, which makes a working cycle exactly 2880 samples long.
"""
import sys

import numpy as np
from scipy.fft import irfft as inverse, rfft as forward

from make_houses import IRON, PANE, bump, creak, knock, off, rustle, t_of
from synth import *

CYCLE = 2880
CYCLES = 48
YARD = space(0.8, 71, 0.5, 3000, 0.012, [(0.05, 0.5, 0.01, 3600)], width=0.4)
SHEET = ((122, 0.060, 1.0), (187, 0.055, 0.9), (291, 0.048, 0.8), (437, 0.040, 0.6), (668, 0.030, 0.5), (1040, 0.022, 0.35), (1730, 0.014, 0.25), (2900, 0.008, 0.15))

# cylinders, pipes of the exhaust (Hz, decay s, gain), unevenness, clatter, loudness of the valves
KINDS = {
    "car": (4, ((92, 0.012, 0.55), (171, 0.012, 0.9), (318, 0.010, 1.0), (540, 0.007, 0.95), (870, 0.005, 0.75), (1420, 0.0035, 0.5)), 0.10, 0.0, 0.055),
    "van": (4, ((70, 0.016, 0.6), (128, 0.015, 0.95), (241, 0.013, 1.0), (396, 0.010, 0.9), (655, 0.006, 0.65), (1080, 0.004, 0.42)), 0.18, 0.06, 0.05),
    "diesel": (6, ((62, 0.018, 0.6), (112, 0.016, 0.9), (205, 0.014, 1.0), (352, 0.010, 0.85), (590, 0.006, 0.6), (960, 0.004, 0.4)), 0.12, 0.62, 0.07),
}


def around(train, ir):
    """Every event of a loop answered by the same response, round the ends."""
    n = len(train)
    folded = np.zeros(n)
    for start in range(0, len(ir), n):
        folded[:len(ir[start:start + n])] += ir[start:start + n]
    return inverse(forward(train) * forward(folded), n)


def pulse(sharp):
    t = t_of(0.03)
    push = (1 - np.exp(-t / (0.0002 / sharp))) * np.exp(-t / (0.0011 / sharp))
    return push - 0.30 * np.exp(-((t - 0.0042) / 0.0015) ** 2)


def pipes(table):
    t = t_of(0.16)
    return sum(g * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, d, g in table)


def engine(kind, pulls, seed):
    cylinders, exhaust, uneven, clatter, valves = KINDS[kind]
    rng = np.random.default_rng(seed)
    n = CYCLE * CYCLES
    fires, ticks, knocks = np.zeros(n), np.zeros(n), np.zeros(n)
    strength = 1 + uneven * rng.normal(size=cylinders)
    early = rng.normal(size=cylinders) * 9 * uneven / 0.1
    for c in range(CYCLES):
        for k in range(cylinders):
            at = int(c * CYCLE + (k * CYCLE) / cylinders + early[k] + rng.normal() * (3 if pulls else 7)) % n
            fires[at] += strength[k] * (1 + (0.035 if pulls else 0.09) * rng.normal())
            knocks[at] += abs(rng.normal(1, 0.35)) * strength[k]
        for v in range(cylinders * 2):
            ticks[int(c * CYCLE + v * CYCLE / (cylinders * 2) + 90 + rng.normal() * 4) % n] += 0.6 + 0.4 * ((v * 7) % 5) / 4
    x = around(fires, pulse(1.7 if pulls else 1.0))
    wet = around(x, pipes(exhaust))
    x = wet / np.std(wet) + 0.30 * x / np.std(x)
    x = x / np.std(x)
    x = soft_clip(x * (0.95 if pulls else 0.5), 1.5) / 0.6
    # Air rushes in with every stroke.
    air = around(fires, (lambda t: (t / 0.0035) * np.exp(1 - t / 0.0035))(t_of(0.03)))
    air = np.clip(air / np.max(air), 0, 1) ** 1.3
    noise = shaped_noise(n, seed + 1, lambda f: slope(0.75, 160, 5200)(f) * (1 + 2.2 * hump(410, 0.35)(f) + 1.3 * hump(980, 0.3)(f)))
    x += noise * air * (1.15 if pulls else 0.30)
    tick = highpass(np.pad(modes(off(((2500, 0.0011, 1.0), (3900, 0.0008, 0.8), (6100, 0.0005, 0.5)), 1.0, seed + 2), 0.012, 9000, seed + 3), (0, 400)), 900)
    x += around(ticks, tick / np.max(np.abs(tick))) * valves * 9
    if clatter:
        # Diesel burns with a blow: iron rings at every one.
        blow = modes(off(((1150, 0.0030, 1.0), (1820, 0.0024, 0.9), (2700, 0.0016, 0.6), (4200, 0.0009, 0.3)), 1.0, seed + 4), 0.03, 6000, seed + 5)
        x += around(knocks, blow / np.max(np.abs(blow))) * clatter * (2.6 if pulls else 2.1)
    t = np.arange(n) / SR
    whine = np.sin(2 * np.pi * SR / CYCLE * 2 * 19 * t) + 0.5 * np.sin(2 * np.pi * SR / CYCLE * 2 * 31 * t)
    x += whine * (0.05 if pulls else 0.035) * drift(n, seed + 6, 2, 0.5, 1.0)
    x += 0.10 * np.sin(2 * np.pi * SR / CYCLE * 2 * t) + 0.18 * shaped_noise(n, seed + 7, slope(1.0, 90, 1500))
    # The seam of the loop lies between two strokes.
    x = np.roll(x, -int(0.8 * CYCLE / cylinders))
    return level(circular_filter(x, lambda f: slope(0.0, 34, 7800 if pulls else 6500)(f) * (1 + 0.8 * hump(480, 0.8)(f))), -19 if pulls else -23, -2)


def turning(kind, plan, seed, sharp=1.0):
    """Single strokes of an engine whose pace changes: plan is (seconds, revolutions a minute, strength)."""
    cylinders, exhaust, uneven, clatter, valves = KINDS[kind]
    rng = np.random.default_rng(seed)
    when, revs, power = (np.array(c, float) for c in zip(*plan))
    n = seconds(when[-1])
    t = np.arange(n) / SR
    turns = np.cumsum(np.interp(t, when, revs) / 120 * cylinders) / SR
    hits = np.flatnonzero(np.diff(np.floor(turns)) > 0)
    train = np.zeros(n)
    for h in hits:
        train[h] = np.interp(h / SR, when, power) * (1 + (uneven + 0.12) * rng.normal())
    wet = signal.fftconvolve(train, signal.fftconvolve(pulse(sharp), pipes(exhaust) + np.pad([3.0], (0, seconds(0.16) - 1))))[:n]
    tick = highpass(np.pad(modes(((2500, 0.0011, 1.0), (3900, 0.0008, 0.8)), 0.012, 9000, seed), (0, 400)), 900)
    out = wet / (np.max(np.abs(wet)) + 1e-9) + 0.10 * signal.fftconvolve(train, tick / np.max(np.abs(tick)))[:n]
    if clatter > 0.3:
        blow = modes(((1150, 0.0030, 1.0), (1820, 0.0024, 0.9), (2700, 0.0016, 0.6)), 0.03, 6000, seed)
        out += 0.4 * signal.fftconvolve(train, blow / np.max(np.abs(blow)))[:n]
    return out


def starter(length, seed, tired=0.0):
    """The little motor that turns the big one, bogging down at every compression."""
    n = seconds(length)
    t = np.arange(n) / SR
    pace = 5.6 - 2.4 * tired * t / length
    beat = 0.5 - 0.5 * np.cos(2 * np.pi * np.cumsum(pace) / SR)
    f = (365 - 95 * beat) * (1 - 0.25 * tired * t / length)
    phase = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(phase * h + h) / h ** 0.9 for h in (1, 2, 3, 4, 6, 9)) * (0.55 + 0.45 * beat)
    x += 0.9 * bandpass(np.random.default_rng(seed).normal(size=n), 700, 4200) * (0.35 + 0.65 * beat)
    chug = shaped_noise(n, seed + 1, slope(1.3, 45, 700)) * beat ** 3
    return (x / np.std(x) * 0.5 + chug * 0.8) * np.clip(t / 0.03, 0, 1) * np.clip((length - t) / 0.05, 0, 1)


def outside(x, rms, top=-2, wet=0.22, end=0.15):
    return fade(level(reverb(peak(x), YARD, wet, 0.95).mean(axis=1), rms, top), 0.001, end)


def engine_start(i):
    x = np.zeros(seconds(2.3))
    add(x, peak(knock(IRON, 1500 + i, 0.6, 3000), -1), 0, 0.3)
    turn = (0.62, 0.85)[i]
    add(x, peak(starter(turn, 1510 + i), -1), seconds(0.03), 0.42)
    runs = turning("car", [(0.0, 260, 0.35), (0.25, 620, 0.9), (0.55, 1500, 1.0), (0.95, 1250, 0.6), (1.5, 850, 0.35)], 1520 + i, 1.4)
    add(x, runs * np.clip((1.5 - np.arange(len(runs)) / SR) / 0.5, 0, 1), seconds(turn - 0.06), 0.8)
    return outside(x, -20)


def engine_fail(i):
    x = np.zeros(seconds(2.3))
    add(x, peak(starter(1.75, 1550 + i, 1.0), -1), 0, 0.5)
    cough = turning("car", [(0.0, 180, 1.0), (0.3, 120, 0.7), (0.45, 60, 0.3)], 1560 + i, 1.2)
    add(x, cough, seconds((1.05, 1.32)[i]), 0.6)
    add(x, peak(knock(IRON, 1570 + i, 0.55, 2600), -1), seconds(1.78), 0.3)
    return outside(x, -22)


def engine_stop(i):
    x = np.zeros(seconds(1.3))
    add(x, turning("car", [(0.0, 800, 0.8), (0.18, 620, 0.55), (0.5, 210, 0.6), (0.72, 60, 0.5)], 1580 + i, 0.9), 0, 0.8)
    add(x, bump(58, 0.06, 1590 + i), seconds(0.66), 0.6)
    for k in range(4):
        add(x, peak(knock(IRON, 1595 + i * 5 + k, 0.7, 4000), -1), seconds(0.64 + 0.045 * k), 0.12)
    return outside(x, -24)


# --- Tyres and air --------------------------------------------------------------------------------

def stones(n, seed, count, low, high, life, power=3.0):
    rng = np.random.default_rng(seed)
    x = np.zeros(n)
    for _ in range(count):
        f = low * (high / low) ** rng.random()
        d = life * rng.uniform(0.5, 1.6)
        t = np.arange(seconds(d * 6)) / SR
        add(x, (np.sin(2 * np.pi * f * t + rng.random() * 6) + 0.6 * rng.normal(size=len(t))) * np.exp(-t / d), int(rng.integers(n)), rng.random() ** power, True)
    return x


def tyre_roll_asphalt():
    n = seconds(3.2)
    x = shaped_noise(n, 1601, lambda f: slope(0.55, 110, 5200)(f) * (1 + 1.5 * hump(880, 0.4)(f)))
    return level(x * drift(n, 1602, 6, 0.86, 1.0), -24, -6)


def tyre_roll_gravel():
    n = seconds(3.6)
    bed = shaped_noise(n, 1611, slope(0.9, 80, 3000)) * drift(n, 1612, 12, 0.6, 1.0)
    crunch = stones(n, 1613, 5200, 1100, 6800, 0.0018)
    under = np.zeros(n)
    for k in range(26):  # stones that fly against the sill
        add(under, peak(knock(SHEET, 1620 + k, 2.2, 4200), -1), int(np.random.default_rng(1620 + k).integers(n)), 0.5 * np.random.default_rng(k).random(), True)
    return level(bed / np.std(bed) * 0.5 + crunch / np.std(crunch) + under * 1.6, -21, -3)


def tyre_roll_grass():
    n = seconds(3.6)
    x = shaped_noise(n, 1631, slope(0.8, 140, 4600)) * drift(n, 1632, 13, 0.35, 1.0, 1.4)
    bumps = np.zeros(n)
    rng = np.random.default_rng(1633)
    for _ in range(24):
        add(bumps, bump(rng.uniform(48, 80), 0.05, int(rng.integers(9999))), int(rng.integers(n)), rng.uniform(0.3, 1.0), True)
    return level(x + bumps * 1.6, -24, -4)


def tyre_skid():
    """Rubber that sticks and lets go some hundred times a second, four wheels never in tune."""
    n = seconds(3.0)
    x = np.zeros(n)
    for k, (f, g) in enumerate(((655, 1.0), (742, 0.8), (908, 0.6), (1210, 0.3))):
        cycles = round(f * n / SR)
        wander = (drift(n, 1640 + k, 7) - 0.5) * 0.055
        wander -= wander.mean()
        phase = 2 * np.pi * (cycles * np.arange(n) / n + np.cumsum(wander) * f / SR)
        x += g * sum(np.sin(phase * h + h * k) / h ** 1.35 for h in range(1, 8)) * drift(n, 1650 + k, 6, 0.35, 1.0)
    hiss = shaped_noise(n, 1660, lambda f: slope(0.2, 500, 7000)(f) * (1 + hump(1500, 0.5)(f)))
    return level(x / np.std(x) + 0.5 * hiss * drift(n, 1661, 9, 0.6, 1.0), -21, -3)


def tyre_skid_loose():
    n = seconds(3.2)
    slides = shaped_noise(n, 1671, lambda f: slope(0.45, 220, 7500)(f) * (1 + 0.8 * hump(1900, 0.6)(f))) * drift(n, 1672, 11, 0.5, 1.0)
    return level(slides + 0.8 * (lambda s: s / np.std(s))(stones(n, 1673, 6000, 900, 7000, 0.0016, 2.4)), -20, -3)


def car_wind():
    n = seconds(4.0)
    x = shaped_noise(n, 1681, lambda f: slope(0.95, 120, 5200)(f) * (1 + 0.9 * hump(620, 0.35)(f))) * drift(n, 1682, 2.5, 0.7, 1.0)
    whistle = sweep(shaped_noise(n, 1683, slope(0.2, 600, 4000)), 1150 + 220 * drift(n, 1684, 1.2), 14, loop=True)
    return level(x + 0.35 * whistle / np.std(whistle) * drift(n, 1685, 1.5, 0.2, 1.0), -24, -6)


# --- Doors, levers, horns -------------------------------------------------------------------------

def car_door_open(i):
    x = np.zeros(seconds(0.9))
    add(x, peak(knock(IRON, 1700 + i, 0.72, 4600), -1), 0, 0.5)
    add(x, peak(knock(SHEET, 1705 + i, 1.5, 2600), -1), seconds(0.035), 0.75)
    add(x, bump(110, 0.03, 1710 + i, 0.2), seconds(0.035), 0.4)
    add(x, peak(creak(0.4, 1715 + i, 60, 260, IRON, 0.42, 0.4), -1), seconds(0.12), 0.16)
    return outside(x, -23, -3)


def car_door_close(i):
    x = np.zeros(seconds(0.9))
    add(x, bump((84, 76, 92)[i], 0.055, 1720 + i), seconds(0.02), 1.0)
    add(x, peak(knock(SHEET, 1725 + i, (1.0, 0.92, 1.08)[i], 2300), -1), seconds(0.02), 0.85)
    add(x, peak(knock(IRON, 1730 + i, 0.66, 3600), -1), seconds(0.032), 0.4)
    for k in range(5):
        add(x, peak(knock(PANE, 1735 + i * 7 + k, 0.8, 4200), -1), seconds(0.03 + 0.024 * k), 0.12 * 0.7 ** k)
    return outside(x, -20, -2)


def horn(notes, length, rasp, seed):
    """A steel disc driven far beyond a sine, once for each note."""
    n = seconds(length)
    t = np.arange(n) / SR
    env = np.clip(t / 0.018, 0, 1) * np.clip((length - t) / 0.035, 0, 1)
    x = np.zeros(n)
    for k, (f, g) in enumerate(notes):
        phase = 2 * np.pi * np.cumsum(f * (1 - 0.03 * np.exp(-t / 0.02)) * (1 + 0.002 * np.sin(2 * np.pi * 7 * t))) / SR
        x += g * np.tanh(rasp * np.sin(phase) + 0.9 * rasp * np.sin(2 * phase + 0.6 + k) * 0.5)
    x = x * env
    bell = 1 + 0 * t
    x = sum(sweep(x, f * bell, q) * g for f, q, g in ((notes[0][0] * 2.2, 1.6, 1.0), (1650, 2.2, 1.1), (2900, 2.4, 0.6))) + 0.35 * x
    out = np.zeros(seconds(length + 0.35))
    add(out, x / np.max(np.abs(x)), 0, 1.0)
    return fade(level(reverb(out, YARD, 0.25, 0.95).mean(axis=1), -14, -2), 0.001, 0.2)


def handbrake():
    x = np.zeros(seconds(0.7))
    for k in range(8):
        add(x, peak(knock(IRON, 1760 + k, 0.8 + 0.02 * k, 5200), -1), seconds(0.02 + 0.036 * k), 0.4 + 0.05 * k)
    add(x, peak(creak(0.32, 1770, 60, 160, IRON, 0.35), -1), 0, 0.2)
    add(x, bump(120, 0.03, 1771, 0.2), seconds(0.33), 0.4)
    return outside(x, -24, -4, 0.12)


def gear_shift(i):
    x = np.zeros(seconds(0.45))
    add(x, bump(105, 0.026, 1780 + i, 0.2), seconds(0.0), 0.6)
    add(x, peak(knock(IRON, 1785 + i, 0.42, 2400), -1), seconds(0.0), 0.4)
    add(x, bump(92, 0.03, 1790 + i, 0.2), seconds(0.10 + 0.02 * i), 0.8)
    add(x, peak(knock(IRON, 1795 + i, 0.36, 2100), -1), seconds(0.10 + 0.02 * i), 0.5)
    return outside(x, -25, -5, 0.1)


def indicator():
    x = np.zeros(seconds(0.12))
    add(x, peak(knock(IRON, 1800, 1.1, 7000), -1), 0, 0.7)
    add(x, peak(knock(((420, 0.012, 1.0), (760, 0.008, 0.7)), 1801, 1.0, 2600), -1), 0, 0.6)
    return fade(level(x, -26, -8), 0.001, 0.03)


# --- Blows ----------------------------------------------------------------------------------------

def crumple(length, seed, count, by=1.0):
    """Sheet steel that folds: many small panels struck one after another."""
    rng = np.random.default_rng(seed)
    x = np.zeros(seconds(length + 0.3))
    for _ in range(count):
        at = length * rng.random() ** 1.9
        add(x, peak(knock(SHEET, int(rng.integers(1 << 30)), by * rng.uniform(0.8, 2.6), 5200), -1), seconds(at), rng.random() ** 1.6 * (1 - at / length) ** 0.7)
    return x


def shards(seed, count, length):
    rng = np.random.default_rng(seed)
    x = np.zeros(seconds(length + 0.3))
    for _ in range(count):
        at = length * rng.random() ** 1.5
        add(x, peak(knock(PANE, int(rng.integers(1 << 30)), rng.uniform(1.0, 2.2), 11000), -1), seconds(at), rng.random() ** 2.4 * (1 - at / length))
    return x


def car_crash_light(i):
    x = np.zeros(seconds(1.1))
    add(x, bump((98, 88, 112)[i], 0.05, 1810 + i), 0, 0.9)
    add(x, peak(crumple(0.16, 1815 + i, 14), -1), 0, 0.85)
    add(x, peak(shards(1820 + i, 10, 0.4), -1), seconds(0.03), 0.14)
    return outside(x, -19, -2, 0.3)


def car_crash_heavy(i):
    x = np.zeros(seconds(2.4))
    add(x, bump((54, 48, 60)[i], 0.13, 1830 + i, 0.8), 0, 1.0)
    add(x, peak(shaped_noise(seconds(0.7), 1835 + i, slope(0.9, 60, 4200)) * np.exp(-t_of(0.7) / 0.12), -1), 0, 0.7)
    add(x, peak(crumple(0.55, 1840 + i, 90, 0.8), -1), 0, 0.95)
    add(x, peak(shards(1845 + i, 70, 1.3), -1), seconds(0.06), 0.34)
    for k in range(4):  # something rolls away
        add(x, peak(knock(IRON, 1850 + i * 5 + k, 0.5, 3600), -1), seconds(0.8 + 0.21 * k * (0.9 ** k)), 0.16 * 0.75 ** k)
    return outside(x, -16, -1, 0.35, 0.4)


def car_scrape(i):
    n = seconds(1.0)
    u = np.linspace(0, 1, n)
    base = shaped_noise(n, 1860 + i, slope(0.35, 260, 8000)) * drift(n, 1865 + i, 45, 0.15, 1.0, 1.5)
    x = sum(sweep(base, f * (1 + 0.08 * (drift(n, 1870 + i + int(f), 6) - 0.5)), 9) * g for f, g in ((520, 0.9), (1180, 1.0), (2050, 0.8), (3400, 0.6)))
    x = (x / np.std(x) + 0.5 * base) * np.sin(np.pi * u ** 0.5) ** 0.8
    return outside(x, -20, -3)


def car_splash(i):
    from make_houses import drops
    n = seconds(1.3)
    t = np.arange(n) / SR
    x = shaped_noise(n, 1880 + i, slope(0.55, 180, 7000)) * (1 - np.exp(-t / 0.02)) * np.exp(-t / (0.26 + 0.08 * i))
    y = np.zeros(seconds(1.6))
    add(y, peak(x, -1), 0, 0.8)
    add(y, bump(70, 0.07, 1885 + i), 0, 0.5)
    add(y, peak(drops(np.random.default_rng(1890 + i), 240, 1.2, 500, 3000), -1), seconds(0.06), 0.35)
    return outside(y, -20, -3)


def suspension_knock(i):
    x = np.zeros(seconds(0.6))
    add(x, bump((74, 66, 83)[i], 0.045, 1900 + i), 0, 1.0)
    add(x, peak(knock(SHEET, 1905 + i, 0.9, 1100), -1), seconds(0.004), 0.45)
    add(x, peak(creak(0.22, 1910 + i, 90, 240, IRON, 0.3), -1), seconds(0.05), 0.10)
    return outside(x, -22, -3, 0.12)


def main():
    jobs = {}
    for k, kind in enumerate(KINDS):
        jobs[f"cars/engine_{kind}_loop"] = lambda kind=kind, k=k: engine(kind, False, 1400 + k * 20)
        jobs[f"cars/engine_{kind}_load_loop"] = lambda kind=kind, k=k: engine(kind, True, 1400 + k * 20)
    for make, count in ((engine_start, 2), (engine_fail, 2), (engine_stop, 2), (car_door_open, 2), (car_door_close, 3), (gear_shift, 3), (car_crash_light, 3),
                        (car_crash_heavy, 3), (car_scrape, 2), (car_splash, 2), (suspension_knock, 3)):
        for i in range(count):
            jobs[f"cars/{make.__name__}_{i + 1}"] = lambda make=make, i=i: make(i)
    for make in (tyre_roll_asphalt, tyre_roll_gravel, tyre_roll_grass, tyre_skid, tyre_skid_loose, car_wind, handbrake, indicator):
        jobs[f"cars/{make.__name__}"] = make
    jobs |= {
        "cars/horn_a": lambda: horn(((349, 1.0), (440, 0.9)), 0.62, 3.2, 1740),
        "cars/horn_b": lambda: horn(((233, 1.0), (294, 0.95)), 0.85, 4.0, 1741),
        "cars/horn_c": lambda: horn(((466, 1.0),), 0.42, 2.6, 1742),
    }
    for name, job in jobs.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(name + ".ogg", job(), 0.45 if "loop" in name else 0.4)
    print("cars done")


if __name__ == "__main__":
    main()
