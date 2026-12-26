# Progress: atmosphere, audio, interface, player

## State
- Sky, clouds, weather, storm, lightning, rain, dust, mist, lens overlay: working on
  the phone renderer, looked at on the stage and in the valley.
- Touch: stick, look, action button, tools, pinch, map and pause, first lessons,
  left-handed layout, safe area, app pauses, back gesture. Tested with real
  `InputEventScreenTouch` and `InputEventScreenDrag` events.
- Interface at phone size: main menu, chapters, settings, controls picture, test
  report, credits, question, loading, HUD, map, pause, capture, results, photo mode,
  debug overlay. Works by finger, keys and pad.
- Continue: `save_state` / `load_state` on player, story and weather.
- Sound: 471 files, 175 ids; peaks, seams and ends checked with
  `tools/audio/review.py`. The bank `tripod.tres` belongs to the machine team.
  The people's voices come from `AudioPeople`: groups murmur, worry or scream by
  their fear, single voices answer strikes, horns and the light.
- Player: movement, stairs, water, view, exposure, tools, reach: working and tested.
- Two modes: the page with the two living cards, three touch layouts, both screens, camera from behind,
  settings, lessons, result page of the machine, hearing indoors and in a car: working. Played through with
  fingers only at 4:3, 16:9 and 21:9 (`tools/common/both_sides.sh`), looked at in pictures.
- Story director: gauges, radio, goals, supplies, ways out, both endings. Works
  with a population of zero.
- Unit tests: `tests/unit/test_atmosphere_*.gd`, on the bases `atmosphere_case.gd`
  and `finger_case.gd`.

## Decisions: sky and light
- **Clouds are drawn into a dome picture, not in the sky passes.** `SkyDome` ray
  marches a few tiles of an octahedral picture per frame (`texture_blit` shader on
  a `DrawableTexture2D`), and the sky blends the two newest pictures with motion
  correction. Cost per frame is constant and does not depend on resolution, and
  reflections reuse the same picture. The colour picture has 16 bits per channel;
  the second one holds the square roots of flash light and distance in 8 bits.
- **Everything about the event is a function of its progress** (`WeatherStorm`),
  so skipping, fast-forward and Continue give the same picture as waiting.
  `WeatherStorm.stage()` holds one moment without an event; the main menu uses it.
- **Light is exposed before the picture is written.** The phone renderer stores at
  most 2.0, so `CameraAttributes.exposure_multiplier` follows the light. Unshaded
  shaders that make their own light divide by `EXPOSURE`.
- **Fill light.** `Environment.ambient_light_energy` only scales a flat colour, not
  light taken from the sky, so `WeatherLighting` mixes the two itself.
- **The eye adapts to the shade.** Under a roof or in a wood less light comes from the sky, but the
  exposure rises by half (`SHADE_OPENS`): what lies in the shade can be made out on a phone and the
  street outside dazzles. The pupil needs 2.5 s, so nothing pulses along the edge of a wood.
- **A storm is lit from above.** Two thirds of its light on the ground come from the
  deck straight above (`DECK_LIGHT`), one third from all sides (`ambient` of the
  look). So grass and road can be read while walls and the machine, which stand
  upright, stay darker than the sky behind them. The far deck sinks into pale haze
  after 8 km (`cloud_visibility`), which gives the machine its light background.
- **One key light.** `Lighting/Key` is the only `DirectionalLight3D`; it changes from
  sun to moon to the storm's glow. Lights are never added or removed: a new number
  of lights compiles every shader again, which stops a phone.
- **`diffuse_lambert` instead of `diffuse_burley`** in our lit shaders: cheaper, and
  the general program that draws until the special one is ready loses the key light
  with Burley.
- **One particle program for everything thrown** (`thrown.gdshader`): sparks, dust,
  flares, splashes. `ParticleProcessMaterial` is not used: Godot writes and compiles
  a new program for every set of choices. All particle shaders are compiled on the
  main thread by `ShaderGate` before a scene loads on another thread, because
  Godot 4.8 has no lock there: two threads at once ruin the program or stop the game.
