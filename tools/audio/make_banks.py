"""Write the sound banks and the import settings of every loop.

Run after the make_*.py scripts. One table says how each sound id plays.
"""
import glob
import os

from loops import LOOPS
from synth import AUDIO, ROOT


# Levels are set for the loudest 0.4 s of a sound as it reaches the ear (LUFS): steps of the player -30, people
# talking -30, a scream beside you -16, a tree that breaks at 20 m -11, a strike at 180 m -6, the machine's foot at 60 m
# -8 and its horn at 100 m -2. tools/common/listen.sh records and measures what comes out.
# id: (files, bus, volume dB, unit size m, max distance m, {other fields})
ENVIRONMENT = {
    "wind_calm": ("weather/wind_calm", "Weather", 0, 10, 100, {}),
    "wind_gust": ("weather/wind_gust", "Weather", 0, 10, 100, {}),
    "wind_gale": ("weather/wind_gale", "Weather", -5, 10, 100, {}),
    "wind_trees": ("weather/wind_trees", "Weather", -5, 10, 100, {}),
    "wind_wires": ("weather/wind_wires", "Weather", 0, 10, 100, {}),
    "leaves_rustle": ("weather/leaves_rustle", "Weather", -3, 6, 60, {}),
    "rain_light": ("weather/rain_light", "Weather", 0, 10, 100, {}),
    "rain_heavy": ("weather/rain_heavy", "Weather", -4, 10, 100, {}),
    "rain_roof": ("weather/rain_roof", "Weather", 0, 10, 100, {}),
    "lightning_crack": ("weather/lightning_crack_*", "Thunder", 10, 170, 1400, {"near_db": 6.0, "travel_delay": True, "distance_cutoff_hz": 14000, "max_voices": 3, "priority": 9, "pitch_jitter": 0.06}),
    "thunder_close": ("weather/thunder_close_*", "Thunder", -1, 260, 3000, {"near_db": 6.0, "travel_delay": True, "distance_cutoff_hz": 9000, "max_voices": 2, "priority": 9, "pitch_jitter": 0.07, "caption": "[thunder cracks overhead]"}),
    "thunder_mid": ("weather/thunder_mid_*", "Thunder", 6, 900, 8000, {"near_db": 6.0, "travel_delay": True, "distance_cutoff_hz": 6000, "max_voices": 4, "priority": 8, "pitch_jitter": 0.08, "caption": "[thunder rolls across the valley]"}),
    "thunder_far": ("weather/thunder_far_*", "Thunder", 4, 2600, 30000, {"near_db": 6.0, "travel_delay": True, "distance_cutoff_hz": 3000, "max_voices": 3, "priority": 7, "pitch_jitter": 0.08, "caption": "[distant thunder]"}),
    "birds_day": ("nature/birds_day", "Ambience", -6, 10, 100, {}),
    "insects_night": ("nature/insects_night", "Ambience", 0, 10, 100, {}),
    "river": ("nature/river", "Ambience", -6, 12, 170, {"distance_cutoff_hz": 6500}),
    "stream": ("nature/stream", "Ambience", -3, 7, 90, {"distance_cutoff_hz": 8000}),
    "lake": ("nature/lake", "Ambience", -6, 9, 80, {"distance_cutoff_hz": 6000}),
    "bird_call": ("nature/warbler_* nature/thrush_* nature/finch_*", "Ambience", -12, 12, 160, {"max_voices": 3, "priority": 2, "distance_cutoff_hz": 9000, "muffled": True}),
    "dove_call": ("nature/dove_*", "Ambience", -11, 16, 220, {"max_voices": 1, "priority": 2, "muffled": True}),
    "crow_call": ("nature/crow_*", "Ambience", -8, 20, 400, {"max_voices": 3, "priority": 3, "pitch_jitter": 0.1}),
    "flock_rise": ("nature/flock_rise_*", "Ambience", -3, 25, 320, {"max_voices": 2, "priority": 4, "distance_cutoff_hz": 6000, "muffled": True, "caption": "[a flock of rooks takes off]"}),
    "owl_call": ("nature/owl_*", "Ambience", -11, 22, 420, {"max_voices": 1, "priority": 3, "caption": "[an owl calls]"}),
    "traffic": ("places/traffic", "Ambience", 0, 10, 100, {}),
    "ironworks": ("places/ironworks", "Ambience", -8, 70, 1100, {"distance_cutoff_hz": 2600}),
    "fair_organ": ("places/fair_organ", "Ambience", -7, 13, 420, {"near_db": 0.0, "distance_cutoff_hz": 5200, "caption": "[a fairground organ]"}),
    "siren_town": ("places/siren", "Effects", -1, 200, 3600, {"distance_cutoff_hz": 2400, "max_voices": 2, "priority": 8, "caption": "[a siren winds up over the town]", "volume_jitter_db": 0, "pitch_jitter": 0.02}),
    "bell_church": ("places/bell_*", "Ambience", -4, 110, 2600, {"travel_delay": True, "distance_cutoff_hz": 3500, "max_voices": 3, "priority": 6, "pitch_jitter": 0.0, "caption": "[a church bell]"}),
    "ground_tremor": ("places/tremor_*", "Effects", 2, 60, 900, {"max_voices": 1, "priority": 7, "caption": "[the ground shivers]"}),
    "tree_break": ("breakage/tree_break_*", "Effects", 3, 22, 700, {"distance_cutoff_hz": 4500, "max_voices": 4, "priority": 6, "pitch_jitter": 0.09, "muffled": True, "caption": "[a tree breaks]"}),
    "glass_break": ("breakage/glass_break_*", "Effects", -4, 14, 260, {"distance_cutoff_hz": 9000, "max_voices": 4, "priority": 5, "pitch_jitter": 0.08, "muffled": True, "caption": "[glass breaks]"}),
    "house_collapse": ("breakage/house_collapse_*", "Effects", 5, 45, 1100, {"travel_delay": True, "distance_cutoff_hz": 2800, "max_voices": 3, "priority": 7, "pitch_jitter": 0.08, "caption": "[a house comes down]"}),
    "radio_static": ("places/static", "Effects", -4, 3, 30, {}),
    "radio_calm": ("radio/line_1 radio/line_2 radio/line_3", "Effects", -3, 3, 30, {"pitch_jitter": 0.03}),
    "radio_broken": ("radio/line_4 radio/line_5 radio/line_6", "Effects", -3, 3, 30, {"pitch_jitter": 0.04}),
    "radio_lost": ("radio/line_7 radio/line_8", "Effects", -3, 3, 30, {"pitch_jitter": 0.05}),
}
CROWD = {
    "crowd_murmur": ("crowd/murmur", "Crowd", -6, 16, 170, {"near_db": 0.0, "distance_cutoff_hz": 4200, "caption": "[people talking]"}),
    "crowd_uneasy": ("crowd/uneasy", "Crowd", -4, 22, 260, {"near_db": 0.0, "distance_cutoff_hz": 4500, "caption": "[uneasy voices]"}),
    "crowd_panic": ("crowd/panic", "Crowd", -1, 34, 620, {"distance_cutoff_hz": 5000, "priority": 7, "caption": "[a crowd panicking]"}),
    "civilian_gasp": ("crowd/gasp_*", "Crowd", -8, 5, 45, {"max_voices": 5, "priority": 4, "pitch_jitter": 0.09}),
    "civilian_shout": ("crowd/shout_*", "Crowd", -6, 15, 300, {"max_voices": 6, "priority": 5, "pitch_jitter": 0.1, "distance_cutoff_hz": 4500}),
    "civilian_dissolve": ("crowd/dissolve_*", "Crowd", -2, 15, 260, {"max_voices": 5, "priority": 7, "pitch_jitter": 0.08, "distance_cutoff_hz": 9000, "caption": "[a rush of rising light]"}),
}
SURFACES = ["grass", "dirt", "gravel", "asphalt", "concrete", "wood", "forest", "water", "carpet", "tile"]
PLAYER = {
    "cloth": ("player/cloth_*", "Effects", -8, 2, 12, {}),
    "jump": ("player/jump_*", "Effects", -4, 3, 20, {}),
    "land": ("player/land_[0-9]", "Effects", -3, 3, 30, {}),
    "land_hard": ("player/land_hard_*", "Effects", 0, 4, 40, {}),
    "heartbeat": ("player/heartbeat", "Effects", -4, 2, 10, {"volume_jitter_db": 0.3, "pitch_jitter": 0.02, "max_voices": 2}),
    "flashlight_on": ("player/light_on", "Effects", 0, 2, 15, {}),
    "flashlight_off": ("player/light_off", "Effects", 0, 2, 15, {}),
    "binoculars": ("player/glasses_up", "Effects", 0, 2, 15, {}),
    "pick_up": ("player/pick_up", "Effects", 0, 2, 15, {}),
    "map_open": ("player/map_open", "Interface", 0, 2, 15, {}),
    "map_close": ("player/map_close", "Interface", 0, 2, 15, {}),
    "flare_ignite": ("player/flare_ignite", "Effects", -5, 14, 260, {"caption": "[a flare catches]"}),
    "flare_loop": ("player/flare_loop", "Effects", -6, 9, 160, {}),
    "flare_throw": ("player/flare_throw", "Effects", 0, 2, 15, {}),
    "player_shout": ("player/shout_*", "Effects", -4, 14, 300, {"pitch_jitter": 0.03}),
}
for breath in ["calm_in", "calm_out", "run_in", "run_out", "tired_in", "tired_out"]:
    PLAYER["breath_" + breath] = (f"player/breath_{breath}_*", "Effects", 0, 2, 10, {"volume_jitter_db": 1.5})
