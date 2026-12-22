class_name SkyClock
extends RefCounted
## Where sun, moon and stars stand over the Corrow Valley at a given hour.
## Early October at 47 degrees north: sunrise about 7:00, sunset about 18:30.

const LATITUDE := deg_to_rad(47.0)
const SUN_DECLINATION := deg_to_rad(-3.5)
const MOON_DECLINATION := deg_to_rad(9.0)
const SOLAR_NOON := 12.75
## The moon trails the sun by this many hours: a little before full.
const MOON_LAG := 10.6


static func sun_direction(hours: float) -> Vector3:
	return _direction((hours - SOLAR_NOON) / 24.0 * TAU, SUN_DECLINATION)


static func moon_direction(hours: float) -> Vector3:
	return _direction((hours - SOLAR_NOON - MOON_LAG) / 24.0 * TAU, MOON_DECLINATION)


## Rotation from the world into the frame the stars are fixed in.
static func star_basis(hours: float) -> Basis:
	var pole := Vector3(0.0, sin(LATITUDE), -cos(LATITUDE))
	return Basis(pole, hours / 24.0 * TAU)


## Unit vector from hour angle and declination; +X east, -Z north.
static func _direction(hour_angle: float, declination: float) -> Vector3:
	var up := sin(LATITUDE) * sin(declination) + cos(LATITUDE) * cos(declination) * cos(hour_angle)
	var east := -cos(declination) * sin(hour_angle)
	var north := cos(LATITUDE) * sin(declination) - sin(LATITUDE) * cos(declination) * cos(hour_angle)
	return Vector3(east, up, -north).normalized()
