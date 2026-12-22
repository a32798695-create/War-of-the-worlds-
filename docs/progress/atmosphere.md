# Progress: atmosphere, audio, interface, player

## State
- Sky, clouds, weather, storm, lightning, rain, dust, lens overlay: working, in tuning.
- Sound: 273 files, 84 ids, all levels, seams and ends checked with `tools/audio/review.py`.
- Player: movement, view, exposure, tools, reach written; being tested.
- Next: interface, story director, unit tests, performance numbers.

## Decisions
- **Clouds are drawn into a dome picture, not in the sky passes.** `SkyDome` ray
  marches a few tiles of an octahedral picture per frame (`texture_blit` shader on
  a `DrawableTexture2D`), and the sky blends the two newest pictures with motion
  correction. Cost per frame is constant and does not depend on resolution, and
  reflections reuse the same picture. The half/quarter resolution sky passes would
  have redrawn every cloud every frame.
- **Everything about the event is a function of its progress** (`WeatherStorm`),
  so skipping and fast-forward give the same picture as waiting.
- Storm states after the last strike stay dark on purpose; `night_factor` stays up.
- Capture is not the end: the player may go on from the last safe place, or stop.
- A loading overlay is added to the root window before the session starts, so no
  extra autoload is needed.

## Rebuild
- `tools/audio/build_all.sh` makes every sound and the banks.
- `tools/atmosphere/bake_sky.py`, `bake_noise.py`, `bake_moon.py`, `bake_effects.py`,
  `build_props.py` make textures and models. Run with `/opt/art/bin/python`.
