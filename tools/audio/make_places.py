"""Town and works: traffic, ironworks, church bell, siren, radio, interface."""
import sys

import numpy as np

from synth import *
from voice import Voice

HILLS = lambda seed, length=4.0: space(length, seed, 3.4, 700, 0.06, [(0.6, 0.6, 0.08, 900), (1.3, 0.45, 0.14, 600), (2.2, 0.25, 0.2, 420)])


def traffic(length, seed):
    """A road half a kilometre away: tyre wash that swells and passes."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    out = np.stack([shaped_noise(n, seed * 3 + c, slope(1.0, 55, 700)) for c in range(2)], 1) * 0.25
    for _ in range(int(length / 5.5)):
        size = seconds(rng.uniform(7, 13))
        t = np.linspace(-1, 1, size)
        env = 1 / (1 + (t * 3.2) ** 2) - 1 / (1 + 3.2 ** 2)
        car = lowpass(rng.normal(size=size), rng.uniform(420, 900), 1) * env
        hum = rng.uniform(62, 96) * (1 - 0.035 * np.tanh(t * 4))
        car = car / np.std(car) + (np.sin(2 * np.pi * np.cumsum(hum) / SR) + 0.6 * np.sin(4 * np.pi * np.cumsum(hum) / SR)) * env * 0.7
        way = rng.choice([-1, 1])
        a = (np.clip(t * way * 0.8, -1, 1) + 1) * np.pi / 4
        add(out, np.stack([car * np.cos(a), car * np.sin(a)], 1), int(rng.integers(n)), rng.uniform(0.3, 1.0), True)
    return circular_filter(out, lambda f: 1 / (1 + (f / 1300) ** 2))


def ironworks(length, seed):
    """Fans, mains hum and far-off work inside a very large shed."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.arange(n) / n
    out = np.zeros((n, 2))
    for k, (cycles, gain) in enumerate([(50, 1.0), (100, 0.8), (150, 0.35), (200, 0.3), (300, 0.14), (24, 0.5), (48.5, 0.4), (97, 0.22)]):
        turns = round(cycles * length)
        sway = 1 + 0.22 * np.sin(2 * np.pi * (t * rng.integers(2, 9) + rng.random()))
        for c in range(2):
            out[:, c] += gain * sway * np.sin(2 * np.pi * (turns * t + rng.random() * 0.2 * c + k * 0.13))
    out /= np.std(out)
    fans = np.stack([shaped_noise(n, seed * 5 + c, slope(0.9, 120, 2600)) for c in range(2)], 1)
    chop = 0.8 + 0.2 * np.sin(2 * np.pi * t * round(length * 11.5))
    out = out * 0.5 + fans * chop[:, None] * 0.55
    clanks = np.zeros((n, 2))
    for _ in range(int(length / 2.7)):
        f = rng.uniform(210, 640)
        table = [(f * r, d * rng.uniform(0.6, 1.4), g) for r, d, g in [(1, 0.5, 1), (2.76, 0.32, 0.7), (5.4, 0.18, 0.5), (8.9, 0.09, 0.3), (1.51, 0.4, 0.5)]]
        add(clanks, pan(modes(table, 1.6, 5200, int(rng.integers(1 << 30))), rng.uniform(-0.8, 0.8)), int(rng.integers(n)), rng.uniform(0.15, 0.9), True)
    for k in range(3):  # a press falling, slow and even
        add(clanks, pan(modes([(58, 0.22, 1.6), (91, 0.16, 1), (171, 0.1, 0.6), (640, 0.03, 0.4)], 0.9, 1500, k), 0.25), int(n * (k + 0.4) / 3), 1.3, True)
    return out + reverb(clanks, space(3.2, seed, 2.8, 1300, 0.03), 1.4, 0.15, True) * 0.9


