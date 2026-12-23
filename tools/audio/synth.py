"""Shared tools for making every sound of the game from scratch.

Loops are built circularly: noise is shaped in the frequency domain, slow
movement repeats exactly once per loop, and events that run past the end carry
on at the start. A loop made this way has no seam to hide.
"""
import os

import numba as nb
import numpy as np
import soundfile as sf
from scipy import signal
from scipy.fft import irfft, next_fast_len, rfft, rfftfreq

SR = 48000
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
AUDIO = os.path.join(ROOT, "audio")


def seconds(t):
    return int(round(t * SR))


def db(x):
    return 10.0 ** (x / 20.0)


def fade(x, start=0.002, end=0.01):
    """Raise and lower the ends so nothing clicks."""
    x = np.array(x, dtype=np.float64)
    a, b = min(seconds(start), len(x) // 2), min(seconds(end), len(x) // 2)
    shape = (-1,) + (1,) * (x.ndim - 1)
    if a > 0:
        x[:a] *= (0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)).reshape(shape)
    if b > 0:
        x[-b:] *= (0.5 + 0.5 * np.cos(np.pi * np.arange(1, b + 1) / b)).reshape(shape)
    return x


# --- Noise and slow movement, all periodic over their length ----------------------

def shaped_noise(n, seed, gain):
    """Periodic noise whose amplitude spectrum is gain(f in Hz)."""
    rng = np.random.default_rng(seed)
    m = next_fast_len(n) if n < 0 else n
    f = rfftfreq(m, 1 / SR)
    spectrum = gain(np.maximum(f, 1.0)) * np.exp(2j * np.pi * rng.random(len(f)))
    spectrum[0] = 0
    x = irfft(spectrum, m)
    return x / (np.sqrt(np.mean(x ** 2)) + 1e-12)


def slope(power, low=20.0, high=20000.0, soft=2.0):
    """Spectrum falling as f^-power inside a band with soft edges."""
    def gain(f):
        edge = 1 / (1 + (low / f) ** (2 * soft)) / (1 + (f / high) ** (2 * soft))
        return (f / 1000.0) ** -power * edge
    return gain


def hump(center, width_octaves):
    """A smooth bump round one frequency."""
    return lambda f: np.exp(-0.5 * (np.log2(f / center) / width_octaves) ** 2)


def drift(n, seed, rate, low=0.0, high=1.0, power=1.0):
    """Slow random movement between low and high, `rate` changes per second."""
    rng = np.random.default_rng(seed)
    length = n / SR
    count = max(int(rate * length * 2), 2)
    t = np.arange(n) / n
    x = np.zeros(n)
    step = max(n // 6000, 1)
    ts = t[::step]
    xs = np.zeros(len(ts))
    for k in range(1, count + 1):
        amp = rng.normal() / (1 + (k / (rate * length + 1e-9)) ** 2)
        xs += amp * np.cos(2 * np.pi * (k * ts + rng.random()))
    order = np.argsort(np.argsort(xs)) / max(len(xs) - 1, 1)  # flat distribution
    soft = 0.5 * order + 0.5 * (xs - xs.min()) / (np.ptp(xs) + 1e-9)
    x = np.interp(t, np.append(ts, 1.0), np.append(soft, soft[0]))
    return low + (high - low) * x ** power


def circular_filter(x, gain):
    """Zero-phase filter that wraps round the ends."""
    f = np.maximum(rfftfreq(len(x), 1 / SR), 1.0)
    if x.ndim == 2:
        return np.stack([irfft(rfft(x[:, c]) * gain(f), len(x)) for c in range(x.shape[1])], 1)
    return irfft(rfft(x) * gain(f), len(x))


@nb.njit(cache=True)
def _sweep(x, freq, q, mode, laps):
    out = np.zeros(len(x))
    low, band = 0.0, 0.0
    for lap in range(laps):
        for i in range(len(x)):
            g = np.tan(np.pi * min(freq[i], 20000.0) / 48000.0)
            k = 1.0 / q[i]
            a1 = 1.0 / (1.0 + g * (g + k))
            v3 = x[i] - low
            v1 = a1 * band + g * a1 * v3
            v2 = low + g * v1
            band = 2.0 * v1 - band
            low = 2.0 * v2 - low
            if lap == laps - 1:
                out[i] = v1 * k if mode == 0 else (v2 if mode == 1 else x[i] - k * v1 - v2)
    return out


def sweep(x, freq, q=2.0, mode="band", loop=False):
    """State variable filter with moving frequency and resonance."""
    freq = np.broadcast_to(np.asarray(freq, float), x.shape).copy()
    q = np.broadcast_to(np.asarray(q, float), x.shape).copy()
    return _sweep(np.asarray(x, float), freq, q, {"band": 0, "low": 1, "high": 2}[mode], 2 if loop else 1)


def lowpass(x, f, order=2):
    return signal.sosfilt(signal.butter(order, min(f, SR * 0.49), "low", fs=SR, output="sos"), x, axis=0)


def highpass(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, "high", fs=SR, output="sos"), x, axis=0)


