# Machine team: working notes

Branch `v2/tripod`. Everything in the Machine row of the ownership table in ARCHITECTURE.md.

## How it fits together
- `MachineDirector` (scene `machine_director.tscn`) owns all machines and one `MachineEmergence` per event, the shared
  walking map (`MachineNav`) and the threat value. It passes noises, flares and calls to the machines' senses.
- `Harrow` (scene `harrow.tscn`) is one machine. Per physics tick: `HarrowBrain` decides, `HarrowPilot` follows a path of
  the map, `HarrowLocomotion` steps and carries the yoke, `HarrowWeapon` runs. Per picture: the pose is blended,
  `HarrowRig` solves the 78 bones, lamps, breath (smoke, steam), ray and voice follow.
- `HarrowPose` is the only thing between motion and picture. Walk, emergence (`HarrowRise`) and menu (`HarrowDisplay`) all
  produce poses, which is why the handover at progress 1.0 has no jump.
- Tiers: NEAR full, further away fewer updates and no small effects (`Harrow.Tier`).

## Model
- `tools/common/heavy.sh /opt/art/bin/python tools/tripod/build_harrow.py` writes `harrow.glb` and the bake. Levels
  50,231 / 23,779 / 3,377 / 1,253 triangles; body and each leg pick theirs separately (70 / 250 / 700 m); shadows from
  level 2 on.
- Flat skeleton: bones without parents, rest basis = yaw only (legs) or identity (body), poses are global.
- One material (`harrow_hull.gdshader`). COLOR = occlusion, wear, soot, soil. CUSTOM0 = layer, glow group, rest xy;
  CUSTOM1 = rest z, seed. Glow 0-7 slits, 8 emitter, 9 rings, 10/11 lamps.
- Sizes: yoke 31 m over the feet, foot circle radius 27.5, reach of a leg 21.85..63, bell tip 21.2 below the yoke, crown
  20 above it.

- `MachineShade`: level 3 of all parts in one mesh, pressed onto the land along the light where the shadow maps end; one
  draw call, a stencil keeps overlaps from darkening twice. Nothing under a storm. The light is found under `Game.weather`.
- `MachineFooting`: a soft dark disc under each foot, pressed onto the land, all three in one draw call. It is what makes
  the machine heavy under a storm, where nothing else casts a shadow. It fades as the foot lifts and beyond 300 m.

## Walk
- A planted foot is never touched, so it cannot slide. A swing is a pure function of its progress. `clear_of_hip` keeps
  raised feet out of the zone where the leg would have to fold through itself; `_knee_ceiling` keeps knees above the yoke.
- Three gaits come from curves over speed in `HarrowConfig` (4, 8 and 13 m/s), not from separate states.
- The world presses the ground down by up to 0.45 m where a foot lands. `Harrow.land()` returns by how much, and the
  foot follows (`HarrowStep.sink`, `HarrowRise.sink`), or it would hang above its own print.

- `HarrowShins`: the legs are solid for the player within 120 m; a landing foot throws them aside.

## Hunt
- State table at the top of `harrow_brain.gd`: AWAKEN, TRAVEL, SEARCH, INVESTIGATE, STALK, HUNT, HORN, CHARGE, FIRE, RECOVER.
- `HarrowHaunts` picks the next settlement (people, distance, how long ago, what others have claimed); `HarrowSenses` keeps
  suspicion; numbers in the constants of those files.
- The map: at most 256 x 256 cells, 32 m in the valley, from slope, water and tall buildings, built on a worker thread in
  about 1 s. It reads the terrain, so `finish_map()` runs before the first event opens the ground.
- Ray: 3.4 s warning, 5.5 s fire, lands short of its target and crawls at most 9 m/s, stops at walls, 11 s to cool down.
  People go through `Game.population.capture_along`, the player through `expose`. `Events.civilians_captured` is the
  population's to emit.