def bell(seed):
    """A swung church bell, not quite in tune with itself."""
    rng = np.random.default_rng(seed)
    nominal = 622.0
    partials = [(0.5, 7.5, 0.55), (1.0, 4.6, 0.80), (1.183, 3.6, 0.95), (1.506, 2.2, 0.42), (2.0, 2.4, 0.90), (2.514, 1.2, 0.40),
                (2.662, 1.0, 0.35), (3.011, 0.95, 0.45), (4.166, 0.55, 0.34), (5.433, 0.35, 0.24), (6.796, 0.22, 0.16), (8.215, 0.15, 0.10)]
    n = seconds(8.5)
    out = np.zeros(n)
    for ratio, decay, gain in partials:
        f = nominal / 2 * ratio
        beat = rng.uniform(0.25, 0.9)  # every partial is a pair: no bell is round
        out += mode(f, decay, 8.5, gain * 0.6, rng.random()) + mode(f + beat, decay * 0.9, 8.5, gain * 0.4, rng.random())
    clap = bandpass(rng.normal(size=seconds(0.03)), 900, 5200) * np.exp(-np.arange(seconds(0.03)) / SR / 0.004)
    add(out, clap, 0, 0.8)
    out = lowpass(out * (1 - np.exp(-np.arange(n) / SR / 0.0012)), 4200, 1)
    return fade(level(reverb(out, HILLS(seed), 0.32, 0.85)[:seconds(10)].mean(axis=1), -19, -2), 0.001, 2.0)


def siren(length, seed):
    """Motor siren: an air chopper that spins up, hangs, and runs down, for ever."""
    n = seconds(length)
    t = np.arange(n) / n
    # Two rises per loop with a slow fall between: pitch follows the motor.
    beat = (t * 2) % 1
    up = 1 - np.exp(-beat * 9.0)
    spin = np.where(beat < 0.56, up / (1 - np.exp(-0.56 * 9.0)), np.exp(-(beat - 0.56) * 2.6))
    low = np.exp(-(1 - 0.56) * 2.6)
    spin = np.where(beat < 0.56, low + (1 - low) * spin, spin)
    pitch = 118 + 310 * spin
    turns = np.cumsum(pitch) / SR
    pitch *= np.round(turns[-1]) / turns[-1]
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    out = np.zeros(n)
    for k, gain in enumerate([1.0, 0.62, 0.50, 0.24, 0.26, 0.10, 0.13], 1):
        out += gain * np.sin(k * phase + k * k * 0.37)
    third = np.zeros(n)  # second rotor with a different number of ports
    ratio = np.round(phase[-1] / 2 / np.pi * 1.2) / (phase[-1] / 2 / np.pi)
    for k, gain in enumerate([1.0, 0.55, 0.40, 0.18], 1):
        third += gain * np.sin(k * phase * ratio)
    rush = shaped_noise(n, seed, slope(0.6, 250, 3500)) * 0.16
    x = (out + third * 0.65) * (0.25 + 0.75 * spin ** 1.4) + rush * spin
    x = circular_filter(x, lambda f: 1 / (1 + (f / 2300) ** 2) / (1 + (110 / f) ** 2))
    wet = reverb(x, HILLS(seed), 0.75, 0.6, True).mean(axis=1)
    return level(wet, -18, -3)


# --- Radio ------------------------------------------------------------------------------

