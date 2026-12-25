"""Deep sounds that a phone's own speaker can still play.

  small_speaker.py            bring every listed sound of audio/ up to its mark
  small_speaker.py --check    only print where each one stands

Such a speaker plays next to nothing below about 480 Hz. A horn of 50 Hz, thunder or a step
three hundred metres away is silent on it, however loud it is on headphones. The ear completes a
deep tone from its overtones, so these sounds get some: first what they have above 480 Hz is
lifted, by 9 dB at most, then overtones made from the deep part itself fill the rest. The deep
part stays as it was. synth.save() does this to every new sound; doing it twice changes nothing.
"""
import os
import sys

import numpy as np
from scipy.fft import irfft, rfft, rfftfreq
from scipy.ndimage import maximum_filter1d
from scipy.signal import lfilter

from loops import LOOPS as SKY_LOOPS

SR = 48000
EDGE = 480.0
LIFT = 9.0
LOOPS = SKY_LOOPS + ["tripod/idle", "tripod/beam_loop", "tripod/rumble"]

# Loudness that has to be left up there (LUFS of the loudest 0.4 s), and what the overtones are:
# "tone" follows the pitch, "roar" is rough air that beats with the deep part, "" only lifts.
MARKS = {
    "tripod/horn": (-20.0, "tone"), "tripod/groan": (-21.0, "tone"), "tripod/slit": (-23.0, "tone"),
    "tripod/shutters": (-24.0, "tone"), "tripod/idle": (-32.0, "tone"), "tripod/step_far": (-31.0, "roar"),
    "tripod/step": (-21.5, "roar"), "tripod/knock": (-30.0, "roar"), "tripod/collapse": (-21.5, "roar"),
    "tripod/rumble": (-28.0, "roar"), "tripod/tremor": (-26.0, "roar"), "tripod/crack": (-19.0, ""),
    "tripod/debris": (-21.5, ""), "weather/thunder_far": (-40.0, "roar"), "weather/thunder_mid": (-33.0, "roar"),
    "weather/thunder_close": (-26.0, "roar"), "player/heartbeat": (-33.0, "roar"), "places/tremor": (-32.0, "roar"),
    "interface/start": (-28.0, "tone"), "interface/mode_tripod": (-25.0, "tone"), "interface/reject": (-32.0, "tone"), "steps/walk_wood": (-31.0, ""),
    "steps/run_wood": (-28.0, ""), "steps/walk_dirt": (-30.0, ""), "steps/run_dirt": (-27.0, ""),
    "steps/walk_carpet": (-32.0, ""), "steps/run_carpet": (-29.0, ""), "houses/door_close": (-26.0, ""), "houses/stair_creak": (-29.0, ""),
    "cars/engine_car": (-25.0, "tone"), "cars/engine_van": (-25.0, "tone"), "cars/engine_diesel": (-25.0, "tone"),
    "cars/car_door_close": (-26.0, ""), "cars/car_crash_heavy": (-19.0, "roar"), "cars/suspension_knock": (-28.0, "roar"),
    "machine/horn": (-19.5, "tone"), "machine/horn_answer": (-24.0, "tone"), "machine/stomp": (-18.5, "roar"), "machine/stride_wind": (-28.0, "roar"),
    "machine/machine_wake": (-23.0, "roar"), "machine/weapon": (-28.0, "tone"), "machine/lamp_switch": (-27.0, ""),
    "music/storm": (-29.0, ""), "music/emergence": (-24.0, ""), "music/pursuit": (-29.0, ""), "music/unease": (-33.0, ""),
}


def mark_of(name):
    """The mark of a sound by the longest matching start of its path below audio/."""
    fitting = [k for k in MARKS if name.startswith(k)]
    return MARKS[max(fitting, key=len)] if fitting else None


def loudness(x):
    """LUFS of the loudest 0.4 s, after ITU-R BS.1770."""
    b1, a1 = [1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585]
    b2, a2 = [1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621]
    y = lfilter(b2, a2, lfilter(b1, a1, x, axis=0), axis=0) ** 2
    y = y.mean(axis=1) if y.ndim == 2 else y
    n = int(SR * 0.4)
    y = np.pad(y, (0, max(n - len(y), 0)))
    total = np.cumsum(np.insert(y, 0, 0.0))
    return -0.691 + 10 * np.log10(max((total[n:] - total[:-n]).max() / n, 1e-14))


def _through(x, gain):
    """Filter by a gain over frequency, without delay and round the ends, so loops stay loops."""
    f = rfftfreq(len(x), 1.0 / SR)
    g = gain(np.maximum(f, 1e-3))
    return irfft(rfft(x, axis=0) * (g[:, None] if x.ndim == 2 else g), len(x), axis=0)


def _above(x, edge=EDGE):
    return _through(x, lambda f: 1.0 / np.sqrt(1.0 + (edge / f) ** 8))


def _smooth(x, width):
    return np.maximum(_through(x, lambda f: np.exp(-2.0 * (np.pi * width * f) ** 2)), 0.0)


