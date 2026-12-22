"""A small speaking machine: glottal pulses through moving formants.

It strings together random syllables with real rhythm and melody, so a crowd
sounds like people without anyone saying a word that means something.
"""
import numba as nb
import numpy as np

from synth import *

# First four formants of an average adult male voice, Hz.
VOWELS = {
    "a": (760, 1230, 2560, 3500), "e": (530, 1840, 2480, 3500), "i": (290, 2250, 3000, 3600),
    "o": (500, 880, 2500, 3400), "u": (330, 900, 2240, 3300), "uh": (620, 1200, 2450, 3450),
    "ae": (690, 1680, 2420, 3450), "er": (490, 1350, 1690, 3200),
}
# Consonants: (closure s, burst centre Hz, burst length s, noise level, voiced, onset F2 pull Hz)
CONSONANTS = {
    "m": (0.055, 0, 0.0, 0.0, 0.45, 1000), "n": (0.050, 0, 0.0, 0.0, 0.45, 1700), "l": (0.045, 0, 0.0, 0.0, 0.6, 1300),
    "w": (0.050, 0, 0.0, 0.0, 0.6, 700), "r": (0.050, 0, 0.0, 0.0, 0.6, 1250), "b": (0.060, 500, 0.008, 0.25, 0.2, 900),
    "d": (0.050, 3200, 0.010, 0.35, 0.2, 1750), "g": (0.055, 1900, 0.016, 0.35, 0.2, 2100), "k": (0.075, 2000, 0.040, 0.55, 0.0, 2100),
    "t": (0.070, 4200, 0.035, 0.6, 0.0, 1750), "p": (0.075, 700, 0.025, 0.4, 0.0, 900), "s": (0.020, 6200, 0.090, 0.5, 0.0, 1700),
    "sh": (0.020, 3000, 0.090, 0.55, 0.0, 1900), "h": (0.010, 1400, 0.055, 0.3, 0.0, 1300), "f": (0.020, 4600, 0.070, 0.22, 0.0, 1000),
}


@nb.njit(cache=True)
def _glottis(f0, open_part, noise, breath, rough):
    out = np.zeros(len(f0))
    phase, wobble, k = 0.0, 1.0, 0
    for i in range(len(f0)):
        phase += f0[i] * wobble / 48000.0
        if phase >= 1.0:
            phase -= 1.0
            k += 1
            wobble = 1.0 + 0.010 * noise[(k * 131) % len(noise)] + rough * 0.20 * ((k % 2) - 0.5)
        o = open_part[i]
        if phase < o * 0.66:
            v = 0.5 * (1.0 - np.cos(np.pi * phase / (o * 0.66)))
        elif phase < o:
            v = np.cos(np.pi * 0.5 * (phase - o * 0.66) / (o * 0.34))
        else:
            v = 0.0
        out[i] = v + breath[i] * noise[i % len(noise)] * (0.25 + v)
    return out


@nb.njit(cache=True)
def _formants(x, f, bw, gains):
    out = np.zeros(len(x))
    for k in range(f.shape[0]):
        y1 = y2 = 0.0
        for i in range(len(x)):
            r = np.exp(-np.pi * bw[k] / 48000.0)
            a1 = 2 * r * np.cos(2 * np.pi * f[k, i] / 48000.0)
            y = x[i] * (1 - r) + a1 * y1 - r * r * y2
            y2, y1 = y1, y
            out[i] += y * gains[k]
    return out