- **Screen and depth are read only in `*_high.gdshader`** (HIGH and ULTRA). The plain
  versions fade by height, distance and view angle.
- **Bolts and pools read the ground** from the world's height map
  (`terrain_heightmap`, two bytes per height), so they end where the ground is.
- **The trace of a bolt on the eye** (`WeatherLens.add_ghost`) starts 0.6 s after the
  strike, when the bolt is out; before that it is a dark line over the light.
- **The power fails with the 26th strike.** `night_factor` (lamps and windows on)
  falls to 0 and stays there; before that it follows night and storm gloom.

- **What the sky costs per pixel** at MEDIUM: 7 texture reads on a fair day, 9 with
  the moon, 3 under closed cloud (it was 17 to 19). Clouds are looked up first and
  what they hide is not worked out. Cloud edges take 4 reads more per picture. The
  software renderer works through both sides of many branches, so its times say
  little about this.
- **Dome schedule**: LOW 32 tiles of 64x128 and MEDIUM 48 tiles of 96x128, one every second
  frame, so a new picture takes 2.1 and 3.2 s; HIGH and ULTRA draw one every frame.
  Light inside a cloud is worked out at fewer and fewer steps further in.

## Decisions: sound
- **Long loops stay on the disk.** Banks name them (`SoundEntry.loop_file`);
  `fetch()` reads one in the background, `pick()` gives it, and it leaves the memory
  25 s after its last voice. The banks take 9 MB instead of 21. Short sounds stay
  loaded, because they have to start at once.
- At most 14, 20, 28 or 48 voices from the pool by quality, no echo at LOW.
- The church clock strikes the quarters, so a player hears it within the first
  minute. Windows burst and trunks snap under the tread of a machine by chance.

- **An engine is a loop at 2000 revolutions a minute** and its pitch is `revs / 2000`: one working
  cycle is exactly 2880 samples, 48 cycles make the loop, and no cylinder is quite like the next.
  Two loops per kind: idling along, and under load (sharper strokes, air rushing in). Small
  loudspeakers play nothing below 480 Hz, so the pipes at 300 to 900 Hz carry it, not the bass.
- **The four horn signals differ by what the pipes play**, not by their voice: a question that rises
  (`horn_call`), three calls with a step up (`horn_gather`), two hard clusters and a third that stays
  (`horn_warning`), all seven pipes for six seconds (`horn_long`). Fifths and ninths, no slide.

- **Walls are heard.** `AudioScene` knows how far the player is inside a house (`walled`, from
  `InteriorProvider.get_openness`), which house it is, and whether the doors of a car are shut (`cabin`).
  `passes(place)` says how much of a sound from there gets through: all of it in the same house, 15 to 25 %
  through walls. `Sfx` makes voices from outside small and dull, a few of them in each picture, so that
  loops change while one walks through a door; `AudioBeds` keeps the wind out and lets rain drum on the roof.
- **A machine hears from its camera** (`ears`, `leads`): more wind, less rain, people far below. Nothing of
  its kind is a danger to it, so no chase music and no heart in the ears; its own weapon drives the score.
- **Never more than 32 voices on LOW**, counted in the valley: 27 on foot in the invasion, 31 driving, 27 as
  a machine. Loops that nobody can hear are paused (`Sfx._let_the_silent_rest`), layers of the ambience more
  than 21 dB below the loudest rest, and more than six loops of others make the pool smaller.

