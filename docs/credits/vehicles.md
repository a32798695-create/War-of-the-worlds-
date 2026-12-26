# Sources and licences: the vehicles

Everything in this area was made for Hollow Ground by our own scripts. No model, texture,
recording or measurement file from anyone else is used. The cars are of our own design: ordinary
shapes of the late nineties without a maker, a badge or a type name, and no real car was copied.

| What | Made by |
|---|---|
| Parked cars: saloon, hatchback, estate, pickup, van, utility vehicle, wreck (`models/world/kit/vehicles.res`) | `tools/world/kit/vehicles.py`, `cars.py`, `carbody.py`, `sheets.py`, `thinning.py` |
| The same cars for driving, with an inside (`models/vehicles/*.res`, `*_shape.tres`) | `tools/vehicles/build.py`, `cabin.py`, `afar.py`, `pack.gd` |
| Seats, dials, levers and trim (`textures/vehicles/cabin_tiles.png`, `cabin_controls.png`) | `tools/vehicles/textures.py` |
| Smoke, dust and spray | drawn with the pictures and the shader of the machines (`textures/tripod/machine_puffs.webp`, see `machine.md`) |
| Shine of lamps and their light on the road | drawn by `shaders/vehicles/car_glow.gdshader`, no picture |
| Sounds the cars call for | `audio/`, see the notes of the sound team |

- **Figures on the dials.** Barlow Condensed, Copyright 2017 The Barlow Project Authors, SIL Open Font
  License 1.1: the typeface of the menus (`resources/ui/fonts/LICENSE-BarlowCondensed.txt`, see
  `atmosphere.md`). Only the drawn figures are in the picture.
- **Physics.** Springs, tyres, engine and gears are written for the game (`scripts/vehicles`). The
  numbers of each kind are those of ordinary cars of its size, not of one real car.
- **Tools.** numpy, scipy and Pillow. None of them ships with the game.
