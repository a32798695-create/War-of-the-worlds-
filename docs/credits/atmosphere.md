# Sources and licences: atmosphere, audio, interface, player

Hollow Ground is an original work. Everything in this area was made for it, by
the scripts in `tools/atmosphere/` and `tools/audio/`, except for the items below.

| What | Source | Licence | Where it is used |
|---|---|---|---|
| Short foley recordings layered into synthesised sounds: `foley-fabric-slide`, `mechanical-switch-light`, `click-toggle-off-medium`, `foley-plastic-touch`, `props-zip`, `foley-paper-slide`, `foley-paper-touch`, `whoosh-fast-soft`, `click-latch-soft` | SFX Kit by Wyzowl 1.0.0, https://github.com/wyzowl/sfx-kit, commit 92780e7ab0cdfb557497a988089c47f46e8c7412 | CC0 1.0 | `audio/player/` and `audio/interface/`, through `tools/audio/make_foley.py` and `make_places.py` |
| Typefaces Barlow (400, 600) and Barlow Condensed (500, 600) | Copyright 2017 The Barlow Project Authors, https://github.com/jpt/barlow; files from npm `@fontsource/barlow` and `@fontsource/barlow-condensed` 5.3.1 | SIL Open Font License 1.1, `resources/ui/fonts/LICENSE-Barlow.txt` and `LICENSE-BarlowCondensed.txt` | All interface text |
| Typeface B612 Mono (400) | Copyright 2012 The B612 Project Authors, https://github.com/polarsys/b612; file from npm `@fontsource/b612-mono` 5.3.1 | SIL Open Font License 1.1, `resources/ui/fonts/LICENSE-B612Mono.txt` | Instrument readings |

- **Music.** Own composition for this game, written as note lists and rendered by
  `tools/audio/make_score.py`. No sample library, no quotation of any theme.
- **Fair organ.** The waltz of the carousel is our own tune, written and rendered pipe by pipe
  in `tools/audio/make_organ.py`.
- **Houses, cars, signals.** Everything in `audio/houses/`, `audio/cars/` and
  `audio/machine/` is computed by `make_houses.py`, `make_cars.py` and
  `make_signals.py`: struck panels, pulses through pipes, filtered noise. No
  recordings of real cars, houses or horns.
- **Steps on carpet and tiles, the flock of rooks, the three sounds of the mode page.** Computed as
  well, by `make_foley.py`, `make_nature.py` and `make_menu.py`. No recording is used for them.
- **The two living pictures of the mode page.** The game's own street, houses, car, people and machine
  on a small stage of their own (`scenes/ui/mode_stage.tscn`); its land is computed by `UiModeGround`.
- **Signs of the touch buttons.** Drawn by `tools/atmosphere/bake_signs.py`.
- **Voices.** Radio, shouts and crowds are formant synthesis of nonsense
  syllables (`tools/audio/voice.py`). No recording of a person is used, and no
  text is spoken.
- **Clouds, sky, moon, dust, leaves.** Computed by `tools/atmosphere/bake_*.py`.
  The sky tables follow published atmospheric scattering physics; no captured
  sky, photograph or third-party texture is used.
- **Lamp, field glasses, flare, supply box, tremor gauge, road barrier.** Modelled
  for this game by `tools/atmosphere/build_props.py`. The survey's mark on them,
  five strokes of a tremor, is our own.
- **Interface.** Layout, signs, key labels, map and the seismograph line are drawn
  by our own scripts. No icon set is used.
- **Field, farmhouse, trees, fence and grass behind the main menu.** Modelled by
  `tools/atmosphere/build_backdrop.py`, textures by `bake_field.py`.
