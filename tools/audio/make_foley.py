"""Footsteps on eight surfaces, breath, heart, cloth and the surveyor's tools.

A step is a heel, a roll and a toe. Each contact is a soft thud from the body's
weight plus what the ground answers: grains for gravel and leaves, ringing modes
for boards, bubbles for water.
"""
import sys

import numpy as np

from synth import *


def thud(rng, pitch, decay, length=0.16):
    n = seconds(length)
    t = np.arange(n) / SR
    f = pitch * (1 + 0.8 * np.exp(-t / 0.012))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay) * (1 - np.exp(-t / 0.0015))


def scuff(rng, low, high, length, attack=0.15):
    n = seconds(length)
    t = np.linspace(0, 1, n)
    x = bandpass(rng.normal(size=n + 600), low, high, 1)[600:]
    ragged = 0.55 + 0.45 * np.interp(t, np.linspace(0, 1, 12), rng.random(12))
    return x * np.clip(t / attack, 0, 1) * (1 - t) ** 1.8 * ragged


def grains(rng, count, spread, low, high, life, power=2.0, skew=1.6):
    """Small hard things knocking together, energy dying away."""
    n = seconds(spread + 0.05)
    out = np.zeros(n)
    for _ in range(count):
        at = spread * rng.random() ** skew
        f = low * (high / low) ** rng.random()
        d = life * rng.uniform(0.4, 1.5)
        m = seconds(d * 7)
        t = np.arange(m) / SR
        g = np.sin(2 * np.pi * f * t + rng.random() * 6) * np.exp(-t / d) + 0.5 * rng.normal(size=m) * np.exp(-t / d * 1.6)
        add(out, g, seconds(at), rng.random() ** power * (1 - at / spread * 0.6))
    return out


