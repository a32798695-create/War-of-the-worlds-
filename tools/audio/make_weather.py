"""Wind, leaves, rain and thunder.

Thunder is computed the way it happens: a crooked channel several hundred metres
long is cut into short pieces, each piece sends out an N-shaped pressure pulse,
and the listener hears them one after another as their distances allow. Claps,
tearing and rolling follow from the shape of the bolt; the valley adds echoes.
"""
import sys

import numba as nb
import numpy as np

from synth import *


# --- Thunder ------------------------------------------------------------------------

def channel(rng, height, reach, detail=3.0):
    """Points of a crooked channel from the cloud to the ground, plus branches."""
    def crooked(a, b, rough):
        pts = [np.array(a, float), np.array(b, float)]
        size = np.linalg.norm(pts[1] - pts[0])
        while size > detail:
            new = [pts[0]]
            for p, q in zip(pts[:-1], pts[1:]):
                along = np.linalg.norm(q - p)
                new += [(p + q) / 2 + rng.normal(size=3) * along * rough, q]
            pts, size = new, size / 2
        return np.array(pts)

    top = np.array([rng.normal() * reach, height, rng.normal() * reach])
    main = crooked(top, [0, 0, 0], 0.17)
    # Inside the cloud the channel runs on sideways for a long way: the long roll.
    away = rng.normal(size=2)
    away /= np.linalg.norm(away)
    inside = crooked(top + [away[0] * reach * 5, rng.uniform(100, 500), away[1] * reach * 5], top, 0.20)
    parts = [(main, 1.0), (inside, 0.55)]
    for _ in range(rng.integers(5, 10)):
        k = int(len(main) * rng.uniform(0.05, 0.8))
        end = main[k] + rng.normal(size=3) * [200, 60, 200] - [0, main[k][1] * rng.uniform(0.2, 0.6), 0]
        parts.append((crooked(main[k], end, 0.2), rng.uniform(0.15, 0.4)))
    return parts


@nb.njit(cache=True)
def pulses(out, a, b, ear, strength, sound_speed, stretch):
    """Add the N-wave of every piece of a polyline to the pressure at the ear."""
    for i in range(len(a)):
        mid = (a[i] + b[i]) / 2
        d = b[i] - a[i]
        size = np.sqrt(np.sum(d * d))
        away = mid - ear
        r = np.sqrt(np.sum(away * away))
        lean = abs(np.sum(d * away)) / (size * r + 1e-9)
        # A piece seen side-on arrives all at once; end-on it is smeared out.
        smear = size * lean / sound_speed
        half = (0.0011 + 0.0017 * (r / 400.0) ** 0.45) * stretch + smear * 0.5
        rise = 0.00002 + r * 1.1e-6 + smear * 0.22
        amp = strength * size / r * (1.0 - 0.75 * lean) * (0.0028 / half) ** 0.5
        centre = r / sound_speed
        first = max(int((centre - half - rise * 4) * 48000), 0)
        last = min(int((centre + half + rise * 4) * 48000) + 1, len(out))
        for n in range(first, last):
            t = n / 48000.0 - centre
            front = 0.5 * (np.tanh((t + half) / rise) - np.tanh((t - half) / rise))
            out[n] += -amp * (t / half) * front


def thunder(seed, distance, length, height=900.0, reach=170.0, stretch=1.0, detail=3.0):
    rng = np.random.default_rng(seed)
    n = seconds(length)
    ears = [np.array([distance - 0.09, 1.7, 0.0]), np.array([distance + 0.09, 1.7, 0.6])]
    dry = np.zeros((n + seconds(distance / 330.0) + SR, 2))
    delays = [0.0]
    for _ in range(rng.integers(2, 5)):  # return strokes run down the same channel
        delays.append(delays[-1] + rng.uniform(0.045, 0.12))
    for line, strength in channel(rng, height, reach, detail):
        for c in range(2):
            one = np.zeros(len(dry))
            speed = 343.0 + rng.normal() * 0.2
            pulses(one, line[:-1], line[1:], ears[c], strength, speed, stretch)
            for k, late in enumerate(delays if strength > 0.5 else delays[:1]):
                add(dry[:, c], one, seconds(late), 1.0 if k == 0 else rng.uniform(0.25, 0.7))
    first = np.argmax(np.abs(dry[:, 0]) > np.max(np.abs(dry[:, 0])) * 0.004)
    return dry[max(first - 400, 0):][:n]