for surface in SURFACES:
    PLAYER["footstep_" + surface] = (f"steps/walk_{surface}_*", "Effects", -7, 3.2, 38, {"max_voices": 10, "priority": 3, "volume_jitter_db": 2.0, "pitch_jitter": 0.07})
    PLAYER["run_" + surface] = (f"steps/run_{surface}_*", "Effects", -3, 4.5, 60, {"max_voices": 12, "priority": 3, "volume_jitter_db": 2.0, "pitch_jitter": 0.07})
INTERFACE = {
    "ui_" + name: (f"interface/{name}", "Interface", 0, 10, 100, {"volume_jitter_db": 0.5, "pitch_jitter": 0.015})
    for name in ["hover", "press", "back", "slide", "open", "start", "notice", "urgent", "objective", "reject"]
} | {
    name: (f"interface/{name}", "Interface", 0, 10, 100, {"volume_jitter_db": 0.0, "pitch_jitter": 0.0}) for name in ["mode_open", "mode_human", "mode_tripod"]
}
# Doors are heard through a house, cupboards in a room.
HOUSES = {
    "door_open": ("houses/door_open_*", "Effects", -8, 2.5, 32, {}),
    "door_close": ("houses/door_close_*", "Effects", -5, 3, 48, {"pitch_jitter": 0.06}),
    "door_locked": ("houses/door_locked_*", "Effects", -6, 2.5, 30, {}),
    "cupboard_open": ("houses/cupboard_open_*", "Effects", -6, 2, 20, {}),
    "cupboard_close": ("houses/cupboard_close_*", "Effects", -6, 2, 24, {}),
    "drawer_open": ("houses/drawer_open_*", "Effects", -8, 2, 20, {}),
    "switch_click": ("houses/switch_click_*", "Effects", -4, 1.6, 15, {}),
    "tap_water": ("houses/tap_water_*", "Effects", -5, 2, 20, {}),
    "toilet_flush": ("houses/toilet_flush", "Effects", -7, 2.5, 26, {"caption": "[water rushes in the pipes]"}),
    "clock_tick": ("houses/clock_tick", "Effects", -2, 1.6, 10, {"priority": 2}),
    "fridge_hum": ("houses/fridge_hum", "Effects", -8, 1.5, 9, {"priority": 2}),
    "tv_static": ("houses/tv_static", "Effects", -9, 2, 16, {}),
    "radio_murmur": ("houses/radio_murmur", "Effects", 0, 2, 20, {"max_voices": 1, "caption": "[a voice on the radio, too far away]"}),
    "stair_creak": ("houses/stair_creak_*", "Effects", -9, 2.5, 24, {"pitch_jitter": 0.1, "volume_jitter_db": 2.5}),
    "curtain": ("houses/curtain_*", "Effects", -6, 2, 18, {}),
    "sofa_sit": ("houses/sofa_sit_*", "Effects", -5, 2, 16, {}),
    "window_rattle": ("houses/window_rattle_*", "Effects", -6, 4, 40, {"max_voices": 4, "pitch_jitter": 0.1, "caption": "[the windows rattle]"}),
    "house_burning": ("houses/house_burning", "Effects", 2, 12, 280, {"distance_cutoff_hz": 3500, "max_voices": 3, "caption": "[a house is burning]"}),
}
# Loops of a car get their loudness from its driver, twenty times a second.
CARS = {
    f"engine_{kind}{pull}_loop": (f"cars/engine_{kind}{pull}_loop", "Effects", -6, unit, 260, {"distance_cutoff_hz": 2600, "priority": 7})
    for kind, unit in (("car", 5.0), ("van", 6.0), ("diesel", 7.5)) for pull in ("", "_load")
} | {
    "engine_start": ("cars/engine_start_*", "Effects", -4, 5, 120, {"pitch_jitter": 0.03, "caption": "[an engine starts]"}),
    "engine_fail": ("cars/engine_fail_*", "Effects", -4, 5, 110, {"pitch_jitter": 0.03, "caption": "[an engine turns over and does not start]"}),
    "engine_stop": ("cars/engine_stop_*", "Effects", -5, 5, 90, {}),
    "tyre_roll_asphalt": ("cars/tyre_roll_asphalt", "Effects", -10, 4, 110, {"distance_cutoff_hz": 3500}),
    "tyre_roll_gravel": ("cars/tyre_roll_gravel", "Effects", -10, 4, 110, {"distance_cutoff_hz": 4500}),
    "tyre_roll_grass": ("cars/tyre_roll_grass", "Effects", -10, 4, 90, {"distance_cutoff_hz": 3500}),
    "tyre_skid": ("cars/tyre_skid", "Effects", -8, 7, 220, {"distance_cutoff_hz": 4500}),
    "tyre_skid_loose": ("cars/tyre_skid_loose", "Effects", -8, 6, 150, {"distance_cutoff_hz": 4500}),
    "car_wind": ("cars/car_wind", "Effects", -12, 3, 24, {"priority": 3}),
    "car_door_open": ("cars/car_door_open_*", "Effects", -7, 3, 45, {}),
    "car_door_close": ("cars/car_door_close_*", "Effects", -4, 3.5, 70, {}),
    "car_horn_a": ("cars/horn_a", "Effects", -2, 15, 460, {"volume_jitter_db": 0.0, "pitch_jitter": 0.0, "distance_cutoff_hz": 3500, "caption": "[a car horn]"}),
    "car_horn_b": ("cars/horn_b", "Effects", 0, 18, 560, {"volume_jitter_db": 0.0, "pitch_jitter": 0.0, "distance_cutoff_hz": 3200, "caption": "[a deep car horn]"}),
    "car_horn_c": ("cars/horn_c", "Effects", -4, 12, 360, {"volume_jitter_db": 0.0, "pitch_jitter": 0.0, "distance_cutoff_hz": 4000, "caption": "[a small car horn]"}),
    "handbrake": ("cars/handbrake", "Effects", -8, 1.8, 14, {}),
    "gear_shift": ("cars/gear_shift_*", "Effects", 0, 2, 16, {}),
    "indicator": ("cars/indicator", "Effects", 0, 1.8, 12, {"volume_jitter_db": 0.0, "pitch_jitter": 0.0}),
    "car_crash_light": ("cars/car_crash_light_*", "Effects", -2, 7, 200, {"pitch_jitter": 0.08, "distance_cutoff_hz": 4500, "caption": "[metal on metal]"}),
    "car_crash_heavy": ("cars/car_crash_heavy_*", "Effects", 2, 16, 620, {"pitch_jitter": 0.06, "distance_cutoff_hz": 3500, "travel_delay": True, "max_voices": 3, "priority": 8, "caption": "[a car crashes]"}),
    "car_scrape": ("cars/car_scrape_*", "Effects", -5, 6, 130, {"pitch_jitter": 0.08}),
    "car_splash": ("cars/car_splash_*", "Effects", -4, 6, 130, {"pitch_jitter": 0.07}),
    "suspension_knock": ("cars/suspension_knock_*", "Effects", -7, 3, 45, {"pitch_jitter": 0.1, "volume_jitter_db": 2.0}),
}
_HORN = {"travel_delay": True, "distance_cutoff_hz": 2400, "max_voices": 3, "priority": 10, "volume_jitter_db": 0.0, "pitch_jitter": 0.0}
# Heard from sixty metres behind the machine that is led, and from every street of the valley.
MACHINE = {
    "horn_call": ("machine/horn_call", "Machines", 5, 330, 8000, _HORN | {"caption": "[its horn: a call]"}),
    "horn_gather": ("machine/horn_gather", "Machines", 5, 330, 8000, _HORN | {"caption": "[its horn: gather]"}),
    "horn_warning": ("machine/horn_warning", "Machines", 5, 330, 8000, _HORN | {"caption": "[its horn: a warning]"}),
    "horn_long": ("machine/horn_long", "Machines", 6, 360, 8000, _HORN | {"caption": "[its horn: one long note]"}),
    "horn_answer": ("machine/horn_answer_*", "Machines", 4, 700, 9000, _HORN | {"distance_cutoff_hz": 1800, "caption": "[another machine answers]"}),
    "scan_pulse": ("machine/scan_pulse", "Machines", 2, 70, 1200, {"distance_cutoff_hz": 6000, "max_voices": 2, "priority": 8, "pitch_jitter": 0.02}),
    "scan_hit": ("machine/scan_hit", "Machines", 0, 80, 700, {"distance_cutoff_hz": 8000, "max_voices": 5, "pitch_jitter": 0.0}),
    "lamp_switch": ("machine/lamp_switch_*", "Machines", 0, 60, 700, {"distance_cutoff_hz": 5000, "max_voices": 2, "priority": 6}),
    "stomp": ("machine/stomp_*", "Machines", 6, 90, 3200, {"travel_delay": True, "distance_cutoff_hz": 2600, "max_voices": 2, "priority": 9, "caption": "[a foot comes down with all its weight]"}),
    "stride_wind": ("machine/stride_wind", "Machines", 1, 70, 900, {"distance_cutoff_hz": 3000, "max_voices": 2, "priority": 6}),
    "weapon_ready": ("machine/weapon_ready", "Machines", 0, 70, 700, {"distance_cutoff_hz": 5000, "max_voices": 1, "pitch_jitter": 0.0}),
    "weapon_refused": ("machine/weapon_refused", "Interface", 0, 10, 100, {"max_voices": 2, "pitch_jitter": 0.03}),
    "machine_wake": ("machine/machine_wake", "Machines", 4, 80, 2200, {"travel_delay": True, "distance_cutoff_hz": 3000, "max_voices": 2, "priority": 9, "caption": "[something enormous wakes]"}),
}
FIELDS = {"near_db": 3.0, "volume_jitter_db": 1.0, "pitch_jitter": 0.05, "distance_cutoff_hz": 5000.0, "travel_delay": False, "max_voices": 6, "priority": 5, "caption": "", "muffled": False}


