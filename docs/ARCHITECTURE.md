# HOLLOW GROUND — architecture and art direction

Godot 4.8 stable, Forward+, GDScript (typed), Jolt. 1 unit = 1 metre, +Y up,
-Z forward, +X east, +Z south. This file is the contract between teams.

## 1. What we are making

An original first-person invasion game. Something has been asleep under the
Corrow Valley for a very long time. One autumn afternoon the sky goes black,
lightning hits the same patch of ground 26 times, and three minutes later the
ground opens. The player cannot fight the machines. They explore, hide, watch,
warn people, and get out.

**Originality rule (hard).** Everything is our own: title, machine, places,
people, text, sound. No design, scene, prop, sound, line or name from any film,
series, game or book cover. In particular the machine must not resemble the
2005 film's: no hooded or cobra-like head on top of the legs, no trio of front
lights, no tentacles, no baskets, no smooth curved grey legs, and no horn that
imitates its horn. The user's two uploaded GLB files are recreations of that
machine: do not open them for shape reference, do not put them in the project.

### The machine: "Harrow"
Reads as **a great foundry bell hung inside a spider's frame**.
- **Yoke**: a massive toothed ring carriage (about 14 m across), ~30 m up. The
  three hips hang on it at 120 degrees. The ring turns independently.
- **Legs**: harvestman silhouette. Short hip knuckle, long femur rising outward
  to a knee *above* the body (~46-50 m), then a long straight shin falling to a
  three-bladed ploughshare foot that bites the ground. Exposed twin pistons,
  cable looms, stops, grease, soil.
- **Bell**: a tall faceted hull hanging *below* the yoke like a pendulum. Bone-ash
  ceramic plates, soot-stained, over black iron ribs. It sways and lags behind
  the motion. A narrow vertical furnace slit in each face glows cold blue. The
  lower end is four shutters that open to bare the emitter.
- **Crown**: seven uneven organ-pipe stacks on top. They sound the horn and vent
  **red smoke**.
- **Lamps**: two gimballed searchlights that ride a rail under the yoke. **Amber
  white**, so they contrast with the blue weapon.
- **Colours**: bone/ash ceramic, black iron, verdigris copper pipes, rust, wet
  soil. Accent: cold blue. Never plain steel grey.
- About 50 m tall overall. Houses are 8-9 m, mature trees 14-22 m.
- **Sound world**: bell foundry, pipe organ, quarry, deep hydraulics. The horn is
  a slow beating chord from the crown pipes.

### The valley
Temperate, rural-industrial, early 2000s, early autumn: broad green fields
going to straw, forests mixing deep green with ochre and rust, a meandering
river, low mountains to the north and west, haze in the distance. Names:
Fennick (main town, market green), Pell Crossing (bridge town), Orin's Mill,
Dunmoor, Low Tarrow (villages), Kessler Works (ironworks and rail yard), Ganton
Quarry (cliffs), Lake Isley, Hollis Farm. All invented; add more in that spirit.

### Tone
Awe and dread, never gore. A captured person dissolves into rising blue-white
motes of light and is gone. No blood, bodies, or injuries anywhere.

### Look
Naturalistic cinematic: AgX, restrained saturation, deep haze layers, wet blacks
in the storm. Colour script: honey afternoon -> slate and black -> sickly yellow
inside black cloud -> white-blue flashes -> near darkness with ember glow ->
amber beams and red smoke in blue-black dusk.

## 2. How it fits together

Autoloads (order matters): `Events` signal bus, `Settings`, `Sfx`, `Emergence`
timeline, `Game` state and service registry.

`scenes/main/game.tscn` (`GameSession`) loads each subsystem scene if it exists
and registers it on `Game`. Missing ones are replaced by inert defaults (or the
stage world), so **every team can run the full game in its own worktree**.

| Slot | Scene the team delivers | Root script extends |
|---|---|---|
| `Game.world` | `scenes/world/world.tscn` | `WorldProvider` |
| `Game.weather` | `scenes/environment/atmosphere.tscn` | `WeatherProvider` |
| `Game.population` | `scenes/humans/population.tscn` | `PopulationProvider` |
| `Game.machines` | `scenes/tripod/machine_director.tscn` | `MachineProvider` |
| `Game.player` | `scenes/player/player.tscn` (group `player`) | `CharacterBody3D` |
| HUD | `scenes/ui/hud.tscn` | `CanvasLayer` |
| Story | `scenes/main/story_director.tscn` | `Node` |
| Menu | `scenes/ui/main_menu.tscn` | any |

