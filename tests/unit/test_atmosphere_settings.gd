extends TestCase
## Settings survive a round trip, and nothing in a damaged file can break them.

const FILE := "user://test_settings.cfg"

var _before: Dictionary


func before_each() -> void:
	_before = (Settings.get(&"_values") as Dictionary).duplicate(true)
	Settings.path = FILE
	DirAccess.remove_absolute(FILE)


func after_each() -> void:
	DirAccess.remove_absolute(FILE)
	Settings.path = Settings.PATH
	Settings.set(&"_values", _before)
	Settings.apply_all()


func _write(text: String) -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_round_trip() -> void:
	Settings.set_quality(Settings.Quality.LOW)
	Settings.set_value(&"graphics", &"fov", 92.0)
	Settings.set_value(&"audio", &"music", 0.35)
	Settings.set_value(&"controls", &"invert_y", true)
	Settings.set_value(&"gameplay", &"caption_size", 2)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	Settings.rebind(&"flare", key)
	Settings.save_settings()
	for section: StringName in Settings.DEFAULTS:
		Settings.reset_section(section)
	check_near(Settings.get_value(&"audio", &"music"), 0.7, 0.001, "reset brings back the default")
	Settings.load_settings()
	Settings.apply_all()
	check_eq(Settings.gfx(&"quality"), Settings.Quality.LOW, "quality")
	check_eq(Settings.gfx(&"clouds"), 0, "a preset's detail")
	check_near(Settings.get_value(&"graphics", &"fov"), 92.0, 0.001, "field of view")
	check_near(Settings.get_value(&"audio", &"music"), 0.35, 0.001, "music volume")
	check_eq(Settings.get_value(&"controls", &"invert_y"), true, "invert")
	check_eq(Settings.get_value(&"gameplay", &"caption_size"), 2, "caption size")
	check(InputMap.event_is_action(key, &"flare"), "the rebound key works again after loading")


func test_presets_cover_every_detail() -> void:
	for quality: int in Settings.PRESETS:
		Settings.set_quality(quality)
		check_eq(Settings.gfx(&"quality"), quality, "preset is remembered")
		for key: StringName in Settings.PRESETS[quality]:
			check_eq(Settings.gfx(key), Settings.PRESETS[quality][key], "%s in preset %d" % [key, quality])
	Settings.set_value(&"graphics", &"glow", false)
	check_eq(Settings.gfx(&"quality"), Settings.Quality.CUSTOM, "changing one detail makes it custom")


func test_values_stay_inside_limits() -> void:
	Settings.set_value(&"graphics", &"fov", 900.0)
	check(Settings.gfx(&"fov") <= 105.0, "field of view has an upper limit")
	Settings.set_value(&"graphics", &"shadows", 77)
	check(int(Settings.gfx(&"shadows")) <= 3, "list positions stay in the list")
	Settings.set_value(&"audio", &"master", -4.0)
	check_near(Settings.get_value(&"audio", &"master"), 0.0, 0.0001, "volume has a lower limit")
	Settings.set_value(&"graphics", &"brightness", NAN)
	check(is_finite(Settings.gfx(&"brightness")), "not-a-number is refused")


func test_damaged_files() -> void:
	var damaged: Array[String] = [
		"", "\u0000\u0001 garbage [[[", "[graphics", "[graphics]\nfov=",
		"[graphics]\nfov=\"wide\"\nshadows=-9\nclouds=400\nquality=\"best\"\nunknown=3\n",
		"[audio]\nmaster=nan\nmusic=inf\n[controls]\nmouse_sensitivity=[]\n",
		"[bindings]\nflare=5\nnot_an_action={\"desk\": \"K\"}\njump={\"desk\": 12, \"pad\": \"nonsense\"}\n",
	]
	for text: String in damaged:
		_write(text)
		Settings.load_settings()
		Settings.apply_all()
		var fov := float(Settings.gfx(&"fov"))
		check(fov >= 60.0 and fov <= 105.0, "field of view is usable after %s" % text.c_escape().left(40))
		check(int(Settings.gfx(&"clouds")) in [0, 1, 2, 3], "clouds is a list position")
		check(int(Settings.gfx(&"shadows")) in [0, 1, 2, 3], "shadows is a list position")
		var master := float(Settings.get_value(&"audio", &"master"))
		check(master >= 0.0 and master <= 1.0, "volume is 0..1")
		check(Settings.get_value(&"controls", &"mouse_sensitivity") is float, "types are kept")
		check(not InputMap.action_get_events(&"jump").is_empty(), "jump still has a key")
	check_eq(Settings.get_value(&"graphics", &"unknown"), null, "unknown keys are dropped")


func test_missing_file_gives_defaults() -> void:
	Settings.set_value(&"gameplay", &"captions", false)
	Settings.load_settings()
	check_eq(Settings.get_value(&"gameplay", &"captions"), true, "captions default to on")


func test_rebinding_moves_a_key() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	Settings.rebind(&"flare", key)
	check(InputMap.event_is_action(key, &"flare"), "F throws a flare")
	check(not InputMap.event_is_action(key, &"flashlight"), "F no longer switches the lamp")
	Settings.reset_section(&"bindings")
	check(InputMap.event_is_action(key, &"flashlight"), "reset gives F back to the lamp")
	for action: StringName in PlayerControls.actions():
		check(InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty(), "%s has a key" % action)
