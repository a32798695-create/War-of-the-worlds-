"""Two homes behind two bays: the halls lie side by side at the wall between them."""
from semis import semi

KIT = dict(H0=0.12, H1=2.25, R=6.52, F=-3.32, B=4.04, top=2.55, up=2.82, high=5.05, bay=True, bay_x=4.45, wall=-3.6,
           porch=0.98, split=3.15, gap=(3.32, 4.42), bath=2.45, zm=-0.06)


def rooms(layout, seed):
    return semi("semi_a", KIT, layout, seed, {0: 1, 1: -1, 4: 1, 5: -1}, 1)


ALL = [lambda: rooms(0, 61), lambda: rooms(1, 63)]