def contact(surface, rng, force, toe):
    """One contact of heel or toe with the ground."""
    n = seconds(0.42)
    out = np.zeros(n)
    k = 0.6 if toe else 1.0
    if surface == "grass":
        add(out, thud(rng, rng.uniform(62, 78), 0.030), 0, 0.50 * k * force)
        add(out, scuff(rng, 900, 6500, rng.uniform(0.09, 0.16), 0.25), 0, 0.30 * force)
        add(out, grains(rng, int(26 * force), 0.12, 2200, 8000, 0.0010, 2.4), seconds(0.004), 0.20)
    elif surface == "dirt":
        add(out, thud(rng, rng.uniform(68, 88), 0.034), 0, 0.75 * k * force)
        add(out, scuff(rng, 240, 2100, rng.uniform(0.07, 0.12), 0.08), 0, 0.42 * force)
        add(out, grains(rng, int(9 * force), 0.09, 1200, 4200, 0.0012), seconds(0.006), 0.16)
    elif surface == "gravel":
        add(out, thud(rng, rng.uniform(72, 95), 0.026), 0, 0.45 * k * force)
        add(out, grains(rng, int(105 * force * (0.7 if toe else 1)), rng.uniform(0.13, 0.20), 1500, 7600, 0.0021, 2.0, 1.3), 0, 0.42)
        add(out, scuff(rng, 900, 7000, 0.15, 0.1), 0, 0.22 * force)
    elif surface in ("asphalt", "concrete"):
        hard = 1.0 if surface == "asphalt" else 1.35
        add(out, thud(rng, rng.uniform(95, 125), 0.018), 0, 0.60 * k * force)
        table = [(rng.uniform(620, 800) * hard, 0.0055, 0.9), (rng.uniform(1300, 1700) * hard, 0.0036, 0.7), (rng.uniform(2600, 3300) * hard, 0.0020, 0.4)]
        add(out, modes(table, 0.06, 5200, int(rng.integers(1 << 30))), 0, 0.42 * k * force)
        add(out, scuff(rng, 700, 5200 * hard, rng.uniform(0.045, 0.09), 0.05), seconds(0.004), 0.22 * force)
        add(out, grains(rng, 7, 0.07, 2600, 6500, 0.0012), seconds(0.008), 0.12)
    elif surface == "wood":
        add(out, thud(rng, rng.uniform(82, 104), 0.045), 0, 0.70 * k * force)
        table = [(rng.uniform(150, 185), 0.050, 0.9), (rng.uniform(265, 330), 0.034, 0.7), (rng.uniform(520, 640), 0.018, 0.45), (rng.uniform(1100, 1400), 0.007, 0.35)]
        add(out, modes(table, 0.22, 3600, int(rng.integers(1 << 30))), 0, 0.55 * k * force)
        add(out, scuff(rng, 500, 3200, 0.05, 0.05), 0, 0.14)
    elif surface == "carpet":
        # Wool over boards: the floor below is felt more than heard.
        add(out, thud(rng, rng.uniform(66, 84), 0.042), 0, 0.85 * k * force)
        add(out, modes([(rng.uniform(150, 180), 0.040, 0.8), (rng.uniform(260, 320), 0.022, 0.4)], 0.2, 700, int(rng.integers(1 << 30))), 0, 0.30 * k * force)
        add(out, scuff(rng, 300, 2600, rng.uniform(0.08, 0.14), 0.3), 0, 0.20 * force)
    elif surface == "tile":
        # Hard and small: glazed clay on concrete, in a room of the same.
        add(out, thud(rng, rng.uniform(110, 140), 0.014), 0, 0.42 * k * force)
        table = [(rng.uniform(980, 1180), 0.0085, 0.8), (rng.uniform(1900, 2300), 0.0060, 0.9), (rng.uniform(3500, 4200), 0.0034, 0.6), (rng.uniform(5600, 6600), 0.0018, 0.3)]
        add(out, modes(table, 0.08, 8500, int(rng.integers(1 << 30))), 0, 0.50 * k * force)
        add(out, scuff(rng, 1200, 7500, rng.uniform(0.03, 0.06), 0.05), seconds(0.003), 0.18 * force)
    elif surface == "forest":
        add(out, thud(rng, rng.uniform(58, 74), 0.032), 0, 0.50 * k * force)
        add(out, grains(rng, int(70 * force), rng.uniform(0.15, 0.24), 1300, 9000, 0.0014, 2.6, 1.2), 0, 0.40)
        add(out, scuff(rng, 1100, 8200, 0.19, 0.2), 0, 0.26 * force)
        if rng.random() < 0.35:
            add(out, grains(rng, 4, 0.018, 900, 2600, 0.0042, 0.6), seconds(rng.uniform(0.02, 0.07)), 0.55 * force)
    elif surface == "water":
        add(out, thud(rng, rng.uniform(70, 90), 0.040), 0, 0.35 * k * force)
        add(out, scuff(rng, 350, 5200, rng.uniform(0.20, 0.30), 0.12), 0, 0.55 * force)
        for _ in range(int(16 * force)):
            f, d = 420 * 6 ** rng.random(), rng.uniform(0.008, 0.028)
            add(out, mode(f, d, d * 6, 1, 0, -0.2), seconds(rng.uniform(0.02, 0.28)), 0.16 * rng.random() ** 1.5)
    return out


def step(surface, seed, running):
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(0.62))
    force = 1.35 if running else 1.0
    add(out, contact(surface, rng, force, False), seconds(0.004))
    gap = rng.uniform(0.050, 0.070) if running else rng.uniform(0.095, 0.135)
    add(out, contact(surface, rng, force * (0.85 if running else 0.62), True), seconds(0.004 + gap))
    cloth = scuff(rng, 500, 3600, 0.24, 0.5)
    add(out, cloth, seconds(0.03), 0.030 * force)
    bright = {"grass": 7500, "dirt": 4200, "gravel": 9500, "asphalt": 7000, "concrete": 8500, "wood": 5200, "forest": 8800, "water": 7500, "carpet": 2400, "tile": 9500}[surface]
    if surface == "tile":
        out = out + 0.5 * np.pad(reverb(out, space(0.5, 77, 0.45, 5200, 0.004, width=0.4), 0.5, 0.0).mean(axis=1), 0)[:len(out)]
    return fade(level(lowpass(out, bright * (1.15 if running else 1.0), 1), -23 if not running else -20, -3), 0.001, 0.12)


