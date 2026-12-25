"""What houses say: doors, cupboards, drawers, switches, water in pipes, a clock, a refrigerator, a
set without a picture, stairs, curtains, a sofa, rattling panes, and a house on fire.

A door is a latch, a dry hinge that sticks and slips, and a panel that booms; the same three parts
make cupboards and stairs. Everything is mono, with a breath of the room it stands in.
"""
import sys

import numpy as np

from synth import *

PANEL = ((92, 0.075, 1.0), (141, 0.060, 0.8), (203, 0.050, 0.7), (318, 0.036, 0.5), (466, 0.026, 0.35), (690, 0.017, 0.2), (1120, 0.010, 0.15))
SMALL = ((235, 0.034, 1.0), (392, 0.026, 0.8), (585, 0.019, 0.55), (910, 0.012, 0.4), (1480, 0.007, 0.28), (2300, 0.004, 0.16))
IRON = ((1180, 0.020, 0.8), (1930, 0.016, 1.0), (2870, 0.012, 0.8), (4150, 0.008, 0.5), (6100, 0.005, 0.3))
HINGE = ((430, 0.016, 1.0), (770, 0.012, 0.85), (1260, 0.008, 0.6), (2180, 0.005, 0.42), (3350, 0.003, 0.22))
PANE = ((930, 0.030, 0.9), (1510, 0.024, 1.0), (2390, 0.018, 0.8), (3480, 0.012, 0.6), (5200, 0.007, 0.35))
ROOM = space(0.55, 51, 0.42, 3600, 0.004, width=0.5)
HALL = space(0.9, 52, 0.75, 4200, 0.007, width=0.5)


def t_of(length):
    return np.arange(seconds(length)) / SR


def off(table, by, seed, spread=0.05):
    rng = np.random.default_rng(seed)
    return [(f * by * rng.uniform(1 - spread, 1 + spread), d * rng.uniform(0.85, 1.2), g * rng.uniform(0.75, 1.2)) for f, d, g in table]


def knock(table, seed, by=1.0, hard=4000, length=None):
    table = off(table, by, seed)
    return modes(table, length or max(d for _, d, _ in table) * 7, hard, seed)


def bump(pitch, decay, seed, length=0.4):
    rng = np.random.default_rng(seed)
    t = t_of(length)
    return np.sin(2 * np.pi * np.cumsum(pitch * (1 + 0.7 * np.exp(-t / 0.012))) / SR) * np.exp(-t / decay) * (1 - np.exp(-t / 0.002)) \
        + 0.25 * lowpass(rng.normal(size=len(t)), 600) * np.exp(-t / (decay * 0.5))


