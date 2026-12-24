"""The clothes of the valley on an October afternoon. Every outfit covers its wearer from collar to boots; its
colours are drawn anew for every person from the lists given here."""
from . import tailor
from .atlas import Part
from .bodies import LEGS, SHOES, TOP, UNDER, dyed, washed
from .tailor import ACCENT, cloth

CAUCASIAN = {"caucasian": 1.0}


def _macro(sex, age, weight=0.5, muscle=0.5):
    return dict(sex=sex, age=float(age), race=CAUCASIAN, weight=weight, muscle=muscle, height=0.5)


MAN, LADY = "middleage_caucasian_male", "middleage_caucasian_female"
AUTUMN = ["#4b5238", "#5c4a33", "#32405a", "#7a3a2c", "#8a6236", "#3f5a55", "#6b5a44", "#54383f"]
DARK = ["#2b2f38", "#33302c", "#3a4048", "#2f3a35", "#3b2e2a"]
CORDS = ["#6a5236", "#4a4236", "#7a6a4c", "#3d4a3a", "#5a3a2c", "#43474f"]
JEANS = ["#3a5078", "#2c3a56", "#50688c", "#3a3f4a", "#262a33"]
LEATHER = ["#4a3020", "#2a1f1a", "#5c4028", "#1e1b1a"]
WELLIES = ["#2f3f2c", "#23282c", "#3a4a34", "#1f2a3c"]
WORK = ["#2c3442", "#3a3d40", "#33404a", "#454038"]


def _legs(piece, kind=None, triangles=(420, 150)):
    paint = washed() if kind is None else (dyed(0.8) if kind == "plain" else cloth(piece, kind, 0.6))
    return Part(piece, LEGS, rough=0.9, density=0.8, paint=paint, triangles=triangles)


def _below(piece, top):
    """What a short top hangs over lies a little flatter under it."""
    return tailor.tucked_under(piece, top, 0.008, 2)


def _shoes(w, name, rough=0.55):
    return Part(w.shoes(name), SHOES, rough=rough, density=0.75, paint=dyed(), triangles=(250, 96))


def _field_jacket(w):
    return [Part(w.get("field_jacket"), TOP, rough=0.75, paint=dyed(), triangles=(720, 250)), Part(w.get("shirt_front"), UNDER, rough=0.85, paint=dyed(0.6), triangles=(170, 56)),
            _legs(w.get("jeans")), _shoes(w, "shoes04", 0.5)]


def _denim_jacket(w):
    top = w.get("field_jacket")
    return [Part(top, TOP, rough=0.9, paint=cloth(top, "tweed", 1.1), triangles=(720, 250)), Part(w.get("shirt_front"), UNDER, rough=0.85, paint=dyed(0.6), triangles=(170, 56)),
            _legs(w.get("slacks"), "cord"), _shoes(w, "shoes01")]


def _plaid_shirt(w):
    top = w.get("shirt")
    return [Part(top, TOP, UNDER, 0.88, paint=cloth(top, "plaid", 0.35), triangles=(740, 260)), _legs(_below(w.get("jeans"), top), None, (460, 170)), _shoes(w, "shoes01", 0.6)]


def _suit(w):
    # The cuffs of the shirt show under both suits.
    legs = w.get("db_trousers")
    top = tailor.follow(w.get("db_jacket", 0.238), legs)
    legs = tailor.tucked_under(legs, top)
    return [Part(top, TOP, rough=0.75, paint=dyed(), triangles=(720, 250)), Part(w.get("db_shirt"), UNDER, rough=0.8, paint=dyed(0.6), triangles=(190, 56)),
            Part(w.get("db_tie"), ACCENT, rough=0.6, paint=dyed(0.8), triangles=(70, 20)), _legs(legs, "plain"), _shoes(w, "shoes04", 0.4)]


def _ladies_suit(w):
    legs = w.get("ladies_trousers")
    top = tailor.follow(w.get("ladies_jacket", 0.238), legs)
    legs = tailor.tucked_under(legs, top)
    return [Part(top, TOP, rough=0.75, paint=dyed(), triangles=(720, 250)), Part(w.get("ladies_shirt"), UNDER, rough=0.8, paint=dyed(0.6), triangles=(190, 56)),
            _legs(legs, "plain"), _shoes(w, "shoes03", 0.5)]


def _jumper(w):
    top = w.get("jumper")
    top.picture = None
    return [Part(top, TOP, rough=0.96, paint=cloth(top, "knit"), triangles=(740, 260)), _legs(_below(w.get("jeans"), top), "cord", (460, 170)), _shoes(w, "shoes05", 0.6)]


