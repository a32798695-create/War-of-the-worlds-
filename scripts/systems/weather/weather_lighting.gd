class_name WeatherLighting
extends Node3D
## Sun, moon, the glow of the storm's heart, and everything in the Environment.
##
## Colours come from the same scattering tables as the sky, so land, fog and sky
## agree at every hour. Exposure follows the known light level instead of the
## picture, which keeps cuts and flashes steady.

const TABLE: SkyTable = preload("res://resources/weather/sky_table.tres")
## Irradiance of the sun above the atmosphere, in engine units.
const SUN_POWER := 8.0
## Moonlight relative to sunlight. Far brighter than life, so nights can be read.
const MOON_POWER := 0.030
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
## What is left on a night without a moon, so the land never turns pure black.
const STARLIGHT := Color(0.012, 0.0165, 0.025)
## Light from straight above under a closed deck, relative to what the open sky would
## give. Two thirds of what reaches the ground: one can see where to walk, while
## walls and machines stand dark before the sky.
const DECK_LIGHT := 1.15
## Share of all daylight that gets through ordinary closed cloud.
const DECK_PASSES := 0.34
## Share of the light that is lost while the ground opens: to land and sky, and
## to the pale strip along the horizon. People still have to see where they run.
const DRAINED := Vector2(0.22, 0.25)
const DECK_GREY := Color(0.95, 0.985, 1.02)
## A deck seen from below is darker than the light it lets through to the land.
const DECK_SHOWS := 0.72
## Under a roof or in a wood: how far the eye opens, and the share of the sky's light that is lost.
const SHADE_OPENS := 0.5
const SHADE_TAKES := 0.30
const SULPHUR := Color(1.0, 0.74, 0.27)
## What the yellow heart does to the light everywhere, at even brightness.
const SICKLY := Color(1.10, 1.01, 0.62)
const FIRE := Color(1.0, 0.36, 0.13)
## The two colours the horizon wanders between after a rising, relative to grey.
const COPPER := Color(1.26, 0.72, 0.38)
const OLIVE := Color(1.02, 0.90, 0.44)

## One light carries sun, moon, the glow of the storm and every flash, and it is
## never switched off. The phone renderer draws each material with a program made
## for the number of lights: a second one would make everything in view change its
## program at the first strike, and would cost a second shadow picture.
@export var key: DirectionalLight3D
@export var holder: WorldEnvironment

## Results other parts of the atmosphere read after update().
var sun_direction := Vector3.UP
var moon_direction := Vector3.DOWN
var sun_elevation := 0.0
var moon_gain := 0.0
## 0 day .. 1 night, by the sun alone.
var night := 0.0
## 0 full daylight .. 1 night-dark, storm included.
var darkness := 0.0
var key_direction := Vector3.UP
var key_light := Color.BLACK
## The part of the light that comes straight from the sun or the moon.
var beam := Color.BLACK
var beam_direction := Vector3.UP
## Light from above on the land, and as the clouds show it to the eye.
var land_fill := Color.BLACK
var ambient_high := Color.BLACK
var ambient_low := Color.BLACK
var air_tint := Color.WHITE
var air_grey := 0.0
var rim_tint := Color.WHITE
## Radiance of fog, mist and rain lit from all sides.
var air_light := Color.BLACK
var sun_disc := Color.BLACK
var high_light := Color.BLACK
var high_ambient := Color.BLACK
## What the eye makes of the light. Every light is multiplied by it before the
## picture is written: a phone stores only 1024 steps, and a storm brightened
## afterwards would show each of them. Unshaded shaders get it as 1.0 / EXPOSURE.
var exposure := 1.0

var _environment: Environment
var _eye: CameraAttributesPractical
var _brightness := 1.0
var _adaptation := 1.0
var _mix := LightMix.new()


## Several lights added up to one that stands where the strongest stand.
class LightMix:
	var color := Color.BLACK
	var towards := Vector3.ZERO
	var weight := 0.0
	var gloss := 0.0
	var blur := 0.0

	func add(from: Vector3, light: Color, p_gloss: float, p_blur: float) -> void:
		var share := smoothstep(-0.02, 0.01, from.y)
		var level := WeatherLighting._luma(light) * share
		color += light * share
		towards += from * level
		gloss += p_gloss * level
		blur += p_blur * level
		weight += level

	func duplicate() -> LightMix:
		var other := LightMix.new()
		other.color = color
		other.towards = towards
		other.weight = weight
		other.gloss = gloss
		other.blur = blur
		return other