def creak(length, seed, slow=34, quick=150, table=HINGE, by=1.0, rough=0.5):
    """It sticks and slips: a row of small knocks that runs faster and slower, through wood and iron."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    pace = slow * (quick / slow) ** drift(n, seed, 3.2 / max(length, 0.4), 0, 1, 1.3)
    hits = np.flatnonzero(np.diff(np.floor(np.cumsum(pace) / SR)) > 0)
    x = np.zeros(n)
    for h in hits:
        x[min(h + int(rng.normal() * 14), n - 1)] += rng.uniform(1 - rough, 1.0) * rng.choice([1.0, 0.75])
    body = knock(table, seed + 1, by, 5200, 0.12)
    out = signal.fftconvolve(x, body)[:n]
    u = np.linspace(0, 1, n)
    return out * np.sin(np.pi * u ** 0.8) ** 0.7 * drift(n, seed + 2, 5, 0.35, 1.0)


def rustle(length, seed, low=500, high=6000, busy=16):
    n = seconds(length)
    u = np.linspace(0, 1, n)
    x = shaped_noise(n, seed, slope(0.5, low, high)) * drift(n, seed + 1, busy, 0.15, 1.0, 2.0)
    return x * np.sin(np.pi * u ** 0.6) ** 1.2


def latch(seed, heavy=False):
    """Handle, spring and bolt: three small pieces of iron, a few hundredths of a second apart."""
    rng = np.random.default_rng(seed)
    x = np.zeros(seconds(0.32))
    for at, g, by in ((0.0, 0.5, 1.15), (rng.uniform(0.045, 0.07), 1.0, 0.92), (rng.uniform(0.10, 0.13), 0.6, 1.05)):
        add(x, knock(IRON, seed + int(at * 1000), by * (0.82 if heavy else 1.0), 6500), seconds(at), g)
        add(x, knock(SMALL, seed + 7 + int(at * 1000), 1.3, 2600), seconds(at), g * 0.5)
    return x


def inside(x, room=ROOM, wet=0.35, rms=-22, top=-3, end=0.12):
    return fade(level(reverb(peak(x), room, wet, 0.95).mean(axis=1), rms, top), 0.001, end)


# --- Doors ----------------------------------------------------------------------------------------

def door_open(i):
    s = 100 + i * 17
    x = np.zeros(seconds(1.5))
    add(x, peak(latch(s, True), -1), 0, 0.75)
    add(x, peak(knock(PANEL, s + 3, 1.05, 1500), -1), seconds(0.12), 0.34)
    long = (0.62, 0.85, 0.5)[i]
    add(x, peak(creak(long, s + 5, (30, 42, 26)[i], (120, 210, 90)[i], by=(1.0, 1.18, 0.88)[i]), -1), seconds(0.17), (0.34, 0.42, 0.2)[i])
    add(x, peak(rustle(0.7, s + 6, 120, 1400, 5), -1), seconds(0.16), 0.13)
    return inside(x, HALL, 0.3, -25, -3)


def door_close(i):
    s = 200 + i * 17
    x = np.zeros(seconds(1.1))
    add(x, peak(rustle(0.22, s, 90, 1300, 4), -1), 0, 0.22)
    if i != 1:
        add(x, peak(creak(0.2, s + 1, 60, 170), -1), 0, 0.10)
    add(x, bump((86, 78, 94)[i], 0.075, s + 2), seconds(0.18), 0.9)
    add(x, peak(knock(PANEL, s + 3, (1.0, 0.93, 1.07)[i], 2600), -1), seconds(0.18), 0.8)
    add(x, peak(latch(s + 4), -1), seconds(0.19), 0.42)
    for k in range(3):  # the frame answers
        add(x, peak(knock(SMALL, s + 9 + k, 0.8, 1900), -1), seconds(0.23 + 0.035 * k), 0.16 / (k + 1))
    return inside(x, HALL, 0.42, -21, -2)


def door_locked(i):
    s = 300 + i * 17
    rng = np.random.default_rng(s)
    x = np.zeros(seconds(0.95))
    at = 0.0
    for k in range(3 + i):
        add(x, peak(latch(s + k * 3), -1), seconds(at), rng.uniform(0.5, 0.8))
        add(x, peak(knock(PANEL, s + 5 + k, 1.1, 1300), -1), seconds(at + 0.05), rng.uniform(0.35, 0.6))
        at += rng.uniform(0.13, 0.2)
    return inside(x, HALL, 0.3, -23, -3)


def cupboard_open(i):
    s = 400 + i * 13
    x = np.zeros(seconds(0.7))
    add(x, peak(knock(IRON, s, 1.2, 6000), -1), 0, 0.35)
    add(x, peak(knock(SMALL, s + 1, 1.0, 3200), -1), seconds(0.004), 0.6)
    add(x, peak(creak(0.36, s + 2, 45, 190, by=1.35), -1), seconds(0.07), 0.24)
    return inside(x, ROOM, 0.3, -26, -4)


def cupboard_close(i):
    s = 440 + i * 13
    x = np.zeros(seconds(0.5))
    add(x, peak(knock(SMALL, s, 0.95, 3600), -1), seconds(0.03), 0.95)
    add(x, bump(135, 0.03, s + 1, 0.2), seconds(0.03), 0.4)
    add(x, peak(knock(SMALL, s + 2, 1.1, 3000), -1), seconds(0.085), 0.3)
    add(x, peak(knock(IRON, s + 3, 1.25, 6000), -1), seconds(0.045), 0.22)
    return inside(x, ROOM, 0.35, -24, -3)


def drawer_open(i):
    s = 480 + i * 13
    n = seconds(0.42)
    u = np.linspace(0, 1, n)
    slide = shaped_noise(n, s, slope(0.7, 220, 3600)) * drift(n, s + 1, 34, 0.2, 1.0, 1.6) * np.sin(np.pi * u ** 0.55) ** 0.8
    x = np.zeros(seconds(0.8))
    add(x, peak(slide, -1), 0, 0.6)
    add(x, peak(creak(0.4, s + 2, 70, 240, SMALL, 0.9), -1), 0, 0.22)
    add(x, peak(knock(SMALL, s + 3, 0.72, 2400), -1), seconds(0.41), 0.75)
    for k in range(5):  # spoons
        add(x, peak(knock(PANE, s + 4 + k, 1.4, 7000), -1), seconds(0.40 + 0.022 * k), 0.09)
    return inside(x, ROOM, 0.3, -25, -4)


def switch_click(i):
    s = 520 + i * 11
    x = np.zeros(seconds(0.22))
    add(x, peak(knock(SMALL, s, 2.1, 6500), -1), 0, 0.7)
    add(x, peak(knock(IRON, s + 1, 1.0, 7500), -1), seconds(0.006), 0.45)
    add(x, peak(knock(SMALL, s + 2, 2.6, 5200), -1), seconds(0.018), 0.3)
    return inside(x, ROOM, 0.2, -26, -5, 0.05)


# --- Water ----------------------------------------------------------------------------------------

def drops(rng, count, length, low=700, high=3200):
    x = np.zeros(seconds(length + 0.1))
    for _ in range(count):
        f, d = low * (high / low) ** rng.random(), rng.uniform(0.004, 0.018)
        add(x, mode(f, d, d * 6, 1, 0, -0.16), seconds(rng.random() * length), rng.random() ** 2)
    return x


def tap_water(i):
    s = 560 + i
    rng = np.random.default_rng(s)
    n = seconds(3.0)
    t = np.arange(n) / SR
    stream = shaped_noise(n, s, lambda f: slope(0.35, 420, 8200)(f) * (1 + 1.6 * hump(1150, 0.22)(f) + 1.1 * hump(2700, 0.2)(f))) * drift(n, s + 1, 24, 0.55, 1.0)
    bubbles = drops(rng, 520, 2.9, 520, 2600)[:n]
    flow = np.clip(t / 0.12, 0, 1) * np.clip((3.0 - t) / 0.18, 0, 1)
    x = np.zeros(seconds(4.6))
    add(x, (peak(stream, -1) * 0.5 + peak(bubbles, -1) * 0.42) * flow, seconds(0.12), 1.0)
    add(x, peak(knock(IRON, s + 2, 0.35, 2600, 0.2), -1), seconds(0.02), 0.3)  # the pipe
    add(x, peak(creak(0.14, s + 3, 180, 420, IRON, 0.7), -1), seconds(3.0), 0.12)
    for at in (3.42, 3.70, 4.12):
        add(x, mode(rng.uniform(950, 1300), 0.02, 0.12, 1, 0, -0.2), seconds(at), 0.28)
    return inside(x, HALL, 0.35, -25, -4, 0.2)


def toilet_flush():
    s = 580
    n = seconds(6.2)
    t = np.arange(n) / SR
    x = np.zeros(seconds(7.2))
    for k in range(4):  # the chain
        add(x, peak(knock(IRON, s + k, 0.75, 5200), -1), seconds(0.05 * k), 0.3)
    add(x, peak(knock(PANEL, s + 5, 1.5, 1900), -1), seconds(0.2), 0.35)
    rush = (1 - np.exp(-t / 0.28)) * np.where(t < 2.5, 1.0, np.exp(-(t - 2.5) / 0.55))
    water = shaped_noise(n, s + 6, slope(0.75, 130, 6500)) * drift(n, s + 7, 9, 0.6, 1.0)
    add(x, peak(water, -1) * rush, seconds(0.2), 0.75)
    swirl = sweep(shaped_noise(n, s + 8, slope(0.6, 120, 2500)), 260 + 260 * drift(n, s + 9, 5), 5.0) * (0.45 + 0.55 * np.sin(2 * np.pi * np.cumsum(6 + 5 * drift(n, s + 10, 2)) / SR)) ** 2
    gulp = np.exp(-((t - 3.0) / 0.55) ** 2)
    add(x, peak(swirl, -1) * gulp, seconds(0.2), 0.8)
    fills = shaped_noise(n, s + 11, slope(0.1, 1800, 8500)) * np.clip((t - 2.2) / 1.2, 0, 1) * np.clip((6.2 - t) / 2.0, 0, 1)
    add(x, peak(fills, -1), seconds(0.2), 0.12)
    return inside(x, HALL, 0.5, -23, -3, 0.5)


# --- Things that go on by themselves -------------------------------------------------------------

def clock_tick():
    x = np.zeros(seconds(2.0))
    for at, by, g in ((0.10, 1.0, 1.0), (1.10, 0.86, 0.86)):
        add(x, peak(knock(IRON, 601, 1.35 * by, 8000), -1), seconds(at), 0.6 * g, True)
        add(x, peak(knock(SMALL, 602, 1.1 * by, 2600), -1), seconds(at), 0.5 * g, True)
        add(x, peak(knock(IRON, 603, 1.9 * by, 9000), -1), seconds(at + 0.021), 0.22 * g, True)
    return level(reverb(x, ROOM, 0.3, 0.95, True).mean(axis=1), -36, -10)


def fridge_hum():
    n = seconds(6.0)
    t = np.arange(n) / SR
    x = sum(g * np.sin(2 * np.pi * f * t + f) for f, g in ((50, 0.8), (100, 1.0), (150, 0.28), (200, 0.5), (300, 0.34), (400, 0.2), (500, 0.13), (700, 0.07), (1100, 0.03)))
    x *= 1 + 0.10 * np.sin(2 * np.pi * 24.5 * t) + 0.06 * np.sin(2 * np.pi * 0.5 * t)
    x = x / np.std(x) + 0.32 * shaped_noise(n, 611, slope(0.9, 160, 3200))
    return level(x, -30, -12)


def tv_static():
    n = seconds(4.0)
    t = np.arange(n) / SR
    x = shaped_noise(n, 621, lambda f: slope(0.15, 700, 9500)(f) * (1 + 0.7 * hump(2300, 0.5)(f)))
    x *= 1 + 0.16 * np.sign(np.sin(2 * np.pi * 50 * t)) + 0.12 * (drift(n, 622, 7) - 0.5)
    buzz = sum(np.sin(2 * np.pi * 50 * h * t + h * h) / h ** 0.5 for h in range(6, 40))
    return level(x + 0.22 * buzz / np.std(buzz), -29, -8)


def radio_murmur():
    """A voice behind a small loudspeaker, too worn to be understood, that is lost after a while."""
    from make_places import radio
    x = np.asarray(radio(41, 9.0, 0.42), dtype=float)
    x = x.mean(axis=1) if x.ndim == 2 else x
    x = np.concatenate([x, np.zeros(seconds(0.6))])
    click = peak(knock(SMALL, 631, 2.1, 6500), -1)
    out = np.zeros(len(x))
    add(out, click, 0, 0.12)
    out += lowpass(peak(x, -2), 2600, 1) * np.clip(np.arange(len(x)) / SR / 0.7, 0, 1)
    return inside(out, ROOM, 0.3, -27, -6, 0.8)


def house_burning():
    """The roar of the draught, crackling wood, and now and then a beam."""
    n = seconds(9.0)
    rng = np.random.default_rng(641)
    roar = shaped_noise(n, 641, slope(1.15, 55, 2400)) * drift(n, 642, 5, 0.55, 1.0) * drift(n, 643, 0.6, 0.75, 1.0)
    flutter = shaped_noise(n, 644, slope(0.8, 90, 900)) * drift(n, 645, 14, 0.0, 1.0, 2.2)
    x = roar + 0.6 * flutter
    snaps = np.zeros(n)
    for _ in range(620):
        d = 0.0006 * 9 ** rng.random()
        m = seconds(d * 7)
        burst = rng.normal(size=m) * np.exp(-np.arange(m) / SR / d)
        add(snaps, highpass(np.pad(burst, (0, 200)), rng.uniform(500, 2600)), int(rng.integers(n)), rng.random() ** 5 * 5.0, True)
    for _ in range(36):
        add(snaps, peak(knock(SMALL, int(rng.integers(1 << 30)), rng.uniform(0.7, 1.7), 4200), -1), int(rng.integers(n)), rng.uniform(0.4, 1.9), True)
    for _ in range(5):
        add(snaps, peak(creak(rng.uniform(0.25, 0.5), int(rng.integers(1 << 30)), 25, 110, PANEL, 1.6), -1), int(rng.integers(n)), 1.5, True)
    return level(x + 0.85 * snaps, -19, -2)


# --- Boards, cloth, panes -------------------------------------------------------------------------

def stair_creak(i):
    s = 660 + i * 19
    x = np.zeros(seconds(0.75))
    add(x, peak(creak((0.34, 0.26, 0.42, 0.3)[i], s, (24, 38, 18, 30)[i], (85, 120, 60, 170)[i], PANEL, (2.1, 2.6, 1.7, 2.4)[i], 0.65), -1), seconds(0.02), 0.7)
    add(x, peak(knock(PANEL, s + 3, 1.2, 1200), -1), 0, 0.25)
    return inside(x, HALL, 0.35, -26, -5)


def curtain(i):
    s = 740 + i * 11
    rng = np.random.default_rng(s)
    x = np.zeros(seconds(0.95))
    add(x, peak(rustle(0.62, s, 420, 5600, 13), -1), 0, 0.55)
    for k in range(13):
        add(x, peak(knock(IRON, s + k, rng.uniform(1.3, 1.9), 9000), -1), seconds(0.03 + 0.56 * (k / 13) ** 0.8 + rng.uniform(0, 0.02)), rng.uniform(0.08, 0.26))
    return inside(x, ROOM, 0.25, -27, -6)


def sofa_sit(i):
    s = 780 + i * 11
    rng = np.random.default_rng(s)
    x = np.zeros(seconds(1.1))
    add(x, bump(66, 0.07, s), seconds(0.05), 0.7)
    add(x, peak(rustle(0.6, s + 1, 260, 3600, 9), -1), 0, 0.34)
    for k in range(4):  # springs
        t = t_of(0.6)
        f = rng.uniform(170, 420)
        add(x, np.sin(2 * np.pi * f * t + 3.0 * np.sin(2 * np.pi * rng.uniform(5, 9) * t)) * np.exp(-t / 0.12), seconds(0.06 + 0.05 * k), 0.09)
    return inside(x, ROOM, 0.25, -26, -5, 0.2)


def window_rattle(i):
    s = 820 + i * 23
    rng = np.random.default_rng(s)
    x = np.zeros(seconds(1.5))
    at = 0.01
    while at < 0.95:
        g = (1 - at) ** 1.3 * rng.uniform(0.45, 1.0)
        add(x, peak(knock(PANE, s + int(at * 999), rng.uniform(0.92, 1.08), 7000), -1), seconds(at), 0.5 * g)
        add(x, peak(knock(SMALL, s + 5 + int(at * 999), 0.9, 2300), -1), seconds(at), 0.45 * g)
        at += rng.uniform(0.028, 0.075) * (1 + at)
    return inside(x, ROOM, 0.3, -23, -4, 0.2)


def main():
    jobs = {}
    for make, count in ((door_open, 3), (door_close, 3), (door_locked, 2), (cupboard_open, 2), (cupboard_close, 2), (drawer_open, 2), (switch_click, 2),
                        (tap_water, 2), (stair_creak, 4), (curtain, 2), (sofa_sit, 2), (window_rattle, 3)):
        for i in range(count):
            jobs[f"houses/{make.__name__}_{i + 1}"] = lambda make=make, i=i: make(i)
    for make in (toilet_flush, clock_tick, fridge_hum, tv_static, radio_murmur, house_burning):
        jobs[f"houses/{make.__name__}"] = make
    for name, job in jobs.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(name + ".ogg", job(), 0.4)
    print("houses done")


if __name__ == "__main__":
    main()
