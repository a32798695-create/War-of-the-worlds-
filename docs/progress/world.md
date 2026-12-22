# World: progress and decisions

Owner: World team. Code: `scripts/world/`, `shaders/world/`, `tools/world/`.

## Pipeline (`tools/world`, run in order with `/opt/art/bin/python`)
| Stage | Makes |
|---|---|
| `s1_terrain.py` | land forms from designed ridges and anchors, stream-power incision, droplets, cliffs |
| `s2_water.py` | river, streams, ponds, Lake Isley, quarry, marsh; water levels that only fall |
| `s3_roads.py` | road and rail network, heights, cuttings, embankments, bridges |
| `s4_land.py` | woods, fields, moor, marsh, hedges, walls |
| `s5_places.py` | plots, buildings, yards, props, doors, walk graphs, sites |
| `s6_export.py` | compact files in `resources/world/` |

Hand-written design data: `design.py` (water, relief), `design_roads.py`, `design_places.py`.
Scratch output is in `tools/world/_cache/` (not in git).

## Conventions
- Map x, z in -4096..4096. Height sample (row, col) sits at x = -4096 + 2 col, z = -4096 + 2 row.
- Both the GPU and the CPU split every 2 m cell along the (x, z) to (x+1, z+1) diagonal, like Jolt.
- A model's front faces -Z. Yaw turns about +Y.
