# World: progress and decisions

Owner: World team. Code: `scripts/world/`, `scenes/world/`, `shaders/world/`, `tools/world/`.
Assets: `models/world/`, `textures/world/`, `resources/world/`. Tests: `tests/unit/test_world_*.gd`.

## What exists
A valley of 8192 x 8192 m: Fennick with its Market Green, Pell Crossing, Orin's Mill, Dunmoor,
Low Tarrow, the Kessler Works, Ganton Quarry, Isley Dam and its lake, a railway and a highway,
33 farms, woods, moor, marsh, about 3,260 buildings, 8,100 other objects and 620,000 trees. Places with a
character of their own: autumn fair, two wind farms, airfield, lake camp, sawmill, scrapyard, football
ground, observatory, castle ruin, windmills, orchards, hop gardens. Eight of them (`ELSEWHERE` in
`s8_tables.py`) have paths, spots and people like a small settlement.

All 88 km of road, 52 km of footpath and 23 bridges can be walked (`tests/unit/test_world_roads.gd`).

## Pipeline (`tools/world`, in this order, with `/opt/art/bin/python`)
`tools/world/rebuild.sh roads|places|maps|paving|models` runs all stages from the one a change begins at.

| Stage | Makes |
|---|---|
| `s1_terrain.py`, `s2_water.py` | land forms, erosion; rivers, streams, ponds, Lake Isley |
| `s3_roads.py`, `s4_land.py`, each first with `plan` | roads, railway, bridges, cuttings; woods, fields, moor, hedges, walls |
| `s5_places.py` (with `s5_greens.py`, `s5_country.py`, `s5_yards.py`, `approaches.py`) | plots, buildings, yards, props, doors, walk graphs, sites; the raised ends of the bridges |
| `s6_maps.py`, `s7_meshes.py`, `s7_water.py` | rasters; carriageways, pavements, kerbs, water sheets |
| `s8_tables.py`, `s9_ground_meshes.py`, `s10_trees.py` | tables by 128 m cell; mesh tiles; every tree, colours for the distance |
| `kit/build.py bridges`, `kit/bridges.py` | bridge models on the finished ground, their decks and walls to stand on |
| `pack.gd -- tables tables`, `-- tables trees_table` | `resources/world/*.res` |
| `kit/build.py`, `kit/levels.py`, `s12_far.py` | buildings, vehicles, props; their coarser levels; everything for the distance |
| `s11_map.py <folder with the fonts>` | the map in the player's hand |
| `tex/ground.py`, `tex/structure.py`, `tex/signs.py`, `tex/noise.py`, `veg/leaves.py`, `veg/clumps.py`, `veg/bark.py`, `veg/bake.py` | materials, lettering, plants |

Hand-written design data: `design.py` (water, relief), `design_roads.py`, `design_places.py`. Scratch
output is in `tools/world/_cache/` (not in git). Stages 3 and 4 run twice: the `plan` lays the roads as
first drawn, and stage 5 places everything along them; the second run leads them round cliffs and lakes.
So a new bend does not reshuffle the valley.

## At run time
- `ValleyWorld` owns the data (`WorldData`) and answers every query of `WorldProvider`; heights, water,
  surfaces and blockers may be asked from any thread once `prepare()` is done.
- `WorldStreamer` builds cells of `WorldLayer`s in workers and sets them up on the main thread in slices of
  0.9 ms. `ViewLayer`s hand rows to `WorldViewer`, which gathers one draw list per model and level.
- Only the main thread touches the renderer (`WorldDrawList.hand_over`). Large files load in a `Thread` of
  its own: `load()` inside a pool task leaves the pictures in ordinary memory.
- `WorldImpacts`, `WorldScars`, `WorldDamage`, `WorldMemory`: craters, fires, felled trees, crushed cars,
  and their saved state.
- `WorldTremor` keeps the two shocks of the ground that are felt most where the viewer stands
  (`Events.ground_impact`, weaker with distance) as two global shader values. Leaves, grass, hedges and wires
  shake by them, water shows rings that run outwards. Nothing is moved by script.
- `WorldBirds`: three to seven flocks of up to 36 rooks, pigeons and gulls rest near the viewer: in fields, in
  the crowns of trees, on water. A heavy step, a horn, the ray, thunder, a crash or somebody who comes close
  makes them rise; they circle and settle elsewhere, and leave for good when the storm gathers. One mesh and
  one draw call per flock, every bird is worked out in `bird.gdshader`; four flocks cost 0.03 ms a picture.
- `NavLayer`: walking map round the settlements. Neighbouring cells share the corners along their border;
  joining them by distance, as the engine does by default, took seconds for each new cell. `NavPieces`
  puts its triangles together to large convex pieces. `NavLayer.layers_between(from, to)` limits a search
  to the cells near the way: 0.2 ms instead of 1.1.

## Buildings, near and far
- One model exists at four levels. Within its cell (64 m) everything is one mesh; beyond that a far tile
  (256 m, `horizon.res`, made by `s12_far.py`) draws the town. What a machine has touched is drawn alone.
- Shadows of buildings come only from shapes in the far tiles that nobody sees. They stand 14 cm inside
  the walls and are moved another 9 cm away from the sun (`caster.gdshader`), so that a wall never lies in its own
  shadow. `s12_far.py` measures each building against its real model for six positions of the sun: 1 % of
  its sunlit surface is wrongly dark, 1.7 % wrongly lit.