- The ray is one ribbon, 2.6 times as broad as its sheath: the room is for two arcs that strike anew 22 times a second
  (5 with `reduce_flashes`). Packets of light run along it and swell it. Six texture reads of the eight allowed.

## Emergence
- Pure function of `phase`, `phase_time`, `strikes_done` and `get_rise_progress()`. `MachineEmergence` leads, `MachineGround`
  shows slabs, soil, cracks and scorch, `HarrowRise` the machine. `t` = seconds of the rise, negative before it.
- Beats in `resources/tripod/emergence_beats.tres`. Slits from 90 s, lamps at 95 and 100.5 s, horn at 120 s and only when
  the end was lived through.
- Streams of dust, embers and soil: `rate()` per second, added up over the time in `MachineStreams.pour()`, so watching from the start
  and skipping give the same. The pillar (`Stream.PLUME`) never gets thinner than on MEDIUM; it is lit from the pit by
  height, see `lift` in `machine_puff.gdshader`.
- Sudden things (strikes, blows, falling slabs, bursting feet, shed earth) are in `MachineBursts`; the order of the
  beats is `_make_plan()`. The rise opens with five blows from below (`MachineGround.BLOWS`): the lid jumps, light flares in
  the cracks, everybody around feels it. Each haul of the body is carried through the ground too.
- Gale: dust follows only a fifth of the wind, and wind counts as 12 m/s at most, or the pillar is gone before one sees it.
- After a rise that was watched the crater goes dark over 24 s (`AFTERGLOW`).
- The world draws crater and torn earth, we draw everything that stands or lies above it. `make_emergence.py` makes the
  slabs and the crack map.

## The machine as the player (update 2)

The player takes over one of the valley's own machines; there is no second model and no second walk.
`Harrow.thinking = false` silences its brain, and `Harrow.driver` (a `MachineReins`) sits in its place.

| File (`scripts/tripod/`) | Job |
|---|---|
| `player/machine_will.gd` | `MachinePlayer`: takes the first machine that stands up, reads stick and buttons, tells the HUD, saves |
| `player/machine_driver.gd` | stick and Halt into speed, turn, bell, lamps, height, lean; every order is answered at once |
| `player/machine_way.gd` | goes round halls, towers, deep water, steep ground; stops at the edge of the map |
| `player/machine_aim.gd`, `machine_trigger.gd` | where the gaze ends and whether the ray gets there; the ray under a finger |
| `player/machine_horn.gd`, `machine_powers.gd`, `machine_marks.gd`, `machine_wave.gd` | four signals; stomp, long strides, scan; its lights on cars and machines; the ring that runs over the land |
| `player/machine_care.gd` | nobody gets under a foot, and people run out of a house before it is trodden down |
| `player/machine_view.gd`, `machine_cinema.gd`, `machine_leaves.gd`, `machine_gap.gd` | behind, crown, cinema; films the rising, the waking and the end; keeps out of houses and tree crowns, and its own legs out of the middle of the picture |
| `player/machine_fellow.gd`, `story/machine_company.gd` | the others: walk far away, answer, come |
| `story/machine_story.gd`, `machine_lines.gd`, `machine_record.gd` | the march: goals, texts, figures for the results |
| `story/machine_beacons.gd`, `machine_embers.gd`, `machine_steam.gd`, `machine_columns.gd` | how the valley answers from afar: red signal rockets, fires the storm has left, steam over the works; the columns are `MachinePlume` ribbons, one draw call and 10 us each |
| `harrow_steered.gd` | the walk under a hand: turns on the spot, brakes, strides, stamps, treads on houses. With `driven = false` it is `HarrowLocomotion` to the last bit |

- **Speeds**: a third of the stick 4 m/s, two thirds 8, all of it 13, back 5, long strides 17, with the ray out 4.
  Turning 22 degrees a second on the spot; the faster it walks, the wider its bends (the outer leg walks at most
  16.5 m/s). It halts from 8 m/s in 9 m, from strides in 43 m.