def breath(seed, kind):
    """In or out through mouth and throat."""
    rng = np.random.default_rng(seed)
    length = {"calm_in": 1.1, "calm_out": 1.3, "run_in": 0.36, "run_out": 0.42, "tired_in": 0.62, "tired_out": 0.85}[kind] * rng.uniform(0.92, 1.1)
    n = seconds(length)
    t = np.linspace(0, 1, n)
    x = rng.normal(size=n)
    inward = kind.endswith("in")
    tilt = 0.5 if inward else 0.95
    x = circular_filter(x, slope(tilt, 260, 7200, 1.2))
    centre = (1550, 2750) if inward else (980, 2100)
    y = sum(sweep(x, f * (1 + (0.12 if inward else -0.16) * t), 2.4) * g for f, g in zip(centre, (1.0, 0.7)))
    env = np.sin(np.pi * t ** (0.75 if inward else 0.5)) ** (1.2 if "calm" in kind else 0.8)
    flutter = 1 + 0.18 * lowpass(rng.normal(size=n), 26) * 14
    loud = {"calm": -36, "run": -25, "tired": -26}[kind.split("_")[0]]
    return fade(level(y * env * np.clip(flutter, 0.4, 1.6), loud, -6), 0.02, 0.06)


def heartbeat():
    out = np.zeros(seconds(0.62))
    rng = np.random.default_rng(5)
    for at, pitch, gain in [(0.02, 46, 1.0), (0.30, 58, 0.62)]:
        add(out, thud(rng, pitch, 0.055, 0.28), seconds(at), gain)
        add(out, lowpass(rng.normal(size=seconds(0.05)), 190, 2) * np.hanning(seconds(0.05)), seconds(at), 0.5 * gain)
    return fade(level(lowpass(out, 170, 2), -16, -2), 0.002, 0.08)


def cloth(seed):
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(0.46))
    for _ in range(rng.integers(2, 4)):
        add(out, scuff(rng, 380, 5200, rng.uniform(0.10, 0.22), 0.45), seconds(rng.uniform(0, 0.2)), rng.uniform(0.4, 1))
    rub = cc0("foley-fabric-slide")
    add(out, rub / np.max(np.abs(rub)), seconds(rng.uniform(0, 0.05)), 0.5)
    return fade(level(out, -27, -6), 0.01, 0.12)


def jump(seed):
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(0.5))
    add(out, scuff(rng, 300, 3500, 0.14, 0.3), 0, 0.7)
    add(out, breath(seed, "run_in"), seconds(0.02), 2.4)
    return fade(level(out, -25, -5), 0.003, 0.1)


def land(seed, hard):
    rng = np.random.default_rng(seed)
    out = np.zeros(seconds(0.8))
    add(out, thud(rng, 54, 0.075, 0.4), 0, 1.0 + hard)
    add(out, scuff(rng, 180, 2600, 0.22, 0.04), 0, 0.6)
    add(out, thud(rng, 70, 0.04), seconds(0.07), 0.5)
    add(out, scuff(rng, 700, 4200, 0.3, 0.4), seconds(0.05), 0.12)
    if hard:
        add(out, breath(seed + 1, "run_out"), seconds(0.08), 3.0)
    return fade(level(out, -19 + 3 * hard, -2), 0.001, 0.2)


def click(name, gain_db, low=None):
    x = cc0(name)
    return fade(level(lowpass(x, low) if low else x, gain_db, -3), 0.0005, 0.03)


def flare_ignite():
    rng = np.random.default_rng(71)
    n = seconds(1.7)
    t = np.arange(n) / SR
    out = np.zeros(n)
    strike = scuff(rng, 1800, 9000, 0.09, 0.5)
    add(out, strike, 0, 0.8)
    burst = highpass(rng.normal(size=n), 700) * (np.exp(-t / 0.05) * 1.6 + 0.42 * np.exp(-t / 0.9)) * (1 - np.exp(-t / 0.004))
    add(out, burst, seconds(0.10), 0.5)
    add(out, thud(rng, 85, 0.05), seconds(0.10), 0.9)
    return fade(level(out[:n], -17, -2), 0.001, 0.4)


