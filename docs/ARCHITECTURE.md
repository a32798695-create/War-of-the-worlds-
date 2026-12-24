# HOLLOW GROUND — architecture and art direction

Godot 4.8 stable, **made for phones** (the Mobile renderer, landscape, touch),
GDScript (typed), Jolt. 1 unit = 1 metre, +Y up, -Z forward, +X east, +Z south.
This file is the contract between teams. Section 5 says what a phone can take.
[UPDATE_2.md](UPDATE_2.md) adds a second way to play, houses to enter and cars to drive.

## 1. What we are making

An original invasion game for phones. Something has been asleep under the
Corrow Valley for a very long time. One autumn afternoon the sky goes black,
lightning hits the same patch of ground 26 times, and three minutes later the
ground opens. It can be lived through in two ways:
- **HUMAN**: as somebody on foot, seen from behind or through the eyes. They cannot fight the
  machines. They explore, enter houses, drive, hide, watch, warn people, and get out.
- **TRIPOD**: as one of the machines, fifty metres tall, in the same valley.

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
in the storm. On a small screen, often in daylight, shapes must read at a glance:
strong silhouettes against the sky, clear light and dark, no important thing that is
only a few pixels wide. Colour script: honey afternoon -> slate and black -> sickly yellow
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
| `Game.interiors` | `scenes/interiors/interiors.tscn` | `InteriorProvider` |
| `Game.vehicles` | `scenes/vehicles/vehicles.tscn` | `VehicleProvider` |
| `Game.player` (group `player`) | `scenes/player/player.tscn`, as a machine `scenes/tripod/machine_player.tscn` | `CharacterBody3D`, `MachinePlayer` |
| HUD | `scenes/ui/hud.tscn`, as a machine `scenes/ui/machine_hud.tscn` | `CanvasLayer` |
| Story | `scenes/main/story_director.tscn`, as a machine `scenes/tripod/machine_story.tscn` | `Node` |
| Menu | `scenes/ui/main_menu.tscn` | any |

`Game.mode` says which of the two it is, `Game.view` what the player sees through (`GameView`).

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
`Game.player` is a `Node3D` in group `player`: a `CharacterBody3D` (`PlayerBody`), also while it
sits in a car, or a `MachinePlayer`. Do not assume the first; ask with `is`. Both implement
`get_detectability() -> float` (0 hidden .. 1 obvious; from stance, movement, light,
cover, flashlight; exactly 0 while the light has taken the player),
`expose(amount: float, source: Node3D)` (beam or near-miss exposure; the player owns the
meter, recovery, and emits `Events.player_captured` at 1.0), and
`get_eye_position() -> Vector3`. Machines call these; always guard with `has_method`.
Shouting emits `Events.player_rallied` and calls
`Game.population.rally()`. Flares emit `Events.player_flare_landed`; machines turn
to look at them.

### Houses that burn or are trodden down
The ray reports `Game.world.apply_impact(at, radius, strength, &"beam")`. A building takes
fire there, burns through, stands for 6 to 22 seconds more (`WorldImpacts.STANDS`) and comes
down: `WorldImpacts.bring_down(row)`. The ruin `<model>_fallen`, made from the same model by
`tools/world/kit/fallen.py`, takes its place, the old house sinks into it for two seconds
(`StructureLayer.fall`), and everything that asks how high it stands there gets the new
answer: collision, line of sight, the machines' map, far tiles and shadows (`object_top`).
`WorldMemory` keeps it in the saved day. `Events.building_fell(place, size, burnt)` tells the others;
dust, crumbs and sparks are the machine team's (`MachineFx.collapse`). Models without a ruin
(halls, towers, churches) stay up and smoulder. Where nobody is left a machine turns the ray
on a house at some of its stops (`HarrowBrain.RAZES`). A `&"foot"` stronger than 1, the player's,
brings down the house it is set on.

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
Written by `Settings`: `cover_cut`, below which cut-out edges are left out.

