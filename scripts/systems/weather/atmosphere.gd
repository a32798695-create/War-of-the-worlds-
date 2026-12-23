class_name WeatherAtmosphere
extends WeatherProvider
## Sky, weather and light of the valley. Root of atmosphere.tscn.
##
## Each frame: advance the clock, blend the weather looks, read the storm from
## the running emergence, then hand the result to wind, light, clouds, falling
## and flying things, and the shader globals every other team reads.

const LOOKS: Dictionary[StringName, WeatherLook] = {
	&"clear": preload("res://resources/weather/clear.tres"),
	&"fair": preload("res://resources/weather/fair.tres"),
	&"overcast": preload("res://resources/weather/overcast.tres"),
	&"storm": preload("res://resources/weather/storm.tres"),
	&"rain": preload("res://resources/weather/rain.tres"),
	&"fog": preload("res://resources/weather/fog.tres"),
	&"unnatural": preload("res://resources/weather/unnatural.tres"),
}
const CLOUD_MAP: Texture2D = preload("res://textures/sky/cloud_map.png")
## Cloud movement at height, relative to the wind on the ground.
const HIGH_WIND := 1.7
## How long the finest cloud shapes last before new ones take their place.
const FRAY_SECONDS := 9.0
## Below this field of view, in degrees, the cloud pictures are seen enlarged.
const GLASSES_FOV := 40.0
## Side in pixels of the copy of the cloud map that tells sun from shade.
const SHADOW_MAP := 128

@export var lighting: WeatherLighting
@export var dome: SkyDome
@export var lightning: WeatherLightning
@export var air: WeatherAir
@export var thunder: WeatherThunder
@export var lens: WeatherLens
@export var mist: WeatherMist
@export var start_look: StringName = &"fair"
@export var clock_scale := 1.0
## Mist beyond what the weather brings, 0..1. The menu likes some.
@export_range(0.0, 1.0) var extra_mist := 0.0

var wind := WeatherWind.new()
var storm := WeatherStorm.new()
## The blended look in force right now.
var look := WeatherLook.new()
var wetness := 0.0
var hours := 15.2

var _state: StringName = &"fair"
var _from := WeatherLook.new()
var _base := WeatherLook.new()
var _blend_time := 0.0
var _blend_length := 0.0
var _announced: StringName = &""
var _focus: Node3D
var _sky: ShaderMaterial
var _drift := Vector2.ZERO
## Speed of the air the clouds hang in, metres per second.
var _high_wind := Vector2.ZERO
var _high_drift := Vector2.ZERO
var _evolution := 0.0
var _clock := 0.0
var _cloud_image: Image
var _shadow := 1.0
var _parameters: Dictionary[StringName, Variant] = {}
## The cloud picture the sky holds now.
var _shown: SkyDome.Picture
## Frames for which the sky's reflections are rebuilt completely each frame.
var _quick_reflections := 0


func _ready() -> void:
	_sky = lighting.holder.environment.sky.sky_material as ShaderMaterial
	_cloud_image = CLOUD_MAP.get_image()
	if _cloud_image and _cloud_image.is_compressed():
		_cloud_image.decompress()
	if _cloud_image:
		# Only the drifting shadow is read from it; a small copy will do.
		_cloud_image.clear_mipmaps()
		_cloud_image.resize(SHADOW_MAP, SHADOW_MAP, Image.INTERPOLATE_TRILINEAR)
	_state = start_look
	_base.copy_from(LOOKS[_state])
	_from.copy_from(_base)
	look.copy_from(_base)
	_drift = Vector2(3100.0, -900.0)
	dome.redrawn.connect(func() -> void: _quick_reflections = 2)
	lightning.struck.connect(_on_struck)
	Events.settings_changed.connect(_on_settings_changed)
	Events.emergence_started.connect(_on_emergence_started)
	_apply_quality()


func set_weather(state: StringName, blend_seconds := 20.0) -> void:
	if not LOOKS.has(state):
		push_warning("Unknown weather '%s'" % state)
		return
	_state = state
	_from.copy_from(_base)
	_blend_time = 0.0
	_blend_length = maxf(blend_seconds, 0.0)
	if _blend_length <= 0.0:
		_base.copy_from(LOOKS[state])
		dome.refresh()


func get_weather() -> StringName:
	if storm.aftermath > 0.5:
		return &"unnatural"
	return &"storm" if storm.gloom > 0.5 else _state


