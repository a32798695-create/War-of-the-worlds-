# Sources and licences: the machines

Everything in this area was made for Hollow Ground by our own scripts. No model,
texture, recording, sample or font from anyone else is used, and no known machine from
a film, book or game served as a template. The model files in the director's uploads
were not opened.

| What | Made by |
|---|---|
| The Harrow: `models/tripod/harrow.glb` | `tools/tripod/build_harrow.py` with `harrow_spec.py`, `harrow_leg.py`, `harrow_body.py`, `harrow_bell.py`, `meshkit.py`, `atlas.py`, `raycast.py`, `glb.py` |
| Hull textures: `harrow_bake.png`, `harrow_layers_*` | `tools/tripod/make_textures.py` and the bake in `build_harrow.py` |
| Slabs, soil and crack map of the emergence: `emergence_ground.glb`, `emergence_marks.png` | `tools/tripod/make_emergence.py` |
| Smoke, dust and noise: `machine_puffs.webp`, `machine_noise.png` | `tools/tripod/make_fx_textures.py` |
| Lamp cone and stones: `beam_cone.obj`, `stone.obj` | `tools/tripod/make_fx_meshes.py` |
| Rings of the scan and the stomp | built and drawn in code: `scripts/tripod/player/machine_wave.gd`, `shaders/tripod/machine_sweep.gdshader` |
| Goals and lines of the march | written for the game: `scripts/tripod/story/machine_lines.gd` |
| Signal rockets, columns of smoke and steam | drawn with the effects above: `scripts/tripod/story/machine_beacons.gd`, `machine_columns.gd` |
| All 55 sounds in `audio/tripod/` and `audio/banks/tripod.tres` | `tools/tripod/make_sounds.py` on the synthesis toolkit `tools/audio/synth.py` |

- **Design.** A foundry bell hung in a spider's frame: three trussed legs with knees
  above the body, a toothed yoke ring, seven uneven organ pipes as a crown, amber lamps
  on gimbals, feet of three ploughshares, bone ceramic over black iron and verdigris.
- **Horn.** Seven organ pipes that enter one after another over a struck bronze bell,
  tuned in open fifths with a ninth and beating slowly. No glide, no recording, no
  imitation of a known horn.
- **Tools.** Blender as the Python module `bpy` (GPL; only its output is used), numpy,
  scipy, numba, Pillow and soundfile. None of them ships with the game.