- **One leg goes ahead**, two follow at the sides: from behind one sees the bell between them.
- **Ray**: 2.3 s to gather, up to 7 s, 1.9 s to close, 3 to 9 s of rest by how long it burnt; the light runs over the ground at up
  to 27 m/s after the gaze. The machine stands 3.8 m higher meanwhile, so that the ray passes over cottages.
- **Rests**: call 11 s, gather 24, warning 14, long note 30; scan 18 (known for 12), stomp 8, breath 12 s and back in 15.
- **Story**: walk, call, town, works, light, others, note, then `Game.end_session(&"done")`. Every goal has more than
  one way and a patience of its own, so nobody can get stuck. `Game.stats`: people, evacuated, taken, left, warned, time,
  distance, steps, houses, burnt, others.
- **Opening**: a march begins among those who run (3.6 s; `MachineCinema.CROWD`: they come towards the camera, the dark
  machine stands behind them; a street or a window where nobody runs) and before the waking machine (4.2 s), a rising with the waking alone.
  Any new press ends it: key, button, mouse or a finger (`window_input`; the finger that still lies on the glass from the
  menu does not count). A saved game comes back straight into the player's hand.
- **Lamps** go where the player looks, side by side, as far as they shine (120 m): from the crown always, from behind for
  5 s after a touch, then they sweep by themselves again.
- **The valley answers**: a settlement (radius from 90 m) that sees the machine within 260 m of its edge sends up a red signal rocket, a town
  two, where the player will see them; once each, also across a break. In march and rising three houses burn at the start and
  one more every 34 to 58 s, at most 8 in a place; they do not count as burnt by the machine. While the works are the goal, their two
  tallest chimneys blow off steam that shows the way from 3 km. Heavy steps shake dust and tiles from houses within 17 m.
- **Lines** of the story wait while the ray is out and come at least 4 s apart.
- **The end** (15 s): the others answer one after the other and then all at once, filmed from a rise and from the air, where most
  of them stand in the picture with the player's machine (`MachineCinema.others`, only for the end).
- **Long strides** are one press: it strides on by itself until the breath is out, the stick is pulled back or Halt.
- **Reticle**: `get_aim()` is the point looked at; behind a house or while the ray burns, where the ray really ends.
- **Input**: the engine makes a mouse out of every finger; `MachineWill` ignores it, or the first finger would fire.
- **Try it**: `tools/tripod/tour.sh --chapter=quiet --acts=walk,ray,signals,powers,views,thumbs` (`thumbs` plays with
  fingers on the real touch layout), `--chapter=march --acts=march,back` (`back` leaves the game half way and comes back),
  `--chapter=rising --acts=march`, `--chapter=quiet --acts=soak --minutes=15 --speed=4` (a restless hand through the
  whole valley); with `--pictures=/abs/folder` it takes pictures. All of it goes through stick, key, mouse and touch events.
- **Costs** (25 December, medians on a busy computer): script for two steps and one picture 0.40 to 0.54 ms, 0.35 of
  it the machine itself. Whole frames at MEDIUM, 1024 x 461: behind 237 to 272 draws and 0.25 to 0.39 M triangles, crown
  160 to 204 and 0.19 to 0.39 M, cinema 187 to 255 and 0.32 to 0.46 M; video memory 417 to 444 MB. Four machines in the
  last picture of a march: 181 draws, 0.25 M triangles, 424 MB. The video memory a picture tool reports after minutes without
  drawing is too high (upload buffers); 15 minutes of play that are drawn ended at 449 MB.
- **Cars** (26 December, five minutes on foot in the quiet valley): 3.3 drive at a time, 109 of 109 braked, 187 m away
  (129 to 239), and stood 1.5 s later; their drivers ran 19 m in 5 s. In a march nobody drives.