### Sound
`Sfx.play_3d(id, position)`, `Sfx.attach(id, node)`, `Sfx.play_ui(id)`. Sounds are
`SoundEntry` resources in a `SoundBank` at `res://audio/banks/{tripod,environment,
crowd,player,interface}.tres`. Buses: Music, Ambience, Weather, Thunder, Machines,
Crowd, Effects, Interface. Wind, music and voices make room when a horn or a strike
arrives; Thunder has its own bus, or it would turn itself down. Godot's compressor
counts each decibel over the threshold twice: ratio 1.22 is about 1.6 to 1, and from
1.92 on louder sounds come out quieter than softer ones (a test guards this).
A phone's own speaker plays next to nothing below 480 Hz, so `tools/audio/
small_speaker.py` adds overtones to every deep sound until it carries there too.
Shared ids any team may call (missing ids are harmless):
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
This is the table of the first version; for update 2 the one in UPDATE_2.md section 3 holds.

| Team | Owns |
|---|---|
| Lead | `project.godot`, `scripts/core/`, `scenes/main/game.tscn`, `scenes/main/boot.tscn`, `tests/harness/`, `tools/common/`, `docs/ARCHITECTURE.md`, `resources/config/` |
| 1 World | `scripts/world/` `scenes/world/` `models/world/` `materials/world/` `textures/world/` `shaders/world/` `resources/world/` `tools/world/` |
| 2 Machine | `scripts/tripod/` `scenes/tripod/` `models/tripod/` `materials/tripod/` `textures/tripod/` `shaders/tripod/` `effects/tripod/` `animations/tripod/` `audio/tripod/` `audio/banks/tripod.tres` `resources/tripod/` `tools/tripod/` |
| 3 Humans | `scripts/humans/` `scenes/humans/` `models/humans/` `materials/humans/` `textures/humans/` `shaders/humans/` `effects/humans/` `animations/humans/` `resources/humans/` `tools/humans/` |
| 4 Atmosphere, audio, UI, player, touch | `default_bus_layout.tres` `scripts/systems/` `scripts/ui/` `scripts/player/` `scenes/environment/` `scenes/ui/` `scenes/player/` `scenes/main/story_director.tscn` `shaders/weather/` `shaders/post/` `effects/weather/` `textures/{sky,ui,effects}/` `audio/` (except tripod) `resources/{weather,ui}/` `tools/audio/` |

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

## 5. Phones

The game is played on phones, so a phone decides everything: what is drawn, how it is
controlled, how big things are. Computers run the same build for testing.

### What one frame may cost
Every number includes shadows. MEDIUM is the phone we design for: make it look good
there, then let LOW drop and HIGH add. `shot.sh` prints the cost of every picture and
says when it is over; `perf.sh` does the same for scripts.

| MEDIUM (720 lines, 30 fps) | Frame | World | Machines (3 visible) | People | Weather, UI, player |
|---|---|---|---|---|---|
| Draw calls | 500 | 270 | 60 | 90 | 80 |
| Triangles | 550 k | 310 k | 110 k | 90 k | 40 k |
| Video memory | 450 MB | 220 MB | 55 MB | 60 MB | 60 MB |
| Script, measured here by `perf.sh` | 4 ms | 1.0 | 0.6 | 1.4 | 0.7 |
| Ordinary memory, by `perf.sh` | 480 MB | 250 MB | 30 MB | 40 MB | 160 MB with the engine |

| Whole frame | LOW 540 lines, 30 fps | MEDIUM | HIGH 900 lines, 60 fps | ULTRA tablets, computers |
|---|---|---|---|---|
| Draw calls | 320 | 500 | 900 | 2000 |
| Triangles | 300 k | 550 k | 1.1 M | 3 M |
| Video memory | 350 MB | 450 MB | 700 MB | 1200 MB |

With houses, cars and the second way to play, video memory may reach 490 MB at MEDIUM and 370 MB
at LOW; ordinary and video memory together stay under 970 MB. Everything else stays.

Your share scales in the same proportion. Script time is per picture at 30 fps: one
`_process` and two `_physics_process`. A phone is about three times slower than this
machine. No single frame over 12 ms here while streaming.

**What fills the video memory** (`tools/common/memory.sh` lists it): the maps of the valley 64 MB,
pictures 130 MB, models 85 MB, the picture being drawn 25 to 60 MB, and 40 to 55 MB that the engine
keeps for uploads. It reserves four times the size of the largest compressed picture layer, rounded
up to a power of two: one of 2048 x 2048 means 32 MB for good, which is why nothing may be larger.
At LOW the large pictures go without their finest level (`PictureDiet`), that saves 50 MB.

**Download.** The installed game stays under 300 MB: engine 30, world 120, machines 30,
people 50, atmosphere and sound 45. Textures are stored on the phone as ASTC 4x4 or ETC2
(about 1 byte or half a byte per pixel, plus a third for smaller copies): add that up,
not the size of the WebP. At most 2048 px; the machine may have one 2048 px array.

### The phone renderer
It has **no** volumetric fog, SSAO, SSIL, SSR, SDFGI, VoxelGI, TAA, FSR, auto exposure,
soft PCSS sun shadows, contact shadows, `GeometryInstance3D.transparency` or range fade
(visibility ranges switch hard). Do the same job another way:

- **Fog and beams**: distance and height fog of the Environment, mist cards, cone meshes
  that fade by view angle.
- **Ambient occlusion**: baked into vertex colour or texture; a dark contact patch under
  feet, people and vehicles.
- **Reflections**: the sky's reflection, wetness by roughness. Reading `hint_screen_texture`
  or `hint_depth_texture` makes a phone copy the whole picture: allowed at HIGH and above
  only. At LOW and MEDIUM water uses its own baked depth, soft particles fade by height
  or distance.
- **Level changes**: dither them in the shader over a few metres.
- **Range of light**: a pixel can be at most 2.0 bright. Glow starts at about 0.9. A thing
  looks bright because its surroundings are dark, not because its energy is 40.
- **Things that glow**: the engine multiplies the `EMISSION` of a shaded material by the
  exposure of the picture, but not the `ALBEDO` of an unshaded one. The eye opens wide in the
  storm, so a lamp that is right at noon turns white at night. `EMISSION * min(0.62 * EXPOSURE,
  1.0)` holds one brightness. Fire covers what is behind it (`blend_premul_alpha`): added
  light alone is pale by day.
- **Sun shadows**: two zones at LOW and MEDIUM, four at HIGH and ULTRA, always fading into
  each other. The finest one reaches at least 8 m: where it ended closer, a line walked along
  with the player and walls the sun only brushes were covered in scales. One plain sample per
  point up to HIGH, or the shade gets grain.
- **Edges**: 4x MSAA, no TAA. Nothing may rely on moving noise to look smooth. Thin things
  (wires, rails, bars, twigs, grass) keep at least one pixel of width and fade out with
  distance instead. Foliage is cut hard with `CUT()` from `shaders/world/coverage.gdshaderinc`,
  keeps its coverage in the smaller mips and is drawn with the solid things: before the sky,
  near to far, so that a phone skips what is hidden. `COVER()` hands an edge to the samples of
  a pixel, but the engine still mixes it with whatever is in the picture at that moment: a
  leaf in front of a leaf would keep a rim of sky. It is for hair only. Look for pale rims,
  black specks and broken lines. Never `ALPHA_ANTIALIASING_EDGE`: the engine then makes a
  program that breaks the rules of Vulkan (`test_core_shaders.gd` checks all this).
- **Random choices in a shader** start from whole numbers: round a value that comes through a
  `varying` before it goes into a hash or a threshold, or mark it `flat`. Even one that is the
  same at every corner differs a little from pixel to pixel, and differently on every chip:
  that striped a road and cut windows in two. Whole numbers above 8 million need
  `int(round(x))`, because adding 0.5 already rounds up there.
- **Things seen from both sides** (`cull_disabled`): the engine turns the normal of a face seen
  from behind. For grass and leaves turn it back, `FRONT_FACING ? NORMAL : -NORMAL`, or half of
  them look at the ground and stay black.
- At most 8 omni and 8 spot lights and 8 decals touch one mesh. No depth prepass: overdraw
  is what kills a phone. Keep see-through layers under 3 on average, and large ones few.
- `#if CURRENT_RENDERER == RENDERER_MOBILE` exists, but one path for everyone is better.