def radio(seed, length, damage):
    """A garbled voice on a county radio. damage 0 clear-ish .. 1 nearly gone."""
    rng = np.random.default_rng(seed)
    n = seconds(length)
    who = Voice(seed * 3 + 1, rng.choice(["man", "woman"]))
    talk = np.zeros(n)
    at = 0.16
    while at < length - 0.7:
        line = who.sentence(int(rng.integers(5, 12)), 0.3, 0.2 + 0.5 * damage)
        add(talk, line, seconds(at))
        at += len(line) / SR + rng.uniform(0.10, 0.32)
    talk[seconds(length - 0.30):] = 0
    talk = bandpass(talk, 420, 2700, 2)
    talk = soft_clip(talk / (np.max(np.abs(talk)) + 1e-9) * 3.2, 1.6)
    # The signal fades and breaks up.
    hold = np.interp(np.arange(n), np.linspace(0, n, int(length * 7) + 2), rng.random(int(length * 7) + 2))
    talk *= np.where(hold > 0.34 * damage + 0.05, 1.0, 0.12)
    step_ = max(int(1 + 5 * damage), 1)
    talk = np.repeat(talk[::step_], step_)[:n]
    noise = bandpass(rng.normal(size=n), 500, 3800, 1)
    crackle = np.zeros(n)
    for _ in range(int(length * (8 + 60 * damage))):
        m = seconds(rng.uniform(0.0006, 0.004))
        add(crackle, rng.normal(size=m), int(rng.integers(n)), rng.random() ** 2 * 1.2)
    whine = np.sin(2 * np.pi * np.cumsum(1450 + 260 * np.interp(np.arange(n), np.linspace(0, n, 9), rng.normal(size=9))) / SR) * 0.03 * damage
    x = talk * 0.75 + noise * (0.07 + 0.30 * damage) * (1.15 - 0.6 * np.clip(np.abs(lowpass(np.abs(talk), 14)) * 3, 0, 1)) + bandpass(crackle, 600, 4000, 1) * 0.5 + whine
    # Squelch opening and closing.
    for where in (0.0, length - 0.24):
        m = seconds(0.11)
        add(x, bandpass(rng.normal(size=m), 700, 4200, 1) * np.exp(-np.arange(m) / SR / 0.035), seconds(where), 0.9)
    key = modes([(1900, 0.006, 1), (3100, 0.004, 0.6)], 0.05, 6000, seed)
    add(x, key, 0, 0.5)
    add(x, key, seconds(length - 0.12), 0.4)
    return fade(level(bandpass(x, 330, 3600, 1), -21, -4), 0.004, 0.06)


def static(length, seed):
    n = seconds(length)
    rng = np.random.default_rng(seed)
    x = shaped_noise(n, seed, slope(0.3, 500, 3800)) * drift(n, seed + 1, 3, 0.35, 1.0)
    for _ in range(int(length * 14)):
        m = seconds(rng.uniform(0.001, 0.01))
        add(x, rng.normal(size=m) * np.hanning(m), int(rng.integers(n)), rng.random() ** 2 * 4, True)
    return level(circular_filter(x, lambda f: 1 / (1 + (f / 3600) ** 4) / (1 + (420 / f) ** 4)), -28, -8)


# --- Interface ------------------------------------------------------------------------------
# One family: a small wooden instrument case. Dry ticks, soft low taps, and for
# anything that matters a plucked tone from the same five notes as the score.

NOTES = {"d3": 146.83, "a3": 220.0, "d4": 293.66, "e4": 329.63, "f4": 349.23, "a4": 440.0, "c5": 523.25, "d5": 587.33, "e5": 659.26}


def pluck(freq, length=0.9, bright=1.0):
    table = [(freq * r * np.sqrt(1 + 0.0007 * r * r), length * d, g) for r, d, g in [(1, 0.34, 1), (2, 0.22, 0.42 * bright), (3, 0.13, 0.22 * bright), (4, 0.08, 0.12 * bright), (6.2, 0.03, 0.10 * bright)]]
    return modes(table, length, 4200, int(freq))


