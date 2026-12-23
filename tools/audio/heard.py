"""How loud each second of a recording is: all of it, and what a phone's own speaker leaves.

  heard.py recording.wav        with recording.txt beside it, what happened when
"""
import os
import sys

import numpy as np
import soundfile as sf

import small_speaker

x, rate = sf.read(sys.argv[1], always_2d=True)
small_speaker.SR = rate
high = small_speaker._above(x)
notes = {}
told = os.path.splitext(sys.argv[1])[0] + ".txt"
if os.path.exists(told):
    for line in open(told):
        part = line.split(None, 2)
        try:
            notes.setdefault(int(float(part[1])), []).append(part[2].strip())
        except (ValueError, IndexError):
            pass
step = rate
rows = []
for i in range(0, len(x) - step // 2, step):
    rows.append((small_speaker.loudness(x[i:i + step]), small_speaker.loudness(high[i:i + step])))
    both = rows[-1]
    bar = "#" * int(max(0, (both[1] + 60) / 1.5))
    print("%3d s  %6.1f %6.1f  %-32s %s" % (i // step, both[0], both[1], bar, "; ".join(notes.get(i // step, [])[:3])))
rows = np.array(rows)
print("HEARD whole: loudest %.1f, middle %.1f LUFS; phone speaker: loudest %.1f, middle %.1f; peak %.1f dB"
      % (rows[:, 0].max(), np.median(rows[:, 0]), rows[:, 1].max(), np.median(rows[:, 1]), 20 * np.log10(np.abs(x).max() + 1e-9)))
