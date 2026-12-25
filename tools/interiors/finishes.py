"""What things indoors are made of: a number for every finish, and the styles houses are furnished in.

A finish is a picture (paint.ALBEDO) in three colours, a relief (paint.RELIEF), a size, roughness and so on. FIXED
ones are the same everywhere; SLOTS are filled per house from one of the STYLES, so the same rooms and the same
furniture look different next door. pack.py writes all of it into resources/interiors/finishes.res; the game
(interior_dress.gd) only picks. Colours are written as on screen (sRGB)."""
import colorsys

import paint

LAYER = {n: i for i, (n, _) in enumerate(paint.ALBEDO)}
METRES = {n: m for n, m in paint.ALBEDO}
RLAYER = {n: i for i, (n, _) in enumerate(paint.RELIEF)}
RMETRES = {n: m for n, m in paint.RELIEF}
OWN = ("boards", "parquet", "oak", "pine", "books", "paintings", "prints", "papers", "faces", "brick", "flags", "wicker", "bark", "beam", "coal")


def rgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]


def F(picture, a="ffffff", b=None, c=None, relief="smooth", rough=1.0, scale=1.0, bump=1.0, metal=0.0, glow=0.0, bright=1.0):
    """rough multiplies what the relief says. scale: size of the picture against its natural one. glow: 1 shines
    with the main lamp of its room, 2 with the small one, 3 always. A picture with colours of its own is tinted by a."""
    A = [x * bright for x in rgb(a)]
    if picture in OWN:
        cols = [[A[0], 0, 0], [0, A[1], 0], [0, 0, A[2]]]
    else:
        B, D = rgb(b) if b else A, rgb(c) if c else (rgb(b) if b else A)
        cols = [A, [x * bright for x in B], [x * bright for x in D]]
    # Relief has a size of its own; both are told the shader in pictures per metre.
    return dict(a=cols[0], b=cols[1], c=cols[2], layer=LAYER[picture], relief=RLAYER[relief], scale=1.0 / (METRES[picture] * scale), rscale=1.0 / (RMETRES[relief] * (scale if picture == relief or (picture, relief) in PAIRS else 1.0)),
                rough=rough, bump=bump, metal=metal, glow=glow)


# Pictures whose relief belongs to them line for line.
PAIRS = {("quarry", "tiles"), ("tiles", "tiles"), ("oak", "grain"), ("pine", "grain")}

# --- The same in every house -------------------------------------------------------------------------------

FIXED = dict(
    CHROME=F("plain", "c9cbce", rough=0.40, metal=1.0, bump=0.3), STEEL=F("plain", "a9abad", rough=0.75, metal=0.9, bump=0.5), BRASS=F("plain", "c9a052", rough=0.60, metal=0.95, bump=0.4),
    COPPER=F("plain", "b8714a", rough=0.6, metal=0.95, bump=0.4), IRON=F("plain", "2a2a2c", rough=1.25, metal=0.3), BLACK=F("plain", "1c1c1e", rough=0.9, bump=0.4), GREY=F("plain", "8a8b8c", rough=1.0, bump=0.4),
    WHITE=F("plain", "ecebe6", rough=0.75, bump=0.4), CREAM=F("plain", "ddd3b8", rough=0.8, bump=0.4), PORCELAIN=F("plain", "f3f2ec", rough=0.25, bump=0.5), DARKGLASS=F("plain", "0c0e11", rough=0.14, bump=0.2),
    BOTTLE=F("plain", "1f3a22", rough=0.15, bump=0.2), AMBER=F("plain", "5a2f10", rough=0.15, bump=0.2), JAR=F("plain", "aab4b0", rough=0.15, bump=0.2), PAPERW=F("plain", "e9e4d6", relief="paper", bump=0.6), CARD=F("plain", "a9825a", relief="paper"),
    SPINES=F("books", relief="books", rough=1.0), PAINTINGS=F("paintings", relief="paper", rough=0.75), PRINTS=F("prints", relief="paper", rough=0.75), PAPERS=F("papers", relief="paper", rough=0.9), FACES=F("faces", rough=0.9, bump=0.0),
    WICKER=F("wicker", relief="wicker"), DARKWICKER=F("wicker", "8a6a50", relief="wicker"), LEATHER=F("leather", "5a3a26", relief="leather"), CORK=F("plain", "b08a5a", relief="paper"), RUBBER=F("plain", "3a3a3a", rough=1.6),
    RED=F("plain", "a83228", rough=0.6, bump=0.4), BLUE=F("plain", "2f5a8c", rough=0.6, bump=0.4), GREEN=F("plain", "3f6b48", rough=0.6, bump=0.4), YELLOW=F("plain", "d9ab3c", rough=0.6, bump=0.4), ORANGE=F("plain", "d27a2c", rough=0.9),
    LEAF=F("leaf", "4f7a38", "86a35a", "3c5e2c", rough=0.9), LEAF2=F("leaf", "2f5a34", "6f9a62", "274a2a", rough=0.75), LEAF3=F("leaf", "7a8f45", "b9c47a", "a39a4a", rough=1.0), BLOOM=F("plain", "c23a4a", rough=1.5), BLOOM2=F("plain", "efe6da", rough=1.5),
    SOIL=F("plain", "2e2219", relief="pile"), TERRACOTTA=F("plain", "b56a45", relief="paper", rough=1.0), WAX=F("plain", "ece2c8", rough=1.1), SOAP=F("plain", "dfe6d6", rough=0.7), APPLE=F("plain", "9fae3c", "b8402c", rough=0.8), BREAD=F("plain", "a9713a", relief="paper"),
    BRICKS=F("brick", relief="brick"), FLAGS=F("flags", relief="flags"), STONE=F("plain", "8f887a", relief="flags", bump=0.4), SLATE=F("plain", "4a4d52", relief="smooth", rough=1.3, bump=2.0), SOOT=F("plain", "161412", relief="paper"), COAL=F("coal", relief="artex", rough=0.7),
    LOG=F("bark", relief="beam"), ENDGRAIN=F("plain", "c49a66", relief="paper"), ASH=F("plain", "8a8680", relief="paper"), TWINE=F("weave", "a98f62", "8a7048", relief="weave"), GARDEN=F("plain", "4c5a3c", relief="paper"), BULB=F("plain", "fff1d8", glow=1.0),
    BULB2=F("plain", "fff1d8", glow=2.0), EMBER=F("coal", "ff8a40", glow=3.0), GLOWGREEN=F("plain", "58e07a", glow=3.0), SCREEN=F("plain", "14181a", rough=0.18, bump=0.1), LINEN=F("weave", "f1ede2", "e6e1d3", relief="weave", bump=0.6), TEATOWEL=F("tartan", "f2efe6", "7f9fb8", "b5473a", relief="weave", bump=0.6),
    HANDS=F("plain", "1a1a1c", rough=0.8, bump=0.0), BLACKBOARD=F("plain", "2b332e", rough=1.4), BINBAG=F("plain", "202226", relief="wrinkle", rough=0.5), DOORMAT=F("pile", "8a6a42", "6a4f30", relief="pile", bump=1.4), BRISTLE=F("plain", "c9b27c", relief="cord"), BOOT=F("plain", "3f4a35", rough=0.85), BOOT2=F("leather", "3a281c", relief="leather", rough=0.8))