class Voice:
    def __init__(self, seed, kind=None):
        self.rng = np.random.default_rng(seed)
        kind = kind or self.rng.choice(["man", "man", "woman", "woman", "child"])
        self.kind = kind
        self.f0 = {"man": self.rng.uniform(92, 138), "woman": self.rng.uniform(178, 236), "child": self.rng.uniform(250, 320)}[kind]
        self.size = {"man": self.rng.uniform(0.96, 1.05), "woman": self.rng.uniform(1.12, 1.20), "child": self.rng.uniform(1.27, 1.38)}[kind]
        self.pace = self.rng.uniform(0.85, 1.2)

    def _tracks(self, plan, effort):
        """plan: list of (vowel, consonant or None, seconds, pitch multiplier, stress)."""
        rng, times, form, voiced, pitch, bursts = self.rng, [], [], [], [], []
        at = 0.0
        for vowel, consonant, length, tune, stress in plan:
            target = np.array(VOWELS[vowel], float) * self.size
            target[0] *= 1 + 0.18 * effort
            if consonant:
                closure, centre, burst, level_, hum, pull = CONSONANTS[consonant]
                closure /= self.pace
                near = target.copy()
                near[0] = 280 * self.size
                near[1] = 0.55 * pull * self.size + 0.45 * near[1]
                times += [at, at + closure]
                form += [near, near]
                voiced += [hum, hum]
                pitch += [tune, tune]
                if burst:
                    bursts.append((at + closure, centre * self.size ** 0.4, burst, level_))
                at += closure + (burst if hum == 0.0 else burst * 0.3)
            times += [at + 0.035, at + length * 0.7, at + length]
            form += [target, target * rng.uniform(0.97, 1.03, 4), target * 0.96]
            voiced += [stress, stress * 0.95, stress * 0.45]
            pitch += [tune * 1.02, tune, tune * 0.95]
            at += length
        return np.array(times), np.array(form), np.array(voiced), np.array(pitch), bursts, at

    def say(self, plan, effort=0.2, rough=0.0, breath=0.03):
        """effort 0 quiet talk .. 1 shouting: pitch, brightness and openness follow."""
        rng = self.rng
        times, form, voiced, pitch, bursts, length = self._tracks(plan, effort)
        n = seconds(length + 0.12)
        t = np.arange(n) / SR
        f = np.stack([np.interp(t, times, form[:, k]) for k in range(4)])
        f = np.vstack([f, np.full(n, 4300.0 * self.size ** 0.5)])
        amp = lowpass(np.interp(t, times, voiced, left=0, right=0), 30, 1)
        shake = 1 + 0.012 * np.sin(2 * np.pi * rng.uniform(4.6, 6.0) * t + rng.random() * 6) * (0.3 + effort)
        f0 = self.f0 * (1 + 1.15 * effort ** 1.3) * np.interp(t, times, pitch) * shake
        noise = rng.normal(size=SR)
        source = _glottis(f0, np.full(n, 0.66 - 0.22 * effort), noise, np.full(n, breath), rough)
        source = np.diff(source, prepend=0.0) * 60
        source = lowpass(source, 1500 + 6500 * effort ** 0.8, 1) * amp
        voice = _formants(source, f, np.array([70, 95, 130, 190, 260.0]) * (1 + 0.5 * effort), np.array([1.0, 0.75, 0.50, 0.32, 0.18]))
        voice /= np.max(np.abs(voice)) + 1e-9
        for at, centre, size, level_ in bursts:
            m = seconds(size)
            hiss = bandpass(rng.normal(size=m + 400), centre * 0.7, min(centre * 1.5, 15000), 1)[400:]
            add(voice, hiss * np.hanning(m) ** 0.7, seconds(at), level_ * 0.45)
        return fade(voice, 0.004, 0.05)

    def sentence(self, syllables, effort=0.2, urgency=0.0):
        """Random syllables with stress, downward drift and a phrase ending."""
        rng, plan = self.rng, []
        ends_up = rng.random() < 0.3 + 0.3 * urgency
        soft = list(CONSONANTS)
        for i in range(syllables):
            along = i / max(syllables - 1, 1)
            stress = 1.0 if rng.random() < 0.4 else rng.uniform(0.45, 0.75)
            tune = 1.10 - 0.24 * along + 0.16 * (stress > 0.9) + rng.normal() * 0.035
            if ends_up and along > 0.8:
                tune += 0.28
            size = rng.uniform(0.07, 0.13) * (1.35 if stress > 0.9 else 1.0) * (1.7 if i == syllables - 1 else 1.0)
            vowel = rng.choice(["a", "e", "i", "o", "u", "uh", "ae", "er", "uh", "e"])
            plan.append((vowel, rng.choice(soft) if rng.random() < 0.88 else None, size / self.pace * (1 - 0.15 * urgency), tune, stress))
        return self.say(plan, effort, breath=0.03 + 0.05 * urgency)

    def call(self, effort=0.95, rough=0.15):
        """One or two long open vowels, as when shouting to someone far off."""
        rng, plan = self.rng, []
        for i in range(rng.integers(1, 3)):
            plan.append((rng.choice(["a", "o", "ae", "uh", "e"]), rng.choice(["h", "w", "d", "b", None, "m"]), rng.uniform(0.24, 0.62), rng.uniform(0.9, 1.25), 1.0))
        return self.say(plan, effort, rough, 0.08)

    def cry(self, length=0.9):
        """High frightened voice, rising then breaking. Distant use only."""
        rng = self.rng
        top = rng.uniform(1.9, 2.6) if self.kind != "man" else rng.uniform(2.2, 2.9)
        plan = [("a", "h" if rng.random() < 0.5 else None, length * 0.35, top * 0.75, 0.8), ("ae", None, length * 0.65, top, 1.0)]
        return self.say(plan, 0.95, 0.10, 0.18)

    def gasp(self):
        """Breath pulled in sharply: noise through an open throat, no voice."""
        rng = self.rng
        n = seconds(rng.uniform(0.28, 0.55))
        t = np.linspace(0, 1, n)
        noise = shaped_noise(n, int(rng.integers(1 << 30)), slope(0.35, 300, 9000))
        f = np.stack([np.linspace(a * 0.85, a * 1.08, n) * self.size for a in (560, 1350, 2500, 3500)] + [np.full(n, 4400.0)])
        x = _formants(noise, f, np.array([170, 190, 230, 320, 420.0]), np.array([0.8, 1.0, 0.8, 0.5, 0.4]))
        x *= np.clip(t / 0.35, 0, 1) ** 1.5 * np.clip((1 - t) / 0.22, 0, 1) ** 0.8
        if rng.random() < 0.6:  # a little voice caught in it
            hum = self.say([("uh", None, n / SR * 0.35, 1.6, 0.6)], 0.35, 0.0, 0.3)
            add(x, hum * np.max(np.abs(x)), int(n * 0.15), 0.35)
        return fade(x / np.max(np.abs(x)), 0.01, 0.05)