func get_wind() -> Vector3:
	return wind.velocity()


func get_wind_strength() -> float:
	return wind.strength


func get_rain() -> float:
	return look.rain


func get_darkness() -> float:
	return lighting.darkness


func get_time_of_day() -> float:
	return hours


func set_time_of_day(value: float) -> void:
	hours = fposmod(value, 24.0)


func save_state() -> Dictionary:
	return {"hour": hours, "weather": _state, "wetness": wetness, "since_rise": storm.invasion_time}


func load_state(state: Dictionary) -> void:
	set_time_of_day(state.get("hour", hours))
	set_weather(state.get("weather", _state), 0.0)
	wetness = state.get("wetness", 0.0)
	storm.invasion_time = state.get("since_rise", 0.0)


func strike_lightning(position: Vector3, intensity := 1.0) -> void:
	lightning.strike(position, intensity)


func set_storm_center(position: Vector3) -> void:
	storm.set_center(position)


func set_focus(node: Node3D) -> void:
	_focus = node


func _process(delta: float) -> void:
	_clock += delta
	var minutes := Game.config.clock_minutes_per_second if Game.is_in_session() else 0.0
	hours = fposmod(hours + delta * minutes * clock_scale / 60.0, 24.0)
	if storm.update(delta):
		dome.refresh()
	_blend_looks(delta)
	_announce()
	var eye := _eye()
	var inflow := Vector2.ZERO
	if storm.is_active():
		var to_center := Vector2(storm.center.x - eye.x, storm.center.z - eye.z)
		inflow = to_center.limit_length(1.0) * 0.55 * storm.core
	wind.update(delta, look.wind, look.gusts, inflow)
	_high_wind = wind.direction * (4.0 + 15.0 * look.wind) * HIGH_WIND
	_drift += _high_wind * delta
	_high_drift += Vector2(0.94, 0.34) * 24.0 * delta
	_evolution += delta * lerpf(0.9, 3.4, clampf(look.wind, 0.0, 1.0))
	wetness = move_toward(wetness, 1.0 if look.rain > 0.05 else 0.0, delta * (0.045 * look.rain if look.rain > 0.05 else 0.006 + 0.01 * (1.0 - lighting.darkness)))
	_shadow = move_toward(_shadow, _cloud_shadow(eye), delta * 0.35)
	lighting.update(hours, look, storm, _shadow, air.indoors, eye)
	_update_sky(eye, delta)
	air.update(delta, look, storm, wind, _rain_light(), lightning.flash.w, eye)
	mist.update(delta, look.mist + extra_mist, storm, lighting, wind.strength, hours, _drift, eye)
	_update_reflections()
	_update_globals()


func _blend_looks(delta: float) -> void:
	if _blend_length > 0.0:
		_blend_time += delta
		var t := clampf(_blend_time / _blend_length, 0.0, 1.0)
		_base.set_mix(_from, LOOKS[_state], smoothstep(0.0, 1.0, t))
		if t >= 1.0:
			_blend_length = 0.0
	look.set_mix(_base, LOOKS[&"storm"], storm.gloom)
	# The storm swallows ordinary clouds; they do not change shape for it.
	look.cloud_base = _base.cloud_base
	look.cloud_thickness = _base.cloud_thickness
	look.cloud_type = _base.cloud_type
	look.coverage = _base.coverage
	if storm.aftermath > 0.0:
		look.set_mix(look, LOOKS[&"unnatural"], storm.aftermath)
	if storm.is_active():
		look.wind = maxf(look.wind * (1.0 - storm.gloom), storm.wind)
		look.rain = maxf(look.rain * (1.0 - storm.gloom), storm.rain)
		look.leaves = maxf(look.leaves * (1.0 - storm.gloom), storm.leaves)
		look.dust = maxf(look.dust * (1.0 - storm.gloom), storm.dust)


func _announce() -> void:
	var now := get_weather()
	if now != _announced:
		_announced = now
		Events.weather_changed.emit(now)


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera:
		return camera.global_position
	return _focus.global_position if is_instance_valid(_focus) else Vector3(0, 20, 0)