# Bytes from which a single recording stays on the disk until it is wanted.
ON_DEMAND = 120_000


def find(patterns):
    found = []
    for pattern in patterns.split():
        found += sorted(glob.glob(os.path.join(AUDIO, pattern + ".ogg")))
    assert found, f"no files for {patterns}"
    return found


def write_bank(name, table):
    ids, external, entries = {}, [], []
    for sound, (patterns, bus, volume, unit, reach, extra) in table.items():
        streams = []
        files = find(patterns)
        # A long loop is only named; the game reads it when it is wanted.
        on_demand = f"res://{os.path.relpath(files[0], ROOT)}" if len(files) == 1 and os.path.getsize(files[0]) > ON_DEMAND else ""
        for path in ([] if on_demand else files):
            if path not in ids:
                ids[path] = f"s{len(ids) + 1}"
                external.append(f'[ext_resource type="AudioStream" path="res://{os.path.relpath(path, ROOT)}" id="{ids[path]}"]')
            streams.append(f'ExtResource("{ids[path]}")')
        source = f'loop_file = "{on_demand}"' if on_demand else f'streams = Array[AudioStream]([{", ".join(streams)}])'
        lines = [f'[sub_resource type="Resource" id="{sound}"]', 'script = ExtResource("entry")', source, f"volume_db = {float(volume)}", f'bus = &"{bus}"',
                 f"unit_size = {float(unit)}", f"max_distance = {float(reach)}"]
        loop = patterns.split()[0] in LOOPS or any(p.endswith("*") and patterns.startswith(p[:-1]) for p in LOOPS)
        if loop:
            extra = {"volume_jitter_db": 0.0, "pitch_jitter": 0.0} | extra
        for key, value in extra.items():
            if value != FIELDS[key]:
                lines.append(f"{key} = " + (f'"{value}"' if isinstance(value, str) else str(value).lower() if isinstance(value, bool) else str(value if isinstance(FIELDS[key], int) else float(value))))
        entries.append("\n".join(lines))
    head = [f"[gd_resource type=\"Resource\" script_class=\"SoundBank\" load_steps={len(external) + len(entries) + 3} format=3]", "",
            '[ext_resource type="Script" path="res://scripts/systems/sound_bank.gd" id="bank"]',
            '[ext_resource type="Script" path="res://scripts/systems/sound_entry.gd" id="entry"]'] + external
    body = ",\n".join(f'&"{sound}": SubResource("{sound}")' for sound in table)
    text = "\n".join(head) + "\n\n" + "\n\n".join(entries) + "\n\n[resource]\nscript = ExtResource(\"bank\")\nentries = Dictionary[StringName, ExtResource(\"entry\")]({\n" + body + "\n})\n"
    os.makedirs(os.path.join(AUDIO, "banks"), exist_ok=True)
    with open(os.path.join(AUDIO, "banks", name + ".tres"), "w") as f:
        f.write(text)
    print(name, len(table), "ids", len(external), "files")


def mark_loops():
    for pattern in LOOPS:
        for path in glob.glob(os.path.join(AUDIO, pattern + ".ogg")):
            target = path + ".import"
            if os.path.exists(target):
                text = open(target).read().replace("loop=false", "loop=true")
            else:
                text = f'[remap]\n\nimporter="oggvorbisstr"\ntype="AudioStreamOggVorbis"\n\n[deps]\n\nsource_file="res://{os.path.relpath(path, ROOT)}"\n\n[params]\n\nloop=true\nloop_offset=0.0\nbpm=0.0\nbeat_count=0\nbar_beats=4\n'
            open(target, "w").write(text)


mark_loops()
write_bank("environment", ENVIRONMENT)
write_bank("crowd", CROWD)
write_bank("player", PLAYER)
write_bank("interface", INTERFACE)
write_bank("houses", HOUSES)
write_bank("cars", CARS)
write_bank("machine", MACHINE)
