extends Node
## User settings (autoload "Settings"): storage, quality presets, application of
## engine-level options. Subsystems read their own keys and react to
## Events.settings_changed(section).

const PATH := "user://settings.cfg"

enum Quality { LOW, MEDIUM, HIGH, ULTRA, CUSTOM }

## What each preset means. The game is made for phones; MEDIUM is the phone the
## budgets are written for. render_lines is the height of the 3D picture in pixels.
## Interface and text are always drawn at full resolution.
const PRESETS: Dictionary[int, Dictionary] = {
	# Small or older phones: short views and a calm 30 frames a second.
	Quality.LOW: {
		&"render_lines": 540, &"fps_limit": 30, &"aa": 2, &"shadows": 0, &"clouds": 0, &"glow": true,
		&"view_distance": 0.5, &"vegetation": 0.3, &"crowd": 0.4, &"particles": 0.35,
	},
	# Phones of the middle class.
	Quality.MEDIUM: {
		&"render_lines": 720, &"fps_limit": 30, &"aa": 3, &"shadows": 1, &"clouds": 1, &"glow": true,
		&"view_distance": 0.75, &"vegetation": 0.6, &"crowd": 0.7, &"particles": 0.6,
	},
	# The fastest phones.
	Quality.HIGH: {
		&"render_lines": 900, &"fps_limit": 60, &"aa": 3, &"shadows": 2, &"clouds": 2, &"glow": true,
		&"view_distance": 1.0, &"vegetation": 1.0, &"crowd": 1.0, &"particles": 1.0,
	},
	# Tablets and computers.
	Quality.ULTRA: {
		&"render_lines": 1440, &"fps_limit": 60, &"aa": 3, &"shadows": 3, &"clouds": 3, &"glow": true,
		&"view_distance": 1.4, &"vegetation": 1.3, &"crowd": 1.0, &"particles": 1.0,
	},
}

const DEFAULTS: Dictionary[StringName, Dictionary] = {
	&"graphics": {
		&"quality": Quality.MEDIUM, &"window_mode": 0, &"vsync": true, &"auto_resolution": true,
		&"fov": 75.0, &"brightness": 1.0,
	},
	&"audio": {
		&"master": 0.9, &"music": 0.7, &"ambience": 0.9, &"machines": 1.0, &"crowd": 0.9,
		&"effects": 0.9, &"interface": 0.7,
	},
	&"controls": {
		&"mouse_sensitivity": 0.22, &"stick_sensitivity": 2.4, &"invert_y": false,
		&"toggle_crouch": true, &"toggle_sprint": false,
		# How a car is steered by touch: 0 two arrows, 1 a wheel under the thumb, 2 tilting the phone.
		&"drive_controls": 0,
		# How soon the car answers to them, and the phone's tilt in degrees that means straight on.
		&"steer_speed": 1.0, &"tilt_zero": 0.0,
		&"touch_look": 1.0, &"touch_size": 1.0, &"touch_opacity": 0.85, &"left_handed": false, &"vibration": true,
		# One bit for each first step that has been done; see UiLessons.
		&"lessons": 0,
	},
	&"gameplay": {
		&"camera_shake": 1.0, &"head_bob": 0.8, &"captions": true, &"caption_size": 1, &"reduce_flashes": false,
		&"crosshair": true,
		# Game.Mode chosen last: 0 human, 1 tripod.
		&"mode": 0,
		# Which of GameView.get_modes() each player likes: 0 from outside, 1 from inside; for the
		# machine 0 behind it, 1 from its crown, 2 cinema.
		&"human_view": 0, &"drive_view": 0, &"machine_view": 0,
		# How far away the camera stays, as a share of its usual distance.
		&"human_distance": 1.0, &"drive_distance": 1.0, &"machine_distance": 1.0,
		# Whether the view turns after somebody who walks to the side with one thumb.
		&"swing_behind": true,
	},
	# Action name to {"desk": text, "pad": text}; empty while nothing was rebound.
	&"bindings": {},
}