# --- Filled per house ----------------------------------------------------------------------------------------

SLOTS = ("PAPER_LIVING", "PAPER_HALL", "PAPER_BED1", "PAPER_BED2", "WALL_KITCHEN", "WALL_BATH", "WALL_OTHER", "CEILING", "JOINERY", "DOORS",
         "FLOOR_LIVING", "FLOOR_HALL", "FLOOR_BED", "FLOOR_KITCHEN", "FLOOR_BATH", "STAIR", "TILE_KITCHEN", "TILE_BATH", "WOOD_A", "WOOD_B", "WOOD_C", "UNIT", "WORKTOP", "BEAMS",
         "SOFA", "SOFA_B", "CUSHION_A", "CUSHION_B", "THROW", "CURTAIN_A", "CURTAIN_B", "CURTAIN_C", "DUVET_A", "DUVET_B", "SHEET", "BLANKET", "RUG_A", "RUG_B", "TOWEL_A", "TOWEL_B", "SHADE_A", "SHADE_B",
         "APPLIANCE", "SUITE", "CHINA_A", "CHINA_B", "COAT_A", "COAT_B", "COAT_C", "HEARTH", "FIREPLACE", "POT")


def paper(kind, a, b=None, c=None, **kw):
    return F(kind, a, b, c, relief="paper", **kw)


def chip(a):
    return F("plain", a, relief="chip", rough=1.0)


def paint_(a, **kw):
    return F("plain", a, relief="smooth", rough=1.7, bump=1.4, **kw)


def rag(a, b):
    return F("ragged", a, b, relief="smooth", rough=1.6)


def carpet(a, b):
    return F("pile", a, b, relief="pile")


def axmin(a, b, c, **kw):
    return F("axminster", a, b, c, relief="pile", **kw)


def boards(t="ffffff", **kw):
    return F("boards", t, relief="boards", bright=1.3, **kw)


def parquet(t="ffffff"):
    return F("parquet", t, relief="parquet")


def lino(kind, a, b, c=None, **kw):
    return F(kind, a, b, c, relief="lino", **kw)


def quarry(a, b="8f8574"):
    return F("quarry", a, b, relief="tiles", rough=2.2, bump=0.7)


def tiles(a, b="c9c4b6", c=None, **kw):
    return F("tiles", a, b, c or a, relief="tiles", **kw)


def wood(kind, tint="ffffff", rough=1.0, **kw):
    # A stain takes light twice: once in the picture, once in its tint. Give half of it back.
    return F(kind, tint, relief="grain", rough=rough, bright=1.45, **kw)


def gloss(a, **kw):
    return F("plain", a, relief="smooth", rough=0.72, bump=0.6, **kw)


def cloth(kind, a, b=None, c=None, relief="weave", **kw):
    return F(kind, a, b, c, relief=relief, **{"bump": 0.7, **kw})


def soft(kind, a, b=None, c=None, **kw):
    """Bedding and curtains: creased."""
    return F(kind, a, b, c, relief="wrinkle", **kw)


WHITES = [chip("eeebe2"), F("plain", "efece4", relief="artex"), paint_("f0eee7")]
SHADES = [cloth("weave", "f0e2c4", "ead9b6", glow=0.0), cloth("weave", "e9d2b4", "e0c5a0"), cloth("weave", "ddc0a8", "d2b096")]
CHINAS = [F("plain", "eceae2", rough=0.3, bump=0.3), F("ticking", "f0eee6", "5d7fa8", "5d7fa8", rough=0.3, scale=0.35), F("plain", "7a9aa8", rough=0.35), F("plain", "c78a4a", rough=0.4), F("plain", "a3b18a", rough=0.35)]
COATS = [cloth("plain", "3a4a3a", relief="cord"), cloth("plain", "2f3440"), cloth("plain", "7a5a3a", relief="cord"), cloth("tartan", "7a2f2a", "28302c", "d8c8a0"), cloth("plain", "a88a3c"), cloth("plain", "5a2f34"), F("plain", "3f5a44", rough=1.1), cloth("plain", "8c8a84")]
PLAIN_WHITE_SUITE = gloss("f1f0ea")


def style(**kw):
    """Every slot a list to choose from; what is left out comes from COMMON."""
    out = {k: v if isinstance(v, list) else [v] for k, v in COMMON.items()}
    out.update({k: v if isinstance(v, list) else [v] for k, v in kw.items()})
    missing = [s for s in SLOTS if s not in out]
    if missing or set(out) - set(SLOTS):
        raise ValueError(f"style: missing {missing}, unknown {set(out) - set(SLOTS)}")
    return out