### What phone chips do not do
- **No filtering of 32-bit float textures.** Sample `terrain_heightmap` and any other `RF`
  texture with `texelFetch` and blend by hand, or use a filterable format.
- **No S3TC/BPTC, no ASTC HDR.** Textures must go through Godot's importer (`compress/mode`
  2 with mipmaps), so the phone build can store them in the phone's format. Never save a
  compressed `Image` into a `.res`. HDR pictures stay uncompressed and small.
- **Relief pictures need `compress/high_quality`.** They hold four unrelated things in one texel (two
  slopes, roughness or openness, depth). Plain compression puts the sixteen texels of a block on one
  line through all four: squares on the clothes wherever light brushes them. The finer kind (ASTC 4x4,
  BC7 on computers) takes the same memory as any other picture with four channels. Set
  `compress/high_quality_mode` to 1 (4x4) as well: left to itself, the engine may choose a grid of 6x6,
  with four times the error on hair.
- Pixel shaders: aim for at most 8 texture reads and no loops with more than 4 steps on
  anything that can fill the screen. Vertex work is cheap in comparison: move what varies
  slowly there.
- **Short numbers.** `mediump` and `lowp` are real on a phone: 16 bits, about three figures,
  65504 at most. A computer ignores the words. Mark colours and unit directions with them,
  never a place, a time, a size in texels or a random number: the people caught by the beam
  stood there as grey cut-outs, because every speck of them got the same number.
  `test_core_shaders.gd` looks for the obvious cases, `tools/phone_chip/run.sh` shows the rest.