def flare_loop():
    """Magnesium fizz with a low flutter and spits."""
    n = seconds(9)
    rng = np.random.default_rng(72)
    hiss = shaped_noise(n, 1, slope(0.1, 1700, 10500)) * drift(n, 2, 24, 0.45, 1.0)
    roar = shaped_noise(n, 3, slope(0.8, 130, 1300)) * drift(n, 4, 9, 0.5, 1.0)
    out = hiss * 0.7 + roar * 0.55
    for _ in range(130):
        m = seconds(rng.uniform(0.001, 0.008))
        add(out, highpass(rng.normal(size=m + 50), 1500)[50:] * np.hanning(m), int(rng.integers(n)), rng.random() ** 2 * 5, True)
    return level(out, -22, -4)


def flare_throw():
    x = cc0("whoosh-fast-soft")
    return fade(level(lowpass(x, 3800, 1), -24, -5), 0.004, 0.1)


def dry_whistle_shout(seed):
    """The player's own call: cupped hands, close and a little hoarse."""
    from voice import Voice
    who = Voice(seed, "man" if seed % 2 else "woman")
    x = who.call(0.92, 0.12)
    ir = space(1.8, seed, 1.3, 1900, 0.02, [(0.22, 0.6, 0.03, 2600), (0.47, 0.35, 0.05, 1500)])
    return fade(level(reverb(x, ir, 0.22, 0.95).mean(axis=1), -17, -2), 0.002, 0.5)


def main():
    jobs = {}
    for s, surface in enumerate(["grass", "dirt", "gravel", "asphalt", "concrete", "wood", "forest", "water", "carpet", "tile"]):
        for i in range(7):
            jobs[f"steps/walk_{surface}_{i + 1}"] = lambda surface=surface, s=s, i=i: step(surface, 1000 + s * 50 + i, False)
            jobs[f"steps/run_{surface}_{i + 1}"] = lambda surface=surface, s=s, i=i: step(surface, 2000 + s * 50 + i, True)
    for kind in ["calm_in", "calm_out", "run_in", "run_out", "tired_in", "tired_out"]:
        for i in range(4):
            jobs[f"player/breath_{kind}_{i + 1}"] = lambda kind=kind, i=i: breath(400 + i * 11 + len(kind), kind)
    for i in range(4):
        jobs[f"player/cloth_{i + 1}"] = lambda i=i: cloth(500 + i)
        jobs[f"player/jump_{i + 1}"] = lambda i=i: jump(520 + i)
        jobs[f"player/land_{i + 1}"] = lambda i=i: land(540 + i, 0)
        jobs[f"player/shout_{i + 1}"] = lambda i=i: dry_whistle_shout(581 + i)
    for i in range(2):
        jobs[f"player/land_hard_{i + 1}"] = lambda i=i: land(560 + i, 1)
    jobs |= {
        "player/heartbeat": heartbeat,
        "player/light_on": lambda: click("mechanical-switch-light", -26, 5200),
        "player/light_off": lambda: click("click-toggle-off-medium", -28, 4200),
        "player/glasses_up": lambda: click("foley-plastic-touch", -30, 4000),
        "player/pick_up": lambda: click("props-zip", -27, 5200),
        "player/map_open": lambda: click("foley-paper-slide", -24),
        "player/map_close": lambda: click("foley-paper-touch", -26),
        "player/flare_ignite": flare_ignite, "player/flare_loop": flare_loop, "player/flare_throw": flare_throw,
    }
    for name, job in jobs.items():
        if sys.argv[1:] and not any(a in name for a in sys.argv[1:]):
            continue
        save(name + ".ogg", job(), 0.4)
    print("foley done")


if __name__ == "__main__":
    main()
