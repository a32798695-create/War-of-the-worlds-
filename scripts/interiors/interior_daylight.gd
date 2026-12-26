class_name InteriorDaylight
extends RefCounted
## What the rooms get of the weather: the day through their windows, lightning, the moon. The eye opens in a dim
## room, but not as far as it does under the open sky: a storm is darker indoors than a clear morning.

const CLEAR := 0.48                ## Light on open ground on a clear morning ...
const SEEN := 0.46                 ## ... and as a room is to show it then.
const OPENS := 0.55                ## 1 shows every weather as dark as it is, 0 shows all of them alike.
const STORM := 0.65                ## What the deck of a storm leaves of it.
const NIGHT := Color(0.032, 0.043, 0.064)  ## Always there at night, so that outlines can be made out ...
const BY_LAMPS := 0.3              ## ... but this is left of it for eyes that are used to a burning lamp.
const FLASH := Color(0.85, 0.97, 1.18)
const LAMPS_BELOW := 0.42          ## Light at which people begin to think of their lamps.

## Light of the open sky outside, for the shaders.
var colour := Color(0.5, 0.5, 0.5)
## How much people at home want a lamp, 0 to 1.
var gloom := 0.0
## What a white floor would show at `colour`, against what a person gets of the sky.
var share := 1.0

var _storm := 0.0


## `ground_share` is what sunlit ground adds to the light of the sky, `lamplight` how brightly lamps burn round the
## viewer, 0 to 1.
func update(delta: float, eye: Vector3, ground_share: float, lamplight: float) -> void:
	var weather := Game.weather as WeatherAtmosphere
	if weather == null:
		return
	var lighting := weather.lighting
	var day := lighting.land_fill + lighting.beam * (ground_share * maxf(lighting.beam_direction.y, 0.0))
	var bright := maxf(day.get_luminance(), 0.0001)
	_storm = move_toward(_storm, 1.0 if weather.get_weather() in [&"storm", &"unnatural"] else 0.0, delta * 0.12)
	var seen := SEEN * pow(bright / CLEAR, OPENS) * lerpf(1.0, STORM, _storm)
	var light := day * (seen / bright) + NIGHT * (lighting.night * lerpf(1.0, BY_LAMPS, lamplight))
	gloom = clampf(1.0 - light.get_luminance() / LAMPS_BELOW, 0.0, 1.0)
	var flash := weather.lightning.flash
	if flash.w > 0.001:
		var far := eye.distance_to(Vector3(flash.x, flash.y, flash.z)) / 900.0
		light += FLASH * (flash.w / ((1.0 + 0.45 * flash.w) * (1.0 + far * far)))
	light *= float(Settings.get_value(&"graphics", &"brightness"))
	light.a = 1.0
	share = light.get_luminance() / maxf(lighting.land_fill.get_luminance() * lighting.exposure, 0.0001)
	colour = light / maxf(lighting.exposure, 0.0001)