def interface():
    room = space(0.8, 3, 0.7, 2600, 0.006)

    def wet(x, amount, loud, tail=0.4):
        return fade(level(reverb(np.pad(x, (0, seconds(tail))), room, amount, 0.9)[:len(x) + seconds(tail)], loud, -4), 0.0008, 0.15)

    def chord(names, spread, bright=0.8, length=1.2):
        out = np.zeros(seconds(length + spread * len(names)))
        for i, name in enumerate(names):
            add(out, pluck(NOTES[name], length, bright), seconds(i * spread), 1.0 - 0.12 * i)
        return out

    tick = lambda f, d: modes([(f, d, 1), (f * 2.3, d * 0.5, 0.4), (f * 0.42, d * 1.6, 0.5)], 0.08, 5200, int(f))
    return {
        "interface/hover": wet(tick(1750, 0.0035), 0.10, -38, 0.1),
        "interface/press": wet(tick(820, 0.010) + 0.35 * np.pad(cc0("click-latch-soft"), (0, 9000))[:seconds(0.08)], 0.16, -27, 0.2),
        "interface/back": wet(tick(560, 0.012), 0.16, -28, 0.2),
        "interface/slide": wet(tick(2300, 0.0022), 0.06, -37, 0.06),
        "interface/open": wet(np.pad(tick(700, 0.012), (0, 5000)) + 0.4 * np.pad(chord(["d4", "a4"], 0.05, 0.5, 0.5), (0, 0))[:seconds(0.08) + 5000], 0.3, -27),
        "interface/start": wet(chord(["d3", "a3", "e4"], 0.09, 0.7, 1.8), 0.6, -23, 1.4),
        "interface/notice": wet(chord(["a4", "d5"], 0.085, 0.6, 0.8), 0.35, -28, 0.6),
        "interface/urgent": wet(chord(["f4", "e4", "f4"], 0.11, 1.0, 0.7), 0.35, -23, 0.6),
        "interface/objective": wet(chord(["d4", "a4", "e5"], 0.13, 0.55, 1.4), 0.55, -26, 1.2),
        "interface/reject": wet(np.pad(tick(300, 0.02), (0, 7000)) + np.pad(tick(280, 0.02), (6000, 1000)), 0.15, -26, 0.2),
    }


def ground_tremor(seed):
    """The odd shiver the surveyor was sent to look at."""
    rng = np.random.default_rng(seed)
    n = seconds(6.5)
    t = np.arange(n) / SR
    x = shaped_noise(n, seed, slope(1.3, 22, 120)) * (1 - np.exp(-t / 0.8)) * np.exp(-t / 1.9) * (0.7 + 0.3 * np.sin(2 * np.pi * 7.3 * t))
    rattle = bandpass(rng.normal(size=n), 900, 4200) * np.clip(lowpass(rng.normal(size=n), 22) * 14, 0, 1) * np.exp(-((t - 1.4) / 0.9) ** 2)
    return fade(level(x / np.std(x) + rattle * 0.7, -18, -2), 0.05, 2.0)


def main():
    jobs = {
        "places/traffic": lambda: level(traffic(44, 3), -29, -9),
        "places/ironworks": lambda: level(ironworks(24, 6), -24, -5),
        "places/siren": lambda: siren(26, 8),
        "places/static": lambda: static(8, 12),
        "places/bell_1": lambda: bell(21),
        "places/bell_2": lambda: bell(22),
        "places/bell_3": lambda: bell(23),
        "places/tremor_1": lambda: ground_tremor(61),
        "places/tremor_2": lambda: ground_tremor(62),
        "places/tremor_3": lambda: ground_tremor(63),
    }
    for i, (length, damage) in enumerate([(2.2, 0.1), (3.2, 0.12), (4.6, 0.15), (2.4, 0.45), (3.4, 0.5), (4.8, 0.55), (3.0, 0.9), (4.4, 0.95)]):
        jobs[f"radio/line_{i + 1}"] = lambda i=i, length=length, damage=damage: radio(40 + i, length, damage)
    wanted = lambda name: not sys.argv[1:] or any(a in name for a in sys.argv[1:])
    for name, job in jobs.items():
        if wanted(name):
            save(name + ".ogg", job(), 0.42)
            print("wrote", name)
    for name, x in interface().items():
        if wanted(name):
            save(name + ".ogg", x, 0.5)
    print("places done")


if __name__ == "__main__":
    main()
