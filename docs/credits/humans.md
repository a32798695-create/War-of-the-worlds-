# Sources and licences: people

The people of Hollow Ground are built by the scripts in `tools/humans/`. Nobody
is modelled on a real person; all are adults between 20 and 75. The raw sources
are not in this repository, only what the scripts made from them.

## What comes from others

| What | Source | Licence | Where it is used |
|---|---|---|---|
| Faces, necks and hands (base mesh, shape targets, skins, eyes, eyebrows, eyelashes), the cuts of the garments, shoes and hair listed below | MakeHuman, http://www.makehumancommunity.org. Released in September 2020 by Data Collection AB, Joel Palmius and Jonas Hauquier | CC0 1.0 Universal | `models/humans/people.res`, `textures/humans/*.webp` |
| Double-breasted suits (man, woman), inverted bob | MakeHuman community asset packs suits01 and hair01, http://static.makehumancommunity.org/assets/assetpacks.html; the pieces used carry the name of Margaret Toigo | CC0 1.0 Universal | the same |
| Bone weights of the `game_engine` rig, vertex groups of the base mesh | MPFB (MakeHuman Plugin for Blender), its data files | CC0 1.0 Universal | weights in `models/humans/people.res` |
| Motion capture, retargeted to our own skeleton | CMU Graphics Lab Motion Capture Database, http://mocap.cs.cmu.edu, read from a file with 836 of its clips on a 31-body figure | Free to use, also in products that are sold; the data itself may not be resold, not even converted | `animations/humans/people.res`, the motion table in `people.res` |

The acknowledgement CMU asks for, which also belongs in the game's credits screen:

> The data used in this project was obtained from mocap.cs.cmu.edu. The database
> was created with funding from NSF EIA-0196217.

CC0 asks for no attribution; the names above are given out of courtesy.

### MakeHuman items used

- Garments: `male_casualsuit01`, `02`, `03`, `05`, `female_elegantsuit01` (top),
  `female_casualsuit01` (trousers), `toigo_male_double-breasted_suit`,
  `toigo_female_double-breasted_suit`.
- Shoes `shoes01` to `shoes06`. Hair `short01` to `short04`, `bob02`, `afro01`,
  `ponytail01`, `long01`, `braid01`, `toigo_inverted_bob`.
- Eyebrows `001` to `012`, eyelashes `01`, eyes `high-poly` with their colours.
- Skins `middleage_african_female`, `middleage_african_male`,
  `middleage_asian_female`, `middleage_asian_male`,
  `middleage_caucasian_female`, `middleage_caucasian_male`,
  `old_caucasian_female`, `old_caucasian_male`, `young_african_female`,
  `young_african_male`, `young_asian_female`, `young_asian_male`,
  `young_caucasian_female`, `young_caucasian_male`, `young_caucasian_male2`.
- From the skin pictures only face, ears, neck and hands are read; everything
  else is replaced by one flat colour in the same step.

### CMU clips used

007_01 walk, 035_02 stroll, 037_01 old walk, 008_09 brisk walk, 016_35 jog, 009_01
and 016_45 run, 040_10 and 040_11 idle, 041_10 and 041_11 listening and standing,
077_02 looking about, 026_07, 029_04 and 032_08 talking.

## What is our own

- **Clothes.** The hi-vis vest, long coats, wax coat, raincoat with hood, scarf,
  apron, long skirt, boots, quilted jacket and T-shirts are cut and sewn by
  `tools/humans/people/tailor.py` and `undershirt.py`. All patterns (plaid, tweed,
  knit, cord, quilt, stripes, fleece, wax, wool) are computed; of the source
  pictures only the light and shade of the folds is left, no print, logo or name.
- **Hats and curls.** Woolly hat, flat cap, hard hat and short curly hair by
  `tools/humans/people/hats.py`.
- **Gestures.** Pointing, waving, shielding the eyes, cowering, flinching,
  sitting, crossed arms, hands in pockets, looking up, working with the hands,
  tripping and helping somebody up are posed by `tools/humans/people/gestures.py` on top of the idle clips above.
- **Colours of clothes, skin and hair**, the far figures and their motion table.
- **Tools.** Blender as the Python module `bpy` (GPL; only its output is used),
  numpy, scipy, h5py and Pillow. None of them ships with the game.
