class_name WeatherLighting
extends Node3D
## Sun, moon, the glow of the storm's heart, and everything in the Environment.
##
## Colours come from the same scattering tables as the sky, so land, fog and sky
## agree at every hour. Exposure follows the known light level; the renderer's
## own auto exposure only trims it, which keeps cuts and flashes steady.

const TABLE: SkyTable = preload("res://resources/weather/sky_table.tres")
## Irradiance of the sun above the atmosphere, in engine units.
const SUN_POWER := 8.0
## Moonlight relative to sunlight. Far brighter than life, so nights can be read.
const MOON_POWER := 0.030
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
## What is left on a night without a moon, so the land never turns pure black.
const STARLIGHT := Color(0.012, 0.0165, 0.025)
## Soft light from above under a closed deck, relative to what the open sky
## would give. It keeps ground and walls apart when nothing else has direction.
const DECK_LIGHT := 0.40
## Share of all daylight that gets through ordinary closed cloud.
const DECK_PASSES := 0.34
const SULPHUR := Color(1.0, 0.74, 0.27)
const FIRE := Color(1.0, 0.36, 0.13)
## The two colours the horizon wanders between after a rising, relative to grey.
const COPPER := Color(1.26, 0.72, 0.38)
const OLIVE := Color(1.02, 0.90, 0.44)

@export var sun: DirectionalLight3D
@export var moon: DirectionalLight3D
@export var heart: DirectionalLight3D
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

var _environment: Environment
var _brightness := 1.0
var _adaptation := 1.0
var _shadow_distance := 420.0
var _shadow_atlas_lights := 1


func _ready() -> void:
	_environment = holder.environment


## Read quality settings. Cheap enough to call on every change.
func apply_settings() -> void:
	var shadows := int(Settings.gfx(&"shadows"))
	var view := float(Settings.gfx(&"view_distance"))
	_shadow_distance = [170.0, 260.0, 420.0, 620.0][shadows] * clampf(view, 0.7, 1.3)
	for light: DirectionalLight3D in [sun, moon, heart]:
		light.directional_shadow_max_distance = _shadow_distance
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if shadows == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		light.directional_shadow_blend_splits = shadows >= 2
	sun.light_angular_distance = 0.0 if shadows < 2 else 0.55
	_environment.ssao_enabled = Settings.gfx(&"ssao")
	_environment.ssil_enabled = Settings.gfx(&"ssil")
	_environment.ssr_enabled = Settings.gfx(&"ssr")
	_environment.sdfgi_enabled = Settings.gfx(&"gi")
	_environment.glow_enabled = Settings.gfx(&"glow")
	var volumetrics := int(Settings.gfx(&"volumetrics"))
	_environment.volumetric_fog_enabled = volumetrics > 0
	if volumetrics > 0:
		RenderingServer.environment_set_volumetric_fog_volume_size([64, 64, 96, 144][volumetrics], [48, 64, 96, 128][volumetrics])
		RenderingServer.environment_set_volumetric_fog_filter_active(volumetrics > 1)
		_environment.volumetric_fog_length = [160.0, 160.0, 240.0, 340.0][volumetrics]
	_brightness = float(Settings.get_value(&"graphics", &"brightness"))


