"""Terraced house with a bay, front door on the right."""
from terraces import terrace


def rooms(layout, seed):
    return terrace("terrace_b", -1, 2.67, 9.4, -1.75, -0.35, -0.72, layout, seed)


ALL = [lambda: rooms(0, 21), lambda: rooms(1, 22)]
