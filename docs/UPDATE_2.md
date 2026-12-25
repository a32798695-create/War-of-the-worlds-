# Update 2: two ways to play

One valley, two games. **HUMAN**: somebody on foot who enters houses, drives cars and lives
through the invasion. **TRIPOD**: one of the machines, fifty metres tall, walking through the
same valley. This file says what is added, who makes it and on what common base. Everything in
[ARCHITECTURE.md](ARCHITECTURE.md) still holds: art direction, originality rule, budgets, phone rules.

This is an extension. **Nothing that exists is removed or made simpler**: places, models,
animations, the emergence event with its clock (26 strikes, 180 s, 120 s), weather, people,
machines, story, menus and settings all stay as they are.

## 1. What the player gets

| | HUMAN | TRIPOD |
|---|---|---|
| Chosen in | the mode page of the main menu, two large cards | the same |
| Is | the surveyor, seen from behind or through the eyes | a machine, seen from behind, from its crown or by a cinematic camera |
| Does | walk, run, jump, crouch, swim, lamp, field glasses; opens doors, goes through whole houses; gets into cars and drives anywhere | walks forwards and backwards, turns, halts; ray with aim and cooldown; horn with several signals; searchlights; scan; stomp; long strides |
| Story | the existing one | its own short march through the valley, with goals and an end |
| Chapters (`Game.chapter`) | prologue, storm, wait, emergence, invasion, free_roam | rising, march, quiet |
| Player node | `scenes/player/player.tscn` (`PlayerBody`) | `scenes/tripod/machine_player.tscn` (`MachinePlayer`) |
| Screen | `scenes/ui/hud.tscn` | `scenes/ui/machine_hud.tscn` |
| Goals | `scenes/main/story_director.tscn` | `scenes/tripod/machine_story.tscn` |

Each mode keeps its own interrupted day. The choice is stored (`Game.choose_mode()`); the card
chosen last is the one that is lit when the game starts again. The cards carry the words HUMAN
and TRIPOD. Everywhere else the machine keeps its own name and its own design: the game does not
show, name or imitate the film's machine or its horn.

## 2. The common base (made by the lead, finished and tested)

### Modes, session, saving
`Game.mode`, `Game.choose_mode()`, `Game.start_session(chapter)`, `Game.has_saved_session(mode)`,
`Game.continue_session()`. `GameSession.PARTS` lists the scenes of each mode; one that does not
exist yet is left out (without a machine player the game falls back to HUMAN), so every team can
run the whole game in its own worktree. Two new slots, loaded after the machines:

| Slot | Scene | Root script extends |
|---|---|---|
| `Game.interiors` | `scenes/interiors/interiors.tscn` | `InteriorProvider` |
| `Game.vehicles` | `scenes/vehicles/vehicles.tscn` | `VehicleProvider` |

Order when a saved day goes on: world, weather, events, people, machines, **interiors, vehicles**,
player, story. Tools: `--mode=tripod --chapter=march` on any of them.

A service that leaves the tree is replaced by its silent default in the same moment (`Game`
watches them). Outside the editor a call to a freed node ends the game, so nobody keeps
`Game.weather`, `Game.world` and so on in a variable from one picture to the next, and whoever
waits (`await`) asks `is_inside_tree()` before going on.

### Views
`Game.view` is a `GameView`: what the picture is taken from. A view extends it, sets `camera`,
and calls `take_over()` when it is its turn; `PlayerView`, the car's and the machine's view do.
Finger, mouse and stick arrive in every view through `take_turn()`, two fingers and the wheel
through `magnify()`. The button `camera_mode` calls `next_mode()`: `&"behind"`, `&"eyes"`,
`&"cinema"`. Store the choice and the distance in `Settings` (`gameplay/drive_view`,
`machine_view`, `drive_distance`, `machine_distance`; the person's are `human_view`,
`human_distance`). `CameraBoom` keeps a camera on a pole that walls, cars and trees shorten.
Whoever is no longer played must give the view back: getting out of a car ends with
`(Game.player as PlayerBody).view.take_over()`.

### Controls
`PlayerControls.LIST` has a group for each kind of player; the same key may serve several groups.
All actions exist already: `camera_mode, vehicle, drive_accelerate, drive_brake, drive_reverse,
steer_left, steer_right, handbrake, vehicle_lights, vehicle_horn, machine_forward, machine_back,
machine_left, machine_right, machine_halt, machine_stride, machine_fire, machine_horn,
machine_signal, machine_lamps, machine_scan, machine_stomp`. The touch layouts press these same
actions (with a strength where it matters), so game code never asks what the player plays with.
`Settings` `controls/drive_controls`: 0 arrows, 1 wheel, 2 tilt.