def _fleece(w):
    top = w.get("jumper")
    top.picture = None
    return [Part(top, TOP, rough=1.0, paint=cloth(top, "fleece"), triangles=(740, 260)), _legs(_below(w.get("slacks"), top), "plain", (460, 170)), _shoes(w, "shoes06", 0.7)]


def _blouse(w):
    top, legs = tailor.hung(w.get("blouse"), w.get("slacks"))
    return [Part(top, TOP, UNDER, 0.85, paint=cloth(top, "stripes", 0.35), triangles=(740, 260)), _legs(_below(legs, top), None, (460, 170)), _shoes(w, "shoes02", 0.5)]


def _wax_jacket(w):
    legs = w.get("jeans")
    top = tailor.lengthened(w.get("field_jacket"), 0.74, 0.01, 3, 0.97, (legs,))
    return [Part(top, TOP, rough=0.5, paint=cloth(top, "wax", 0.9), triangles=(800, 280)), Part(w.get("shirt_front"), UNDER, rough=0.9, paint=dyed(0.6), triangles=(170, 56)),
            _legs(legs, "cord"), Part(tailor.boots(legs), SHOES, rough=0.35, density=0.5, paint=tailor.rubber, triangles=(120, 48)), _shoes(w, "shoes04", 0.35)]


def _vest(piece):
    part = Part(piece, ACCENT, UNDER, 0.8, 0.8, paint=tailor.hi_vis, triangles=(300, 110))
    part.outermost = True
    return part


def _hi_vis(w):
    top, front = w.get("field_jacket"), w.get("shirt_front")
    vest = tailor.vest(w.get("shirt"), w.rig, 0.013, 0.90, 0.080, top, 0.05)
    top = tailor.tucked_under(top, vest, 0.014, 2, 1.36)
    return [_vest(vest), Part(top, TOP, rough=0.85, paint=dyed(0.8), triangles=(700, 230)), Part(front, UNDER, rough=0.85, paint=dyed(0.6), triangles=(150, 50)),
            _legs(w.get("jeans"), "plain"), _shoes(w, "shoes06", 0.7)]


def _hi_vis_lady(w):
    top, legs = tailor.hung(w.get("blouse"), w.get("slacks"), 0.89)
    vest = tailor.vest(top, w.rig, 0.02, 0.92)
    legs, top = _below(legs, top), tailor.tucked_under(top, vest, 0.008, 2)
    return [_vest(vest), Part(top, TOP, rough=0.95, paint=cloth(top, "fleece", 0.4), triangles=(700, 240)), _legs(legs, "plain", (460, 170)), _shoes(w, "shoes06", 0.7)]


def _boiler_suit(w):
    whole = w.get("work_shirt")
    return [Part(whole, TOP, rough=0.9, paint=cloth(whole, "wool", 0.55), triangles=(1080, 390)), _shoes(w, "shoes06", 0.7)]


def _long_coat(w):
    top = tailor.lengthened(tailor.evened(w.get("db_jacket", 0.258)), 0.54, 0.035, 5, 1.0, (w.get("db_trousers"),))
    wrap, end = tailor.scarf(top)
    return [Part(wrap, ACCENT, UNDER, 0.95, 0.8, paint=tailor.fringe, triangles=(190, 70)), Part(end, ACCENT, UNDER, 0.95, 0.8, paint=tailor.fringe, triangles=(36, 14)),
            Part(top, TOP, rough=0.95, paint=cloth(top, "wool", 0.8), triangles=(820, 290)),
            _legs(w.get("db_trousers"), "plain", (330, 120)), _shoes(w, "shoes04", 0.45)]


def _long_coat_lady(w):
    top = tailor.lengthened(tailor.evened(w.get("ladies_jacket", 0.258)), 0.48, 0.05, 5, 1.02, (w.get("ladies_trousers"),))
    wrap, end = tailor.scarf(top, 0.28)
    return [Part(wrap, ACCENT, UNDER, 0.95, 0.8, paint=tailor.fringe, triangles=(190, 70)), Part(end, ACCENT, UNDER, 0.95, 0.8, paint=tailor.fringe, triangles=(36, 14)),
            Part(top, TOP, rough=0.95, paint=cloth(top, "wool", 0.8), triangles=(820, 290)),
            _legs(w.get("ladies_trousers"), "plain", (330, 120)), _shoes(w, "shoes03", 0.45)]


def _quilted(w):
    top, legs = tailor.hung(w.get("blouse"), w.get("slacks"), 0.88)
    top = tailor.puffed(top, 0.014)
    top.picture = top.normal = None
    return [Part(top, TOP, rough=0.55, paint=cloth(top, "quilt"), triangles=(780, 270)), _legs(legs, None, (430, 160)), _shoes(w, "shoes06", 0.6)]