func _ready() -> void:
	_environment = holder.environment
	_eye = holder.camera_attributes as CameraAttributesPractical


## Read quality settings. Cheap enough to call on every change.
func apply_settings() -> void:
	var shadows := int(Settings.gfx(&"shadows"))
	var view := float(Settings.gfx(&"view_distance"))
	# Everything inside this distance is drawn a second time for its shadow.
	key.directional_shadow_max_distance = [55.0, 110.0, 190.0, 340.0][shadows] * clampf(view, 0.7, 1.3)
	# The shadow map is shared by zones, the nearest one finest. That one has to reach past the
	# things a player looks at up close: where a zone ends, shadows change their edges.
	var four := shadows >= 2
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if four else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_split_1 = 0.05 if four else 0.22
	key.directional_shadow_blend_splits = true
	# Measured in pixels of the shadow map: enough to step over what one lookup covers, or walls
	# that the sun only brushes shade themselves in a pattern of scales.
	key.shadow_normal_bias = 3.0 if shadows == 3 else 2.0
	_environment.glow_enabled = Settings.gfx(&"glow")
	_brightness = float(Settings.get_value(&"graphics", &"brightness"))


## cloud_shadow: 1 in open sun, 0 under a passing cloud. pupil: 1 for an eye that has got used to the
## shade under a roof or in a wood.
func update(hours: float, look: WeatherLook, storm: WeatherStorm, cloud_shadow: float, pupil: float, eye: Vector3) -> void:
	sun_direction = SkyClock.sun_direction(hours)
	moon_direction = SkyClock.moon_direction(hours)
	sun_elevation = asin(sun_direction.y)
	var moon_elevation := asin(moon_direction.y)
	night = 1.0 - smoothstep(deg_to_rad(-7.0), deg_to_rad(2.0), sun_elevation)
	moon_gain = MOON_POWER * smoothstep(deg_to_rad(-4.0), deg_to_rad(12.0), moon_elevation) * smoothstep(0.25, 1.0, night)

	var direct := _calm_red(TABLE.sample(sun_elevation, SkyTable.Column.SUN_GROUND) * (SUN_POWER / PI))
	var by_moon := TABLE.sample(moon_elevation, SkyTable.Column.SUN_GROUND) * (SUN_POWER / PI) * moon_gain * 1.5 * Color(0.72, 0.86, 1.12)
	var through := look.sunlight * (1.0 - smoothstep(0.30, 0.86, storm.cover))
	var by_day := _luma(direct) >= _luma(by_moon)
	beam = (direct if by_day else by_moon) * through * cloud_shadow
	beam_direction = sun_direction if by_day else moon_direction
	_mix = LightMix.new()
	_mix.add(sun_direction, direct * through * cloud_shadow, 0.5, 1.0)
	_mix.add(moon_direction, by_moon * through * cloud_shadow, 0.5, 1.6)

	var sky_e := TABLE.sample(sun_elevation, SkyTable.Column.SKY_ON_GROUND) * SUN_POWER
	sky_e += TABLE.sample(moon_elevation, SkyTable.Column.SKY_ON_GROUND) * SUN_POWER * moon_gain * Color(0.72, 0.86, 1.12)
	sky_e += Color(0.0011, 0.0015, 0.0026) * night
	# Closed cloud turns sun and sky together into even, nearly white light.
	var closed := smoothstep(0.78, 1.15, look.coverage) * (1.0 - smoothstep(0.2, 0.7, storm.cover))
	var falling := (direct * maxf(sun_direction.y, 0.0) + by_moon * maxf(moon_direction.y, 0.0)) * PI + sky_e
	sky_e = sky_e.lerp(Color(0.95, 0.985, 1.03) * _luma(falling) * DECK_PASSES, closed)
	sky_e *= look.sky_gain * look.tint * (1.0 - DRAINED.x * storm.blackness)
	rim_tint = Color.WHITE.lerp(COPPER.lerp(OLIVE, 0.5 - 0.5 * cos(storm.invasion_time * 0.007)), storm.aftermath)
	_update_cloud_light(look, storm, sky_e, direct * through + by_moon * through)
	# Under a closed sky distance is grey, not the blue of open air.
	air_light = sky_e * (1.0 / PI)
	air_light = air_light.lerp(Color.WHITE * _luma(air_light), 0.85 * air_grey) * Color.WHITE.lerp(rim_tint, 0.75)
	# What an open sky would give at this hour decides how far the eye opens up.
	var open := direct * maxf(sun_direction.y, 0.0) + by_moon * maxf(moon_direction.y, 0.0) + sky_e * (1.0 / PI / maxf(look.sky_gain, 0.05))
	_adaptation = clampf(pow(1.05 / maxf(_luma(open), 0.0001), 0.36), 0.92, 3.4)
	_update_environment(look, storm, pupil)
	_add_storm(storm, eye, sky_e)
	_shine(_mix)

	var lit := (direct * through * maxf(sun_direction.y, 0.0) + sky_e * (1.0 / PI))
	var level := _luma(lit)
	# Full daylight is about 1.2 here; every halving counts the same.
	darkness = clampf(1.0 - (log(maxf(level, 0.001)) - log(0.012)) / (log(1.0) - log(0.012)), 0.0, 1.0)