def valley(seed, length, decay, bright):
    rng = np.random.default_rng(seed)
    echoes = [(rng.uniform(0.35, length * 0.55), rng.uniform(0.25, 0.9), rng.uniform(0.05, 0.35), rng.uniform(0.35 * bright, bright)) for _ in range(7)]
    return space(length, seed, decay, damp=420.0, predelay=0.08, echoes=echoes)


def close_thunder(seed):
    x = thunder(seed, 120 + 40 * (seed % 5), 9.0, height=760, reach=120, detail=0.9)
    x = soft_clip(x / np.max(np.abs(x)) * 2.6, 1.4)
    out = reverb(x, valley(seed, 6.5, 5.5, 1500), 0.22)[:seconds(11)]
    bass = lowpass(out, 75, 2) * 1.6
    return fade(level(out + bass, -17, -1.0), 0.0005, 2.5)


def crack(seed):
    """The first instant close by: tearing, then the snap itself."""
    rng = np.random.default_rng(seed)
    x = thunder(seed, 26 + 9 * (seed % 4), 2.4, height=420, reach=60, stretch=0.42, detail=0.3)
    x = x / np.max(np.abs(x))
    n = len(x)
    tear = np.zeros(n)
    at = 0.0
    while at < 0.16:  # corona and little leaders, quicker and quicker
        size = rng.uniform(0.0004, 0.0016)
        burst = rng.normal(size=seconds(size * 6)) * np.exp(-np.arange(seconds(size * 6)) / SR / size)
        add(tear, burst, seconds(at), 0.05 + 0.5 * (at / 0.16) ** 2 * rng.random())
        at += rng.exponential(0.0045 * (1.15 - at / 0.16))
    tear = highpass(tear, 1400)
    # Shock fronts this close still carry the hiss of torn air.
    shape = np.abs(x[:, 0]) / np.max(np.abs(x[:, 0]))
    sizzle = highpass(rng.normal(size=(n, 2)), 2600) * lowpass(shape, 60, 1)[:, None] * np.exp(-np.arange(n) / SR / 0.30)[:, None]
    x = x + sizzle * 0.55
    body = np.zeros((n + seconds(0.16), 2))
    body[:n] += tear[:, None] * 0.6
    body[seconds(0.15):seconds(0.15) + n] += soft_clip(x * 3.2, 1.6)
    out = reverb(body, space(2.0, seed + 5, 1.6, 1800, 0.03, [(0.21, 0.6, 0.02, 4000), (0.48, 0.4, 0.05, 1800)]), 0.16)
    return fade(level(out[:seconds(2.6)], -15.5, -3.0), 0.001, 1.0)


def mid_thunder(seed):
    x = thunder(seed, 700 + 190 * (seed % 5), 12.0, height=1100, reach=260, stretch=1.35)
    x = x / np.max(np.abs(x))
    out = reverb(x, valley(seed + 40, 8.0, 7.5, 700), 0.45)[:seconds(15)]
    out = lowpass(out, 1500, 1)
    return fade(level(out + lowpass(out, 60) * 1.2, -19, -1.5), 0.004, 4.0)


def far_thunder(seed):
    x = thunder(seed, 3200 + 700 * (seed % 5), 15.0, height=1500, reach=520, stretch=2.6)
    x = x / np.max(np.abs(x))
    out = reverb(x, valley(seed + 80, 9.0, 9.0, 260), 0.9)[:seconds(18)]
    out = lowpass(out, 260, 2)
    return fade(level(out, -21, -3), 0.4, 6.0)


# --- Wind ----------------------------------------------------------------------------

def wind_layer(length, seed, strength):
    """Air pouring over open land and past the ears, 0 calm .. 1 gale."""
    n = seconds(length)
    out = np.zeros((n, 2))
    push = drift(n, seed, 0.16 + 0.10 * strength, 0.25, 1.0, 1.3)
    flutter = drift(n, seed + 1, 2.2 + 3.5 * strength, 0.65, 1.0)
    speed = push * (1 - 0.35 * strength + 0.35 * strength * flutter)
    for c in range(2):
        s = seed * 10 + c
        # Buffeting round the head: slow, deep, irregular.
        low = shaped_noise(n, s, slope(1.25, 28, 190, 1.5)) * drift(n, s + 50, 5.0, 0.2, 1.0, 1.8)
        body = sweep(shaped_noise(n, s + 1, slope(0.75, 90, 5000)), 170 + 480 * speed * (0.55 + 0.6 * strength), 0.75, "low", True)
        air = shaped_noise(n, s + 2, slope(0.6, 1400, 9500, 1.2))
        out[:, c] = low * (0.35 + 1.25 * strength) * speed ** 2 + body * 0.9 * speed ** 1.4 + air * (0.05 + 0.10 * strength) * speed ** 2.2
        # Edges and gaps whistle faintly, each at its own pitch.
        for k, (pitch, narrow, amount) in enumerate([(310, 9, 0.30), (520, 12, 0.24), (840, 15, 0.13), (1240, 18, 0.06)]):
            own = drift(n, s * 7 + k, 0.35 + 0.2 * k, 0.0, 1.0, 2.2)
            tone = sweep(shaped_noise(n, s * 13 + k, slope(0.2, 80, 6000)), pitch * (0.72 + 0.55 * speed) * (1 + 0.04 * c), narrow, "band", True)
            out[:, c] += tone * own * speed ** 1.6 * amount * (0.25 + 2.3 * strength)
    return out


