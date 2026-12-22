extends Node
## User settings (autoload "Settings"): storage, quality presets, application of
## engine-level options. Subsystems read their own keys and react to
## Events.settings_changed(section).

const PATH := "user://settings.cfg"

enum Quality { LOW, MEDIUM, HIGH, ULTRA, CUSTOM }

const PRESETS: Dictionary[int, Dictionary] = {
	Quality.LOW: {
		&"render_scale": 0.67, &"upscaler": 1, &"aa": 1, &"shadows": 0, &"volumetrics": 0,
		&"ssao": false, &"ssil": false, &"ssr": false, &"gi": false, &"glow": true,
		&"clouds": 0, &"view_distance": 0.55, &"vegetation": 0.35, &"crowd": 0.45, &"particles": 0.4,
	},
	Quality.MEDIUM: {
		&"render_scale": 0.85, &"upscaler": 1, &"aa": 2, &"shadows": 1, &"volumetrics": 1,
		&"ssao": true, &"ssil": false, &"ssr": false, &"gi": false, &"glow": true,
		&"clouds": 1, &"view_distance": 0.8, &"vegetation": 0.65, &"crowd": 0.7, &"particles": 0.7,
	},
	Quality.HIGH: {
		&"render_scale": 1.0, &"upscaler": 0, &"aa": 3, &"shadows": 2, &"volumetrics": 2,
		&"ssao": true, &"ssil": false, &"ssr": true, &"gi": false, &"glow": true,
		&"clouds": 2, &"view_distance": 1.0, &"vegetation": 1.0, &"crowd": 1.0, &"particles": 1.0,
	},
	Quality.ULTRA: {
		&"render_scale": 1.0, &"upscaler": 0, &"aa": 3, &"shadows": 3, &"volumetrics": 3,
		&"ssao": true, &"ssil": true, &"ssr": true, &"gi": true, &"glow": true,
		&"clouds": 3, &"view_distance": 1.4, &"vegetation": 1.3, &"crowd": 1.0, &"particles": 1.0,
	},
}

const DEFAULTS: Dictionary[StringName, Dictionary] = {
	&"graphics": {
		&"quality": Quality.HIGH, &"window_mode": 0, &"vsync": true, &"fps_limit": 0,
		&"fov": 75.0, &"brightness": 1.0,
	},
	&"audio": {
		&"master": 0.9, &"music": 0.7, &"ambience": 0.9, &"machines": 1.0, &"crowd": 0.9,
		&"effects": 0.9, &"interface": 0.7,
	},
	&"controls": {
		&"mouse_sensitivity": 0.22, &"stick_sensitivity": 2.4, &"invert_y": false,
		&"toggle_crouch": true, &"toggle_sprint": false,
	},
	&"gameplay": {
		&"camera_shake": 1.0, &"head_bob": 0.8, &"captions": true, &"caption_size": 1, &"reduce_flashes": false,
		&"crosshair": true,
	},
	# Action name to {"desk": text, "pad": text}; empty while nothing was rebound.
	&"bindings": {},
}

## Lowest and highest accepted value. A damaged or hand-edited file can hold
## anything, and several of these are used as list positions. Volumes are 0..1.
const LIMITS: Dictionary[StringName, Vector2] = {
	&"quality": Vector2(0, 4), &"window_mode": Vector2(0, 2), &"fps_limit": Vector2(0, 360),
	&"fov": Vector2(60, 105), &"brightness": Vector2(0.6, 1.6), &"render_scale": Vector2(0.5, 1.5),
	&"upscaler": Vector2(0, 2), &"aa": Vector2(0, 3), &"shadows": Vector2(0, 3), &"volumetrics": Vector2(0, 3),
	&"clouds": Vector2(0, 3), &"view_distance": Vector2(0.4, 1.6), &"vegetation": Vector2(0.0, 1.5),
	&"crowd": Vector2(0.2, 1.0), &"particles": Vector2(0.2, 1.0),
	&"mouse_sensitivity": Vector2(0.02, 1.0), &"stick_sensitivity": Vector2(0.5, 6.0),
	&"camera_shake": Vector2(0, 1), &"head_bob": Vector2(0, 1), &"caption_size": Vector2(0, 2),
}

## Where the settings live. Tests point it somewhere else.
var path := PATH

var _values: Dictionary[StringName, Dictionary] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	PlayerControls.setup()
	load_settings()
	apply_all.call_deferred()


func get_value(section: StringName, key: StringName) -> Variant:
	return _values[section].get(key)


## Graphics shortcut, e.g. Settings.gfx(&"vegetation").
func gfx(key: StringName) -> Variant:
	return _values[&"graphics"].get(key)