def _overtones(x, kind, seed):
    deep = _through(x, lambda f: 1.0 / np.sqrt(1.0 + (f / EDGE) ** 8))
    slow = np.sqrt(_smooth(deep ** 2, 0.030)) + 1e-9
    beat = deep / slow
    if kind == "tone":
        # A bent wave has overtones of the same pitch, even ones too because it is bent off centre.
        made = np.tanh(2.4 * beat + 0.9) * slow
        return _through(made, lambda f: 1.0 / np.sqrt(1.0 + (EDGE / f) ** 6) / (1.0 + (f / 1300.0) ** 2))
    noise = np.random.default_rng(seed).normal(size=x.shape)
    # From where the deep part ends, falling evenly: with a gap between them it would be a hiss of its own.
    noise = _through(noise, lambda f: 1.0 / np.sqrt(1.0 + (170.0 / f) ** 6) / (1.0 + (f / 480.0) ** 1.5))
    return noise * slow * (0.30 + 0.70 * np.clip(beat, 0.0, 2.0))


def _tamed(x, top):
    """Peaks below `top`, by a gain that moves smoothly."""
    env = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    if env.max() <= top:
        return x
    w = int(SR * 0.004)
    over = maximum_filter1d(np.maximum(env / top, 1.0), 2 * w + 1, mode="wrap")
    over = np.maximum(_smooth(over, 0.0016), 1.0)
    x = x / (over[:, None] if x.ndim == 2 else over)
    return np.clip(x, -top, top)


def _reach(make, want, most):
    """The smallest gain up to `most` that brings make(gain) to the wanted loudness."""
    if loudness(_above(make(most))) < want:
        return most
    lo, hi = 0.0, most
    for _ in range(14):
        middle = (lo + hi) * 0.5
        if loudness(_above(make(middle))) < want:
            lo = middle
        else:
            hi = middle
    return hi


def carry(name, x):
    """The sound as it should be saved: unchanged unless a small speaker would lose it."""
    mark = mark_of(name)
    if mark is None:
        return x
    want, kind = mark
    x = np.asarray(x, dtype=np.float64)
    if want - loudness(_above(x)) < 1.0:
        return x
    from synth import fade
    # Loops are treated round their ends. A single sound gets room, or its start would echo at its end.
    room = 0 if is_loop(name) else int(SR * 0.25)
    wide = np.pad(x, [(room, room)] + [(0, 0)] * (x.ndim - 1))
    top = max(np.abs(x).max(), 0.5)
    high = _above(wide)
    out = wide + high * _reach(lambda g: wide + high * g, want, 10 ** (LIFT / 20) - 1.0)
    if kind and want - loudness(_above(out)) > 0.3:
        lifted = out
        extra = _overtones(wide, kind, sum(name.encode()))
        out = lifted + extra * _reach(lambda g: lifted + extra * g, want, 40.0)
    out = out[room:len(out) - room] if room else out
    if room:
        out = fade(out, 0.002, min(0.05, 0.25 * len(out) / SR))
    return _tamed(out, top)


def is_loop(name):
    return any(name == l or (l.endswith("*") and name.startswith(l[:-1])) for l in LOOPS)


def _close(path, x, write):
    """The encoder bends the ends of a loop a little. Bends the last 15 ms back until they meet the start."""
    import soundfile as sf
    n = int(SR * 0.015)
    ramp = 0.5 - 0.5 * np.cos(np.pi * np.arange(1, n + 1) / n)
    for _ in range(4):
        y = sf.read(path, always_2d=True)[0]
        gap = y[0] - (2.0 * y[-1] - y[-2])
        if np.abs(gap).max() < 1.5 * np.sqrt(np.mean(np.diff(y, axis=0) ** 2)):
            return
        x = np.array(x)
        x[-n:] += (ramp[:, None] * gap).reshape(x[-n:].shape)
        write(x)


if __name__ == "__main__":
    import glob

    import soundfile as sf

    from synth import AUDIO, save
    only = [a for a in sys.argv[1:] if not a.startswith("--")]
    low = 0
    for path in sorted(glob.glob(os.path.join(AUDIO, "**/*.ogg"), recursive=True)):
        name = os.path.relpath(path, AUDIO)[:-4]
        mark = mark_of(name)
        if mark is None or (only and not any(name.startswith(o) for o in only)):
            continue
        x = sf.read(path)[0]
        before = loudness(_above(x))
        if "--check" not in sys.argv and mark[0] - before >= 1.0:
            done = carry(name, x)
            save(name + ".ogg", done, 0.45)
            if is_loop(name):
                _close(path, done, lambda y: save(name + ".ogg", y, 0.45))
            y = sf.read(path)[0]
            print("%-28s %6.1f -> %6.1f (mark %.0f)   whole %6.1f -> %6.1f" % (name, before, loudness(_above(y)), mark[0], loudness(x), loudness(y)))
            before = loudness(_above(y))
        elif "--check" in sys.argv:
            print("%-28s %6.1f (mark %.0f)%s" % (name, before, mark[0], "   <-- too quiet" if mark[0] - before >= 1.5 else ""))
        low += mark[0] - before >= 1.5
    print("%d below their mark" % low)
    sys.exit(1 if low else 0)