Read the contract classes in `scripts/core/contracts/` first. Override what they
declare, keep the signatures. Optional `prepare()` may await; the session waits
for it. Teams talk only through `Game.<service>` and `Events`, never by node path
or by another team's classes.

### Emergence timeline (core, finished, tested)
`Emergence.begin_primary(site)` runs `EmergenceEvent` phases: DARK_CLOUDS ->
YELLOW_CLOUDS -> LIGHTNING (26 strikes, one place) -> WAIT (180 s) -> EMERGENCE
(120 s) -> COMPLETE. Read `phase`, `get_phase_progress()`, `strikes_done`,
`get_rise_progress()`; listen to `Events.emergence_*`. **Never keep your own timer
for it**, and make visuals a function of progress so skipping and fast-forward
work. Remote events start at LIGHTNING (`is_primary == false`).

Who shows what: *in the air* (clouds, vortex, yellow light, bolts, flash, thunder,
wind, rain, airborne dust) = atmosphere team. *On and under the ground* (scorch,
glowing cracks, heave, opening, debris, crater, machine, rumble) = machine team.
Reactions of people = human team. Terrain hole and lasting crater = world team,
through `open_ground / set_crater / close_ground`.

### Player (what other systems may rely on)
`Game.player` is a `CharacterBody3D` in group `player`. It implements
`get_detectability() -> float` (0 hidden .. 1 obvious; from stance, movement, light,
cover, flashlight), `expose(amount: float, source: Node3D)` (beam or near-miss
exposure; the player owns the meter, recovery, and emits `Events.player_captured`
at 1.0), and `get_eye_position() -> Vector3`. Machines call these; always guard with
`has_method`. Shouting emits `Events.player_rallied` and calls
`Game.population.rally()`. Flares emit `Events.player_flare_landed`; machines turn
to look at them.

### Menu backdrop
The machine team delivers `scenes/tripod/harrow_display.tscn`: the full model on its
feet with idle motion, lamps and slits lit, no AI, no `Game` dependency. The menu
shows it.

### Shader globals (declared in project.godot)
Written by atmosphere: `wind_direction` vec2, `wind_strength` 0..1.5, `wind_phase`
(accumulated, use this to scroll so gusts never jump), `wetness`, `rain_amount`,
`storm_darkness`, `storm_yellow`, `night_factor` (0..1, lamps and windows on),
`lightning_flash` vec4 (xyz position, w 0..1). Written by world:
`terrain_heightmap`, `terrain_params`, `focus_position`, `ground_hole_a..d` vec4
(x, z, radius, depth; discard inside when radius > 0). Anything on the ground that
is not the event's own mesh (terrain, grass, roads, props) must respect the holes.

### Sound
`Sfx.play_3d(id, position)`, `Sfx.attach(id, node)`, `Sfx.play_ui(id)`. Sounds are
`SoundEntry` resources in a `SoundBank` at `res://audio/banks/{tripod,environment,
crowd,player,interface}.tres`. Buses: Music, Ambience, Weather, Machines, Crowd,
Effects, Interface. Shared ids any team may call (missing ids are harmless):
`footstep_{grass,dirt,gravel,asphalt,concrete,wood,forest,water}`,
`run_{same}`, `crowd_murmur`, `crowd_uneasy`, `crowd_panic`, `civilian_gasp`,
`civilian_shout`, `civilian_dissolve`, `thunder_{close,mid,far}`, `lightning_crack`,
`machine_step`, `machine_horn`, `machine_servo`, `machine_groan`, `machine_idle`,
`machine_vent`, `beam_charge`, `beam_loop`, `beam_stop`, `beam_impact`,
`ground_rumble`, `ground_crack`, `ground_collapse`, `debris_fall`, `tree_break`,
`glass_break`, `siren_town`, `bell_church`.

## 3. Who owns which files

Only create or edit files in your own area. Core files are the lead's. If you need
a change elsewhere, message `main` with the exact change; do not work around it.

