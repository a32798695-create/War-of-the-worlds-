"""Terraced house with the front door on the left."""
from terraces import terrace


def rooms(layout, seed):
    return terrace("terrace_a", 1, 2.47, 9.0, -1.55, -0.35, -0.30, layout, seed)


ALL = [lambda: rooms(0, 11), lambda: rooms(1, 12)]
