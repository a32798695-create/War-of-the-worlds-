# World: progress and decisions

Owner: World team. Code: `scripts/world/`, `scenes/world/`, `shaders/world/`, `tools/world/`.
Assets: `models/world/`, `textures/world/`, `resources/world/`. Tests: `tests/unit/test_world_*.gd`.

## What exists
A valley of 8192 x 8192 m: Fennick with its Market Green, Pell Crossing, Orin's Mill, Dunmoor,
Low Tarrow, the Kessler Works, Ganton Quarry, Isley Dam and its lake, a railway and a highway,
33 farms, woods, moor, marsh, about 3,260 buildings, 8,100 other objects and 620,000 trees. Places with a
character of their own: autumn fair, two wind farms, airfield, lake camp, sawmill, scrapyard, football
ground, observatory, windmills, orchards, hop gardens.

## Pipeline (`tools/world`, in this order, with `/opt/art/bin/python`)
| Stage | Makes |
|---|---|
| `s1_terrain.py`, `s2_water.py` | land forms, erosion; rivers, streams, ponds, Lake Isley |
| `s3_roads.py`, `s4_land.py` | roads, railway, bridges, cuttings; woods, fields, moor, hedges, walls |
| `s5_places.py` (with `s5_greens.py`, `s5_country.py`) | plots, buildings, yards, props, doors, walk graphs, sites |
| `s6_maps.py`, `s7_meshes.py`, `s7_water.py` | rasters; carriageways, pavements, kerbs, water sheets |
| `s8_tables.py`, `s9_ground_meshes.py`, `s10_trees.py` | tables by 128 m cell; mesh tiles; every tree, colours for the distance |
| `pack.gd -- tables tables`, `-- tables trees_table` | `resources/world/*.res` |
| `kit/build.py`, `kit/levels.py`, `s12_far.py` | buildings, vehicles, props; their coarser levels; everything for the distance |
| `s11_map.py` | the map in the player's hand |
| `tex/ground.py`, `tex/structure.py`, `tex/signs.py`, `tex/noise.py`, `veg/leaves.py`, `veg/clumps.py`, `veg/bark.py`, `veg/bake.py` | materials, lettering, plants |

Hand-written design data: `design.py` (water, relief), `design_roads.py`, `design_places.py`. Scratch
output is in `tools/world/_cache/` (not in git). A change of places needs stages 5, 8, `pack.gd -- tables
tables` and 12; one that moves trees or paves ground needs 5 to 12.

## At run time
- `ValleyWorld` owns the data (`WorldData`) and answers every query of `WorldProvider`; heights, water,
  surfaces and blockers may be asked from any thread once `prepare()` is done.
- `WorldStreamer` builds cells of `WorldLayer`s in workers and sets them up on the main thread in slices of
  0.9 ms. `ViewLayer`s hand rows to `WorldViewer`, which gathers one draw list per model and level.
- Only the main thread touches the renderer (`WorldDrawList.hand_over`). Large files load in a `Thread` of
  its own: `load()` inside a pool task leaves the pictures in ordinary memory.
- `WorldImpacts`, `WorldScars`, `WorldDamage`, `WorldMemory`: craters, fires, felled trees, crushed cars,
  and their saved state.
- `NavLayer`: walking map round the settlements. Neighbouring cells share the corners along their border;
  joining them by distance, as the engine does by default, took seconds for each new cell. `NavPieces`
  puts its triangles together to large convex pieces. `NavLayer.layers_between(from, to)` limits a search
  to the cells near the way: 0.2 ms instead of 1.1.

## Conventions
- Map x, z in -4096..4096. Height sample (row, col) sits at x = -4096 + 2 col, z = -4096 + 2 row.
- Both the GPU and the CPU split every 2 m cell along the (x, z) to (x+1, z+1) diagonal, like Jolt.
- A model's front faces -Z. Yaw turns about +Y.

## Measured on 23 December, MEDIUM, on a busy desktop processor with software graphics
| What | Number | Budget |
|---|---|---|
| Six places, whole game: draws, triangles | 86 to 207, 0.12 to 0.31 M | 500, 0.55 M |
| Video memory, ordinary memory, whole game | 387 to 394 MB, 288 to 299 MB | 450 MB, 480 MB |
| Ordinary memory of the valley alone | 128 MB (207 MB with engine and autoloads) | 250 MB |
| Ride at 20 m/s, 30 s, whole game: 95 of 100 phone frames | under 3.7 ms | 4.0 ms |
| The same ride: worst process time in a frame, worst phone frame | 9.1 ms, 19.9 ms | |

Not measured: a real phone, and LOW, HIGH and ULTRA beyond a first look.

## Known weaknesses
- Woods reach the triangle share of the valley (0.31 M). Trees 30 to 100 m away are made of few, large clumps
  that can look like huge leaves against the sky, the willow most of all.
- Up close: blurred bark and hedge leaves, large orchard leaves, mown grass like specks.
- The yard of the works is empty, containers are plain boxes, the wide path of the fair has a grey streak in
  its middle, bridge abutments show wedges.
- Fair rides stand still. Buildings burn but are not crushed. Night, rain and burning streets were looked at little.
