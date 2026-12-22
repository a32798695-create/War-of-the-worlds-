# Machine team: working notes

Branch: `worktree-agent-a6b5032cc1c11c294` (based on 64a8efa).

## Design decisions
- Model generated in `tools/tripod/` (bpy/mathutils + numpy): `harrow_spec.py` dimensions, `meshkit.py`
  primitives, `harrow_leg.py`, `harrow_body.py`, `harrow_bell.py`, `build_harrow.py` -> `models/tripod/harrow.glb`.
  Build: `tools/common/heavy.sh /opt/art/bin/python tools/tripod/build_harrow.py` (`--fast` = few AO rays).
- Flat skeleton: 78 bones without parents, rest basis = yaw only (legs) or identity (body). Pose = global.
  One leg mesh is used by three skins. Nodes `Leg{0..2}_L{0..3}`, `Body_L{0..3}`; HarrowModel picks LOD per part.
- One material (`harrow_hull.gdshader`), texture arrays (`make_textures.py`). Vertex data: COLOR = AO, wear, soot,
  soil; CUSTOM0 = layer, glow group, rest xy; CUSTOM1 = rest z, seed. Glow 0-7 slits, 8 core, 9 rings, 10/11 lamps.
- Motion: compact `HarrowPose` simulated in physics ticks, blended per rendered frame, solved by `HarrowRig`.
  The emergence produces the same pose from progress, so handover is seamless.

## Phones decide (lead, 22 Dec; ARCHITECTURE section 5)
- Three visible machines with shadows on MEDIUM: 110 k triangles, 60 draws, 55 MB, script 0.6 ms per picture here
  (one _process plus two _physics_process). Download share 30 MB for everything of ours, harrow.glb under 9 MB.
- One machine: about 45 k nearest (parts within 60-80 m), 18 k to 250 m, 6 k to 700 m, 1.5 k beyond; shadows from
  the 6 k level. The 346 k model is only the source for baking, it is not shipped.
- No volumetric fog, SSAO, TAA, depth or screen reads at LOW/MEDIUM; brightness ends at 2.0, glow from 0.9; at most
  8 spot lights per mesh, so only the lamps of the two nearest machines are real lights, others cone + ground patch.
- Smoke: few large sprites with baked light direction, about 3 layers, limits follow Settings.gfx(&"particles"), fade
  by height above ground. Thin parts at least a pixel wide or faded. Outline must read in black at 400 m (9 mm).
- Commit after every step. Contact sheets about 1600 px. Send `main` one sheet with the cost lines when the phone
  model stands in storm light, and one when the emergence runs 0 to 1.

## Continue after the phone closed the game (lead, 22 Dec; ARCHITECTURE "Touch")
- An event may start in the middle: emergence_started, then ONE emergence_phase_changed to the saved phase with
  phase_time set. Everything is a function of event.phase, get_rise_progress(), phase_time and strikes_done.
- A finished event goes straight to COMPLETE: open the ground, final crater, machine standing. The world saves no
  craters. Several events may do this in one frame.
- Override MachineProvider.save_state()/load_state(): per machine state, goal, weapon heat/cooldown, damage; plain
  values, under 1 ms. load_state runs after the events: match by order, plant the feet again after moving.
- Unit test wanted: event at 40 % rise, at COMPLETE, round trip of two machines with different states.

## Order of work (set by the lead)
Art fixes -> effects -> EMERGENCE with ground and crater -> AI -> weapon -> sound. Commit after each step; send
`main` one contact sheet path when the emergence runs from 0 to 1. Population is the inert default for now: test
against an own fake provider.

Art review, keep: silhouette, toothed yoke, pistons, trusses, foot. Fix:
- [ ] 1 ground contact: walk rendered from eye height at ~120 m with terrain and houses, plus a planted foot close up
- [ ] 2 every knee clearly above the yoke in all gaits, slopes, turns (measure, unit test)
- [ ] 3 ceramic: dirty bone grey, tone and gloss per plate, crazing, chips to iron, soot from the crown down, rust
      from the ribs, water streaks, soil low down; the bottom of the bell must not read like a ball
- [ ] 4 slits: one continuous uneven furnace glow deep behind the bars, spilling onto the recess (no bright squares)
- [ ] 5 crown: seven stacks spread out, very different heights and widths, a few tilted
- [ ] 6 scale details on bell rim, yoke, shins: rungs, hatches, bolts, brackets, hanging cables
Triangles: level 0 only for parts within ~60 m, shadows use a lower level; 1 M for three machines with shadows.

## State
- [x] model, textures, hull shader, rig, locomotion, footing, director (spawn only)
- [ ] art fixes above, effects, emergence, AI, weapon, sound, unit tests, display scene

## Agreed with the world team
- After world.prepare(): get_height/normal/water/surface/biome/get_blockers are safe from one WorkerThreadPool
  task. Writers are open_ground/set_crater/close_ground only, so finish the walking grid before the first of those.
- Map is -4096..4096, terrain grid 2 m. get_height includes pavements and craters, not bridges.
- Rim material: Texture2DArrays (16 layers), guard with ResourceLoader.exists (absent in this worktree):
  `res://textures/world/ground_albedo.webp` (rgb albedo sRGB, a height), `res://textures/world/ground_normal.webp`
  (r rough, g normal +z, b occlusion, a normal +x). UV = world xz / tile. Layers (tile m): 0 meadow 2.6,
  1 dry grass 3.0, 2 litter 2.6, 4 dirt 2.8, 5 mud 3.0, 6 gravel 1.8, 7 ploughed 2.6, 9 rock 5.0,
  10 dark rock 5.0, 13 scree 3.6.
- Primary site is Market Green (0, 600): grass only within 56 m, slope about 2 %. Remote sites: open, 45 m clear.
- They will ship `res://shaders/world/ground_sample.gdshaderinc` later (tinted ground). Optional upgrade; until then
  dither the outer 2-3 m to layer 0.
- apply_impact is cheap on their side at our rates; no throttling needed.
