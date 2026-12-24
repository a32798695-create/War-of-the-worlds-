"""The two coarser levels of every model as plain arrays, which the game merges into one
mesh per map cell (StructureBuilder)   -> res://models/world/kit/parts.res

  python tools/world/kit/levels.py

"mid" serves from about 35 to 100 m, "far" from there to where the ready-made town tiles
take over (s12_far.py). Small things have no far level at all. "mid_12" is what wall 1 wears
in dress 2 (sidewalls.py)."""
import os
import pickle
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

import meshpack
from common import cache_path, log, write_pack
from kernel import CHOICE, CODE, codes

GROUPS = "homes shops farm industry ruins vehicles props country runs fallen".split()
# Triangles allowed at each level; the finest level that fits is taken.
MID = {"homes": 1500, "shops": 2000, "farm": 1300, "industry": 2200, "ruins": 2100, "vehicles": 360, "props": 260, "country": 1500, "runs": 140, "fallen": 6000}
FAR = {"homes": 210, "shops": 320, "farm": 180, "industry": 600, "ruins": 720, "vehicles": 160, "props": 130, "country": 420, "runs": 40, "fallen": 1200}
# Props that can still be made out beyond 100 m.
FAR_PROPS = {"lamp_street", "lamp_old", "bale_round", "bale_square", "container", "muck_heap", "coal_heap", "gravel_heap", "scrap_heap", "platform", "gate_field", "sign_road", "hay_feeder", "log_pile", "pipe_stack", "beam_stack", "container_stack", "container_pair", "semi_box", "semi_flat", "spoil_heap", "stone_blocks", "beam_row", "pipe_row", "coil_row", "billet_row",
              "lychgate", "steel_coils", "post_box", "crates", "barrels", "gravestone",
             "bandstand", "stall", "goal", "allotment_a", "allotment_b", "allotment_c"}
# These are many things in one.
MORE = {"semi_box": (260, 60), "semi_flat": (260, 60), "spoil_heap": (160, 70), "coil_row": (300, 264), "billet_row": (260, 180), "allotment_a": (1100, 160), "allotment_b": (1100, 160), "allotment_c": (1100, 160), "bandstand": (500, 240), "stall": (330, 240)}
# Things of the country that are props, not buildings: gone beyond 100 m unless named here.
COUNTRY_PROPS = {"light_string", "awning", "tent", "jetty", "rowing_boat", "sail_boat", "village_pump", "phone_box", "notice_board", "cafe_table", "flower_tub", "pumpkins", "road_works", "beehives", "orchard_set", "hop_row", "stooks", "windsock", "floodlight"}
MORE.update({n: (260, 90) for n in COUNTRY_PROPS})
FAR_PROPS |= {"light_string", "tent", "jetty", "rowing_boat", "sail_boat", "phone_box", "pumpkins", "hop_row", "stooks", "windsock", "floodlight", "road_works"}
# These turn, see WorldRotors.
RESIDENT = {"pylon", "pole_wood", "sails", "turbine_blades", "wheel_ring", "carousel_top"}
SEE_THROUGH = (CODE["WIRE"], CODE["MESH"])


def pick(m, limit):
    """Index list of the finest level within the limit, not counting what only some show."""
    always = m["U2"][:, 0] < CHOICE
    for l in m["lists"]:
        if 0 < np.count_nonzero(always[l[:, 0]]) <= limit:
            return l
    return min((l for l in m["lists"] if len(l)), key=len)


def tints(m):
    c = np.clip(np.column_stack([m["C"][:, :3] * 127.5, m["C"][:, 3] * 255]) + 0.5, 0, 255)
    glassy = codes(m["U2"]) == CODE["GLASS"]
    c[glassy, :3] = np.clip(m["C"][glassy, :3] * 255 + 0.5, 0, 255)
    return c.astype(np.uint8)


def part(m, tris, col):
    use, inv = np.unique(tris, return_inverse=True)
    f = np.float32
    uv2 = np.column_stack([codes(m["U2"][use]), m["U2"][use, 1]])
    return dict(pos=m["P"][use].astype(f), nrm=m["N"][use].astype(f), uv=m["UV"][use].astype(f), uv2=uv2.astype(f), tint=col[use], idx=inv.reshape(-1).astype(np.int32))


def main():
    arrays, total = {}, {}
    for g in GROUPS:
        kit = pickle.load(open(cache_path(f"kit_{g}.pkl"), "rb"))
        for name, m in kit.items():
            if name in RESIDENT:
                continue
            col = tints(m)
            code, choice = codes(m["U2"]), np.round(m["U2"][:, 0]).astype(int) // CHOICE
            for level, limit in zip(("mid", "far"), MORE.get(name, (MID[g], FAR[g]))):
                if level == "far" and (g == "props" or name in COUNTRY_PROPS) and name not in FAR_PROPS:
                    continue
                tris = np.asarray(pick(m, limit)).reshape(-1, 3)
                lace, only = np.isin(code[tris[:, 0]], SEE_THROUGH), choice[tris[:, 0]]
                # Dresses of side walls by wall and dress; StructureBuilder takes the one that is worn.
                worn = [(f"{level}_{(c - 1) // 4}{(c - 1) % 4}", tris[only == c]) for c in np.unique(only) if c]
                for tag, t in [(level, tris[~lace & (only == 0)]), (level + "_lace", tris[lace & (only == 0)])] + worn:
                    if len(t):
                        for k, v in part(m, t, col).items():
                            arrays[f"{name}/{tag}/{k}"] = v
                        a = total.setdefault((g, tag.split("_")[0] + ("_lace" if tag.endswith("lace") else " dress" if "_" in tag else "")), [0, 0, 0])
                        a[0] += 1; a[1] += len(t); a[2] += len(np.unique(t))
    for k, v in total.items():
        log("levels", *k, "models", v[0], "triangles", v[1], "mean", v[1] // v[0], "vertices", v[2])
    write_pack(cache_path("kit_parts.pack"), arrays, dict(target="res://models/world/kit/parts.res"), level=3)
    meshpack.run_pack("parts", "kit_parts")


if __name__ == "__main__":
    main()