## Lowest and highest accepted value. A damaged or hand-edited file can hold
## anything, and several of these are used as list positions. Volumes are 0..1.
const LIMITS: Dictionary[StringName, Vector2] = {
	&"quality": Vector2(0, 4), &"window_mode": Vector2(0, 2), &"fps_limit": Vector2(0, 360),
	&"fov": Vector2(60, 105), &"brightness": Vector2(0.6, 1.6), &"render_lines": Vector2(360, 2160),
	&"aa": Vector2(0, 3), &"shadows": Vector2(0, 3),
	&"clouds": Vector2(0, 3), &"view_distance": Vector2(0.4, 1.6), &"vegetation": Vector2(0.0, 1.5),
	&"crowd": Vector2(0.2, 1.0), &"particles": Vector2(0.2, 1.0),
	&"mouse_sensitivity": Vector2(0.02, 1.0), &"stick_sensitivity": Vector2(0.5, 6.0),
	&"touch_look": Vector2(0.4, 2.5), &"touch_size": Vector2(0.8, 1.3), &"touch_opacity": Vector2(0.3, 1.0),
	&"lessons": Vector2(0, 65535),
	&"camera_shake": Vector2(0, 1), &"head_bob": Vector2(0, 1), &"caption_size": Vector2(0, 2),
	&"mode": Vector2(0, 1), &"drive_controls": Vector2(0, 2),
	&"steer_speed": Vector2(0.5, 1.6), &"tilt_zero": Vector2(-45, 45),
	&"human_view": Vector2(0, 1), &"drive_view": Vector2(0, 1), &"machine_view": Vector2(0, 2),
	&"human_distance": Vector2(0.5, 2.0), &"drive_distance": Vector2(0.5, 2.0), &"machine_distance": Vector2(0.5, 2.0),
}

## Where the settings live. Tests point it somewhere else.
var path := PATH

## Part of the chosen 3D resolution in use right now. FrameGovernor moves it.
var picture_share := 1.0:
	set(value):
		picture_share = clampf(value, 0.1, 1.0)
		_apply_resolution()

var _values: Dictionary[StringName, Dictionary] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	PlayerControls.setup()
	load_settings()
	get_window().size_changed.connect(_apply_resolution)
	apply_all.call_deferred()


## A phone may end the app without a word once it is out of sight.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and is_node_ready():
		save_settings()


func get_value(section: StringName, key: StringName) -> Variant:
	return _values[section].get(key)


## Graphics shortcut, e.g. Settings.gfx(&"vegetation").
func gfx(key: StringName) -> Variant:
	return _values[&"graphics"].get(key)


## The preset, LOW to ULTRA. Somebody's own mixture counts as the preset its
## clouds come from.
func level() -> int:
	var quality := int(gfx(&"quality"))
	return quality if PRESETS.has(quality) else int(gfx(&"clouds"))


## Shaders that read the finished picture or its depth (named *_high) are for the
## two higher presets: a phone has to copy the whole picture for them.
func may_read_picture() -> bool:
	return int(gfx(&"clouds")) >= 2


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
		_use_recommended()
	apply(section)


func load_settings() -> void:
	for section: StringName in DEFAULTS:
		_values[section] = DEFAULTS[section].duplicate(true)
	_use_recommended()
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


## Start from the preset that suits this device.
func _use_recommended() -> void:
	var quality := int(DeviceProfile.recommend())
	_values[&"graphics"][&"quality"] = quality
	_values[&"graphics"].merge(PRESETS[quality], true)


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
	_apply_resolution()
	var aa := int(g[&"aa"])
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	# Phones smooth edges while they draw, which costs them little.
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][aa]
	# Without multisampling cut-out edges fall back to a plain cut, see coverage.gdshaderinc.
	RenderingServer.global_shader_parameter_set(&"cover_cut", 0.08 if aa >= 2 else 0.5)
	var shadow := int(g[&"shadows"])
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 2048, 4096][shadow], true)
	# Phones take one plain sample. One in a random direction costs more and lays grain over every
	# wall the sun brushes.
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if shadow == 3 else RenderingServer.SHADOW_QUALITY_HARD)
	viewport.positional_shadow_atlas_size = [0, 1024, 2048, 2048][shadow]
	viewport.mesh_lod_threshold = [3.0, 2.0, 1.4, 1.0][shadow]


## Draw the 3D picture with the chosen number of lines, never more than the screen
## has.
func _apply_resolution() -> void:
	var window := get_window()
	if window == null or window.size.y <= 0 or not _values.has(&"graphics"):
		return
	var lines := float(_values[&"graphics"][&"render_lines"]) * picture_share
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	window.scaling_3d_scale = clampf(lines / minf(window.size.x, window.size.y), 0.25, 1.0)


func _apply_audio() -> void:
	var a: Dictionary = _values[&"audio"]
	# Thunder has a bus of its own, so that wind and rain can make room for it.
	var buses: Dictionary[StringName, StringName] = {
		&"Master": &"master", &"Music": &"music", &"Ambience": &"ambience", &"Thunder": &"ambience", &"Machines": &"machines",
		&"Crowd": &"crowd", &"Effects": &"effects", &"Interface": &"interface",
	}
	for bus_name: StringName in buses:
		var bus := AudioServer.get_bus_index(bus_name)
		if bus >= 0:
			var level := clampf(float(a[buses[bus_name]]), 0.0, 1.0)
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(level * level, 0.00001)))
			AudioServer.set_bus_mute(bus, level <= 0.001)