### Sounds of the second update (made by `tools/audio`, nothing recorded)
| Bank | Names |
| --- | --- |
| `houses` (`make_houses.py`) | door_open 3, door_close 3, door_locked 2, cupboard_open 2, cupboard_close 2, drawer_open 2, switch_click 2, tap_water 2, toilet_flush, clock_tick (loop 2 s), fridge_hum (loop), tv_static (loop), radio_murmur (once, 10 s), stair_creak 4, curtain 2, sofa_sit 2, window_rattle 3, house_burning (loop) |
| `player` (`make_foley.py`) | footstep_carpet 7, run_carpet 7, footstep_tile 7, run_tile 7 |
| `cars` (`make_cars.py`) | engine_car_loop, engine_car_load_loop, engine_van_loop, engine_van_load_loop, engine_diesel_loop, engine_diesel_load_loop, engine_start 2, engine_fail 2, engine_stop 2, tyre_roll_asphalt, tyre_roll_gravel, tyre_roll_grass, tyre_skid, tyre_skid_loose, car_wind (loops), car_door_open 2, car_door_close 3, car_horn_a, car_horn_b, car_horn_c, handbrake, gear_shift 3, indicator, car_crash_light 3, car_crash_heavy 3, car_scrape 2, car_splash 2, suspension_knock 3 |
| `machine` (`make_signals.py`) | horn_call, horn_gather, horn_warning, horn_long, horn_answer 2, scan_pulse, scan_hit, lamp_switch 2, stomp 2, stride_wind, weapon_ready, weapon_refused, machine_wake |
| `environment` (`make_nature.py`) | flock_rise 3 |
| `interface` (`make_menu.py`) | mode_open, mode_human, mode_tripod |

A number is the count of variations. Loops end where they begin; `loops.py` lists them.

## Decisions: player, story, interface
- **What the player knows is not the truth.** Compass and map show machines where
  they were last seen or heard (`UiKnowledge`), and forget them after 150 s. The
  player owns it, so Continue brings it back.
- **The map does not stop the world**, and the beam makes the player put it away. While its sheet covers
  the screen the valley behind it is not drawn (`UiMap._hide_world`): 107 draws instead of 594.
- **Names on the map look for a free place** beside or upon their sign, the ways out and the big places
  first; what finds none is left out until the player looks closer (`UiMapMarks._write`).
  Pause, settings and photo mode do stop it. Capture and results do not, because
  the session goes on without the player.
- Capture is not the end: the player may go on from the last safe place, or stop.
- A loading overlay is added to the root window before the session starts, so no
  extra autoload is needed.
- **Fingers are tracked by index** in `UiTouch`; everything becomes the usual
  actions. Mouse events that come from touch are ignored.
- **Menu background below 0.4 M triangles**: the field is a fan in front of the
  camera, far grass is a clump of 18 triangles. `UiMenuMachine` stands the true
  model in the field until `scenes/tripod/harrow_display.tscn` exists.

### Two games on one phone
- **Mode page** (`scripts/ui/modes/`): one stage (`mode_stage.tscn`, a street of the town, a field above it,
  the machine, the person) is seen by two cameras into two small pictures (`UiModeViews`); the cards show
  them. At LOW the two take turns. The stage is built in slices while the menu runs and sleeps when no page
  shows it. `UiModes.choose()` sets `Game.choose_mode`, which is remembered; each card has the interrupted
  day and the chapters of its own mode.
- **Layouts are a table** (`UiTouchLayouts`: PARTS, EDGE, PLACES): what a button does, its sign, and where
  it stands from the lower corners in design pixels. `UiTouch` changes the layout by itself (`wanted()`: seat
  in a car, machine, else on foot). Steering by arrows, by a wheel, or by tilting (`UiTouchWheel`); with
  tilting the pedals lie under both thumbs.
- **An arrow is a hand, not a switch**: held, it follows the car's own law for a key (`CarSteering`: gentle,
  then quicker, calmer on a fast road) and goes no further than 70 % of the sharpest bend the tyres hold.
  A thumb is about 0.2 s late; with full lock the car swung a metre and more to both sides of its lane at
  50 km/h, so it stays within 0.7 m. `test_atmosphere_bend.gd` drives a bend with all three ways.
- **One screen, two kinds** (`UiGameHud`; `UiHud` for a person, `UiMachineHud` for a machine): pages, map,
  goal, compass and captions are shared, only the instruments differ. The dash (`UiDash`) is part of the
  person's screen and shows itself at the wheel.
- **The camera behind the person** (`PlayerFollow`) hangs on a pole over the right shoulder. What blocks it
  makes it try above the head and over the other shoulder; feelers shorten the pole before a corner comes
  into the picture; the room it needs is that of the four corners of its lens. Where less than half a metre
  is left it goes into the eyes and comes back when there is room for longer than a moment. In rooms the pole
  is shorter and the lens a little wider. Tests walk through a real cottage and shoot a ray in every picture.
