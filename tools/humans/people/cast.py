"""Who lives in the valley: every head and every outfit. Nobody here is a real person."""
from .atlas import Part
from .bodies import LEGS, PLAIN, SHOES, TOP, UNDER, dyed, washed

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
    dict(name="ravi", sit="m", macro=_macro(1, 39, SOUTH_ASIAN, 0.55, 0.5), skin="middleage_asian_male", hair="hair_short03", beard=0.95,
         eyes="darkbrown", brow="eyebrow002", brow_strength=1.0,
         details={"nose/nose-hump": 0.5, "nose/nose-scale-depth": 0.4, "eyes/eye-bag": 0.3}),
    dict(name="arthur", sit="m", macro=_macro(1, 82, CAUCASIAN, 0.45, 0.4), skin="old_caucasian_male", hair="hair_short01", beard=0.2, moustache=0.9,
         eyes="lightblue", brow="eyebrow009",
         details={"ears/ear-scale": 0.5, "nose/nose-scale-vert": 0.4, "chin/chin-jaw-drop": 0.2, "head/head-fat": -0.3}),
    dict(name="helen", sit="w", macro=_macro(0, 43, CAUCASIAN, 0.5, 0.45), skin="middleage_caucasian_female", hair="hair_bob01",
         eyes="green", brow="eyebrow010",
         details={"cheek/cheek-bones": 0.4, "mouth/mouth-scale-horiz": 0.3, "chin/chin-height": 0.2}),
    dict(name="margaret", sit="w", macro=_macro(0, 80, CAUCASIAN, 0.6, 0.4), skin="old_caucasian_female", hair="hair_toigo_inverted_bob",
         eyes="grey", brow="eyebrow011",
         details={"head/head-round": 0.4, "nose/nose-volume": 0.3, "neck/neck-double": 0.4}),
    dict(name="aisha", sit="w", macro=_macro(0, 35, AFRICAN, 0.5, 0.5), skin="young_african_female", hair="hair_afro01",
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
]


def _jacket(w):
    top, front, legs = w.get("field_jacket"), w.get("shirt_front"), w.get("jeans")
    return [Part(top, TOP, rough=0.75, paint=dyed(), triangles=(720, 250)), Part(front, UNDER, rough=0.85, paint=dyed(0.6), triangles=(190, 60)),
            Part(legs, LEGS, rough=0.9, density=0.8, paint=washed(), triangles=(420, 150)),
            Part(w.shoes("shoes04"), SHOES, rough=0.5, density=0.8, paint=dyed(), triangles=(260, 100))]


def _shirt(w):
    top, legs = w.get("shirt"), w.get("jeans")
    return [Part(top, TOP, rough=0.85, paint=dyed(0.8), triangles=(740, 260)), Part(legs, LEGS, rough=0.9, density=0.8, paint=washed(), triangles=(470, 170)),
            Part(w.shoes("shoes01"), SHOES, rough=0.6, density=0.8, paint=dyed(), triangles=(260, 100))]


def _suit(w):
    return [Part(w.get("db_jacket"), TOP, rough=0.75, paint=dyed(), triangles=(720, 250)), Part(w.get("db_shirt"), UNDER, rough=0.8, paint=dyed(), triangles=(200, 60)),
            Part(w.get("db_tie"), PLAIN, rough=0.6, triangles=(70, 20)),
            Part(w.get("db_trousers"), LEGS, rough=0.8, density=0.8, paint=dyed(), triangles=(400, 150)),
            Part(w.shoes("shoes04"), SHOES, rough=0.4, density=0.8, paint=dyed(), triangles=(260, 100))]


def _ladies(w):
    return [Part(w.get("ladies_jacket"), TOP, rough=0.75, paint=dyed(), triangles=(720, 250)), Part(w.get("ladies_shirt"), UNDER, rough=0.8, paint=dyed(), triangles=(200, 60)),
            Part(w.get("ladies_trousers"), LEGS, rough=0.8, density=0.8, paint=dyed(), triangles=(400, 150)),
            Part(w.shoes("shoes03"), SHOES, rough=0.5, density=0.8, paint=dyed(), triangles=(260, 100))]


def _blouse(w):
    return [Part(w.get("blouse"), TOP, rough=0.85, paint=dyed(0.6), triangles=(740, 260)), Part(w.get("slacks"), LEGS, rough=0.9, density=0.8, paint=washed(), triangles=(470, 170)),
            Part(w.shoes("shoes02"), SHOES, rough=0.5, density=0.8, paint=dyed(), triangles=(260, 100))]


def _jumper(w):
    return [Part(w.get("jumper"), TOP, rough=0.95, paint=dyed(0.5), triangles=(740, 260)), Part(w.get("jeans"), LEGS, rough=0.9, density=0.8, paint=washed(), triangles=(470, 170)),
            Part(w.shoes("shoes05"), SHOES, rough=0.6, density=0.8, paint=dyed(), triangles=(260, 100))]


# sit: "m", "w" or both. skin: whose hands (their colour comes from the person).
BODIES = [
    dict(name="field_jacket", sit="mw", macro=_macro(1, 42, CAUCASIAN, 0.55, 0.55), skin="middleage_caucasian_male", make=_jacket),
    dict(name="shirt", sit="m", macro=_macro(1, 34, CAUCASIAN, 0.45, 0.55), skin="young_caucasian_male", make=_shirt),
    dict(name="suit", sit="m", macro=_macro(1, 50, CAUCASIAN, 0.55, 0.5), skin="middleage_caucasian_male", make=_suit),
    dict(name="jumper", sit="m", macro=_macro(1, 60, CAUCASIAN, 0.62, 0.45), skin="middleage_caucasian_male", make=_jumper),
    dict(name="ladies_suit", sit="w", macro=_macro(0, 42, CAUCASIAN, 0.5, 0.45), skin="middleage_caucasian_female", make=_ladies),
    dict(name="blouse", sit="w", macro=_macro(0, 32, CAUCASIAN, 0.45, 0.45), skin="young_caucasian_female", make=_blouse),
]
