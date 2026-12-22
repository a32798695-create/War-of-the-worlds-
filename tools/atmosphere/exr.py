"""Minimal OpenEXR writer: uncompressed half-float scanlines, RGB or RGBA."""
import struct

import numpy as np


def write_exr(path, image):
    """image: float array [height, width, 3 or 4]."""
    image = np.asarray(image, dtype=np.float32)
    height, width, count = image.shape
    names = ["R", "G", "B", "A"][:count]
    order = sorted(range(count), key=lambda i: names[i])  # EXR stores A, B, G, R

    def attribute(name, kind, data):
        return name.encode() + b"\0" + kind.encode() + b"\0" + struct.pack("<i", len(data)) + data

    channels = b""
    for i in order:
        channels += names[i].encode() + b"\0" + struct.pack("<iB3xii", 1, 0, 1, 1)
    channels += b"\0"
    window = struct.pack("<4i", 0, 0, width - 1, height - 1)
    header = struct.pack("<ii", 20000630, 2)
    header += attribute("channels", "chlist", channels)
    header += attribute("compression", "compression", b"\0")
    header += attribute("dataWindow", "box2i", window)
    header += attribute("displayWindow", "box2i", window)
    header += attribute("lineOrder", "lineOrder", b"\0")
    header += attribute("pixelAspectRatio", "float", struct.pack("<f", 1.0))
    header += attribute("screenWindowCenter", "v2f", struct.pack("<2f", 0.0, 0.0))
    header += attribute("screenWindowWidth", "float", struct.pack("<f", 1.0))
    header += b"\0"

    half = np.clip(image, -65000.0, 65000.0).astype(np.float16)
    line_bytes = width * count * 2
    start = len(header) + 8 * height
    with open(path, "wb") as out:
        out.write(header)
        out.write(struct.pack("<%dQ" % height, *[start + y * (8 + line_bytes) for y in range(height)]))
        for y in range(height):
            out.write(struct.pack("<ii", y, line_bytes))
            for i in order:
                out.write(half[y, :, i].tobytes())
