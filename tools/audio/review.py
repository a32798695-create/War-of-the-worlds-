"""Check finished sounds without ears: spectrogram sheet plus hard numbers.

  review.py out.png name [name...]      names are paths below audio/, globs allowed
Prints peak, loudness, DC, and for loops the jump across the seam compared with
the usual step between neighbouring samples (1 means no seam at all).
"""
import glob
import os
import sys

import numpy as np
import soundfile as sf
from PIL import Image, ImageDraw
from scipy import signal

from synth import AUDIO, SR
from loops import LOOPS

files = []
for pattern in sys.argv[2:]:
    files += sorted(glob.glob(os.path.join(AUDIO, pattern + ".ogg")))
cells = []
for path in files:
    x, rate = sf.read(path, always_2d=True)
    name = os.path.relpath(path, AUDIO)[:-4]
    mono = x.mean(axis=1)
    top = 20 * np.log10(np.max(np.abs(x)) + 1e-9)
    loud = 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-9)
    loop = any(name == l or (l.endswith("*") and name.startswith(l[:-1])) for l in LOOPS)
    step = np.abs(np.diff(mono))
    seam = abs(mono[0] - mono[-1]) / (np.sqrt(np.mean(step ** 2)) + 1e-12)
    ends = max(np.abs(x[:3]).max(), np.abs(x[-3:]).max())
    clipped = int(np.sum(np.abs(x) > 0.999))
    flag = " <-- LOOK" if clipped or (loop and seam > 4) or (not loop and ends > 0.02) or abs(mono.mean()) > 0.003 else ""
    print(f"{name:32s} {len(mono) / SR:6.2f}s peak {top:6.1f} rms {loud:6.1f} {'seam %.2f' % seam if loop else 'ends %.4f' % ends}{flag}")
    if len(mono) < 9600:
        mono = np.pad(mono, (0, 9600 - len(mono)))
    f, t, s = signal.spectrogram(mono, SR, nperseg=2048, noverlap=1024 if len(mono) > SR * 6 else 1920)
    rows = np.geomspace(30, 20000, 200)
    picture = np.stack([np.interp(rows, f, s[:, i]) for i in range(0, s.shape[1], max(s.shape[1] // 400, 1))], 1)
    picture = 10 * np.log10(picture + 1e-14)
    picture = np.clip((picture - picture.max() + 85) / 85, 0, 1)[::-1]
    rgb = np.stack([np.clip(picture * 1.6 - 0.35, 0, 1), np.clip(picture * 1.5 - 0.6, 0, 1), np.clip(1.6 * picture * (1.2 - picture), 0, 1)], 2)
    cell = Image.fromarray((rgb * 255).astype(np.uint8)).resize((420, 200))
    ImageDraw.Draw(cell).text((6, 4), name, fill=(255, 255, 255))
    cells.append(cell)
cols = 4
sheet = Image.new("RGB", (cols * 426, (len(cells) + cols - 1) // cols * 206), (20, 20, 20))
for i, cell in enumerate(cells):
    sheet.paste(cell, (i % cols * 426, i // cols * 206))
sheet.save(sys.argv[1])