def _skirt(w):
    under = w.get("slacks")
    top, skirt = tailor.hung(w.get("blouse"), tailor.long_skirt(under))
    skirt = _below(skirt, top)
    top.picture = None
    return [Part(top, TOP, rough=0.96, paint=cloth(top, "knit"), triangles=(700, 250)), Part(skirt, LEGS, rough=0.92, density=0.8, paint=cloth(skirt, "tweed"), triangles=(520, 190)),
            Part(tailor.boots(under, 0.47), SHOES, rough=0.5, density=0.5, paint=cloth(skirt, "plain"), triangles=(120, 48)), _shoes(w, "shoes04", 0.45)]


def _raincoat(w):
    legs = w.get("jeans")
    top = tailor.lengthened(w.get("field_jacket"), 0.64, 0.03, 4, 0.98, (legs,))
    return [Part(tailor.hood(), TOP, rough=0.4, density=0.8, paint=cloth(top, "plain", 0.0), triangles=(170, 64)),
            Part(top, TOP, rough=0.4, paint=cloth(top, "plain", 0.75), triangles=(800, 280)), Part(w.get("shirt_front"), UNDER, rough=0.9, paint=dyed(0.6), triangles=(150, 50)),
            _legs(legs, None, (330, 120)), Part(tailor.boots(legs, 0.36), SHOES, rough=0.3, density=0.5, paint=tailor.rubber, triangles=(120, 48)), _shoes(w, "shoes04", 0.3)]


def _apron(w):
    top, legs = w.get("shirt"), w.get("jeans")
    front = tailor.apron(top, legs)
    top, legs = tailor.pressed(top, front, 0.008), tailor.pressed(legs, front)
    return [Part(front, ACCENT, rough=0.9, paint=cloth(top, "plain", 0.0), triangles=(260, 80)), Part(top, TOP, UNDER, 0.88, paint=cloth(top, "stripes", 0.35), triangles=(720, 250)),
            _legs(legs, "plain", (400, 150)), _shoes(w, "shoes01", 0.6)]