## Light for the clouds: the sun or moon, sliding to the pale strip along the
## horizon as the storm shuts out the sky above.
func _update_cloud_light(look: WeatherLook, storm: WeatherStorm, sky_e: Color, on_land: Color) -> void:
	var by_sun := _calm_red(TABLE.sample(sun_elevation, SkyTable.Column.SUN_CLOUD) * SUN_POWER)
	var moonlit := TABLE.sample(asin(moon_direction.y), SkyTable.Column.SUN_CLOUD) * SUN_POWER * moon_gain * Color(0.72, 0.86, 1.12)
	var sun_side := _luma(by_sun) >= _luma(moonlit)
	var open_direction := sun_direction if sun_side else moon_direction
	# Clouds as bright beside the dark land as they are by day would not look like night.
	var open_light := (by_sun if sun_side else moonlit * 0.42) * look.sky_gain
	var strip := TABLE.sample(sun_elevation, SkyTable.Column.HORIZON_NEAR_SUN) * SUN_POWER * look.sky_gain
	strip = (strip + moonlit * 0.02) * rim_tint * (1.0 - DRAINED.y * storm.blackness)
	var flat := Vector3(open_direction.x, 0.0, open_direction.z).normalized()
	var low_direction := (flat + Vector3.DOWN * 0.10).normalized()
	var shut := smoothstep(0.25, 0.85, storm.cover)
	land_fill = ambient_high_for(sky_e, 0.0).lerp(ambient_high_for(sky_e, 1.0), shut)
	key_direction = open_direction.slerp(low_direction, shut) if open_direction.y > -0.98 else low_direction
	key_light = open_light.lerp(strip * 0.52 * look.tint, shut)
	ambient_high = land_fill * lerpf(1.0, DECK_SHOWS, shut)
	var bounce := (on_land * maxf(open_direction.y, 0.0) + sky_e * (1.0 / PI)) * Color(0.10, 0.11, 0.08)
	ambient_low = bounce + strip * lerpf(0.02, 0.055, shut)
	air_tint = Color.WHITE.lerp(Color(0.50, 0.56, 0.64), shut)
	air_grey = maxf(0.75 * shut, 0.78 * smoothstep(0.78, 1.15, look.coverage))
	sun_disc = TABLE.sample(sun_elevation, SkyTable.Column.SUN_GROUND) * SUN_POWER * 55.0 * look.sky_gain
	high_light = _calm_red(TABLE.sample(sun_elevation, SkyTable.Column.SUN_HIGH) * SUN_POWER) * look.sky_gain * 1.4
	high_ambient = sky_e * (0.55 / PI)


## Light from above on land and cloud. What comes through a thick deck has lost the
## blue of the sky and is nearly grey.
static func ambient_high_for(sky_e: Color, shut: float) -> Color:
	return (sky_e * (1.0 / PI)).lerp(DECK_GREY * _luma(sky_e) * (0.88 / PI), shut)