- **What a pass does not ask to keep is gone**, because phones draw in tiles. The engine asks
  for the right things; a pass of our own must too.
- No `discard` on solid things; foliage only.
- At most 12 slots from the vertex to the pixel stage. Every `varying` takes a whole one,
  however small, and a matrix one per column: pack small values into one `vec4`.
- Only shaders named `*_high.gdshader` read the picture or its depth, and only HIGH and
  ULTRA use them. `test_core_shaders.gd` checks this and the slots.
- Skinning is paid per vertex and per pass. Few bones, few vertices, low shadow levels.

### Touch
Landscape, both thumbs. On a phone (`OS.has_feature("mobile")`) and with `--touch` on the
command line the game is played by touch; a gamepad or keyboard still works and hides the
touch controls as soon as it is used. Sizes are physical, for a screen 65 mm high with
1080 design pixels: **a target is at least 9 mm (150 design pixels), text at least 36 design
pixels**, captions 40. Nothing important under the thumbs or outside
`DisplayServer.get_display_safe_area()`. Rows in lists scroll with the finger. Prompts name
no keys. Touch events also arrive as mouse events with `device == InputEvent.DEVICE_ID_EMULATION`;
ignore those for looking around. `Input.vibrate_handheld` answers steps of a machine,
strikes and the beam; a setting turns it off.

The system can take the screen away at any moment: pause on
`NOTIFICATION_APPLICATION_PAUSED` and `NOTIFICATION_APPLICATION_FOCUS_OUT`. The back gesture
(`NOTIFICATION_WM_GO_BACK_REQUEST`) does what Escape does and never quits a running game.

A paused app may be closed without another word, so the session is stored when the app goes
to the back, at every new phase and every 20 seconds, and the menu offers to continue it
(`Game.has_saved_session()`, `Game.continue_session()`). Every provider, the player and the
story node have `save_state() -> Dictionary` and `load_state(Dictionary)`: plain values only,
a few kilobytes, under 1 ms, no nodes and no resources. When continuing, the session is
built as usual, `session_ready` is emitted, and then, in this order:
1. `world.load_state`, `weather.load_state`;
2. every event so far goes to its saved phase and second through the usual signals. A
   finished one goes straight to `COMPLETE`: whoever opens the ground and raises the machine
   must then leave the same crater and the same standing machine as if it had been watched.
   The world therefore saves no craters;
3. `population.load_state`, `machines.load_state`, `interiors.load_state`,
   `vehicles.load_state`, player, story.

Each of the two ways to play keeps a file of its own.

### The test report
`Game.report.text()` says on which device the game runs, how smooth each part of the
story was and which errors came up; `Game.report.ended_badly` is true after a run that
died. It works in packages only. Nobody but the player sends it anywhere. After such a
run `LastRunPage` shows it before the menu is loaded, so that it can be copied even when
the menu is what fails; the settings show it at any time.

### Settings
React to `Events.settings_changed(&"graphics")` and `Settings.gfx(key)`: `vegetation`,
`crowd`, `particles`, `view_distance` (multipliers), `shadows`, `clouds` (0..3), `glow` (bool).
The first start picks a preset from the graphics chip (`DeviceProfile`); `FrameGovernor`
changes the 3D resolution while playing, so nothing may assume a fixed one.

### General
Worker threads may create new meshes and pictures, but must never change, show, move or free
anything that is already in the scene: Godot runs their commands in the middle of drawing a
frame as soon as a particle system comes into view. Prepare in the worker, apply in `_process()`.