COMMON = dict(
    CEILING=WHITES, WALL_OTHER=[paint_("dcd8cc"), paint_("cfd3cc")], JOINERY=[gloss("efece2"), gloss("e6e0cf")], DOORS=[gloss("eeeae0")], STAIR=[carpet("8a7358", "74604a")], TILE_KITCHEN=[tiles("efece2")], TILE_BATH=[tiles("eef0ee")], BEAMS=[F("beam", "8a6a4a", relief="beam", bright=1.3), F("beam", "5a4634", relief="beam", bright=1.3)],
    SHEET=[cloth("plain", "f1eee6", relief="wrinkle"), cloth("plain", "e9e4d8", relief="wrinkle")], BLANKET=[F("knit", "b98a72", "e3d8c4", relief="knit"), F("knit", "6f8a92", "d9dcd4", relief="knit"), F("knit", "8a9a72", "e6dfc6", relief="knit")],
    TOWEL_A=[F("pile", "7f9fae", "93b0bd", relief="pile"), F("pile", "c98f7e", "d6a394", relief="pile"), F("pile", "e6dfd0", "f0eade", relief="pile")], TOWEL_B=[F("pile", "e9e4d8", "f4f0e6", relief="pile"), F("pile", "5f7f6a", "6f9079", relief="pile")],
    SHADE_A=SHADES, SHADE_B=SHADES, APPLIANCE=[gloss("f0efeb"), gloss("e9e4d4")], SUITE=[PLAIN_WHITE_SUITE], CHINA_A=CHINAS, CHINA_B=CHINAS, COAT_A=COATS, COAT_B=COATS, COAT_C=COATS, HEARTH=[F("plain", "6f6a62", relief="flags", bump=0.5), quarry("a5593a")],
    FIREPLACE=[F("brick", relief="brick"), F("brick", "e6d8c8", relief="brick")], POT=[F("plain", "b56a45", relief="paper"), F("plain", "6f8f9a", rough=0.4), F("plain", "e4ddcb", rough=0.4)],
    RUG_A=[F("rug", "7a2a26", "20283c", "d9c39a", relief="pile"), F("rug", "26364f", "7f2f2a", "d8c8a4", relief="pile")], RUG_B=[F("kilim", "b8532f", "2f3a48", "e2cfa2", relief="weave"), F("kilim", "7a8a6a", "c9b489", "5a3a30", relief="weave")])

