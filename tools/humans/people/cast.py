"""Who lives in the valley: every head (outfits.py holds the clothes). Nobody here is a real person; everybody is an adult
between 20 and 75."""
from . import hats
from .outfits import BODIES  # noqa: F401  (cast.BODIES is what the other steps read)

CAUCASIAN, ASIAN, AFRICAN = {"caucasian": 1.0}, {"asian": 1.0}, {"african": 1.0}
SOUTH_ASIAN = {"caucasian": 0.55, "asian": 0.2, "african": 0.25}
MIXED = {"caucasian": 0.45, "african": 0.55}


def _macro(sex, age, race, weight=0.5, muscle=0.5):
    return dict(sex=sex, age=float(age), race=race, weight=weight, muscle=muscle, height=0.5)


# hair: item, None for a shaved head. beard, moustache: 0..1. sit: which outfits the head goes with ("m", "w").
HEADS = [
    dict(name="tom", sit="m", macro=_macro(1, 44, CAUCASIAN, 0.55, 0.55), skin="middleage_caucasian_male", hair="hair_short02", beard=0.4,
         eyes="bluegreen", brow="eyebrow006",
         details={"nose/nose-hump": 0.4, "chin/chin-width": 0.4, "head/head-square": 0.3, "mouth/mouth-scale-vert": -0.3}),
    dict(name="callum", sit="m", macro=_macro(1, 27, CAUCASIAN, 0.42, 0.55), skin="young_caucasian_male2", hair="hair_short04", beard=0.25,
         eyes="blue", brow="eyebrow001",
         details={"nose/nose-point": 0.4, "chin/chin-prominent": 0.4, "head/head-oval": 0.5, "eyes/eye-scale": 0.25, "cheek/cheek-volume": -0.4}),
    dict(name="desmond", sit="m", macro=_macro(1, 53, AFRICAN, 0.6, 0.6), skin="middleage_african_male", hair=None, scalp=True, beard=0.7,
         eyes="darkbrown", brow="eyebrow008",
         details={"head/head-round": 0.4, "chin/chin-width": 0.3, "nose/nose-scale-horiz": -0.2}),
    dict(name="wei", sit="m", macro=_macro(1, 34, ASIAN, 0.5, 0.5), skin="young_asian_male", hair="hair_short01", beard=0.0,
         eyes="blackbrown", brow="eyebrow004",
         details={"head/head-rectangular": 0.4, "cheek/cheek-bones": 0.4, "mouth/mouth-scale-horiz": 0.2}),
    dict(name="ravi", sit="m", macro=_macro(1, 39, SOUTH_ASIAN, 0.55, 0.5), skin="middleage_asian_male", hair="hair_short03", beard=0.85,
         eyes="darkbrown", brow="eyebrow002", brow_strength=1.0,
         details={"nose/nose-hump": 0.5, "nose/nose-scale-depth": 0.4, "eyes/eye-bag": 0.3}),
    dict(name="arthur", sit="m", macro=_macro(1, 74, CAUCASIAN, 0.45, 0.4), skin="old_caucasian_male", hair="hair_short01", beard=0.2, moustache=0.9,
         eyes="lightblue", brow="eyebrow009",
         details={"ears/ear-scale": 0.5, "nose/nose-scale-vert": 0.4, "chin/chin-jaw-drop": 0.2, "head/head-fat": -0.3}),
    dict(name="helen", sit="w", macro=_macro(0, 43, CAUCASIAN, 0.5, 0.45), skin="middleage_caucasian_female", hair="hair_toigo_inverted_bob",
         eyes="green", brow="eyebrow010",
         details={"cheek/cheek-bones": 0.4, "mouth/mouth-scale-horiz": 0.3, "chin/chin-height": 0.2}),
    dict(name="margaret", sit="w", macro=_macro(0, 72, CAUCASIAN, 0.6, 0.4), skin="old_caucasian_female", hair="hair_toigo_inverted_bob",
         eyes="grey", brow="eyebrow011",
         details={"head/head-round": 0.4, "nose/nose-volume": 0.3, "neck/neck-double": 0.4}),
    dict(name="aisha", sit="w", macro=_macro(0, 35, AFRICAN, 0.5, 0.5), skin="young_african_female", hair=None, scalp=True, hat=hats.curls(0.030),
         eyes="darkbrown", brow="eyebrow012",
         details={"head/head-oval": 0.5, "cheek/cheek-bones": 0.3, "mouth/mouth-scale-vert": 0.2}),
    dict(name="mei", sit="w", macro=_macro(0, 30, ASIAN, 0.42, 0.45), skin="young_asian_female", hair="hair_ponytail01",
         eyes="blackbrown", brow="eyebrow003",
         details={"head/head-invertedtriangular": 0.4, "chin/chin-width": -0.3}),
    dict(name="priya", sit="w", macro=_macro(0, 29, SOUTH_ASIAN, 0.5, 0.45), skin="middleage_asian_female", hair="hair_long01",
         eyes="darkbrown", brow="eyebrow007",
         details={"nose/nose-hump": 0.3, "eyes/eye-scale": 0.3, "head/head-diamond": 0.3}),
    dict(name="ellie", sit="w", macro=_macro(0, 25, CAUCASIAN, 0.45, 0.45), skin="young_caucasian_female", hair="hair_bob02",
         eyes="lightblue", brow="eyebrow005",
         details={"nose/nose-point": 0.5, "nose/nose-scale-vert": -0.3, "head/head-round": 0.3}),
    dict(name="george", sit="m", macro=_macro(1, 66, CAUCASIAN, 0.62, 0.45), skin="old_caucasian_male", hair="hair_short02", beard=0.35, moustache=0.5,
         eyes="grey", brow="eyebrow006", hat=hats.flat_cap, colors=dict(hat=["#5a4c38", "#3c4238", "#4a4a4c", "#6a5434"]),
         details={"nose/nose-volume": 0.4, "head/head-fat": 0.3, "ears/ear-scale": 0.3, "chin/chin-width": 0.3}),
    dict(name="liam", sit="m", macro=_macro(1, 24, CAUCASIAN, 0.45, 0.5), skin="young_caucasian_male", hair="hair_short03", beard=0.15,
         eyes="green", brow="eyebrow002", hat=hats.woolly(), colors=dict(hat=["#8a3a2a", "#2c3a4c", "#c08a2c", "#3a5040"], hair=["#5a3a22", "#7a5434", "#2c2018"]),
         details={"nose/nose-scale-vert": 0.3, "head/head-rectangular": 0.4, "cheek/cheek-bones": 0.3}),
    dict(name="piotr", sit="m", macro=_macro(1, 47, CAUCASIAN, 0.65, 0.6), skin="middleage_caucasian_male", hair="hair_short04", beard=0.5, moustache=0.8,
         eyes="blue", brow="eyebrow009", hat=hats.hard_hat, work="works", colors=dict(hat=["#e8e4d8", "#e6b422", "#e6b422", "#d8622a"]),
         details={"head/head-square": 0.5, "nose/nose-scale-horiz": 0.3, "chin/chin-jaw-drop": 0.2}),
    dict(name="kwame", sit="m", macro=_macro(1, 31, AFRICAN, 0.48, 0.6), skin="young_african_male", hair="hair_afro01", beard=0.3,
         eyes="darkbrown", brow="eyebrow001", hat=hats.woolly(), colors=dict(hat=["#3c4a5c", "#6a2f2a", "#54583c"]),
         details={"head/head-oval": 0.4, "chin/chin-prominent": 0.3, "nose/nose-scale-horiz": 0.2}),
    dict(name="omar", sit="m", macro=_macro(1, 52, SOUTH_ASIAN, 0.6, 0.5), skin="middleage_asian_male", hair="hair_short02", beard=0.8, moustache=0.8,
         eyes="brown", brow="eyebrow008", hat=hats.hard_hat, work="works", colors=dict(hat=["#e8e4d8", "#3a6aa8", "#e6b422"]),
         details={"nose/nose-hump": 0.4, "head/head-round": 0.3, "eyes/eye-bag": 0.4}),
    dict(name="joan", sit="w", macro=_macro(0, 68, CAUCASIAN, 0.58, 0.4), skin="old_caucasian_female", hair="hair_toigo_inverted_bob",
         eyes="lightblue", brow="eyebrow012", hat=hats.woolly(), colors=dict(hat=["#7a3a4c", "#5a6a7c", "#b8a888", "#3f5a4c"]),
         details={"nose/nose-point": 0.3, "head/head-oval": 0.4, "cheek/cheek-volume": 0.3}),
    dict(name="sandra", sit="w", macro=_macro(0, 51, CAUCASIAN, 0.55, 0.5), skin="middleage_caucasian_female", hair="hair_ponytail01",
         eyes="brown", brow="eyebrow004", hat=hats.hard_hat, work="works", colors=dict(hat=["#e8e4d8", "#e6b422", "#d8622a"]),
         details={"chin/chin-width": 0.3, "mouth/mouth-scale-horiz": 0.2, "head/head-rectangular": 0.3}),
    dict(name="ruth", sit="w", macro=_macro(0, 45, MIXED, 0.55, 0.45), skin="middleage_african_female", hair="hair_braid01",
         eyes="darkbrown", brow="eyebrow006",
         details={"head/head-round": 0.4, "nose/nose-volume": 0.2, "mouth/mouth-scale-vert": 0.3}),
]