## cloud_shadow: 1 in open sun, 0 under a passing cloud. indoors: 1 under a roof.
func update(hours: float, look: WeatherLook, storm: WeatherStorm, cloud_shadow: float, indoors: float, eye: Vector3) -> void:
	sun_direction = SkyClock.sun_direction(hours)
	moon_direction = SkyClock.moon_direction(hours)
	sun_elevation = asin(sun_direction.y)
	var moon_elevation := asin(moon_direction.y)
	night = 1.0 - smoothstep(deg_to_rad(-7.0), deg_to_rad(2.0), sun_elevation)
	moon_gain = MOON_POWER * smoothstep(deg_to_rad(-4.0), deg_to_rad(12.0), moon_elevation) * smoothstep(0.25, 1.0, night)

	var direct := _calm_red(TABLE.sample(sun_elevation, SkyTable.Column.SUN_GROUND) * (SUN_POWER / PI))
	var by_moon := TABLE.sample(moon_elevation, SkyTable.Column.SUN_GROUND) * (SUN_POWER / PI) * moon_gain * 1.5 * Color(0.72, 0.86, 1.12)
	var through := look.sunlight * (1.0 - smoothstep(0.22, 0.66, storm.cover))
	_set_light(sun, sun_direction, direct * through * cloud_shadow, 0.02)
	_set_light(moon, moon_direction, by_moon * through * cloud_shadow, 0.002)

	var sky_e := TABLE.sample(sun_elevation, SkyTable.Column.SKY_ON_GROUND) * SUN_POWER
	sky_e += TABLE.sample(moon_elevation, SkyTable.Column.SKY_ON_GROUND) * SUN_POWER * moon_gain * Color(0.72, 0.86, 1.12)
	sky_e += Color(0.0011, 0.0015, 0.0026) * night
	# Closed cloud turns sun and sky together into even, nearly white light.
	var closed := smoothstep(0.78, 1.15, look.coverage) * (1.0 - smoothstep(0.2, 0.7, storm.cover))
	var falling := (direct * maxf(sun_direction.y, 0.0) + by_moon * maxf(moon_direction.y, 0.0)) * PI + sky_e
	sky_e = sky_e.lerp(Color(0.95, 0.985, 1.03) * _luma(falling) * DECK_PASSES, closed)
	sky_e *= look.sky_gain * look.tint * (1.0 - 0.62 * storm.blackness)
	rim_tint = Color.WHITE.lerp(COPPER.lerp(OLIVE, 0.5 - 0.5 * cos(storm.invasion_time * 0.007)), storm.aftermath)
	_update_cloud_light(look, storm, sky_e, direct * through + by_moon * through)
	# Under a closed sky distance is grey, not the blue of open air.
	air_light = sky_e * (1.0 / PI)
	air_light = air_light.lerp(Color.WHITE * _luma(air_light), 0.85 * air_grey) * Color.WHITE.lerp(rim_tint, 0.75)
	# What an open sky would give at this hour decides how far the eye opens up.
	var open := direct * maxf(sun_direction.y, 0.0) + by_moon * maxf(moon_direction.y, 0.0) + sky_e * (1.0 / PI / maxf(look.sky_gain, 0.05))
	_adaptation = clampf(pow(1.05 / maxf(_luma(open), 0.0001), 0.36), 0.92, 3.4)
	_update_environment(look, storm, indoors)
	_update_heart(storm, eye, sky_e)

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
	var open_light := (by_sun if sun_side else moonlit) * look.sky_gain
	var strip := TABLE.sample(sun_elevation, SkyTable.Column.HORIZON_NEAR_SUN) * SUN_POWER * look.sky_gain
	strip = (strip + moonlit * 0.02) * rim_tint * (1.0 - 0.55 * storm.blackness)
	var flat := Vector3(open_direction.x, 0.0, open_direction.z).normalized()
	var low_direction := (flat + Vector3.DOWN * 0.10).normalized()
	var shut := smoothstep(0.25, 0.85, storm.cover)
	key_direction = open_direction.slerp(low_direction, shut) if open_direction.y > -0.98 else low_direction
	key_light = open_light.lerp(strip * 0.85 * look.tint, shut)
	# What comes through a thick deck has lost the blue of the sky.
	var slate := Color(0.86, 0.97, 1.10) * _luma(sky_e)
	ambient_high = (sky_e * (1.0 / PI)).lerp(slate * (0.88 / PI), shut)
	var bounce := (on_land * maxf(open_direction.y, 0.0) + sky_e * (1.0 / PI)) * Color(0.10, 0.11, 0.08)
	ambient_low = bounce + strip * lerpf(0.02, 0.055, shut)
	air_tint = Color.WHITE.lerp(Color(0.50, 0.56, 0.64), shut)
	air_grey = maxf(0.75 * shut, 0.78 * smoothstep(0.78, 1.15, look.coverage))
	sun_disc = TABLE.sample(sun_elevation, SkyTable.Column.SUN_GROUND) * SUN_POWER * 55.0 * look.sky_gain
	high_light = _calm_red(TABLE.sample(sun_elevation, SkyTable.Column.SUN_HIGH) * SUN_POWER) * look.sky_gain * 1.4
	high_ambient = sky_e * (0.55 / PI)