def bandpass(x, f1, f2, order=2):
    return signal.sosfilt(signal.butter(order, [f1, min(f2, SR * 0.49)], "band", fs=SR, output="sos"), x, axis=0)


# --- Events and spaces ------------------------------------------------------------

def add(buffer, event, at, gain=1.0, wrap=False):
    """Mix an event in at a sample position, wrapping if asked."""
    n = len(buffer)
    if wrap:
        at %= n
        while len(event) > 0:
            part = min(len(event), n - at)
            buffer[at:at + part] += event[:part] * gain
            event, at = event[part:], 0
        return
    if at < 0:
        event, at = event[-at:], 0
    part = min(len(event), n - at)
    if part > 0:
        buffer[at:at + part] += event[:part] * gain


def pan(x, position):
    """Mono to stereo with a level and a small time difference. -1 left .. 1 right."""
    angle = (position + 1) * np.pi / 4
    delay = int(abs(position) * 0.00045 * SR)
    left = np.concatenate([np.zeros(delay if position > 0 else 0), x, np.zeros(delay if position <= 0 else 0)])
    right = np.concatenate([np.zeros(delay if position <= 0 else 0), x, np.zeros(delay if position > 0 else 0)])
    return np.stack([left * np.cos(angle), right * np.sin(angle)], 1)


def space(length, seed, decay=1.6, damp=2500.0, predelay=0.01, echoes=(), width=1.0, density=1.0):
    """Impulse response of a place: dense decaying noise that darkens as it goes.

    echoes: (time, gain, spread, brightness in Hz) for hillsides and buildings.
    """
    rng = np.random.default_rng(seed)
    n = seconds(length)
    t = np.arange(n) / SR
    out = np.zeros((n, 2))
    base = [rng.normal(size=n) for _ in range(3)]
    for c in range(2):
        raw = base[2] * np.sqrt(1 - width) + base[c] * np.sqrt(width)
        total = np.zeros(n)
        edges = [60, 250, 700, 1800, 4500, 11000]
        for i in range(5):
            mid = np.sqrt(edges[i] * edges[i + 1])
            life = decay / (1 + (mid / damp) ** 1.2)
            total += bandpass(raw, edges[i], edges[i + 1]) * np.exp(-6.9 * t / life) * (1 / (1 + mid / damp))
        # The first moments are single reflections, not yet a wash.
        total *= np.clip(t / 0.05, 0.05, 1) ** 0.4 * density
        total[:seconds(predelay)] = 0
        for (when, gain, spread, bright) in echoes:
            m = seconds(spread * 4)
            burst = rng.normal(size=m) * np.exp(-np.arange(m) / SR / spread) * (1 - np.exp(-np.arange(m) / SR / (spread * 0.3)))
            add(total, lowpass(burst, bright), seconds(when * rng.uniform(0.98, 1.02)), gain)
        out[:, c] = total
    return out / (np.sqrt(np.sum(out ** 2)) + 1e-12) * np.sqrt(2)