# sit: who can wear it. work: where it belongs. share: how common it is.
BODIES = [
    dict(name="field_jacket", sit="mw", macro=_macro(1, 42, 0.55, 0.55), skin=MAN, make=_field_jacket, share=1.1, colors=dict(top=AUTUMN, legs=JEANS, shoes=LEATHER)),
    dict(name="plaid_shirt", sit="m", macro=_macro(1, 34, 0.45, 0.55), skin=MAN, make=_plaid_shirt, share=0.9,
         colors=dict(top=["#7a2f28", "#3a4a34", "#38445c", "#8a5a2c"], under=["#22252b", "#2c2a26", "#c2b493", "#30363f"], legs=JEANS, shoes=LEATHER)),
    dict(name="suit", sit="m", shirt=0, macro=_macro(1, 50, 0.55, 0.5), skin=MAN, make=_suit, share=0.45,
         colors=dict(top=["#2d3340", "#4a4038", "#3a3d42", "#33402f"], under=["#d8d4ca", "#b9c4d2"], legs=["#2d3340", "#33312e", "#3a3d42"], shoes=["#1e1b1a", "#3a2418"], accent=["#6a2430", "#28405c", "#4c5a34", "#7a5a24"])),
    dict(name="jumper", sit="m", macro=_macro(1, 60, 0.62, 0.45), skin=MAN, make=_jumper, share=1.0,
         colors=dict(top=["#7a3b2a", "#40543c", "#33455e", "#9a7a44", "#5a5650", "#b5a585"], legs=CORDS, shoes=LEATHER)),
    dict(name="ladies_suit", sit="w", macro=_macro(0, 42, 0.5, 0.45), skin=LADY, make=_ladies_suit, share=0.5,
         colors=dict(top=["#38424f", "#5a4636", "#4b2f38", "#44504a"], under=["#d6cfc2", "#a8b4bd"], legs=DARK, shoes=["#1e1b1a", "#3a2418"])),
    dict(name="blouse", sit="w", macro=_macro(0, 32, 0.45, 0.45), skin=LADY, make=_blouse, share=0.8,
         colors=dict(top=["#8c3f38", "#3f5a6a", "#c0a06a", "#5a6a4a", "#a8a49a"], under=["#d8d0c0", "#2c3440", "#c8c0b0"], legs=JEANS, shoes=LEATHER)),
    dict(name="wax_jacket", sit="mw", macro=_macro(1, 55, 0.6, 0.5), skin=MAN, make=_wax_jacket, share=1.0, work="",
         colors=dict(top=["#333a26", "#2a3036", "#443a28", "#3a4430"], under=["#8a7a5a", "#6a3a30", "#9aa0a4"], legs=CORDS, shoes=WELLIES)),
    dict(name="hi_vis", sit="mw", macro=_macro(1, 38, 0.55, 0.6), skin=MAN, make=_hi_vis, share=1.0, work="works",
         colors=dict(top=WORK, under=["#c9cdcf", "#b4babd"], legs=WORK, shoes=["#5a4028", "#2a2624"], accent=["#d8e03a", "#f07a1c"])),
    dict(name="boiler_suit", sit="m", macro=_macro(1, 45, 0.6, 0.55), skin=MAN, make=_boiler_suit, share=0.7, work="works",
         colors=dict(top=["#2c4468", "#3a4a3c", "#7a4a22", "#474c52"], shoes=["#2a2624", "#4a3626"])),
    dict(name="long_coat", sit="m", macro=_macro(1, 58, 0.55, 0.45), skin=MAN, make=_long_coat, share=0.6,
         colors=dict(top=["#3a3834", "#2c3240", "#6a5840", "#4a4a4c"], under=["#c2b8a4", "#3a3f46"], legs=DARK, shoes=["#1e1b1a", "#3a2418"], accent=["#8a2f2a", "#3f5a44", "#a8803a", "#51617a"])),
    dict(name="long_coat_lady", sit="w", macro=_macro(0, 48, 0.5, 0.45), skin=LADY, make=_long_coat_lady, share=0.9,
         colors=dict(top=["#7a2f34", "#a88a5e", "#3a4258", "#4c5442", "#5a5358"], under=["#d8cfbc", "#33383f", "#b8a07a"], legs=DARK, shoes=["#1e1b1a", "#4a2c1c"], accent=["#c2a878", "#5a6a7c", "#8a3a34", "#40584a"])),
    dict(name="quilted", sit="w", macro=_macro(0, 36, 0.5, 0.45), skin=LADY, make=_quilted, share=1.0,
         colors=dict(top=["#34465c", "#5a2f3a", "#44543a", "#7a5a30", "#2e2f34"], legs=JEANS, shoes=LEATHER)),
    dict(name="skirt", sit="w", macro=_macro(0, 55, 0.55, 0.42), skin=LADY, make=_skirt, share=0.8,
         colors=dict(top=["#8a4a3a", "#5a6a70", "#a89470", "#4a3a4c", "#6a7a58"], legs=["#4a3a34", "#36424a", "#5a3038", "#4a5040", "#6a5a48"], shoes=LEATHER)),
    dict(name="raincoat", sit="mw", macro=_macro(1, 36, 0.5, 0.5), skin=MAN, make=_raincoat, share=0.7,
         colors=dict(top=["#c79a2a", "#a8382c", "#2f6a72", "#3a5a8a", "#5a7038"], under=["#8a8e92", "#3a3f46"], legs=JEANS, shoes=WELLIES)),
    dict(name="apron", sit="mw", macro=_macro(1, 47, 0.6, 0.5), skin=MAN, make=_apron, share=0.35, work="shop",
         colors=dict(top=["#c9c4b8", "#6a7a8c", "#8a4a40"], under=["#e0dccf", "#3a4250"], legs=DARK, shoes=LEATHER, accent=["#2f4a3a", "#2c3a54", "#5a2c2c", "#3a3a3c"])),
    dict(name="denim_jacket", sit="mw", macro=_macro(1, 28, 0.45, 0.55), skin=MAN, make=_denim_jacket, share=0.8,
         colors=dict(top=["#3f5a86", "#33456a", "#5a7090", "#2c303a"], under=["#b8b2a4", "#7a302c", "#3a3f46"], legs=CORDS, shoes=LEATHER)),
    dict(name="fleece", sit="m", macro=_macro(1, 32, 0.5, 0.55), skin=MAN, make=_fleece, share=0.8,
         colors=dict(top=["#3a5a4c", "#8a4a26", "#3c4a66", "#6a2f34", "#5a5c5e"], legs=["#4a463c", "#33383f", "#5a5240"], shoes=["#4a3a2c", "#2a2624"])),
    dict(name="hi_vis_lady", sit="w", macro=_macro(0, 38, 0.55, 0.5), skin=LADY, make=_hi_vis_lady, share=0.9, work="works",
         colors=dict(top=WORK, under=["#c9cdcf", "#b4babd"], legs=WORK, shoes=["#5a4028", "#2a2624"], accent=["#d8e03a", "#f07a1c"])),
]