func _update_environment(look: WeatherLook, storm: WeatherStorm, indoors: float) -> void:
	_environment.background_energy_multiplier = 1.0
	# With the sun on the horizon the eye lives on the light of the sky.
	var low_sun := (1.0 - smoothstep(deg_to_rad(3.0), deg_to_rad(16.0), sun_elevation)) * (1.0 - night * 0.6)
	# In the minutes around sunrise the ground has nothing but the glowing sky.
	low_sun += 1.5 * smoothstep(deg_to_rad(-9.0), deg_to_rad(-1.0), sun_elevation) * (1.0 - smoothstep(deg_to_rad(0.5), deg_to_rad(5.0), sun_elevation))
	_set_fill(maxf(look.ambient + 1.9 * low_sun, 1.0), STARLIGHT * night * (1.0 - 0.6 * storm.blackness), 1.0 - 0.42 * indoors)
	_environment.fog_density = log(2.0) / look.land_visibility
	_environment.fog_light_color = _to_srgb(air_light)
	_environment.fog_sun_scatter = 0.10 * look.haze * look.sunlight
	_environment.volumetric_fog_density = look.near_fog
	_environment.volumetric_fog_albedo = Color(0.92, 0.94, 0.97).lerp(Color(0.72, 0.62, 0.48), storm.dust * 0.6)
	_environment.adjustment_saturation = look.saturation
	_environment.adjustment_contrast = look.contrast
	_environment.adjustment_brightness = 1.0
	# Under a roof the eye opens a little, so the street outside looks bright.
	_environment.tonemap_exposure = look.exposure * _adaptation * _brightness * (1.0 + 0.2 * indoors)


## The engine scales only flat fill light; light taken from the sky picture keeps
## its own strength. What a look asks for beyond that is added as flat colour.
## `open` is the share of the sky that reaches the eye's surroundings.
func _set_fill(amount: float, extra: Color, open: float) -> void:
	var share := 1.0 / sqrt(amount)
	if _luma(extra) > 0.00001:
		share = minf(share, 0.85)
	var fill := (ambient_high * (amount - share) + extra) * open
	share *= open
	fill *= 1.0 / maxf(1.0 - share, 0.0001)
	_environment.ambient_light_sky_contribution = share
	var energy := maxf(maxf(fill.r, maxf(fill.g, fill.b)), 0.0001)
	_environment.ambient_light_color = _to_srgb(fill / energy)
	_environment.ambient_light_energy = energy if share < 0.999 else 0.0


## Light that falls from the storm itself: slate from the closed deck, sulphur
## from the vortex, then fire thrown back by the lowest cloud. One light carries
## all three, so its colour and direction drift instead of switching.
func _update_heart(storm: WeatherStorm, eye: Vector3, sky_e: Color) -> void:
	var from := storm.center + Vector3.UP * 980.0 - eye
	var distance := from.length()
	var shut := smoothstep(0.35, 0.9, storm.cover)
	var deck := Color(0.80, 0.92, 1.10) * _luma(sky_e) * DECK_LIGHT * shut
	var glow := SULPHUR * storm.yellow * 0.20 / (1.0 + pow(distance / 2100.0, 2.0))
	glow += FIRE * storm.ember * 0.085 / (1.0 + pow(distance / 1500.0, 2.0))
	var total := deck + glow
	var pale := Vector3(sun_direction.x, 0.0, sun_direction.z).normalized()
	var above := (Vector3.UP + pale * 0.45).normalized()
	var turn := _luma(glow) / maxf(_luma(total), 0.0001)
	_set_light(heart, above.slerp(from / maxf(distance, 1.0), turn), total, 0.004)
	# One set of shadows is enough while the sun still shows.
	heart.shadow_enabled = not sun.visible and not moon.visible


func _set_light(light: DirectionalLight3D, towards: Vector3, color: Color, threshold: float) -> void:
	var energy := maxf(color.r, maxf(color.g, color.b))
	light.visible = energy > threshold and towards.y > -0.02
	if not light.visible:
		return
	light.light_energy = energy
	light.light_color = _to_srgb(color / energy)
	light.basis = Basis.looking_at(-towards, Vector3.UP if absf(towards.y) < 0.99 else Vector3.RIGHT)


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
