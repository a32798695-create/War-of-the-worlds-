# Progress: atmosphere, audio, interface, player

## State
- Sky, clouds, weather, storm, lightning, rain, dust, mist, lens overlay: working.
- Sound: 273 files, 84 ids, all levels, seams and ends checked with `tools/audio/review.py`.
- Player: movement, stairs, water, view, exposure, tools, reach: working and tested.
- Interface: main menu, chapters, settings, credits, loading, HUD, map, pause,
  capture, results, photo mode, debug overlay: working and tested by keys and pad.
- Story director: gauges, radio, goals, supplies, ways out, both endings. Works
  with a population of zero.
- 54 unit tests in `tests/unit/test_atmosphere_*.gd`.

## Decisions
- **Clouds are drawn into a dome picture, not in the sky passes.** `SkyDome` ray
  marches a few tiles of an octahedral picture per frame (`texture_blit` shader on
  a `DrawableTexture2D`), and the sky blends the two newest pictures with motion
  correction. Cost per frame is constant and does not depend on resolution, and
  reflections reuse the same picture. The half/quarter resolution sky passes would
  have redrawn every cloud every frame.
- **Everything about the event is a function of its progress** (`WeatherStorm`),
  so skipping and fast-forward give the same picture as waiting. The story reads
  the same phase and progress. `WeatherStorm.stage()` holds one moment without an
  event; the main menu uses it.
- **Fill light.** `Environment.ambient_light_energy` only scales a flat colour, not
  light taken from the sky, so `WeatherLighting` mixes the two itself.
- **The storm's heart light has no specular.** It stands for a whole cloud; as a
  point-like light it made roofs glare.
- **The power fails with the 26th strike.** `night_factor` (lamps and windows on)
  falls to 0 and stays there; before that it follows night and storm gloom.
- **What the player knows is not the truth.** Compass and map show machines where
  they were last seen or heard (`UiKnowledge`), and forget them after 150 s.
- **The map does not stop the world**, and the beam makes the player put it away.
  Pause, settings and photo mode do stop it. Capture and results do not, because
  the session goes on without the player.
- Capture is not the end: the player may go on from the last safe place, or stop.
- A loading overlay is added to the root window before the session starts, so no
  extra autoload is needed.

## Interfaces for others
- Things to use: put a node in group `interactable` with `get_prompt() -> String`,
  `interact(player)`, and if wanted `get_hold_seconds()`, `get_reach()`.
- The story is the node in group `story` with `title`, `detail`, `get_goals()`.
- Sites read by the story: `player_start`, `emergence`, `evacuation`, `supply`.
  Without `supply` sites, boxes are placed near each settlement and way out.

## Rebuild
- `tools/audio/build_all.sh` makes every sound and the banks.
- `tools/atmosphere/bake_sky.py`, `bake_noise.py`, `bake_moon.py`, `bake_effects.py`,
  `bake_field.py`, `build_props.py`, `build_backdrop.py` make textures and models.
  Run with `/opt/art/bin/python`.
- `godot --headless --path . --script res://tools/atmosphere/build_theme.gd` writes
  the interface theme.
