"""Two homes with broad windows: the halls lie at the outer walls."""
from semis import semi

KIT = dict(H0=-6.04, H1=-4.36, R=-0.12, F=-3.72, B=3.74, top=2.50, up=2.78, high=5.10, bay=False, porch=0.98,
           split=-3.60, gap=(-3.0, -1.0), bath=-3.85, zm=-0.11)


def rooms(layout, seed):
    return semi("semi_b", KIT, layout, seed, {0: -1, 1: 1}, -1)


ALL = [lambda: rooms(0, 65), lambda: rooms(1, 67)]
