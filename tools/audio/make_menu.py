"""The three sounds of the page where the side is chosen: the evening opens, the way of a person, the
way of a machine."""
import sys

import numpy as np

from make_foley import step
from synth import *

STREET = space(1.9, 31, 1.5, 3600, 0.012, [(0.11, 0.5, 0.02, 4200)])
VALLEY = space(4.6, 32, 3.0, 1700, 0.05, [(0.42, 0.5, 0.06, 1600), (0.93, 0.3, 0.1, 1000)])


def t_of(length):
    return np.arange(seconds(length)) / SR


def pluck(f, length=1.8, bright=1.0):
    """A string struck softly: high partials die first."""
    t = t_of(length)
    x = np.zeros(len(t))
    for h in range(1, 12):
        if f * h > 9000:
            break
        g = 1.0 / h ** (1.5 - 0.4 * bright)
        x += g * np.sin(2 * np.pi * f * h * np.sqrt(1 + 0.0004 * h * h) * t + h) * np.exp(-t * (1.5 + 0.9 * h))
    return x * (1 - np.exp(-t / 0.004))


def pipe(f, length, rise, seed):
    t = t_of(length)
    env = np.clip(t / rise, 0, 1) ** 2 * (1 - np.clip((t - length * 0.55) / (length * 0.45), 0, 1)) ** 1.8
    x = np.zeros(len(t))
    for h in range(1, 13):
        if f * h > 4000:
            break
        x += (1.0 if h % 2 else 0.6) / h ** 1.05 * np.exp(-f * h / 1300) * np.sin(2 * np.pi * f * h * (1 + 0.0007 * np.sin(2 * np.pi * 4.1 * t + seed)) * t + h * 0.7) * env ** (0.8 + 0.1 * h)
    return x


def breath_of_air(length, seed, low, high):
    n = seconds(length)
    t = np.linspace(0, 1, n)
    x = shaped_noise(n, seed, slope(0.9, low, high)) * np.sin(np.pi * t ** 0.7) ** 2
    return sweep(x, np.linspace(low * 1.6, high * 0.5, n), 0.9)


def mode_open():
    x = np.zeros(seconds(3.4))
    add(x, peak(breath_of_air(2.8, 401, 180, 2600), -3), 0, 0.42)
    for f, at, g in ((146.83, 0.0, 0.5), (220.0, 0.16, 0.42), (329.63, 0.34, 0.24)):
        add(x, pipe(f, 2.5, 0.7, at * 9), seconds(at), g)
    return fade(level(reverb(peak(x), VALLEY, 0.5, 0.7), -27, -6), 0.01, 0.9)


def mode_human():
    """Two steps on the wet pavement, a lamp, and a string or two."""
    x = np.zeros(seconds(2.6))
    add(x, peak(step("asphalt", 91, False), -3), seconds(0.0), 0.55)
    add(x, peak(step("asphalt", 92, False), -3), seconds(0.43), 0.7)
    for f, at, g in ((146.83, 0.10, 0.75), (220.0, 0.19, 0.6), (293.66, 0.29, 0.5), (440.0, 0.46, 0.34)):
        add(x, pluck(f, 2.0), seconds(at), g * 0.5)
    return fade(level(reverb(peak(x), STREET, 0.3, 0.9), -23, -4), 0.002, 0.7)


def mode_tripod():
    """A foot far away, and three of the crown's pipes drawing breath."""
    x = np.zeros(seconds(3.6))
    t = t_of(1.1)
    fall = np.sin(2 * np.pi * np.cumsum(38 + 60 * np.exp(-t / 0.05)) / SR) * np.exp(-t / 0.28) * (1 - np.exp(-t / 0.004))
    add(x, fall, 0, 1.0)
    add(x, peak(shaped_noise(seconds(0.9), 411, slope(1.4, 45, 1400)) * np.exp(-t_of(0.9) / 0.2), -3), seconds(0.01), 0.5)
    for f, at, g in ((73.42, 0.22, 0.55), (110.0, 0.33, 0.45), (164.81, 0.46, 0.3), (220.0, 0.55, 0.12)):
        add(x, pipe(f, 2.4, 0.5, at * 7), seconds(at), g)
    bronze = modes(((110.3, 2.2, 1.0), (165.4, 1.7, 0.6), (276.0, 1.0, 0.4), (442.0, 0.7, 0.2)), 2.4, 1400, 412)
    add(x, peak(bronze, -3), seconds(0.02), 0.22)
    return fade(level(reverb(peak(x), VALLEY, 0.45, 0.9), -21, -2.5), 0.002, 1.0)


def main():
    for name, make in {"interface/mode_open": mode_open, "interface/mode_human": mode_human, "interface/mode_tripod": mode_tripod}.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(name + ".ogg", make(), 0.45)
    print("menu done")


if __name__ == "__main__":
    main()