## How open the sun is behind the drifting clouds, read from the same map the
## clouds are drawn from.
func _cloud_shadow(eye: Vector3) -> float:
	if _cloud_image == null or lighting.sun_direction.y < 0.05 or look.coverage > 0.95:
		return 1.0
	var towards := lighting.sun_direction
	var at := Vector2(eye.x, eye.z) + Vector2(towards.x, towards.z) / towards.y * (look.cloud_base + 200.0 - eye.y) - _drift
	var size := _cloud_image.get_width()
	var map := _cloud_image.get_pixel(posmod(floori(at.x / 21000.0 * size), size), posmod(floori(at.y / 21000.0 * size), size))
	var local := map.r * 0.72 + map.g * 0.28
	var amount := clampf((local - 1.0 + look.coverage) / 0.34, 0.0, 1.0)
	return 1.0 - 0.72 * smoothstep(0.25, 0.7, amount)


func _update_sky(eye: Vector3, delta: float) -> void:
	var l := lighting
	var slice := WeatherLighting.TABLE.slice_of(l.sun_elevation)
	var moon_slice := WeatherLighting.TABLE.slice_of(asin(l.moon_direction.y))
	var tint := look.tint * look.sky_gain
	var shared: Dictionary[StringName, Variant] = {
		&"sun_direction": l.sun_direction, &"sun_slice": slice, &"moon_direction": l.moon_direction,
		&"moon_slice": moon_slice, &"moon_gain": l.moon_gain, &"haze": look.haze,
		&"sky_tint": _v(tint), &"rim_tint": _v(l.rim_tint), &"air_grey": l.air_grey, &"storm_center": storm.center, &"storm_core": storm.core,
	}
	for key: StringName in shared:
		_sky.set_shader_parameter(key, shared[key])
		_parameters[key] = shared[key]
	_parameters.merge({
		&"evolution": _evolution, &"cloud_base": look.cloud_base, &"cloud_thickness": look.cloud_thickness,
		&"coverage": look.coverage, &"cloud_type": look.cloud_type, &"cloud_density": look.cloud_density,
		&"rain_shafts": look.rain, &"visibility": look.cloud_visibility,
		&"storm_from": storm.from.normalized(), &"storm_cover": storm.cover, &"storm_lowering": storm.lowering,
		&"storm_yellow": storm.yellow, &"storm_ember": storm.ember,
		&"key_direction": l.key_direction, &"key_light": _v(l.key_light), &"ambient_high": _v(l.ambient_high),
		&"ambient_low": _v(l.ambient_low), &"air_tint": _v(l.air_tint),
	}, true)
	var signature := PackedFloat32Array([
		hours * 0.6, look.coverage * 0.5, storm.cover, storm.yellow * 0.6, storm.ember * 0.6, storm.core * 0.6])
	dome.advance(_parameters, signature, eye, _drift, storm.spin, delta)

	# Handing over a texture makes the engine rebuild the material, so do it only
	# when there is a new picture.
	if _shown != dome.newer:
		_shown = dome.newer
		_sky.set_shader_parameter(&"dome_a", dome.older.color)
		_sky.set_shader_parameter(&"dome_b", dome.newer.color)
		_sky.set_shader_parameter(&"aux_a", dome.older.aux)
		_sky.set_shader_parameter(&"aux_b", dome.newer.aux)
	_sky.set_shader_parameter(&"dome_blend", dome.blend)
	_sky.set_shader_parameter(&"eye", eye)
	_sky.set_shader_parameter(&"eye_moved_a", eye - dome.older.eye)
	_sky.set_shader_parameter(&"eye_moved_b", eye - dome.newer.eye)
	_sky.set_shader_parameter(&"carried_a", _carried(dome.older))
	_sky.set_shader_parameter(&"carried_b", _carried(dome.newer))
	var camera := get_viewport().get_camera_3d()
	_sky.set_shader_parameter(&"rounding", 2 if camera and camera.fov < GLASSES_FOV else mini(int(Settings.gfx(&"clouds")), 2))
	_sky.set_shader_parameter(&"fray_wind", _high_wind * (1.0 - storm.cover) * FRAY_SECONDS)
	_sky.set_shader_parameter(&"fray_phase", fmod(_clock, FRAY_SECONDS) / FRAY_SECONDS)
	_sky.set_shader_parameter(&"cirrus_amount", look.cirrus)
	_sky.set_shader_parameter(&"cirrus_drift", _high_drift)
	_sky.set_shader_parameter(&"cirrus_light", _v(l.high_light))
	_sky.set_shader_parameter(&"cirrus_ambient", _v(l.high_ambient))
	_sky.set_shader_parameter(&"sun_disc_light", _v(l.sun_disc))
	_sky.set_shader_parameter(&"moon_light", 0.55 * l.night)
	# The first stars come out well after sunset, the faint ones last.
	_sky.set_shader_parameter(&"stars_gain", 1.0 - smoothstep(deg_to_rad(-13.0), deg_to_rad(-4.5), l.sun_elevation))
	_sky.set_shader_parameter(&"star_rotation", SkyClock.star_basis(hours))
	_sky.set_shader_parameter(&"clock", fmod(_clock, 1000.0))
	_sky.set_shader_parameter(&"flash", lightning.flash)
	_sky.set_shader_parameter(&"flash_in_core", _flash_in_core())
	_sky.set_shader_parameter(&"ground_color", _v(l.ambient_low) * 0.6)
	_sky.set_shader_parameter(&"exposure", l.exposure)


