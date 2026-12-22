"""Reader for the MHP1 container the CC0 MakeHuman data was downloaded in.

Layout, worked out from the bytes: a gzip stream holding the magic `MHP1`, a
little-endian uint32 header length, a JSON header (`meta` plus a list of named
typed arrays with byte offsets) and then the array data. Only numpy views are
created; nothing in the file is executed.
"""
import json
import zlib

import numpy as np

_TYPES = {
    "Uint8Array": np.uint8, "Int8Array": np.int8, "Uint16Array": np.uint16, "Int16Array": np.int16,
    "Uint32Array": np.uint32, "Int32Array": np.int32, "Float32Array": np.float32,
}
_LIMIT = 256 * 1024 * 1024


def read_pack(path):
    """Return (meta, {name: ndarray}) for one .pack file."""
    with open(path, "rb") as handle:
        raw = zlib.decompressobj(31).decompress(handle.read(), _LIMIT)
    if raw[:4] != b"MHP1":
        raise ValueError("%s is not an MHP1 pack" % path)
    header_length = int.from_bytes(raw[4:8], "little")
    header = json.loads(raw[8:8 + header_length])
    base = 8 + header_length
    arrays = {}
    for entry in header["arrays"]:
        dtype = np.dtype(_TYPES[entry["type"]])
        start = base + entry["offset"]
        end = start + entry["length"] * dtype.itemsize
        if end > len(raw):
            raise ValueError("%s: array %s runs past the end" % (path, entry["name"]))
        arrays[entry["name"]] = np.frombuffer(raw[start:end], dtype=dtype)
    return header["meta"], arrays