def trees(length, seed, leaves):
    """Wind in branches: thousands of leaves touching, heard as grains in a rush."""
    n = seconds(length)
    rng = np.random.default_rng(seed)
    gust = drift(n, seed, 0.20, 0.08, 1.0, 1.5)
    out = np.zeros((n, 2))
    for c in range(2):
        rush = shaped_noise(n, seed * 3 + c, slope(0.35, 700, 7500, 1.3))
        fine = shaped_noise(n, seed * 3 + c + 20, slope(-0.1, 2600, 11000, 1.4)) * drift(n, seed + c + 7, 14, 0.4, 1.0)
        sway = shaped_noise(n, seed * 3 + c + 40, slope(1.0, 60, 420)) * 0.5
        out[:, c] = (rush * 0.85 + fine * 0.45 * leaves) * gust ** 1.3 + sway * gust ** 1.8
    count = int(length * 260 * leaves)
    for _ in range(count):
        at = rng.integers(n)
        if rng.random() > gust[at]:
            continue
        size = seconds(rng.uniform(0.002, 0.011))
        grain = rng.normal(size=size) * np.hanning(size)
        grain = bandpass(np.pad(grain, (0, 200)), rng.uniform(1800, 4200), rng.uniform(5500, 11500), 1)
        add(out, pan(grain, rng.uniform(-0.9, 0.9)), at, 1.1 * rng.uniform(0.2, 1.0) ** 2, True)
    return out


def wires(length, seed):
    """Power lines singing: vortices leave a wire at 0.2 * speed / thickness."""
    n = seconds(length)
    out = np.zeros((n, 2))
    speed = drift(n, seed, 0.18, 6.5, 14.0)
    for k, thick in enumerate([0.0125, 0.0165, 0.021, 0.028, 0.0098]):
        local = speed * (1 + 0.02 * np.sin(2 * np.pi * np.arange(n) / n * (3 + k)))
        pitch = 0.2 * local / thick
        source = shaped_noise(n, seed * 5 + k, slope(0.0, 40, 4000))
        tone = sweep(source, pitch, 26, "band", True) + 0.35 * sweep(source, pitch * 2.01, 30, "band", True)
        amp = drift(n, seed * 9 + k, 0.30, 0.0, 1.0, 1.8) * (speed / 14) ** 2
        side = (k / 4 * 2 - 1) * 0.7
        out += np.stack([tone * amp * np.cos((side + 1) * np.pi / 4), tone * amp * np.sin((side + 1) * np.pi / 4)], 1)
    air = np.stack([shaped_noise(n, seed + 90 + c, slope(0.9, 200, 3000)) for c in range(2)], 1)
    return out + air * 0.05 * (speed / 14)[:, None]


# --- Rain ----------------------------------------------------------------------------

@nb.njit(cache=True)
def _drops(out, at, freq, life, gain, side, noise, tone):
    n = len(out)
    for k in range(len(at)):
        size = min(int(life[k] * 6 * 48000), n)
        left, right = np.cos((side[k] + 1) * np.pi / 4), np.sin((side[k] + 1) * np.pi / 4)
        w = 2 * np.pi * freq[k] / 48000
        offset = (k * 7919) % (len(noise) - size)
        for i in range(size):
            env = np.exp(-i / 48000 / life[k]) * min(1.0, i / 8.0)
            v = env * gain[k] * (np.sin(w * i) * tone[k] + noise[offset + i] * (1 - tone[k]))
            j = (at[k] + i) % n
            out[j, 0] += v * left
            out[j, 1] += v * right