## Ambient light and reflections normally follow the sky over several frames.
## After a jump they must match it straight away.
func _update_reflections() -> void:
	var sky := lighting.holder.environment.sky
	var mode := Sky.PROCESS_MODE_QUALITY if _quick_reflections > 0 else Sky.PROCESS_MODE_INCREMENTAL
	if RenderingServer.render_loop_enabled:
		_quick_reflections = maxi(_quick_reflections - 1, 0)
	if sky.process_mode != mode:
		sky.process_mode = mode


## Rain shows the light of the whole sky behind it.
func _rain_light() -> Color:
	return lighting.air_light * 0.95 + lighting.ambient_low * 1.2


## 1 when the brightest bolt stands in the vortex the clouds were drawn around.
func _flash_in_core() -> float:
	var away := Vector2(lightning.flash.x - storm.center.x, lightning.flash.z - storm.center.z).length()
	return storm.core * (1.0 - smoothstep(500.0, 1100.0, away))


func _carried(picture: SkyDome.Picture) -> Vector3:
	var moved := (_drift - picture.drift) * (1.0 - storm.cover)
	return Vector3(moved.x, moved.y, wrapf(storm.spin - picture.spin, -PI, PI))


func _update_globals() -> void:
	RenderingServer.global_shader_parameter_set(&"wind_direction", wind.direction)
	RenderingServer.global_shader_parameter_set(&"wind_strength", wind.strength)
	RenderingServer.global_shader_parameter_set(&"wind_phase", wind.phase)
	RenderingServer.global_shader_parameter_set(&"wetness", wetness)
	RenderingServer.global_shader_parameter_set(&"rain_amount", look.rain)
	RenderingServer.global_shader_parameter_set(&"storm_darkness", storm.gloom)
	RenderingServer.global_shader_parameter_set(&"storm_yellow", clampf(storm.yellow, 0.0, 1.0))
	RenderingServer.global_shader_parameter_set(&"night_factor", maxf(lighting.night, storm.gloom * 0.8) * get_power())


## Electricity in the valley, 1 on .. 0 off. The strikes make it dip more and
## more, and the last one takes it for good.
func get_power() -> float:
	var event := Emergence.primary
	if event == null or event.phase < EmergenceEvent.Phase.LIGHTNING or event.phase == EmergenceEvent.Phase.CANCELLED:
		return 1.0
	if event.phase == EmergenceEvent.Phase.LIGHTNING:
		return 1.0 - 0.85 * clampf(lightning.flash.w, 0.0, 1.0) * event.strikes_done / EmergenceProfile.STRIKE_COUNT
	if event.phase == EmergenceEvent.Phase.WAIT and event.phase_time < 1.7 and not Settings.get_value(&"gameplay", &"reduce_flashes"):
		# A few tries to come back, each weaker.
		return maxf(sin(event.phase_time * 23.0) * sin(event.phase_time * 7.1), 0.0) * (1.0 - event.phase_time / 1.7)
	return 0.0


func _apply_quality() -> void:
	dome.set_quality(int(Settings.gfx(&"clouds")))
	_shown = null
	lighting.apply_settings()
	air.apply_settings()
	mist.apply_settings()


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_apply_quality()


func _on_emergence_started(event: EmergenceEvent) -> void:
	if not event.is_primary:
		storm.follow_remote(event)


func _on_struck(bolt: WeatherBolt, position: Vector3, power: float, distance: float) -> void:
	thunder.roll(position, power, distance)
	if not Settings.get_value(&"gameplay", &"reduce_flashes"):
		lens.add_ghost(bolt.channel, power, distance)


static func _v(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