STYLES = {
    # Whitewash, beams, old pine and roses.
    "cottage": style(
        PAPER_LIVING=[paint_("ece4d0"), paint_("e8dcc0"), paper("sprig", "ede6d4", "8a9a78", "b87a72")], PAPER_HALL=[paint_("ebe5d6"), paper("stripe", "eee7d6", "e2d6bc", "c3b088")], PAPER_BED1=[paper("rosepaper", "f1ead9", "8c9d78", "c4707a"), paper("sprig", "eef0ea", "8fa08c", "7f93b8"), paper("sprig", "f2ebdc", "9aa888", "d09a86")],
        PAPER_BED2=[paint_("d9e0dc"), paper("sprig", "f0e9da", "a0a584", "b0889a"), paint_("e9dfc8")], WALL_KITCHEN=[paint_("e9ddb8"), paint_("dfe3d2"), paint_("ece6d8")], WALL_BATH=[paint_("d3ded6"), paint_("ebe5d8")], JOINERY=[gloss("ece6d6"), gloss("dfe0d2")], DOORS=[wood("pine", "d9b894"), gloss("ebe5d6")],
        FLOOR_LIVING=[boards("c9a988"), carpet("8f9a78", "a3ac8c"), boards("a88a70")], FLOOR_HALL=[quarry("a5593a"), F("flags", relief="flags", rough=0.9)], FLOOR_BED=[carpet("c9b79a", "b8a588"), boards("d2b79a"), carpet("9fb0a4", "b3c0b4")], FLOOR_KITCHEN=[quarry("a85c3c"), quarry("8f4a34"), F("flags", relief="flags")],
        FLOOR_BATH=[lino("vinyl", "e6e2d6", "a9b4a8", "4f6a72"), lino("check", "e3ded0", "9fb0a8"), boards("e0cdb4")], STAIR=[carpet("7f8a68", "8f9a78"), carpet("8a4a3c", "7a3f34")], TILE_KITCHEN=[tiles("efe6d0", "b9ae98", "8a9a78"), tiles("e4ead9", "bfb9a8", "a5593a")], TILE_BATH=[tiles("e6ede6", "c8c6ba", "7f9f90"), tiles("f0ece0", "c9c2b2", "6f8fae")],
        WOOD_A=[wood("oak", "d8b48c"), wood("oak", "a8805c", 0.9)], WOOD_B=[wood("pine", "f2d8b8"), wood("pine", "d8b088")], WOOD_C=[wood("pine", "ecd0a8"), wood("oak", "b58a64")], UNIT=[gloss("dfe0cc"), gloss("e9e2cc"), wood("pine", "f0d4ac")], WORKTOP=[wood("oak", "caa078", 0.8), F("speckle", "6a6458", "8a8474", "4a463c", rough=0.7)],
        SOFA=[cloth("chintz", "efe6d2", "7f8f6a", "b85a5e", bump=0.6), cloth("ticking", "ece4d0", "7f93a3", "a85a4a"), cloth("weave", "8f9a78", "7f8a68")], SOFA_B=[cloth("weave", "a85a4a", "954f42"), cloth("weave", "7f8f6a", "6f7f5c"), cloth("tartan", "6a2f2a", "2f3f30", "d9c9a2")], CUSHION_A=[cloth("tartan", "7a2f2a", "2f3f30", "d9c9a2"), cloth("weave", "c98a5a", "b87a4c")],
        CUSHION_B=[cloth("ticking", "efe9da", "6f86a0", "6f86a0"), cloth("chintz", "f0e8d6", "8a9a74", "b8626a")], THROW=[F("knit", "e6dcc4", "c9b894", relief="knit"), cloth("tartan", "3f5a44", "26342c", "d8c890")], CURTAIN_A=[soft("chintz", "ede3cd", "8a9a74", "b8626a"), soft("leaves", "e9e0c8", "8a9a68", "b88a5a")], CURTAIN_B=[soft("rosepaper", "f1ead9", "8c9d78", "c4707a"), soft("ticking", "f0eadb", "8fa3b5", "8fa3b5")],
        CURTAIN_C=[soft("tartan", "f1ebdc", "b8564a", "b8564a"), soft("tartan", "f1ebdc", "6f8fae", "6f8fae")], DUVET_A=[F("patchwork", "c9746a", "e9dfca", "7f93a8", relief="wrinkle"), soft("rosepaper", "f3ede0", "93a380", "c9808a")], DUVET_B=[F("patchwork", "8fa08c", "ede4cf", "b8867a", relief="wrinkle"), soft("ticking", "f0ece0", "7f98b5", "7f98b5")]),
    # Autumn colours that nobody has changed since they moved in.
    "seventies": style(
        PAPER_LIVING=[paper("geo", "d9b98a", "a8622f", "7a3f22"), paper("damask", "cfae7a", "b8925a"), chip("d8c49a")], PAPER_HALL=[paper("geo", "e2cfa2", "c98f3c", "8a5a2c"), chip("dccba6")], PAPER_BED1=[paper("geo", "e6dcc6", "c9a57f", "a8795a"), paper("rosepaper", "e6d6b4", "8a8a4c", "c97a3c")], PAPER_BED2=[chip("d6cda8"), paper("stripe", "e2d2ac", "c9a86a", "a8743a")],
        WALL_KITCHEN=[paint_("d9b25c"), chip("e2d6b0")], WALL_BATH=[chip("d8d6ae"), paint_("dcd0a6")], CEILING=[F("plain", "e9e2d0", relief="artex"), chip("e6dfcc")], JOINERY=[gloss("e4dac0"), wood("oak", "a87c56")], DOORS=[wood("oak", "b88a60"), gloss("e6dcc2")],
        FLOOR_LIVING=[axmin("7a3f22", "c98f3c", "d8c08a"), carpet("8a5a2f", "a06c38"), carpet("9a6f34", "7f5a2a")], FLOOR_HALL=[axmin("6a3a24", "b87a34", "d2b680"), parquet("e0c0a0")], FLOOR_BED=[carpet("a88a52", "94783f"), carpet("8f6a4a", "a07a58")], FLOOR_KITCHEN=[lino("check", "d8c9a0", "8a5a34"), lino("vinyl", "dcc890", "a8743a", "7a4a28")], FLOOR_BATH=[lino("vinyl", "d9d3ae", "8f9458", "6f7440"), carpet("8f9458", "7f844c")],
        STAIR=[axmin("7a3f22", "c98f3c", "d8c08a"), carpet("8a5a2f", "a06c38")], TILE_KITCHEN=[tiles("d8a04c", "cbbf9f", "8a4a24"), tiles("e6dab4", "bfb392", "b8692f")], TILE_BATH=[tiles("c9cc94", "bdb99a", "8f9458"), tiles("ded6b0", "b9b292", "a8743a")], WOOD_A=[wood("oak", "b57c50", 0.85), wood("oak", "c08a5c", 0.85)], WOOD_B=[wood("oak", "a87248", 0.85), wood("oak", "c9976a")], WOOD_C=[wood("oak", "c08a5c"), wood("pine", "d8a878")],
        UNIT=[wood("oak", "b88a62", 0.8), gloss("d8902c"), gloss("e2d8b8")], WORKTOP=[F("speckle", "d9cda8", "b8a884", "efe8d0", rough=0.6), F("plain", "e4d9bc", rough=0.6)], SOFA=[cloth("plain", "a8742c", relief="cord"), cloth("plain", "6a4a2c", relief="cord"), cloth("weave", "9a5a30", "844a26")], SOFA_B=[cloth("plain", "7a7a3c", relief="cord"), cloth("geo", "a8642c", "d8a04c", "6a3a20", scale=0.7)],
        CUSHION_A=[cloth("plain", "d27a2c"), cloth("geo", "d8a04c", "a84a24", "6a3a20", scale=0.4)], CUSHION_B=[cloth("plain", "7a7a3c", relief="cord"), cloth("knit", "e2c88a", "a8642c", relief="knit")], THROW=[F("patchwork", "c9702c", "e2c88a", "6a4a2c", relief="knit")], CURTAIN_A=[soft("geo", "d8a04c", "a8562a", "6a3a20"), soft("plain", "a8642c")], CURTAIN_B=[soft("leaves", "e2cfa2", "a8743a", "8a4a24"), soft("plain", "c08a4a")], CURTAIN_C=[soft("tartan", "ecdcb0", "d27a2c", "8a4a24")],
        DUVET_A=[F("patchwork", "c9702c", "e6d4a4", "7a5a34", relief="wrinkle"), soft("leaves", "e6d8b4", "b8843c", "8a5a2c")], DUVET_B=[soft("ticking", "eadfc0", "b87a3c", "8a4a24"), soft("plain", "b88a4c")], RUG_A=[F("rug", "8a4a24", "3a2a1c", "d8b46a", relief="pile")], RUG_B=[F("pile", "e2d6b8", "d2c4a2", relief="pile", bump=1.6)], TOWEL_A=[F("pile", "c97a34", "d88c48", relief="pile")], TOWEL_B=[F("pile", "8f9458", "a0a56a", relief="pile")],
        SHADE_A=[cloth("weave", "e2a85c", "d8984a"), cloth("weave", "eac890", "e0b878")], APPLIANCE=[gloss("ebe3cc"), gloss("e9d9ac")], SUITE=[gloss("a3a568"), gloss("d9c39a"), gloss("e8d6a8")], FIREPLACE=[F("brick", "e0a888", relief="brick"), F("flags", "e6d2b0", relief="flags", scale=0.4)]),
    # Peach and blue, borders, a border too many: 1994.
    "nineties": style(
        PAPER_LIVING=[rag("efd2b4", "e6be9a"), paper("stripe", "f0dcc0", "e2bf98", "a8b8a4"), rag("e9dfb8", "ddcb96")], PAPER_HALL=[paper("stripe", "efe2cc", "dcc9a8", "8fa39a"), rag("f0dfc6", "e8cda8")], PAPER_BED1=[paper("sprig", "f3e6de", "8fa89a", "cf8f8f"), rag("e9dbe4", "d9c0d2"), paper("rosepaper", "f3ece0", "8fb0a4", "d98f9a")], PAPER_BED2=[rag("cfe0ea", "b2cbdc"), rag("e6ecd0", "d0dcae")],
        WALL_KITCHEN=[rag("f2e2ae", "ead08a"), paint_("c9dbe4")], WALL_BATH=[rag("cfe4e2", "aed0ce"), paint_("e6ecdc")], FLOOR_LIVING=[carpet("5f8078", "6f9088"), carpet("b98f7a", "c9a28e"), carpet("6f7f9a", "8291aa")], FLOOR_HALL=[carpet("5f8078", "6f9088"), parquet("f2d8b8")], FLOOR_BED=[carpet("c98f94", "d8a6aa"), carpet("a9b8c4", "b9c6d0"), carpet("d6c3a6", "c8b394")], FLOOR_KITCHEN=[lino("vinyl", "ece8de", "8fa8b8", "2f5a80"), lino("check", "ece6d8", "6f98a4")],
        FLOOR_BATH=[lino("vinyl", "e9eeec", "8fb8b4", "3f7a7a"), carpet("9fc4c0", "8fb4b0")], STAIR=[carpet("5f8078", "6f9088"), carpet("b98f7a", "c9a28e")], TILE_KITCHEN=[tiles("f4f1e6", "c4d0d4", "3f6f98"), tiles("f6eccb", "cfc6a8", "b8602f")], TILE_BATH=[tiles("eef4f2", "bcd0ce", "3f8f8c"), tiles("f6e6e0", "d2c0ba", "c98a8a")], WOOD_A=[wood("pine", "ffe2bc"), wood("pine", "f0c894")], WOOD_B=[wood("pine", "ffe6c4"), gloss("f0ece2")], WOOD_C=[wood("pine", "ffdcb0")],
        UNIT=[gloss("f1eee6"), wood("pine", "ffe0b4"), gloss("9fb8c4")], WORKTOP=[F("speckle", "8fa3a8", "b8c6c8", "5f7478", rough=0.6), F("speckle", "e2dac6", "c4b89c", "f4efe2", rough=0.6)], SOFA=[cloth("ticking", "efe6d4", "5f80a0", "c98a6a"), cloth("leaves", "e2d8c0", "6f9088", "b8705a"), cloth("weave", "7f98ae", "6f889e")], SOFA_B=[cloth("weave", "c98a76", "b87a66"), cloth("leaves", "e6dcc6", "7f9a90", "c08068")],
        CUSHION_A=[cloth("plain", "c9705a"), cloth("ticking", "f0e8d6", "3f6f8c", "3f6f8c")], CUSHION_B=[cloth("plain", "3f7a7a"), cloth("chintz", "f2eadc", "7f9f90", "c97a7a")], THROW=[F("knit", "e9d8c0", "8fb0a8", relief="knit")], CURTAIN_A=[soft("leaves", "efe4cc", "6f9088", "c07a60"), soft("ticking", "f0e6d2", "6f8fb0", "c98a6a")], CURTAIN_B=[soft("chintz", "f4eae2", "8fae9e", "d58a94"), soft("plain", "a9bcd0")], CURTAIN_C=[soft("tartan", "f6f0e0", "3f6f98", "3f6f98"), soft("sprig", "f8eecc", "7f9a60", "c9602f")],
        DUVET_A=[soft("leaves", "eef0ea", "7fa8a0", "d59a84"), soft("stripe", "f0ece4", "8fb0c8", "d8a088")], DUVET_B=[soft("stripe", "eef2f4", "3f78a8", "d8b04c"), soft("sprig", "f4eee6", "8fae9e", "cf7a86")], RUG_A=[F("kilim", "c98a6a", "5f7f8c", "efe0c0", relief="weave")], RUG_B=[F("pile", "e6d6c0", "d8c6ac", relief="pile", bump=1.5), F("rug", "5f7f8c", "a8564a", "ecdcbc", relief="pile")], TOWEL_A=[F("pile", "3f8f8c", "559f9c", relief="pile"), F("pile", "e09a86", "eaac9a", relief="pile")],
        SUITE=[PLAIN_WHITE_SUITE, gloss("f0dccf"), gloss("d9c9d6")], FIREPLACE=[tiles("b8604a", "7a4a3a"), F("brick", "f0d0b8", relief="brick")]),
    # Let to tenants: whatever is cheap and easy to paint over.
    "magnolia": style(
        PAPER_LIVING=[chip("eee4cc"), chip("ebe2cf")], PAPER_HALL=[chip("eee6d2")], PAPER_BED1=[chip("ece4d2"), chip("e9e6dc")], PAPER_BED2=[chip("eee6d2"), chip("dfe4e2")], WALL_KITCHEN=[paint_("eee6d0"), paint_("f0ede4")], WALL_BATH=[paint_("eeebe0")], FLOOR_LIVING=[carpet("a8957a", "9a876c"), carpet("8a8478", "7a7468")], FLOOR_HALL=[carpet("a8957a", "9a876c"), lino("check", "cfc3a8", "a8987a")],
        FLOOR_BED=[carpet("a8957a", "9a876c"), carpet("8f98a0", "a0a8ae")], FLOOR_KITCHEN=[lino("check", "ded8c8", "a8a498"), lino("vinyl", "d8cfb8", "a39878", "8a7a5a")], FLOOR_BATH=[lino("check", "e6e4dc", "b4b8b4")], STAIR=[carpet("a8957a", "9a876c"), carpet("7a7468", "6c665c")], TILE_KITCHEN=[tiles("f2f0e8", "cfccc0")], TILE_BATH=[tiles("f2f2ee", "cdccc4")], WOOD_A=[wood("oak", "e6c49a", 0.8), wood("oak", "8a6040", 0.7)], WOOD_B=[wood("oak", "e2be92", 0.8), gloss("eceae2")], WOOD_C=[wood("oak", "d8b082"), F("plain", "3a3a3e", rough=0.8)],
        UNIT=[gloss("f0eee8"), wood("oak", "d0a878", 0.7)], WORKTOP=[F("speckle", "5f5c58", "7f7c76", "3f3c3a", rough=0.6), F("speckle", "c9bea4", "a89c80", "e2dac6", rough=0.6)], SOFA=[cloth("weave", "3f5068", "35455a"), cloth("weave", "8a8478", "7a7468"), F("leather", "2a2626", relief="leather", rough=0.8)], SOFA_B=[cloth("weave", "6a4a3c", "5c4034"), cloth("weave", "3f5068", "35455a")], CUSHION_A=[cloth("plain", "b8503c"), cloth("plain", "d8c8a4")], CUSHION_B=[cloth("plain", "d2a04a"), cloth("ticking", "e6e0d0", "6a6a6a", "6a6a6a")],
        THROW=[cloth("tartan", "3a4a6a", "22283a", "d8c8a0"), F("kilim", "a8562f", "2f3a48", "e2cfa2", relief="weave")], CURTAIN_A=[soft("plain", "8f6a5a"), soft("plain", "5f7488"), soft("weave", "c9b896", "b8a682")], CURTAIN_B=[soft("plain", "7f90a8"), soft("ticking", "ece6d8", "9aa0a8", "9aa0a8")], CURTAIN_C=[soft("plain", "e2d2a8")], DUVET_A=[soft("ticking", "ecebe6", "4f6f98", "4f6f98"), soft("tartan", "e9e6de", "8f9aa8", "b8564a")], DUVET_B=[soft("plain", "6f86a0"), soft("geo", "e6e2d8", "8fa3b8", "3f4f68")], RUG_A=[F("pile", "7a3a34", "6a302c", relief="pile", bump=1.5), F("kilim", "a8562f", "2f3a48", "e2cfa2", relief="weave")]),
    # Good dark furniture, flowers everywhere, everything polished on Fridays.
    "parlour": style(
        PAPER_LIVING=[paper("damask", "d9cba4", "c4b07c"), paper("damask", "c9cfb8", "aeb894"), paper("stripe", "e4d8ba", "ccb98c", "8a6a4a")], PAPER_HALL=[paper("damask", "e0d2b0", "ccb98a"), paper("stripe", "dfd6bc", "c9bd98", "7a8a6a")], PAPER_BED1=[paper("rosepaper", "f0e2da", "93a383", "c06478"), paper("rosepaper", "e6eae0", "8a9f80", "b0708a")], PAPER_BED2=[paper("sprig", "ece6da", "98a68a", "a86a84"), paper("stripe", "ebe2d6", "dccbc0", "b88a90")],
        WALL_KITCHEN=[paint_("dfe6cc"), paint_("ede2c0")], WALL_BATH=[paint_("ecd9d4"), paint_("dbe4e6")], JOINERY=[gloss("ebe4d2"), wood("oak", "7a5236", 0.8)], DOORS=[wood("oak", "8a5c3c", 0.8), gloss("ebe4d2")], FLOOR_LIVING=[axmin("7a2a2a", "3f4a34", "d9bf8c"), axmin("34453a", "8a4a3a", "d6c48e"), axmin("5a2f38", "8f8a58", "dcc8a0")], FLOOR_HALL=[axmin("7a2a2a", "3f4a34", "d9bf8c"), lino("check", "d8cdb0", "4a3a30")], FLOOR_BED=[carpet("a8848a", "987478"), axmin("8f9a88", "6a7a64", "e2d8c0"), carpet("8f9f88", "a0ae98")],
        FLOOR_KITCHEN=[lino("check", "d8d2be", "5f7a68"), lino("vinyl", "ddd3b8", "8a7a58", "8a3f34")], FLOOR_BATH=[carpet("d0a0a4", "c09094"), lino("check", "ecdcd6", "c29a9a")], STAIR=[axmin("7a2a2a", "3f4a34", "d9bf8c"), carpet("6a2c2c", "5c2626")], TILE_KITCHEN=[tiles("eef0de", "c4c6b2", "6f8a5a")], TILE_BATH=[tiles("f0dcd8", "cdb8b4", "b8707c"), tiles("dfe8ea", "bcc6c8", "5f86a0")], WOOD_A=[wood("oak", "7a4a30", 0.7), wood("oak", "6a4430", 0.7)], WOOD_B=[wood("oak", "84543a", 0.7), wood("oak", "9a6a48", 0.75)], WOOD_C=[wood("oak", "7f5034", 0.75)],
        UNIT=[gloss("e4e6d0"), gloss("d6dfd8"), wood("oak", "9a6c4a", 0.8)], WORKTOP=[F("speckle", "c9c0a0", "a89f80", "e4dcc2", rough=0.6), F("plain", "a83a32", rough=0.6)], SOFA=[cloth("chintz", "d9c9a4", "6f7a4c", "8a3a3c"), cloth("damask", "7a3a3c", "8f4c4a", relief="smooth", rough=1.8), cloth("damask", "5f6f58", "748468", relief="smooth", rough=1.8)], SOFA_B=[cloth("damask", "9a5a5c", "ae706e", relief="smooth", rough=1.8), cloth("chintz", "cfd0b4", "6f7a4c", "a84a54")], CUSHION_A=[cloth("damask", "c9a860", "b0903f"), cloth("plain", "7a2f34")], CUSHION_B=[F("knit", "e6dcc6", "c08a94", relief="knit"), cloth("chintz", "ece0c8", "7f8a5c", "a84a54")],
        THROW=[F("knit", "ecdfc8", "b0707a", relief="knit")], CURTAIN_A=[soft("damask", "9a4a48", "ae605a"), soft("damask", "6f8068", "85957c"), soft("chintz", "e2d4b0", "74804f", "8f3f42")], CURTAIN_B=[soft("rosepaper", "f0e4dc", "8f9f7c", "b85f74"), soft("plain", "b88a90")], CURTAIN_C=[soft("sprig", "f2ecd8", "7f9060", "a84a44")], DUVET_A=[soft("damask", "c08a94", "ae7682"), soft("chintz", "f0e8dc", "8a9a74", "b8606e")], DUVET_B=[F("knit", "e6dcc8", "8fa39a", relief="knit"), soft("sprig", "f0eadf", "93a383", "a86a90")], RUG_A=[F("rug", "7a2a2a", "26324a", "dcc89c", relief="pile")], RUG_B=[F("rug", "3f5044", "8a3a34", "d8c89c", relief="pile")],
        TOWEL_A=[F("pile", "c98f98", "d6a3aa", relief="pile")], SHADE_A=[cloth("weave", "e6c9a0", "dcb888"), cloth("damask", "ecd6b4", "e0c49c", relief="smooth")], SHADE_B=[cloth("weave", "e2b0a8", "d8a098"), cloth("weave", "ecd9ae", "e2c994")], SUITE=[gloss("e2b8b4"), gloss("a9c3cc"), gloss("e9dcc0")], FIREPLACE=[tiles("a8866a", "6f5a48"), tiles("7a8a78", "5f6a5c")]),
    # Pale wood, laminate, one strong wall: straight from the shop in 2001.
    "modern": style(
        PAPER_LIVING=[paint_("ece9e2"), paint_("b84a3a"), paint_("9fb09a"), paint_("e2dccb")], PAPER_HALL=[paint_("eeece6"), paint_("dde2de")], PAPER_BED1=[paint_("c3b4cc"), paint_("c4d2dc"), paper("geo", "e9e6de", "cfd4d0", "a8b0b0", scale=1.3)], PAPER_BED2=[paint_("a9c4d8"), paint_("d8dfb4"), paint_("ecd8a0")], WALL_KITCHEN=[paint_("e9ece8"), paint_("d2dfa8"), paint_("e4a24c")], WALL_BATH=[paint_("b4d0dc"), paint_("eef0ec")], CEILING=[paint_("f3f2ee")], JOINERY=[gloss("f3f2ec")], DOORS=[gloss("f3f1ea"), wood("oak", "e6c49c", 0.8)],
        FLOOR_LIVING=[boards("f4d8b4", rough=0.7), boards("d8b48c", rough=0.7), carpet("c4b8a4", "b4a892")], FLOOR_HALL=[boards("f4d8b4", rough=0.7), tiles("c4b8a0", "8f8674", scale=2.0, rough=2.0)], FLOOR_BED=[carpet("c4b8a4", "b4a892"), boards("f0d4b0", rough=0.7), carpet("8a93a4", "7c8596")], FLOOR_KITCHEN=[tiles("b8a88c", "7f7462", scale=2.0, rough=2.0), lino("check", "e9e9e4", "3a3e44")], FLOOR_BATH=[tiles("cfd6d8", "9aa0a0", scale=2.0, rough=2.0), lino("vinyl", "e6eef0", "8fb0c4", "3f6f98")],
        STAIR=[carpet("c4b8a4", "b4a892"), carpet("7a7f88", "6c717a")], TILE_KITCHEN=[tiles("f2f2ee", "bfc2c0", scale=0.67), tiles("5f8fae", "c9ced0", scale=0.67)], TILE_BATH=[tiles("eef2f4", "c0c8cc", "5f8fae"), tiles("7fb0c4", "d6dee0", scale=0.67)], WOOD_A=[wood("oak", "f0cfa4", 0.8), wood("oak", "3f3230", 0.7)], WOOD_B=[wood("oak", "f0cfa4", 0.8), gloss("f1f0ea")], WOOD_C=[wood("oak", "f0cfa4", 0.8), F("plain", "b8babc", rough=0.8, metal=0.8)], UNIT=[gloss("f2f1ec"), wood("oak", "f0cda0", 0.7), gloss("4f6f8c")], WORKTOP=[wood("oak", "f0cc9c", 0.7), F("speckle", "3a3c40", "5a5c60", "24262a", rough=0.5)],
        SOFA=[cloth("weave", "a83a34", "98322c"), cloth("weave", "8f9296", "808388"), cloth("weave", "d8ccb4", "c9bda4"), F("leather", "2c2624", relief="leather", rough=0.75)], SOFA_B=[cloth("weave", "4f6f8c", "456380"), cloth("weave", "d8ccb4", "c9bda4")], CUSHION_A=[cloth("plain", "e2a03c"), cloth("geo", "ece6d8", "a83a34", "3a3c40", scale=0.4)], CUSHION_B=[cloth("plain", "3f4a5a"), cloth("plain", "9fae5a")], THROW=[F("knit", "ece6da", "d8d0c0", relief="knit")], CURTAIN_A=[soft("plain", "e6ddc8"), soft("plain", "a83a34"), soft("weave", "b4bcae", "a4ac9e")],
        CURTAIN_B=[soft("plain", "8f82a4"), soft("plain", "e9e4d8")], CURTAIN_C=[soft("ticking", "f2f0ea", "5f8fae", "5f8fae")], DUVET_A=[soft("plain", "f0eee8"), soft("geo", "eceae4", "9a90b0", "4f4a6a"), soft("stripe", "f0eee8", "7f98b8", "3f5a88")], DUVET_B=[soft("stripe", "ecebe6", "a83a34", "3a3c40"), soft("plain", "7f98b8")], RUG_A=[F("pile", "ece4d4", "ded4c2", relief="pile", bump=1.8), F("kilim", "ece2cc", "a83a34", "3a3c40", relief="weave")], RUG_B=[F("pile", "7f98b8", "6f88a8", relief="pile", bump=1.6)], SHADE_A=[cloth("weave", "f4eee0", "ebe3d2")], SHADE_B=[cloth("weave", "f4eee0", "ebe3d2"), cloth("weave", "e2a878", "d89868")], FIREPLACE=[paint_("e9e6de"), F("flags", "c9c4ba", relief="flags", scale=0.4)]),
    # Work first: stone floors, oak, dogs, boots.
    "farm": style(
        PAPER_LIVING=[paint_("e9e0c8"), paint_("c9a27a"), paint_("aab394")], PAPER_HALL=[paint_("e6ddc6"), paint_("b8a888")], PAPER_BED1=[paper("sprig", "efe8d6", "8a9470", "a86a5c"), paint_("dfe2d2")], PAPER_BED2=[paint_("d8d2b8"), paper("stripe", "e9e2d0", "d6cbb0", "8a9470")], WALL_KITCHEN=[paint_("e6d8ae"), paint_("cdd3b8")], WALL_BATH=[paint_("dfe2d2"), paint_("d3dde0")], CEILING=[paint_("ece7da")], JOINERY=[gloss("5f6f5c"), gloss("e6dfca"), wood("pine", "c99c70")], DOORS=[wood("pine", "c99c70"), wood("oak", "9a7250")],
        FLOOR_LIVING=[boards("a07c5c"), F("flags", relief="flags"), carpet("6a6a48", "7c7c58")], FLOOR_HALL=[F("flags", relief="flags"), quarry("9a5238")], FLOOR_BED=[boards("b08c6c"), carpet("8a7a5c", "9c8c6c")], FLOOR_KITCHEN=[F("flags", relief="flags"), quarry("9a5238")], FLOOR_BATH=[boards("c9b090"), lino("check", "dcd8c8", "6a7a78")], STAIR=[carpet("6a3a2c", "5c3226"), boards("a07c5c")], TILE_KITCHEN=[tiles("ece4cc", "a89c84", "5f7a4c"), tiles("4f6a54", "a8a490")], TILE_BATH=[tiles("eceade", "bfbbaa"), tiles("dce6e4", "b4bcba", "4f6f7a")],
        WOOD_A=[wood("oak", "8a6040"), wood("oak", "a87c56")], WOOD_B=[wood("oak", "94694a"), wood("pine", "d0a274")], WOOD_C=[wood("oak", "94694a"), gloss("5f6f5c")], UNIT=[gloss("5f6f5c"), gloss("e4dcc0"), wood("oak", "a87c56")], WORKTOP=[wood("oak", "b88a62", 0.9), F("plain", "55585c", relief="flags", bump=0.3)], SOFA=[F("leather", "5a3a24", relief="leather"), cloth("tartan", "3f4f3a", "22302a", "c98a4a"), cloth("plain", "6a5a3c", relief="cord")], SOFA_B=[F("leather", "4a2f20", relief="leather"), cloth("plain", "5f6a48", relief="cord")],
        CUSHION_A=[cloth("tartan", "7a2f2a", "28302c", "d8c8a0"), F("kilim", "a8562f", "2f3a48", "e2cfa2", relief="weave", scale=0.5)], CUSHION_B=[cloth("weave", "c9b48a", "b8a278"), cloth("plain", "7a3a2c")], THROW=[cloth("tartan", "7a2f2a", "28302c", "d8c8a0"), F("knit", "d8ccb0", "8a7a5c", relief="knit")], CURTAIN_A=[soft("plain", "7a3a2c"), soft("tartan", "6a5a3c", "3a3a2c", "c98a4a"), soft("weave", "c4b084", "b49f74")], CURTAIN_B=[soft("ticking", "ece4d0", "6f7f8f", "6f7f8f"), soft("plain", "8a9470")], CURTAIN_C=[soft("tartan", "f0e9d8", "5f7a4c", "5f7a4c")],
        DUVET_A=[F("patchwork", "8a4a3c", "e2d6ba", "4f5f54", relief="wrinkle"), F("patchwork", "5f6f8a", "e6dcc4", "a8644c", relief="wrinkle")], DUVET_B=[cloth("tartan", "4a5a72", "2a3444", "d8c8a0", relief="wrinkle"), soft("ticking", "ece4d0", "8a5a4a", "8a5a4a")], RUG_A=[F("rug", "6a2a24", "1f2a34", "cdb584", relief="pile")], RUG_B=[F("kilim", "8a3f2a", "2f3a34", "d2be90", relief="weave")], FIREPLACE=[F("flags", "d8ccb4", relief="flags", scale=0.5), F("brick", relief="brick")]),
}