### Single things of the world
`Game.world.find_objects(kinds, centre, radius)` returns `WorldObject`s, nearest first: houses,
cars, benches, bins ... with number, place, size, finish and damage.
- `take_object(id)`: a parked car leaves the world (not seen, not solid, in nobody's way).
- `place_object(id, transform, wrecked)`: it stands somewhere else, solid, saved, and machines can
  crush and burn it there. About 90 at a time.
- `dress_object(instance, id)`: a model of our own gets the very paint, dirt and soot of that thing.
- `open_building(id, shell)` / `close_building(id)`: draws `shell` (a mesh with open doorways)
  instead of the closed house, lets people through its walls and gives shelter. What is solid
  inside is then the interior team's.
- `apply_impact(at, radius, strength, &"bump")`: a car runs into light fences, signs, bins, lamp
  posts; the harder, the more gives way. Walls, trees and houses stop it.
- `apply_impact(at, radius, strength, &"foot")`: with a strength above 1 the house that stands
  there is trodden down.
- `can_be_trodden(at, margin) -> bool`: whether a building stands there that a foot of more than
  strength 1 (`apply_impact(.., &"foot")`) brings down.
- `Events.ground_impact(position, radius, strength)`: a heavy foot, a stomp, a house that falls.
  Everything that stands on the ground answers by itself: crowns, hedges and grass shake, wires
  swing, water throws rings (`WorldTremor`), birds take off (`WorldBirds`).
- `Events.object_hurt(id, burnt, wrecked)`: something burns, was crushed or came down.
- `get_trees(centre, radius)`: where standing trees are, five numbers for each: x, z, radius of
  the crown, height of its foot and of its top. For cameras that would else end up in the leaves.
  Burnt and fallen ones are left out. Ask once in a while, not in every picture.
- `get_road_graph() -> RoadGraph`: every road that can be driven, with width, usual speed and
  direction. **One drives on the right.** `lane_at()` gives the middle of the lane.

Physics layers: 1 world, 2 props, 3 player, 4 humans, 5 machines, 6 water, 7 vegetation (tree
trunks), 8 interactables, 9 debris, 10 posts (lamp posts, signs, benches, bins ...). Everything
that walks or drives collides with 1, 2, 7 and 10.

### People
- `Game.population.make_way(from, to, width, seconds)`: whoever stands in the way of a car jumps
  aside. **Nobody is ever run over.** Returns how many are still in the way: the car waits.
- `step_out(position, yaw, fright)`: the driver of a car that is left behind appears beside it.
- `make_figure(who) -> PersonFigure`: a dressed person to pose; below 0 the player's own
  (-1 .. -6), from 0 on anybody. It may be null: do without it then.
- `scatter_light(at, height)`: the specks of light where the beam took somebody.
- `catch_up(from, share)`: a chapter begins in the middle of it. Everybody round `from` is at once
  where he would be by then: behind a door, far down the street, or rooted to the spot.
- `Game.interiors.opened(building)`: whoever lives there is at home (`CrowdRooms`): they sit,
  stand about, look out of a window at the places of `get_spots()`, greet whoever comes in, and
  duck when it gets loud. Three houses out of ten are empty. People who flee into the house or
  leave it call `pass_door()`.
- `Game.interiors.get_dimness(at)`: how much of the sky's light is missing there. People and the
  player's figure are shaded by it (`PersonFigure.set_dim`).
- People fear every machine in `Game.machines.get_machines()`, the player's too.

### The player in a seat
`PlayerBody.sit_down(seat)` hands the body to a seat, `stand_up(at, yaw)` gives it back.
`Game.player` stays the same node, so people, machines, story and map go on working.
`DriverSeat` holds the measures of a driver's place: every vehicle uses them, so that one pose
fits all. Climbing in takes `DriverSeat.GET_IN` seconds, out `GET_OUT`; the door has to be open
that long. The figure climbs by itself: `PlayerFigure` (`Game.player.figure`) follows the body,
picks the movement that fits, climbs in and out, turns the wheel by `DriverSeat.steer`, holds the
lamp, throws, calls and drinks. Nobody else needs to pose the player.

### Movements of a `PersonFigure`
From the crowd: `idle, idle_b, stroll, walk, walk_brisk, jog, run, run_back, step_back, sit,
look_up, shield, cower, stumble, wave, point, talk` and more (`CivCast.clip_names`). Made for
single figures (`animations/humans/moves.res`): `stand, sprint, crouch, crouch_walk, leap, jump,
fall, land, swim, swim_idle, drive, get_in, get_out, reach, throw, call, drink`. Unknown names are
ignored.

`play(clip, blend, rate, begin)` runs a movement, `hold(clip, share)` stays at a moment of it,
`walk(speed)` picks stroll, walk, jog or sprint and keeps the feet from sliding, `gesture(clip)`
moves only the upper body, `look()` and `turn_chest()` turn head and chest, `lead_hand(side, to,
share)` puts a palm somewhere, `stand_on(floor)` sets the feet on uneven ground, `set_shown(false)`
leaves only the shadow, `set_shown(true, true)` hides the head alone (the driver's own view),
`set_lively(false)` makes a cheap still figure (drivers far away).

### Sounds
Every team calls `Sfx` with these names from the start; subagent 4 makes the sounds. A name
without a sound is silent and harmless.

| For | Names |
|---|---|
| Houses | `door_open door_close door_locked cupboard_open cupboard_close drawer_open switch_click tap_water toilet_flush clock_tick fridge_hum tv_static radio_murmur stair_creak curtain sofa_sit window_rattle house_burning` |
| Steps | `footstep_carpet run_carpet footstep_tile run_tile` (wood exists) |
| Cars | `engine_start engine_fail engine_stop`; loops made for 2000 revolutions a minute: `engine_car_loop engine_car_load_loop engine_van_loop engine_van_load_loop engine_diesel_loop engine_diesel_load_loop`; `tyre_roll_asphalt tyre_roll_gravel tyre_roll_grass tyre_skid tyre_skid_loose car_wind car_door_open car_door_close car_horn_a car_horn_b car_horn_c handbrake gear_shift indicator car_crash_light car_crash_heavy car_scrape car_splash suspension_knock` |
| Machine | `horn_call horn_gather horn_warning horn_long horn_answer scan_pulse scan_hit lamp_switch stomp stride_wind weapon_ready weapon_refused machine_wake` |
| Menu | `mode_human mode_tripod mode_open` |

## 3. Who makes what

One team for each part, each in its own worktree and branch. Files outside your part belong to
somebody else: ask `main` with the exact change you need.

| Team | Branch | Owns |
|---|---|---|
| Lead | the common branch | `scripts/core/` `project.godot` `scenes/main/` `scripts/world/` `tools/world/` `scripts/humans/` `tools/humans/` `scripts/player/player_body.gd` `player_figure.gd` `scenes/player/player.tscn` `scripts/systems/story/` `scripts/systems/weather/` `docs/ARCHITECTURE.md` `docs/UPDATE_2.md` |
| 1 Interiors | `v2/interiors` | `scripts/interiors/` `scenes/interiors/` `models/interiors/` `materials/interiors/` `textures/interiors/` `shaders/interiors/` `resources/interiors/` `tools/interiors/` `scripts/player/player_reach.gd`; helpers may be added to `tools/world/kit/homes.py`, `shops.py`, `parts.py` as long as every model they make today stays the same to the last vertex |
| 2 Vehicles | `v2/vehicles` | `scripts/vehicles/` `scenes/vehicles/` `models/vehicles/` `materials/vehicles/` `textures/vehicles/` `shaders/vehicles/` `resources/vehicles/` `tools/vehicles/` `tools/world/kit/vehicles.py`; a step `fleet()` in `tools/world/s8_tables.py` |
| 3 Tripod | `v2/tripod` | `scripts/tripod/` `scenes/tripod/` `models/tripod/` `materials/tripod/` `textures/tripod/` `shaders/tripod/` `effects/tripod/` `resources/tripod/` `tools/tripod/` |
| 4 Phone | `v2/phone` | `scripts/ui/` `scenes/ui/` `scripts/player/player_view.gd` `player_controls.gd` `player_hands.gd` `scripts/systems/settings.gd` `sfx.gd` `scripts/systems/audio/` `audio/` `tools/audio/` `textures/ui/` `resources/ui/` `shaders/post/` |

Class names begin with the part they belong to: `Interior*` `House*` `Room*` `Door*`;
`Vehicle*` `Car*` `Traffic*`; `Machine*` `Harrow*`; `Ui*` `Player*` `Audio*`. Tests:
`tests/unit/test_{interiors,vehicles,machine,atmosphere}_*.gd`. A long automatic tour of your part
goes to `tests/harness/tour_<part>.gd` with its scene. Notes: `docs/progress/<part>.md`; sources
and licences: `docs/credits/<part>.md`.

## 4. Part 1: houses one can enter

- Every one of the 17 house models of the valley (2,193 houses) can be entered; then shops and
  pubs, as far as time and space allow. Which house looks how inside follows from its number and
  finish, so it is the same every time.
- **No empty boxes.** Hall, living room, kitchen, bedrooms, bathroom, stairs where the house has
  an upper floor; at least two different layouts and furnishings for each model, several sets of
  wallpaper, floor, fabric and wood, and small things that tell who lives there. Rooms fit the
  windows and doors the house has outside.
- Real models with real materials (rules of section 4 of ARCHITECTURE.md). Late 1990s to early
  2000s, rural, a little worn, slightly different from house to house. Everything our own: no
  brands, no pictures of real people or known works on the walls.
- Doors open and close with a hinge, a handle and a sound, front, back and inner ones; they never
  trap or push the player through a wall. People who flee into a house open its door
  (`pass_door`).
- Windows: daylight comes in, the storm darkens the room, lightning lights it up, one sees
  outside. No sky light in dark corners: bake how much daylight and how much lamplight reaches
  each spot and let weather, hour and switches drive them. Lamps have switches; when the machines
  come the power fails.
- Solid: walls, furniture, stairs (a ramp under the steps), ceilings. The camera behind the
  player must work in a small room.
- Rain, wind and noise stay outside (`get_openness`).
- Fire: a house that burns can still be left, smoke and heat inside; before it falls the player
  is outside (`Events.object_hurt`). Burning and fallen houses cannot be entered. Where the ground
  lies above the floor the door is locked, and the prompt says so.
- `get_rooms`, `get_spots`: the lead lets people sit and hide there.
- Loaded only near: the shell and rooms of the one or two houses within reach.

## 5. Part 2: cars one can drive

- Kinds: family car (hatchback and estate), saloon, pickup, van, and a new utility vehicle (our
  own design). They are the cars that stand in the valley: a parked one is taken out of the world,
  driven, and put back where it is left. The change from one model to the other is not visible.
- Model to drive: doors that open, see-through windows, seats, dashboard with instruments and a
  steering wheel that turns, wheels that turn, steer and spring, headlights that light the road,
  brake lights, reversing lights, number plate.
- Physics for four wheels: suspension with spring, damper and anti-roll, engine with gears,
  braking, handbrake, reverse, tyre grip that depends on surface and rain, slides that can be
  caught, no rolling away when parked, steering that gets calmer with speed. Easy with a thumb,
  heavy enough to feel like a car. Jolt, 60 steps a second.
- Collision with houses, trees, cars, posts, machines; it breaks light things (`bump`, asked
  ahead so that it does not stop dead). Damage: dents or scratches, smoke, breakdown. Water stops
  the engine; the player gets out.
- Getting in and out: offer (`get_offer`), button, door, figure, camera; never into a wall.
- Camera: follows with a soft lag, turns with the finger and comes back by itself, distance with
  two fingers, `CameraBoom`, and a view from the driver's seat.
- Traffic: a few cars drive on the roads near the player, on the right, at the usual speed, stop
  for people, for the player and for each other, have lights at dusk. They are real parked cars
  taken from far out of sight. When a machine comes near they brake; the drivers get out and run,
  and the car stays abandoned with an open door or its lights on. In the invasion some stand on
  the roads from the start.
- A machine's foot flattens a car; whoever drives it gets out alive.

## 6. Part 3: the player is a machine

- The machine is the existing one, driven by the player: legs, bell, crown, lamps, weapon, voice.
  `Harrow.thinking = false` stops its own will; walking, weapon and lamps go on.
- Rising: the player's machine comes out of the ground in the existing event, seen by a cinematic
  camera; then the player takes control. `march`: it stands already. `quiet`: a calm valley to
  walk through.
- Stick: forward, back, turn; the farther the stick, the faster the gait; Halt; long strides as
  a special movement; stomp. Every order is answered at once (bell, lamps, a servo sound), then
  the great mass follows. It feels enormous: slow, heavy, the ground shakes, trees and houses are
  small. Feet step over houses or, when the player wants it, through them.
- Weapon: aim with the camera, a mark on the ground that says whether the ray gets there; charge,
  ray, closing, cooldown. It burns houses, trees, cars; people caught by it rise into light as
  they do now. No blood, no bodies, nobody trodden on: people always get out of the way of a foot.
- Horn with several signals that do something: people flee, other machines answer and come;
  searchlights that can be led or switched off; a scan that shows people, cars and machines for a
  while; everything with its own cooldown.
- Cameras: behind (distance with two fingers, never inside a hill or a house), from the crown,
  cinematic: from the ground, from the side, from a window's height, cutting by itself.
- The world answers: people run, cars stop, windows go dark, bells and sirens; other machines
  walk on the horizon.
- Goals and an end of its own, with a result (`Game.end_session(&"done")`), and free walking.

## 7. Part 4: phone, cameras, sound, speed

- Mode page: two large cards, HUMAN: somebody in a street of the town with a machine far away;
  TRIPOD: a machine in a field above a town. Made of the game's own models, in depth and moving,
  not a flat picture. Works with thumb, mouse, keys and gamepad on every screen shape. Each card
  offers to go on with its own interrupted day, and the chapters of its mode.
- Three layouts: **on foot** (stick, look, run, jump, crouch, use, get in, lamp, camera), **driving**
  (steering by arrows, wheel or tilt; accelerator, brake, reverse, handbrake, lights, horn, camera,
  get out), **machine** (stick, look, fire, horn, signal, lamps, scan, stomp, stride, halt, camera).
  They change by themselves (`Events.vehicle_entered`, `view_changed`, `Game.mode`). Rules for
  sizes in ARCHITECTURE.md section 5. From 4:3 tablets to 21:9 phones.
- Instruments: speed and gear in the car; ray, abilities, bearing and goal for the machine.
- The person's camera from behind: rooms, stairs, crouching, doors, running, aiming with glasses.
- Settings and controls pages for all of it; result page for the machine; map marks for cars.
- All the sounds of section 2, indoor hearing, engine and tyre voices that follow the numbers of
  the car. Loudness fits what is there; small speakers must carry it.
- Speed and memory of the whole game: find the savings that pay for parts 1 to 3.

## 8. What it may cost

The limits of ARCHITECTURE.md section 5 stay for draw calls, triangles and script time. Video
memory at MEDIUM may rise from 450 to **490 MB**, at LOW from 350 to **370 MB**; ordinary and video
memory together stay under 970 MB. The installed game stays under 300 MB: about 60 MB are free.

| MEDIUM | Interiors | Vehicles | Machine player | Phone, sound |
|---|---|---|---|---|
| Draw calls | 40 indoors (what is outside is mostly hidden then) | 40 with 6 cars | 20 over a machine | 40 |
| Triangles | 90 k indoors | 60 k | 10 k | 25 k |
| Video memory | 25 MB near a house, 0 far away | 12 MB | 5 MB | 5 MB |
| Script per picture | 0.2 ms | 0.5 ms with traffic | 0.4 ms | 0.3 ms |
| Files | 25 MB | 12 MB | 5 MB | 18 MB |

Nothing may take more than 12 ms in one picture while it is loaded or set up (6 ms is better).

## 9. How we work

- Read `docs/ARCHITECTURE.md`, this file and the contracts first; then the code you build on.
- Work only in your worktree. Commit often on your branch, small commits, tests green. Never push,
  never rebase, never touch another branch; the lead merges. When the lead says that the common
  branch has something for you: `git merge --no-edit <commit>`.
- `tools/common/import.sh` after new files, `check.sh` before every commit, `test.sh <filter>` for
  your part, `test_all.sh` before you say you are done.
- The computer has four cores for all of us. Blender, baking, encoding, pictures and long runs only
  through the tools or `tools/common/heavy.sh`, which queue. Never two at once from one team. Measure
  speed (`perf.sh`) only in one go when you are done; the lead measures again alone.
- **Look at your pictures** (`tools/common/shot.sh`), from the player's height, on MEDIUM and LOW, by
  day, in the storm and at night; improve; look again. Small pictures and contact sheets are cheap.
- Do not say that something works unless you have run it. What is simplified is named as such.
- No placeholder, no empty button, no TODO.

## 10. How it is tested

| Asked for | Shown by |
|---|---|
| Buildings can be entered, doors work, interiors have collision | `test_interiors_*`, `tour_interiors`: into each house model, through each room, against each wall, out again |
| Vehicles can be entered and driven, player can exit | `test_vehicles_*`, `tour_vehicles`: each kind in, drive, brake, reverse, park, out |
| Vehicle cameras | the same tours with pictures; `test_vehicles_camera` |
| Tripod movement, animation, weapon | `test_machine_player_*`, `tour_machine` |
| Mobile controls | `test_atmosphere_touch*`: every button of every layout presses its action and something happens; pictures at 4:3, 16:9, 19.5:9, 21:9 |
| Both sides as a player meets them | `tools/common/both_sides.sh`: fingers on the glass only, from the main menu through house, car and machine, away and back |
| Mode selection | `test_atmosphere_modes`, `test_core_modes` |
| Emergence event still works | `soak.sh`, `test_emergence_timeline`, `playthrough.sh` |
| Existing world intact | all old tests, comparison pictures before and after, `check.sh` |
| Phone package | `package_android.sh`, `inspect_android.sh`, `test_export.sh`, phone chip simulation |