Four more rules about threads, each of them learned from a fault:
- `load()` in a `Thread` of its own, never inside a `WorkerThreadPool` task: there it starts a
  second task, and the loader never lets go of some of what that returns.
- End a loading thread before its scene leaves the tree, and serve the renderer while you wait
  (`ValleyWorld._end_loading()`). Files that load while the engine shuts down crash it.
- Particle and screen shaders compile on the main thread before anything loads beside it
  (`ShaderGate`). Only the compiler for spatial shaders has a lock. No `ParticleProcessMaterial`
  in a scene: it brings a program of its own.
- An `OmniLight3D` in the scene makes the renderer prepare every shadow caster for lamps with
  shadows, and a single picture without glow makes it prepare every material twice. The number
  of programs the driver has to build stands behind `SHOT programs` and `GROWTH`; on a phone it
  is loading time and memory.

Work that can be distance-based, time-sliced or threaded must be. Nothing may allocate per
frame in hot loops. No single file in git over 45 MB. Store photos and albedo as WebP or JPG,
masks and normals as PNG or WebP.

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
| `tools/common/test_all.sh [areas]` | All of them, area by area side by side: about two minutes. |
| `tools/common/shot.sh ...` | Real renders of any scene or the whole game, with the phone renderer, and their cost against the budget. `PHONE=1` gives a phone's screen shape and touch controls. See `tests/harness/shot.gd`. `advance` fast-forwards without rendering; `run` evaluates an expression first. |
| `tools/common/playthrough.sh` | An automatic player plays the story from the first gauge to the road out with real inputs and names every place where it got stuck. |
| `tools/common/perf.sh ...` | Main-thread time while travelling, against the phone budget. `--parts` lists what every part of the game takes, `--parts=World` the same inside one of them. |
| `tools/common/growth.sh ...` | Plays with the picture on and notes the memory and the graphics programs built. Both have to level off. |
| `tools/common/cost.sh ...` | Which part of a picture costs how much: draws the same moment again and again, each time without one part. |
| `tools/common/memory.sh ...` | What fills the video memory, biggest first; `--at=x,z` says where. |
| `tools/common/listen.sh --chapter=storm --phase=3 --stand=180 --seconds=20 --out=/abs/file.wav` | Records what the player hears there and prints, second by second, how loud it is, how loud on a phone's own speaker, and what happened. `--bus=Machines` for one channel. |
| `tools/common/storyboard.sh /abs/dir` | Plays the whole story by itself and keeps a picture every few seconds. |
| `tools/common/soak.sh` | Runs the whole event and checks its clock: 26 strikes, 180 s, 120 s. |
| `tools/phone_chip/run.sh <cmd>` | Runs any of these as if the computer had a phone's graphics chip: 16-bit numbers where a shader allows them, a phone's limits and picture formats, pictures that are lost unless they are kept. Compare the pictures with those without it. `PHONE_CHIP_NAME="Mali-G57 MC2"` names the chip, `CHECK=1` adds Vulkan's own checker. |
| `tools/common/sheet.sh out.png a.png b.png` | Contact sheet, cheaper to review. |
| `tools/common/package_android.sh [out.apk]` | Builds an Android package of what is committed and checks it (signature, texture formats, size by kind). |
| `tools/common/test_export.sh [menu\|chapter ...]` | Exports the game for this computer and plays it for a moment: finds what only fails outside the editor. |
| `tools/common/on_display.sh <cmd>` | Runs a command on a private virtual screen. The scripts above already do. |
| `tools/common/heavy.sh <cmd>` | Queue a CPU/RAM-heavy command. **Use for Blender, baking, erosion, encoding.** The scripts above already do. Where a container has less memory than the machine shows, write its limit in MB into `/tmp/hollow_ground_locks/limit_mb`. |

The engine source of this exact version, with the full class reference, is in
`/home/user/godotengine/godot` (`doc/classes/*.xml`; read only). Check it before using an API
from memory; 4.8 differs from older versions.
Art Python: `/opt/art/bin/python` (3.13) with Blender 5.3.1 as `bpy` (Cycles CPU
bakes, glTF export), numpy, scipy, numba, Pillow, soundfile, h5py, trimesh.
Generator scripts are part of the deliverable: keep them in `tools/<area>/` so any
asset can be rebuilt; scratch output goes to `tools/<area>/_cache/` (ignored).
