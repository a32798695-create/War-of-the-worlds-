"""Settlements, sites, woods and farmland character, designed by hand."""

# name, kind, centre, radius, people at the start, plaza
SETTLEMENTS = [
    dict(name="Fennick", kind="TOWN", center=(40, 690), radius=470, population=1900, plaza=(0, 600)),
    dict(name="Pell Crossing", kind="TOWN", center=(1080, -640), radius=360, population=680, plaza=(1010, -690)),
    dict(name="Orin's Mill", kind="VILLAGE", center=(-1440, -290), radius=250, population=230, plaza=(-1452, -250)),
    dict(name="Dunmoor", kind="VILLAGE", center=(2610, -1480), radius=240, population=215, plaza=(2600, -1500)),
    dict(name="Low Tarrow", kind="VILLAGE", center=(2300, 2360), radius=240, population=245, plaza=(2300, 2310)),
    dict(name="Kessler Works", kind="INDUSTRIAL", center=(2720, 250), radius=430, population=330, plaza=(2620, 300)),
    dict(name="Ganton Quarry", kind="INDUSTRIAL", center=(-2320, -1690), radius=170, population=22, plaza=(-2320, -1720)),
    dict(name="Isley Dam", kind="INDUSTRIAL", center=(420, -1960), radius=170, population=14, plaza=(300, -1985)),
    dict(name="Sorrel End", kind="ABANDONED", center=(-2440, 2590), radius=130, population=0, plaza=(-2440, 2600)),
]

# Where the ground may open. The first is the Market Green. x, z, clear radius
EMERGENCE = [
    ("Market Green", 0, 600, 56), ("Slag Field", 3190, 120, 58), ("Weir Meadow", 740, -850, 54), ("The Listeners", -1735, 2832, 60),
    ("Dunmoor Common", 2830, -1390, 54), ("Tarrow Leas", 2280, 2860, 54), ("Ganton Floor", -2312, -1762, 47),
    ("Isley Foot", -170, -1980, 54), ("Hollis Field", -820, 1110, 54), ("Hanger Field", 3590, 2370, 54),
    ("South Meadows", 430, 2900, 54), ("Beck Pasture", -1130, -480, 54),
]
EVACUATION = [
    ("Corrow Halt", 262, 1093, 24, 0.0), ("Pell Bridge", 1296, -738, 18, 0.0), ("Isley Dam Road", 262, -1990, 18, 0.0),
    ("Trunk Road East", 3960, 1206, 22, 0.0), ("Trunk Road West", -3960, 1398, 22, 0.0),
]

# Woods: x, z, half length, half width, angle, kind (b broadleaf, c conifer, m mixed), strength
WOODS = [
    (-2900, -900, 950, 700, 0.5, "m", 1.0), (-2500, -2350, 700, 420, 0.1, "c", 1.0), (-3500, 200, 560, 800, 0.0, "m", 1.0),
    (-2300, 330, 520, 330, 0.4, "b", 0.85), (-3700, -2100, 420, 900, 0.0, "c", 1.0), (-1900, -1350, 420, 260, 0.6, "m", 0.8),
    (-1500, -2350, 520, 330, 0.2, "c", 1.0), (-900, -2700, 300, 420, 0.3, "c", 0.9), (150, -2450, 260, 130, 0.5, "m", 0.7),
    (1050, -1900, 420, 330, 0.4, "m", 1.0), (1700, -2200, 520, 420, 0.2, "c", 1.0), (2500, -2500, 520, 420, 0.0, "c", 1.0),
    (3500, -2300, 520, 520, 0.0, "c", 0.95), (850, -2600, 330, 380, 0.0, "c", 0.95), (3560, -1150, 420, 300, 0.3, "c", 0.9),
    (2050, -560, 330, 190, 0.5, "b", 0.95), (-720, 700, 170, 260, 0.2, "b", 0.8), (-980, -640, 260, 150, 0.4, "b", 0.8),
    (-560, 2850, 330, 420, 0.3, "b", 0.95), (-1050, 1240, 230, 90, 0.2, "b", 0.6), (3700, 1950, 330, 520, 0.2, "b", 0.95),
    (3000, 2380, 230, 150, 0.8, "b", 0.8), (1280, 2560, 230, 160, 0.3, "b", 0.6), (900, 3500, 300, 230, 0.2, "b", 0.85),
    (2900, 3560, 360, 230, 0.5, "m", 0.9), (1500, 1050, 170, 110, 0.2, "b", 0.7), (1330, 330, 190, 130, 0.9, "b", 0.75),
    (3640, 720, 230, 160, 0.2, "b", 0.6), (-300, -900, 250, 120, 0.3, "b", 0.6), (1800, 2900, 160, 260, 0.1, "b", 0.6),
    (3850, -300, 210, 330, 0.0, "m", 0.7), (-1850, 700, 230, 160, 0.3, "b", 0.65), (330, 1330, 120, 80, 0.4, "b", 0.5),
    (640, 60, 70, 120, 0.1, "b", 0.5), (2380, 1050, 160, 100, 0.3, "b", 0.55), (3150, 1080, 170, 90, 0.2, "b", 0.5),
]

# Viewpoints: name, x, z, look at x, z. Open ground with a wide view that can be reached on foot;
# the map names them, and whoever was caught may wake up there.
VIEWPOINTS = [
    ("Chapel Rise", -218, 408, 20, 600), ("Gaunt Shoulder", 802, -2774, 550, -2230), ("Dam Crest", 452, -2052, 640, -1500),
    ("Skarrow Rise", -612, 1368, -644, 1334), ("Hanger Top", 3320, 2102, 2740, 1947), ("Harl Edge", -2398, -3116, -2100, -2600),
    ("Quarry Lip", -2426, -1863, -2300, -1700), ("Moor Edge", 3218, -1450, 2800, -1030), ("Works Bank", 2320, 454, 2720, 250),
]
# Name plates: strips 64 and up of signs.webp, in this order. Places last.
STREET_SIGNS = [
    "Crossing Street", "Market Ring", "High Street", "Chapel Rise", "North Row", "Abbot Street", "Mill Lane", "Orchard Road", "Bell Lane", "Chandler Street",
    "Quay Street", "Weaver Street", "Foundry Row", "Cooper Street", "Tanner Street", "School Lane", "Priory Street", "Barley Street", "Malt Street", "Hill Road",
    "West Crescent", "Garth Close", "Station Road", "Eastbank", "Eastbank South", "Fernside", "Ferry Lane", "Tow Street", "Lock Street", "Eel Street", "Bridge End",
    "Copper Lane", "Upper Copper Lane", "Wheel Street", "Beck Side", "Moor Street", "Church Path", "Kessler Row", "Ingot Street", "Anvil Street",
]
FINGER_SIGNS = [
    ("Fennick", 0, 600), ("Pell Crossing", 1010, -690), ("Orin's Mill", -1452, -250), ("Dunmoor", 2600, -1500), ("Low Tarrow", 2300, 2310), ("Kessler Works", 2620, 300),
    ("Ganton Quarry", -2320, -1720), ("Isley Dam", 300, -1985), ("Corrow Halt", 262, 1093), ("Trunk Road", 3960, 1206),
]

PLAYER_START = ("Chapel Rise", -214, 424, 0, 604)
MENU_VIEW = ("Menu", -196, 452, 20, 610)