- Doors and window frames set back into a wall lie about where the shape that throws the shadow has its face,
  and would wear a jagged shadow of it. `structure_body.gdshaderinc` looks up the sun 13 cm outside the wall
  (`LIGHT_VERTEX`).
- Every pane has the number of its room (`kit/panes.py`), the same at every level: the lamps that burn in
  a house are the same ones from near and far. Greenhouses stay dark.
- The shade of a model (`occlude()` in `kernel.py`) is stored in the corners of its faces, but measured all over
  them; the corners get the values that fit best. Measured at the corners alone, roofs beside a chimney, walls
  under a sill and whole shop fronts behind their sign came out up to black.
- `WorldLamps`: ten real lights serve the lamps closest to the player, in the streets and at the fair.
  All others only glow. Power failure, a fallen post and a burnt-out house put them out.
- A corner without a colour is stored as black. `bake()` in `kernel.py` stops at a place, direction or colour
  that is not a number, and `test_world_places.gd` looks for black corners in the finished library.
- Dirt at the foot of walls belongs to upright faces only: the height above the ground is not known for others
  (`above` in `structure_body.gdshaderinc`).
- Heaps throw the shadow of their own second level drawn in by a few centimetres (`core()` in `s12_far.py`).
- Changing one model: `kit/build.py <group> <names>`, then `rebuild.sh models`. `build.py <group> --pack`
  only writes the library again.
- A garden plot is one model with hundreds of leaves. For the lowest preset the library also holds it without
  its finest level (`LIGHT` in `kit/props.py`, `WorldKit.light`): 7,000 triangles less, three times over with shadows.

## Ground and herbs
- Rock faces go by the slope of the triangle that is drawn, at every distance. The smoothed direction smears
  ledges, and even puddles, down cliffs and quarry walls (`cliff` in `terrain.gdshaderinc`).
- Beyond `detail_start` rock wears the same layer as underfoot, four times as large. It is laid on from the side
  from a slope of 27 degrees on, so that its beds follow the hillside; other ground only from 39 degrees.
- Boulders lie on slopes up to 37 degrees (`rock()` in `veg_rules.gd`).
- Herbs have two levels: the fine one up to `plant_near`, the coarse one up to `plant`.

## Hedges and leaves
- Leaf cards are mostly holes: scattered over a plain body they never close, and the hedge looks like a painted
  box. So the body itself wears a picture of dense leaves (`WALLS` in `veg/clumps.py`, code 132 + kind in UV2.x),
  seamless on all sides, and the cards are sprigs that begin inside it. Both ends have sprigs of their own.
- Pieces are turned and mirrored at random (`HedgeLayer.build`), and their colour changes gently along the hedge
  (`hedge_tone()` in `world_common.gdshaderinc`), the same near and far.
- After a change to leaves: `veg/clumps.py` (`walls`: only those two pictures), `shrink.py foliage_albedo
  foliage_normal`, `veg/bake.py plants`, `veg/bake.py impostors` for the distance, `tools/common/import.sh`.
  Cells 24 and 25 of the atlas are free.

## Conventions
- Map x, z in -4096..4096. Height sample (row, col) sits at x = -4096 + 2 col, z = -4096 + 2 row.
- Both the GPU and the CPU split every 2 m cell along the (x, z) to (x+1, z+1) diagonal. Jolt splits a
  height map along the other one, so `BodyLayer` hands it the ground turned by 90 degrees.
- `get_floor_height` knows one height for each point: the deck, where there is one. Whoever walks below a
  bridge (Works Link, South Road, Corrow Trunk Road) must ask `get_height`.
- A model's front faces -Z. Yaw turns about +Y.
- Shelters, viewpoints, ways out and the start are places where a caught player may wake up: free of walls and
  water (`test_world_places.gd`) and reachable on foot. Viewpoints stand in `design_places.py`; after a change there
  `s8_tables.py` and `pack.gd -- tables tables` are enough.

## Measured on 23 December, MEDIUM, on a busy desktop processor with software graphics
| What | Number | Budget |
|---|---|---|
| Ten places at MEDIUM, whole game: draws, triangles | 114 to 215, 0.14 to 0.39 M | 500, 0.55 M |
| The same: video memory | 406 to 439 MB | 450 MB |
| The same places at LOW: draws, triangles, video memory | 92 to 194, 0.10 to 0.25 M, 317 to 340 MB | 350 MB |
| Bridges, tracks, highway at MEDIUM: draws, triangles, video memory | 123 to 246, 0.18 to 0.31 M, 404 MB | |
| Ordinary memory of the valley alone (earlier that day) | 128 MB (207 MB with engine and autoloads) | 250 MB |
| Ride at 20 m/s, 30 s, whole game (earlier that day): 95 of 100 phone frames | under 3.7 ms | 4.0 ms |

Not measured: a real phone, and LOW, HIGH and ULTRA beyond a first look.

## Known weaknesses
- The village green with all its people is the dearest view: 0.39 M triangles, 431 MB of video memory.
- Up close: blurred bark, large orchard leaves, mown grass like specks.
- Burning streets by night were looked at little.
- Nothing stands beyond the edge of the valley. Side walls lose their creeper and patches beyond the range of
  the cells. Optional pieces of walls throw no shadow.
