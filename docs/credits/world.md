# Sources and licences: the valley

The Corrow Valley, its towns, names, buildings, vehicles, plants and textures were designed for
Hollow Ground and made by our own scripts in `tools/world/`. No model, photograph, scan, height
map, map data or sound from anyone else is in it. No place in it is real, and no company, sign or
brand on it exists. The model files in the director's uploads were not opened.

The only outside material are typefaces. They were used to draw the lettering into pictures; no
font file ships with the valley.

| Typeface | Copyright | Licence | Where it appears |
|---|---|---|---|
| Alfa Slab One | 2016 The Alfa Slab One Project Authors, http://www.jmsole.cl | SIL Open Font License 1.1 | shop signs, `textures/world/signs.webp` |
| Bebas Neue | 2019 The Bebas Neue Project Authors, https://github.com/dharmatype/Bebas-Neue | SIL Open Font License 1.1 | works and road signs, `signs.webp` |
| Cinzel | 2020 The Cinzel Project Authors, https://github.com/NDISCOVER/Cinzel | SIL Open Font License 1.1 | public buildings, `signs.webp` |
| Libre Baskerville | 2012 The Libre Baskerville Project Authors, https://github.com/impallari/Libre-Baskerville | SIL Open Font License 1.1 | shop signs, `signs.webp`; names on the map, `valley_map.webp` |
| Lobster Two | 2011 Pablo Impallari, www.impallari.com | SIL Open Font License 1.1 | shop signs, `signs.webp` |
| Oswald | 2016 The Oswald Project Authors, https://github.com/googlefonts/OswaldFont | SIL Open Font License 1.1 | street names and road signs, `signs.webp` |
| Playfair Display | 2017 The Playfair Display Project Authors, https://github.com/clauseggers/Playfair-Display | SIL Open Font License 1.1 | inn and shop signs, `signs.webp` |

The files came from the npm packages `@fontsource/<name>` 5.3.1.

| What | Made by |
|---|---|
| Shape of the land, rivers, erosion | `s1_terrain.py`, `s2_water.py`, `erosion.py`, from curves drawn in `design.py` |
| Roads, railway, land use, towns, farms, fields | `s3_roads.py` to `s6_maps.py`, `s5_greens.py`, `s5_country.py`, from the plans in `design_roads.py` and `design_places.py` |
| Buildings, street furniture, vehicles, bridges, the fair | `kit/*.py`, modelled part by part in code, shaded by our own ray caster |
| Trees, hedges, shrubs, crops, grass, stones | `veg/*.py`; leaves modelled and rendered to `foliage_*` and `tree_far_*` |
| Ground: grass, litter, soil, gravel, rock | `tex/ground.py`: blades, leaves, twigs and stones modelled and scattered on a wrapping tile |
| Walls, roofs, wood, metal, cloth | `tex/structure.py`, `tex/raster.py` |
| Bark | `veg/bark.py` |
| Noise that breaks up repetition, small waves | `tex/noise.py` |
| Map of the valley | `s11_map.py`, drawn from the data of the game |

- **Tools.** Blender as the Python module `bpy` (GPL; only its output is used), numpy, scipy,
  numba and Pillow. None of them ships with the game.