def drops(length, seed, rate, freq, life, gain, tone):
    """Poisson shower of tiny impacts. freq/life/gain/tone are (low, high) ranges."""
    rng = np.random.default_rng(seed)
    n, count = seconds(length), int(rate * length)
    out = np.zeros((n, 2))
    span = lambda pair, p=1.0: pair[0] * (pair[1] / pair[0]) ** (rng.random(count) ** p)
    _drops(out, rng.integers(0, n, count), span(freq), span(life), span(gain, 2.4),
           rng.uniform(-1, 1, count), rng.normal(size=SR * 4), rng.uniform(tone[0], tone[1], count))
    return out


def rain(length, seed, heavy):
    n = seconds(length)
    swell = drift(n, seed, 0.25, 0.75, 1.0)[:, None]
    hiss = np.stack([shaped_noise(n, seed * 4 + c, slope(0.25, 1500, 12500, 1.1)) for c in range(2)], 1)
    wash = np.stack([shaped_noise(n, seed * 4 + 8 + c, slope(0.9, 180, 1500, 1.2)) for c in range(2)], 1)
    fine = drops(length, seed + 1, 1500 + 3800 * heavy, (2200, 9500), (0.0005, 0.0022), (0.05, 0.9), (0.0, 0.35))
    fat = drops(length, seed + 2, 45 + 130 * heavy, (480, 2600), (0.002, 0.010), (0.08, 0.8), (0.2, 0.75))
    plinks = drops(length, seed + 3, 9 + 14 * heavy, (700, 3300), (0.010, 0.030), (0.04, 0.30), (0.95, 1.0))
    fine /= np.sqrt(np.mean(fine ** 2))
    fat /= np.sqrt(np.mean(fat ** 2))
    plinks /= np.sqrt(np.mean(plinks ** 2))
    return (hiss * (0.35 + 0.55 * heavy) + wash * (0.10 + 0.42 * heavy) + fine * 0.62 + fat * (0.30 + 0.12 * heavy) + plinks * 0.10) * swell


def rain_on_roof(length, seed):
    """Drops on slate and tin above, with the room below answering."""
    n = seconds(length)
    tap = drops(length, seed, 420, (260, 1500), (0.004, 0.016), (0.06, 1.0), (0.3, 0.8))
    ring = drops(length, seed + 1, 120, (900, 3800), (0.006, 0.030), (0.04, 0.6), (0.7, 1.0))
    hiss = np.stack([shaped_noise(n, seed * 4 + c, slope(0.8, 250, 4200)) for c in range(2)], 1)
    x = tap / np.std(tap) + ring / np.std(ring) * 0.30 + hiss * 0.45
    room = space(0.9, seed + 3, 0.5, 1700, 0.004)
    gutter = drops(length, seed + 5, 55, (500, 1500), (0.012, 0.035), (0.05, 0.5), (0.95, 1.0))
    return circular_filter(reverb(x, room, 0.6, 0.7, True), lambda f: 1 / (1 + (f / 3800) ** 2)) + gutter / np.std(gutter) * 0.10


def main():
    jobs = {
        "wind_calm": lambda: level(wind_layer(34, 3, 0.05), -27, -6),
        "wind_gust": lambda: level(wind_layer(38, 7, 0.5), -21, -3),
        "wind_gale": lambda: level(wind_layer(42, 12, 1.0), -17, -1.5),
        "wind_trees": lambda: level(trees(40, 21, 1.0), -21, -3),
        "wind_wires": lambda: level(wires(36, 31), -23, -4),
        "leaves_rustle": lambda: level(trees(22, 41, 2.6)[:, :] * drift(seconds(22), 43, 0.8, 0.1, 1.0, 2.0)[:, None], -23, -3),
        "rain_light": lambda: level(rain(26, 51, 0.12), -25, -4),
        "rain_heavy": lambda: level(rain(30, 55, 1.0), -18, -2),
        "rain_roof": lambda: level(rain_on_roof(28, 61), -21, -3),
    }
    for i in range(4):
        jobs[f"lightning_crack_{i + 1}"] = lambda i=i: crack(300 + i)
        jobs[f"thunder_close_{i + 1}"] = lambda i=i: close_thunder(101 + i)
        jobs[f"thunder_mid_{i + 1}"] = lambda i=i: mid_thunder(141 + i)
        jobs[f"thunder_far_{i + 1}"] = lambda i=i: far_thunder(181 + i)
    for name, job in jobs.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(f"weather/{name}.ogg", job(), 0.42)
        print("wrote", name)


if __name__ == "__main__":
    main()
