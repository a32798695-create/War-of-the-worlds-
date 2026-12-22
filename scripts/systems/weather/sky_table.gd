class_name SkyTable
extends Resource
## Light colours of a clear sky by sun elevation, baked by
## tools/atmosphere/bake_sky.py from the same model as the sky textures.

enum Column { SUN_GROUND, SUN_CLOUD, SUN_HIGH, SKY_ON_GROUND, HORIZON_NEAR_SUN, HORIZON_OPPOSITE, HORIZON_MEAN, ZENITH }

@export var rows := 0
@export var columns := 0
## Elevation = sign(x) * x * x * 90 degrees, x from sun_x_min to 1.
@export var sun_x_min := -0.42
@export var values := PackedFloat32Array()


## Table coordinate 0..1 of a sun elevation in radians.
func slice_of(elevation: float) -> float:
	var x := signf(elevation) * sqrt(absf(rad_to_deg(elevation)) / 90.0)
	return clampf((x - sun_x_min) / (1.0 - sun_x_min), 0.0, 1.0)


## Colour for a sun of strength 1. Components are linear and may be tiny.
func sample(elevation: float, column: Column) -> Color:
	var at := slice_of(elevation) * (rows - 1)
	var row := mini(int(at), rows - 2)
	var f := at - row
	var i := row * columns + column * 3
	var j := i + columns
	return Color(
			lerpf(values[i], values[j], f),
			lerpf(values[i + 1], values[j + 1], f),
			lerpf(values[i + 2], values[j + 2], f))