- **First lessons** (`UiLessons`) belong to a kind of player and are asked for once each, by doing the thing.
- **Pulses in the hand** come from `PlayerBuzz` on foot and `UiBuzz` at the wheel and as a machine.
- The map keeps the last three cars one got out of (`UiKnowledge.cars`).
- **The page draws nothing while it is closed**: the stage sleeps and its two pictures shrink to nothing.
  They are never drawn smaller than 512 x 320: the glow needs room for its steps. The stage itself stays in
  the memory of the graphics chip. At MEDIUM: 216 MB for the home page, 292 with the stage asleep, 342 with
  the page open. After that was measured the stage learnt to let go of the parts of the kit and the wardrobe
  it does not use. 63 MB of its pictures are those of the game (houses, ground, machine, people); its own sky
  is never larger than MEDIUM's.
- **Few draws on the glass**: an antialiased `draw_arc`, `draw_line` or `draw_circle` is three draws, a letter
  and its outline come from two pictures. So `UiInk` gathers strokes into one triangle list, `UiSigns.stroke()`
  takes straight strokes from the picture of signs, and `UiStyle.draw_words()` draws all outlines first.
  Draws of everything on the glass (40 are allowed): on foot 10 in a quiet moment, 22 with the objective open
  and a car to get into; at the wheel 16, 28 with a first lesson; as the machine 9 in a quiet moment (it had 47).
- **Hearing** (`AudioScene`): walls between ear and source, the room, the cabin of a car and the height of the
  machine's lamps change what one hears; loops nobody can hear are paused. At most 32 voices.
- **A house speaks by itself** (`AudioHouse`): refrigerator and clock from `Game.interiors.get_rooms()`, stairs
  that creak, panes that rattle at a step, a horn or lightning outside.
- **A fire is heard once.** `AudioHouse` gives a voice to the two fires that are loudest where the ears are
  (`get_fires`), but to none within 14 m of a `house_burning` that somebody else has attached: a house one can
  walk into burns with a voice of its own (`InteriorBlaze`), and the flames on its roof are the same fire.
- A loop that somebody plays once (`Sfx.play_3d`) ends after 1.4 s by itself.
- **The frame governor** (`FrameGovernor`) times the work for each picture itself, from the first step of the
  physics to the drawing. Pictures that are late because of the processor (cars, machines, streaming) do not make
  the picture coarser, and 60 a second become a steady 30 when the processor cannot keep up. Tried with measured
  pictures of a drive in traffic and of the burning ray on phones made of numbers
  (`test_atmosphere_governor.gd`), not on a real phone.

## Interfaces for others
- Things to use: put a node in group `interactable` with `get_prompt() -> String`,
  `interact(player)`, and if wanted `get_hold_seconds()`, `get_reach()`.
- The story is the node in group `story` with `title`, `detail`, `get_goals()`.
- Sites read by the story: `player_start`, `emergence`, `evacuation`, `supply`.
  Without `supply` sites, boxes are placed near each settlement and way out.
- `tests/harness/playthrough.gd` reads `StoryDirector.goal/gauges/exits/centre()/
  record` and `PlayerBody.view/stamina/winded`: change both sides together.

## Things learned
- glTF export from Blender 5 writes white into the first colour set; use
  `export_vertex_color="ACTIVE", export_all_vertex_colors=False`.
- A lambda of a `RefCounted` connected to an autoload keeps the object alive.
- Setting a texture parameter every frame rebuilds the material.
- `use_half_res_pass`: `HALF_RES_COLOR` has two alpha bits and carries the exposure
  once more.

## Rebuild
- `tools/audio/build_all.sh` makes every sound and the banks.
- `tools/atmosphere/bake_sky.py`, `bake_noise.py`, `bake_moon.py`, `bake_effects.py`,
  `bake_field.py`, `build_props.py`, `build_backdrop.py` make textures and models.
  Run with `/opt/art/bin/python`.
- `godot --headless --path . --script res://tools/atmosphere/build_theme.gd` writes
  the interface theme.