func set_value(section: StringName, key: StringName, value: Variant) -> void:
	value = _limited(section, key, value)
	if _values[section].get(key) == value:
		return
	_values[section][key] = value
	if section == &"graphics" and PRESETS[Quality.HIGH].has(key):
		_values[section][&"quality"] = Quality.CUSTOM
	apply(section)


func set_quality(quality: Quality) -> void:
	_values[&"graphics"][&"quality"] = quality
	if PRESETS.has(quality):
		_values[&"graphics"].merge(PRESETS[quality], true)
	apply(&"graphics")


func reset_section(section: StringName) -> void:
	_values[section] = DEFAULTS[section].duplicate(true)
	if section == &"graphics":
		_values[section].merge(PRESETS[Quality.HIGH], true)
	apply(section)


func load_settings() -> void:
	for section: StringName in DEFAULTS:
		_values[section] = DEFAULTS[section].duplicate(true)
	_values[&"graphics"].merge(PRESETS[Quality.HIGH], true)
	var file := ConfigFile.new()
	if not FileAccess.file_exists(path) or file.load(path) != OK:
		return
	for section: StringName in DEFAULTS:
		if not file.has_section(section):
			continue
		var known: Dictionary = _values[section]
		for text: String in file.get_section_keys(section):
			var key := StringName(text)
			var value: Variant = file.get_value(section, text)
			if section == &"bindings":
				if PlayerControls.actions().has(key) and value is Dictionary:
					known[key] = value
			# Ignore keys from other versions and values of the wrong type.
			elif known.has(key) and typeof(value) == typeof(known[key]):
				known[key] = _limited(section, key, value)


func save_settings() -> void:
	var file := ConfigFile.new()
	for section: StringName in _values:
		for key: StringName in _values[section]:
			file.set_value(section, key, _values[section][key])
	if file.save(path) != OK:
		push_warning("Settings could not be saved to %s." % path)


## Moves an action to another key or button and applies it at once.
func rebind(action: StringName, event: InputEvent) -> void:
	_values[&"bindings"] = PlayerControls.rebind(_values[&"bindings"], action, event)
	apply(&"bindings")


func apply_all() -> void:
	for section: StringName in DEFAULTS:
		apply(section)


func apply(section: StringName) -> void:
	match section:
		&"graphics":
			_apply_graphics()
		&"audio":
			_apply_audio()
		&"bindings":
			PlayerControls.apply(_values[&"bindings"])
	Events.settings_changed.emit(section)


static func _limited(section: StringName, key: StringName, value: Variant) -> Variant:
	var limit: Vector2 = Vector2(0, 1) if section == &"audio" else LIMITS.get(key, Vector2.INF)
	if limit == Vector2.INF or not (value is int or value is float):
		return value
	if value is float:
		return clampf(value, limit.x, limit.y) if is_finite(value) else limit.x
	return clampi(value, int(limit.x), int(limit.y))


func _apply_graphics() -> void:
	var g: Dictionary = _values[&"graphics"]
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_WINDOWED
		match int(g[&"window_mode"]):
			1:
				mode = DisplayServer.WINDOW_MODE_FULLSCREEN
			2:
				mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if DisplayServer.window_get_mode() != mode and not OS.has_feature("editor_hint"):
			DisplayServer.window_set_mode(mode)
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if g[&"vsync"] else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(g[&"fps_limit"])
	var viewport := get_viewport()
	if viewport == null:
		return
	viewport.scaling_3d_scale = float(g[&"render_scale"])
	viewport.scaling_3d_mode = [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2][int(g[&"upscaler"])]
	viewport.use_taa = int(g[&"aa"]) == 3 and int(g[&"upscaler"]) != 2
	viewport.screen_space_aa = [Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, Viewport.SCREEN_SPACE_AA_SMAA, Viewport.SCREEN_SPACE_AA_DISABLED][int(g[&"aa"])]
	var shadow := int(g[&"shadows"])
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 8192][shadow], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][shadow])
	viewport.positional_shadow_atlas_size = [1024, 2048, 4096, 4096][shadow]
	viewport.mesh_lod_threshold = [3.0, 1.8, 1.0, 0.7][shadow]


func _apply_audio() -> void:
	var a: Dictionary = _values[&"audio"]
	var buses: Dictionary[StringName, StringName] = {
		&"master": &"Master", &"music": &"Music", &"ambience": &"Ambience", &"machines": &"Machines",
		&"crowd": &"Crowd", &"effects": &"Effects", &"interface": &"Interface",
	}
	for key: StringName in buses:
		var bus := AudioServer.get_bus_index(buses[key])
		if bus >= 0:
			var level := clampf(float(a[key]), 0.0, 1.0)
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(level * level, 0.00001)))
			AudioServer.set_bus_mute(bus, level <= 0.001)
