class_name WeatherLook
extends Resource
## How one kind of weather looks and feels. Atmosphere blends between these.

@export_group("Cloud")
## Share of the sky covered. Above 1 closes the last gaps.
@export_range(0.0, 1.6, 0.01) var coverage := 0.35
## 0 flat sheets .. 1 heaped cumulus.
@export_range(0.0, 1.0, 0.01) var cloud_type := 1.0
@export_range(200.0, 3000.0, 10.0, "suffix:m") var cloud_base := 1150.0
@export_range(200.0, 3000.0, 10.0, "suffix:m") var cloud_thickness := 1500.0
@export_range(0.0, 3.0, 0.01) var cloud_density := 1.0
## Ice cloud at 8600 m.
@export_range(0.0, 1.0, 0.01) var cirrus := 0.35

@export_group("Air")
## Aerosol in the clear air. Whitens the sky and widens the glow round the sun.
@export_range(0.0, 6.0, 0.01) var haze := 1.0
## Distance over which clouds sink into the haze.
@export_range(1000.0, 90000.0, 100.0, "suffix:m") var cloud_visibility := 28000.0
## Distance at which half of the land's own colour is lost.
@export_range(40.0, 40000.0, 10.0, "suffix:m") var land_visibility := 7000.0
## Mist lying in low ground, 0..1.
@export_range(0.0, 1.0, 0.01) var mist := 0.05
## Density of the volumetric fog close to the player.
@export_range(0.0, 0.2, 0.0001) var near_fog := 0.0008

@export_group("Light")
## Direct sun or moon that gets through the cloud, 0..1.
@export_range(0.0, 1.0, 0.01) var sunlight := 1.0
## Brightness of the clear sky behind and below the clouds.
@export_range(0.0, 2.0, 0.01) var sky_gain := 1.0
## Fill light on the land, relative to what the sky gives.
@export_range(0.0, 6.0, 0.01) var ambient := 1.0
@export_range(0.1, 6.0, 0.01) var exposure := 1.0
@export_range(0.0, 2.0, 0.01) var saturation := 1.0
@export_range(0.5, 2.0, 0.01) var contrast := 1.0
## Colour cast on cloud and air.
@export var tint := Color.WHITE

@export_group("Motion")
## 0 calm .. 1 gale.
@export_range(0.0, 1.5, 0.01) var wind := 0.2
@export_range(0.0, 1.0, 0.01) var gusts := 0.35
@export_range(0.0, 1.0, 0.01) var rain := 0.0
@export_range(0.0, 1.0, 0.01) var leaves := 0.1
@export_range(0.0, 1.0, 0.01) var dust := 0.0

const FIELDS: Array[StringName] = [
	&"coverage", &"cloud_type", &"cloud_base", &"cloud_thickness", &"cloud_density", &"cirrus",
	&"haze", &"cloud_visibility", &"land_visibility", &"mist", &"near_fog",
	&"sunlight", &"sky_gain", &"ambient", &"exposure", &"saturation", &"contrast", &"tint",
	&"wind", &"gusts", &"rain", &"leaves", &"dust",
]
## Distances blend by ratio, so fog closes in evenly instead of all at the end.
const BY_RATIO: Array[StringName] = [&"cloud_visibility", &"land_visibility"]


func copy_from(other: WeatherLook) -> void:
	for field: StringName in FIELDS:
		set(field, other.get(field))


## Become the mix of two looks; t 0 is a, 1 is b.
func set_mix(a: WeatherLook, b: WeatherLook, t: float) -> void:
	if t <= 0.0:
		copy_from(a)
		return
	if t >= 1.0:
		copy_from(b)
		return
	for field: StringName in FIELDS:
		if BY_RATIO.has(field):
			set(field, a.get(field) * pow(b.get(field) / a.get(field), t))
		else:
			set(field, lerp(a.get(field), b.get(field), t))