CODE = {n: i for i, n in enumerate(list(SLOTS) + list(FIXED))}
COUNT = len(CODE)
# A share of what light a finish throws back, for the light that is worked out in advance (light.py).
GREY = {n: 0.45 for n in CODE}
GREY.update({s: 0.62 for s in SLOTS if s.startswith(("PAPER", "WALL"))}, CEILING=0.80, JOINERY=0.70, DOORS=0.62, TILE_BATH=0.72, TILE_KITCHEN=0.68, SHEET=0.75, SUITE=0.72, APPLIANCE=0.75)
GREY.update({s: 0.26 for s in SLOTS if s.startswith("FLOOR")}, STAIR=0.20, SOFA=0.30, SOFA_B=0.30, WOOD_A=0.25, WOOD_B=0.35, WOOD_C=0.35, BEAMS=0.18, RUG_A=0.25, RUG_B=0.3)
for _n, _f in FIXED.items():
    GREY[_n] = min(max(sum(_f["a"]) + sum(_f["b"]) * 0.2, 0.05) / 3.4, 0.8)


def swatch(f, size=96):
    """How a finish looks on a flat metre, for sheets of samples."""
    import os
    import numpy as np
    from PIL import Image
    name = paint.ALBEDO[f["layer"]][0]
    t = np.asarray(Image.open(os.path.join(paint.OUT, name + "_a.png")), np.float32) / 255
    t = np.where(t <= 0.04045, t / 12.92, ((t + 0.055) / 1.055) ** 2.4)
    q = (np.arange(size * 2) / (size * 2) * 0.8 * f["scale"] % 1.0 * t.shape[0]).astype(int)
    p = t[q][:, q]
    c = p[..., :1] * np.array(f["a"]) + p[..., 1:2] * np.array(f["b"]) + p[..., 2:] * np.array(f["c"])
    c = c.reshape(size, 2, size, 2, 3).mean((1, 3))
    return paint.to_srgb(np.clip(c, 0, 1))


def sheet(path):
    """Every choice of every slot, a row for each slot, a block for each style."""
    import numpy as np
    from PIL import Image, ImageDraw
    n = 44
    wide = max(sum(len(st[s]) for st in [STYLES[k]]) for k in STYLES for s in SLOTS)
    im = Image.new("RGB", (len(STYLES) * (4 * n + 12) + 110, len(SLOTS) * (n + 2)), (40, 40, 40))
    d = ImageDraw.Draw(im)
    for r, s in enumerate(SLOTS):
        d.text((2, r * (n + 2) + 14), s, fill=(255, 255, 255))
        for c, k in enumerate(STYLES):
            for i, f in enumerate(STYLES[k][s][:4]):
                im.paste(Image.fromarray((swatch(f, n) * 255).astype(np.uint8)), (110 + c * (4 * n + 12) + i * n, r * (n + 2)))
    im.save(path, quality=90)


if __name__ == "__main__":
    import sys
    print(COUNT, "finishes,", len(SLOTS), "of them per house;", {k: sum(len(v) for v in st.values()) for k, st in STYLES.items()})
    if len(sys.argv) > 1:
        sheet(sys.argv[1])