def reverb(x, ir, wet=0.3, dry=1.0, wrap=False):
    """Place a sound in a space. Mono or stereo in, stereo out."""
    x = np.stack([x, x], 1) if x.ndim == 1 else x
    if wrap:
        n = len(x)
        folded = np.zeros((n, 2))
        for start in range(0, len(ir), n):
            piece = ir[start:start + n]
            folded[:len(piece)] += piece
        tail = np.stack([irfft(rfft(x[:, c]) * rfft(folded[:, c]), n) for c in range(2)], 1)
        return x * dry + tail * wet
    tail = np.stack([signal.fftconvolve(x[:, c], ir[:, c]) for c in range(2)], 1)
    out = tail * wet
    out[:len(x)] += x * dry
    return out


def mode(freq, decay, length, gain=1.0, phase=0.0, glide=0.0):
    """One ringing partial."""
    t = np.arange(seconds(length)) / SR
    f = freq * (1 + glide * np.exp(-t / 0.05))
    return gain * np.sin(2 * np.pi * np.cumsum(f) / SR + phase) * np.exp(-t / decay)


def modes(table, length, hardness=3000.0, seed=0):
    """Struck body: (frequency, decay, gain) partials with a soft first contact."""
    rng = np.random.default_rng(seed)
    out = sum(mode(f, d, length, g, rng.random() * 0.5) for f, d, g in table)
    return lowpass(out, hardness, 1) * (1 - np.exp(-np.arange(seconds(length)) / SR / 0.0004))


def soft_clip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


# --- Finishing --------------------------------------------------------------------

def level(x, rms_db=-20.0, peak_db=-1.5):
    """Bring to a loudness, never past the peak limit; tames single spikes."""
    x = x - np.mean(x, axis=0)
    rms = np.sqrt(np.mean(x ** 2)) + 1e-12
    x = x * db(rms_db) / rms
    limit = db(peak_db)
    peak = np.max(np.abs(x))
    if peak > limit:
        # Smooth gain reduction instead of clipping.
        env = np.max(np.abs(x), axis=1) if x.ndim == 2 else np.abs(x)
        need = np.minimum(1.0, limit / np.maximum(env, 1e-9))
        w = seconds(0.004)
        need = -signal.oaconvolve(-_lowest(need, w), np.hanning(2 * w + 1) / np.sum(np.hanning(2 * w + 1)), "same")
        x = x * (need[:, None] if x.ndim == 2 else need)
        x = np.clip(x, -limit, limit)
    return x


def peak(x, peak_db=-1.5):
    x = x - np.mean(x, axis=0)
    return x * db(peak_db) / (np.max(np.abs(x)) + 1e-12)


def _lowest(x, w):
    from scipy.ndimage import minimum_filter1d
    return minimum_filter1d(x, 2 * w + 1, mode="nearest")


def save(path, x, quality=0.45):
    """Write an OGG below audio/. quality 0..1."""
    from small_speaker import carry
    full = os.path.join(AUDIO, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    data = np.asarray(carry(path[:-4], x), dtype=np.float32)
    assert np.isfinite(data).all(), path
    assert np.max(np.abs(data)) <= 1.0, (path, np.max(np.abs(data)))
    # The encoder can overshoot sharp attacks, so check what it really made.
    for _ in range(4):
        with sf.SoundFile(full, "w", SR, 1 if data.ndim == 1 else data.shape[1], format="OGG", subtype="VORBIS",
                          compression_level=1.0 - quality) as f:
            for i in range(0, len(data), 24000):  # libsndfile overflows its stack on one big write
                f.write(data[i:i + 24000])
        peak = np.max(np.abs(sf.read(full)[0]))
        if peak < 0.97:
            break
        data = data * (0.93 / peak)
    return full


def cc0(name):
    """A recording from the CC0 effects kit, mono 48 kHz. See docs/credits/atmosphere.md."""
    base = os.environ.get("SFX_CC0", "/tmp/claude-0/s/567714917402/scratchpad/assets/sfx_cc0/sounds")
    for folder in os.listdir(base):
        path = os.path.join(base, folder, name + ".flac")
        if os.path.exists(path):
            x, rate = sf.read(path, always_2d=True)
            x = x.mean(axis=1)
            return x if rate == SR else signal.resample_poly(x, SR, rate)
    raise FileNotFoundError(name)