### Simplified on purpose
- The machine is steered, not simulated: feet choose their places and never slide, but nothing can trip it or push it over.
- Its way is closed by halls and towers from 13.5 m above the ground on, water deeper than 6.5 m, steep slopes and the edge of the
  map; it goes round them by itself. Only houses that `can_be_trodden` give way; a house is whole, burning or a ruin.
- The other machines are company: they walk, answer and come. They burn nothing, and the ray does nothing to them.
- Burnt houses and fallen ones are the world's `apply_impact`; the ray leaves no hole of its own shape.
- The scan shows people as groups with a number (`UiScanMarks`, also through houses) and lays a light on the 40 nearest cars and
  on the other machines (hidden by houses). All of it is known for 12 s; the places are those of the moment it was sent out.
- The fires in the towns of a march are chosen by chance, they do not spread; at most three columns of smoke stand at a time.
- The columns of smoke and steam are flat ribbons that turn to the camera: from right above one sees it.
- The camera of the cinema view looks for its place by trying; a pole or a wire can stand before the picture.

## Sound
- `tools/tripod/make_sounds.py [group]` writes files and bank (18 s for all). `HarrowVoice` plays the walk, `HarrowWeapon` the
  ray, `MachineEmergence` the ground.

## Phones decide (ARCHITECTURE section 5)
- MEDIUM, three machines: 110 k triangles, 60 draws, 55 MB, script 0.6 ms per picture here. No depth or screen reads, no
  volumetric fog; brightness ends at 2.0, glow from 0.9; only the lamps of the two nearest machines are real lights.
- Smoke: few large sprites, limits follow `Settings.gfx(&"particles")`. The long red trail is one ribbon (`MachinePlume`)
  through 18 knots, one a second; puffs at the crown only close by. The knots follow the even course of the crown, not
  its nodding: a line that bends sharper than it is broad folds into black shards.
- One simulation step covers two physics ticks (four beyond 150 m, `Harrow.TICKS`); pictures are blended in between.
- Exposure is applied while drawing: everything that shines by itself is divided by `EXPOSURE` in its shader.

## Agreed with the world team
- After `world.prepare()` its reading functions are safe from one worker task. Writers are open_ground, set_crater and
  close_ground.
- Map -4096..4096, terrain grid 2 m. `get_height` includes pavements and craters, not bridges.
- `apply_impact` is cheap at our rates.

## Numbers (23 December, this computer)
- Three machines in the storm at 120, 205 and 330 m cost 27 draws and about 50 k triangles (same picture with and
  without them). One at 60 m and two within 250 m come to about 105 k with shadows, by the triangle counts above.
- Script for three hunting machines per phone picture (one process, two physics ticks): about 0.8 ms, over the share of
  0.6. Rig 0.25, lamps 0.15, walk 0.13, brain 0.08, smoke and light 0.07, shared effects 0.06, the rest 0.1. What is
  left is mostly the 78 bones; solving them for every other picture only would show as stutter at 150 m.

## Pictures
- `tools/tripod/pose_shot.sh` is the common picture harness with helpers to stage a scene (`walk`, `ray`, `people`,
  `portrait`). `tools/tripod/portrait.json` takes the two best angles, both at dusk under the storm:
  - app icon: 60 m away on the green, azimuth 210 degrees from the site, eye height, looking up 35 m, fov 66, 18.45 h;
    two legs like a gate, the ray gathered under the bell in the middle, a lamp to either side;
  - start picture: 90 m away in the street, azimuth 0, fov 48, 18.7 h, with the ray landing beside the viewer.

## Never checked
- Nobody has listened to the sounds: only their spectrograms and levels were looked at. Nothing has run on a real phone.

## Tests
`tools/common/test.sh machine`: emergence (6), crater (1), hunt (8), ten minutes in the real valley (1), walk, budget and solid legs (4),
smoke ribbon (1), far shadow (2), menu display (1), saved session (1, core); the player's machine: hand (8), ray (5), powers (7),
signals (5), march and views (13), film camera (4). Paths are awaited after every tick, so a busy computer changes
nothing.
