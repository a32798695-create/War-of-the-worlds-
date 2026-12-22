"""List the steepest roads and the largest cuts and fills."""
import pickle

import design_roads as dr
from common import *

net = pickle.load(open(cache_path('s3_network.pkl'), 'rb'))
rows = []
for r in net['roads']:
    g = np.gradient(r['h'], 2.0)
    lim = dr.KINDS[r['kind']]['grade']
    i = int(np.argmax(abs(g)))
    e = np.abs(r['h'] - r['ground'])
    j = int(np.argmax(e))
    rows.append((abs(g[i]) / lim, f"{r['name']:22s} {r['kind']:9s} grade {g[i]:+.3f} at {r['p'][i].round()}  worst cut/fill {r['h'][j] - r['ground'][j]:+.1f} at {r['p'][j].round()}"))
rows.sort(key=lambda t: -t[0])
for q in rows[:24]:
    print(f"{q[0]:.2f}", q[1])