func _update_environment(look: WeatherLook, storm: WeatherStorm, pupil: float) -> void:
	# In the shade the eye opens: what lies there stays as bright as before, the street outside dazzles.
	exposure = look.exposure * _adaptation * _brightness * (1.0 + SHADE_OPENS * pupil)
	_eye.exposure_multiplier = exposure
	# With the sun on the horizon the eye lives on the light of the sky.
	var low_sun := (1.0 - smoothstep(deg_to_rad(3.0), deg_to_rad(16.0), sun_elevation)) * (1.0 - night * 0.6)
	# In the minutes around sunrise the ground has nothing but the glowing sky.
	low_sun += 1.5 * smoothstep(deg_to_rad(-9.0), deg_to_rad(-1.0), sun_elevation) * (1.0 - smoothstep(deg_to_rad(0.5), deg_to_rad(5.0), sun_elevation))
	# A closed storm hides the glow, and the eye has opened far enough already.
	low_sun *= 1.0 - smoothstep(0.25, 0.85, storm.cover)
	var cast := Color.WHITE.lerp(SICKLY, 0.55 * minf(storm.yellow, 1.0))
	_set_fill(maxf(look.ambient + 1.9 * low_sun, 1.0), cast, STARLIGHT * night * (1.0 - 0.6 * storm.blackness), 1.0 - SHADE_TAKES * pupil)
	_environment.fog_density = log(2.0) / look.land_visibility
	_environment.fog_light_color = _to_srgb(air_light)
	# The engine exposes lights and sky, but not the flat colours.
	_environment.fog_light_energy = exposure
	# Never quite nothing: at nothing every material would change its program.
	_environment.fog_sun_scatter = maxf(0.10 * look.haze * look.sunlight, 0.0012)
	_environment.adjustment_saturation = look.saturation
	_environment.adjustment_contrast = look.contrast


## The engine scales only flat fill light; light taken from the sky picture keeps
## its own strength. What a look asks for beyond that is added as flat colour.
## `open` is the share of the sky that reaches the eye's surroundings.
func _set_fill(amount: float, cast: Color, extra: Color, open: float) -> void:
	var share := 1.0 / sqrt(amount)
	if _luma(extra) > 0.00001:
		share = minf(share, 0.85)
	var fill := (land_fill * cast * (amount - share) + extra) * open
	share *= open
	fill *= 1.0 / maxf(1.0 - share, 0.0001)
	_environment.ambient_light_sky_contribution = share
	var energy := maxf(maxf(fill.r, maxf(fill.g, fill.b)), 0.0001)
	_environment.ambient_light_color = _to_srgb(fill / energy)
	_environment.ambient_light_energy = energy * exposure if share < 0.999 else 0.0


## Light that falls from the storm itself: slate from the closed deck, sulphur
## from the vortex, then fire thrown back by the lowest cloud.
func _add_storm(storm: WeatherStorm, eye: Vector3, sky_e: Color) -> void:
	var from := storm.center + Vector3.UP * 980.0 - eye
	var distance := from.length()
	var shut := smoothstep(0.12, 0.8, storm.cover)
	var deck := Color(0.80, 0.92, 1.10) * _luma(sky_e) * DECK_LIGHT * shut
	var glow := SULPHUR * storm.yellow * 0.11 / (1.0 + pow(distance / 2100.0, 2.0))
	glow += FIRE * storm.ember * 0.085 / (1.0 + pow(distance / 1500.0, 2.0))
	var pale := Vector3(sun_direction.x, 0.0, sun_direction.z).normalized()
	_mix.add((Vector3.UP + pale * 0.25).normalized(), deck, 0.0, 3.0)
	_mix.add(from / maxf(distance, 1.0), glow, 0.0, 3.0)


## A flash outshines everything else for the pictures it lasts, and the shadows
## swing round to it. Lasts until the next update().
func flash(from: Vector3, light: Color) -> void:
	var lit := _mix.duplicate()
	lit.add(from, light, 0.7, 0.8)
	_shine(lit)


func _shine(lit: LightMix) -> void:
	var energy := maxf(lit.color.r, maxf(lit.color.g, lit.color.b))
	key.light_energy = maxf(energy, 0.0001)
	# Too weak to throw a shadow anybody could see.
	key.shadow_enabled = energy > 0.003
	if lit.weight <= 0.0 or energy <= 0.0:
		return
	key.light_color = _to_srgb(lit.color / energy)
	key.light_specular = lit.gloss / lit.weight
	key.shadow_blur = lit.blur / lit.weight
	var towards := lit.towards.normalized()
	if towards != Vector3.ZERO:
		key.basis = Basis.looking_at(-towards, Vector3.UP if absf(towards.y) < 0.99 else Vector3.RIGHT)


## The tables leave a setting sun pure red. Real air mixes in light from the
## whole glowing sky, so pull the deepest reds towards amber and rose.
static func _calm_red(c: Color) -> Color:
	var level := _luma(c)
	var purity := clampf(1.0 - c.g / maxf(c.r, 0.0001), 0.0, 1.0)
	return c.lerp(Color(1.50, 0.88, 0.55) * level, 0.72 * smoothstep(0.35, 0.95, purity))


static func _to_srgb(color: Color) -> Color:
	var c := color.linear_to_srgb()
	c.a = 1.0
	return c


static func _luma(c: Color) -> float:
	return c.r * LUMA.x + c.g * LUMA.y + c.b * LUMA.z