| Team | Owns |
|---|---|
| Lead | `project.godot`, `scripts/core/`, `scenes/main/game.tscn`, `scenes/main/boot.tscn`, `tests/harness/`, `tools/common/`, `docs/ARCHITECTURE.md`, `resources/config/` |
| 1 World | `scripts/world/` `scenes/world/` `models/world/` `materials/world/` `textures/world/` `shaders/world/` `resources/world/` `tools/world/` |
| 2 Machine | `scripts/tripod/` `scenes/tripod/` `models/tripod/` `materials/tripod/` `textures/tripod/` `shaders/tripod/` `effects/tripod/` `animations/tripod/` `audio/tripod/` `audio/banks/tripod.tres` `resources/tripod/` `tools/tripod/` |
| 3 Humans | `scripts/humans/` `scenes/humans/` `models/humans/` `materials/humans/` `textures/humans/` `shaders/humans/` `effects/humans/` `animations/humans/` `resources/humans/` `tools/humans/` |
| 4 Atmosphere, audio, UI, player | `default_bus_layout.tres` `scripts/systems/` `scripts/ui/` `scripts/player/` `scenes/environment/` `scenes/ui/` `scenes/player/` `scenes/main/story_director.tscn` `shaders/weather/` `shaders/post/` `effects/weather/` `textures/{sky,ui,effects}/` `audio/` (except tripod) `resources/{weather,ui}/` `tools/audio/` |

Everyone: tests in `tests/unit/test_<area>_*.gd`, notes in `docs/progress/<area>.md`,
sources and licences in `docs/credits/<area>.md`. Areas: `world`, `machine`, `humans`,
`atmosphere`. Global class names carry a prefix so merges never clash: `World*`
`Terrain*` `Veg*`; `Harrow*` `Machine*`; `Civ*` `Crowd*`; `Sky*` `Weather*` `Ui*`
`Player*` `Audio*` `Story*`.

## 4. Quality bar

- No primitive placeholder geometry in the shipped scenes. Real modelled assets,
  real UVs, PBR materials with albedo, normal, roughness (and AO/height where it
  shows), at a consistent texel density.
- Look at your own renders. Every visible feature must have been rendered with
  `tools/common/shot.sh` and *looked at*, then improved, more than once.
- Nothing essential left as TODO, empty function, or unused file.
- No errors or warnings from your files in `tools/common/check.sh`.

## 5. Budgets (High preset, 1080p, mid-range desktop GPU, 60 fps)

| | Whole frame | World | Machines (3 visible) | People | Weather/UI |
|---|---|---|---|---|---|
| Draw calls incl. shadows | 3000 | 1800 | 300 | 450 | 150 |
| Triangles incl. shadows | 6 M | 3.8 M | 1 M | 0.8 M | 0.1 M |
| Main-thread script | 6 ms | 1.5 ms | 1 ms | 2 ms | 1 ms |
| Files in git | 380 MB | 170 MB | 60 MB | 90 MB | 60 MB |

No single file over 45 MB. Textures: at most 2048 px except a few hero maps at
4096. Store photos/albedo as WebP or JPG, masks/normals as PNG or WebP.
Work that can be distance-based, time-sliced or threaded must be. Nothing may
allocate per frame in hot loops. No frame hitch over 8 ms while streaming.
React to `Events.settings_changed(&"graphics")` and `Settings.gfx(key)`:
`vegetation`, `crowd`, `particles`, `view_distance` (multipliers), `shadows`,
`volumetrics`, `clouds` (0..3), `ssao`, `ssil`, `ssr`, `gi`, `glow` (bool).

## 6. Code style

Typed GDScript, tabs, doc comment on every class and non-obvious function. Small
files with one job (aim under 400 lines). Tunables in a `Resource` or `@export`,
not magic numbers. Signals up, calls down. `print` only through `print_verbose`.
Commit the `.import` and `.uid` files Godot creates; never commit `.godot/`.

## 7. Tools

| Command | Does |
|---|---|
| `tools/common/import.sh` | Import assets, register classes. Run after adding files. |
| `tools/common/check.sh` | Load every script, shader, scene, resource. Must be clean. |
| `tools/common/test.sh [filter]` | Headless unit tests, 60 Hz fixed step. |
| `tools/common/shot.sh ...` | Real renders of any scene or the whole game. See `tests/harness/shot.gd`. `advance` fast-forwards without rendering; `run` evaluates an expression first. |
| `tools/common/sheet.sh out.png a.png b.png` | Contact sheet, cheaper to review. |
| `tools/common/heavy.sh <cmd>` | Queue a CPU/RAM-heavy command. **Use for Blender, baking, erosion, encoding.** The scripts above already do. |

The class reference for this exact engine version is in `/opt/godot/doc` (XML).
Check it before using an API from memory; 4.8 differs from older versions.
Art Python: `/opt/art/bin/python` (3.13) with Blender 5.3.1 as `bpy` (Cycles CPU
bakes, glTF export), numpy, scipy, numba, Pillow, soundfile, h5py, trimesh.
Generator scripts are part of the deliverable: keep them in `tools/<area>/` so any
asset can be rebuilt; scratch output goes to `tools/<area>/_cache/` (ignored).
