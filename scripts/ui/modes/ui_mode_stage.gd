class_name UiModeStage
extends Node3D
## One evening seen from both sides, for the two cards of the mode page: a street of the town with
## somebody in it who has stopped, and the machine on the hillside above, its lamps going over the
## roofs. One camera stands behind the person, the other behind the machine.
##
## Everything is the game's own: houses, cars and lamps of the world's kit, the person one plays,
## the machine as the menu knows it, the real sky and weather. It needs no world around it.
## build() puts it up a little in each picture; it moves between wake() and rest().

## Everything stands. Until then nothing of it should be shown.
signal built

## What each picture has to show, as slopes from the eye: up, down and to either side of straight
## ahead. The lens is shifted instead of tilted, so that walls and lamp posts stay upright.
const SHOWS: Array[Vector3] = [Vector3(0.405, 0.35, 0.29), Vector3(0.36, 0.43, 0.34)]
## So far to the right of the middle it stands, as a share of the width: the person beside the big word on
## the card and not behind it.
const ASIDE: Array[float] = [0.05, 0.0]
## Share of a picture that stays free above it.
const HEADROOM := 0.03
## How far the eye of each camera wanders about its place in metres.
const WANDER: Array[Vector3] = [Vector3(0.16, 0.05, 0.22), Vector3(1.6, 0.35, 1.2)]
## How much further than in the game the eye opens for each picture: the town below the machine has to be
## seen on a phone in the sun.
const OPENS: Array[float] = [1.0, 1.3]
## Share of light the lamps' beams show in the evening air beyond what the machine gives them.
const BEAM_HAZE := 0.16

@export var town: UiModeTown
@export var atmosphere: WeatherAtmosphere
@export var machine: HarrowDisplay
## Behind the person, and behind the machine. Only their places count, see film().
@export var eyes: Array[Camera3D] = []
## Trees and whatever else has to be set down on the land.
@export var grounded: Array[Node3D] = []
@export var hour := 18.35
@export var look: StringName = &"fair"
@export var haze := 0.4
@export_range(0.0, 1.0) var wet := 0.55

## False when somebody else calls build(), wake() and rest(). By itself it is only looked at by tools.
var by_itself := true
var is_built := false

var _clock := 0.0
var _places: Array[Transform3D] = []
var _weather: WeatherProvider


func _ready() -> void:
	# After the sky has said how dark it is: here the lamps are lit before the light has gone.
	process_priority = 10
	for node in grounded:
		node.position.y += height_at(node.position.x, node.position.z)
	for eye in eyes:
		eye.position.y += height_at(eye.position.x, eye.position.z)
		_places.append(eye.transform)
	atmosphere.clock_scale = 0.0
	atmosphere.set_weather(look, 0.0)
	Events.settings_changed.connect(_spare_the_sky)
	_spare_the_sky(&"graphics")
	if by_itself:
		wake()
		build()
	else:
		rest()


func _exit_tree() -> void:
	rest()


## The sky of a card half as high as the glass needs no larger pictures of clouds than MEDIUM has: at ULTRA
## they would take 80 MB. After the weather has heard of the change.
func _spare_the_sky(section: StringName) -> void:
	if section == &"graphics" and int(Settings.gfx(&"clouds")) > 1:
		atmosphere.dome.set_quality(1)


func build() -> void:
	await town.build(eyes[1].position)
	is_built = true
	built.emit()


## The evening begins to move, and the machine asks its weather how far its lamps show.
func wake() -> void:
	if Game.weather != atmosphere:
		_weather = Game.weather
		Game.weather = atmosphere
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(4096, 0, 0, 2))
	process_mode = Node.PROCESS_MODE_INHERIT


func rest() -> void:
	# On the way into a session the sky of the menu has already gone.
	if Game.weather == atmosphere and is_instance_valid(_weather) and _weather.is_inside_tree():
		Game.weather = _weather
	process_mode = Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	_clock += delta
	atmosphere.set_time_of_day(hour)
	atmosphere.extra_mist = haze
	atmosphere.wetness = wet
	RenderingServer.global_shader_parameter_set(&"night_factor", 1.0)
	_sweep()
	for spot in town.far_lamps:
		var up := global_transform * spot
		machine.fx.show_glow(up, 1.5, WorldLamps.LAMPLIGHT * 0.9, 0.4)
		machine.fx.show_glow(up - Vector3(0.0, 5.7, 0.0), 11.0, WorldLamps.LAMPLIGHT * 0.10, 0.2, 1.0)


## Height of the ground for the feet of the machine, in stage space.
func height_at(x: float, z: float) -> float:
	return UiModeGround.height(x, z)


## For tools: see it through one of the two cameras in the shape of the window.
func look_from(which: int, covered := 0.3) -> void:
	eyes[which].make_current()
	film(which, eyes[which], get_viewport().get_visible_rect().size.aspect(), covered)


## Hold a camera of any viewport of this world where one of the two eyes is now. shape: width of its
## picture by its height; covered: share of the height, from below, that words lie on; middle: share
## of the width that is always seen; lean: -1..1, which way the player leans.
func film(which: int, camera: Camera3D, shape: float, covered: float, middle := 1.0, lean := Vector2.ZERO) -> void:
	var place := _places[which]
	var t := _clock + which * 40.0
	var drift := Vector3(sin(t * 0.13) + lean.x * 1.3, sin(t * 0.19 + 1.0) - lean.y, cos(t * 0.097)) * WANDER[which]
	var turn := Basis.from_euler(Vector3(sin(t * 0.11) * 0.006 - lean.y * 0.010, sin(t * 0.083) * 0.010 - lean.x * 0.016, 0.0))
	camera.global_transform = global_transform * Transform3D(place.basis * turn, place.origin + place.basis * drift)
	var shows := SHOWS[which]
	var free := 1.0 - covered - HEADROOM
	var tall := maxf((shows.x + shows.y) / free, 2.0 * shows.z / maxf(shape * middle, 0.1))
	# From the upper edge down to straight ahead, with what is shown in the middle of the free part.
	var above := (HEADROOM + free * 0.5) * tall + (shows.x - shows.y) * 0.5
	var aside := -ASIDE[which] * shape * middle * tall
	camera.set_frustum(tall * camera.near, Vector2(aside, above - tall * 0.5) * camera.near, camera.near, camera.far)
	var eye := camera.get_world_3d().camera_attributes as CameraAttributesPractical
	if eye:
		if camera.attributes == null:
			camera.attributes = eye.duplicate() as CameraAttributes
		(camera.attributes as CameraAttributesPractical).exposure_multiplier = eye.exposure_multiplier * OPENS[which]


## The lamps go over the street and the roofs, each on a way of its own.
func _sweep() -> void:
	for i in 2:
		var t := _clock * (0.16 + 0.05 * i) + i * 2.1
		var at := Vector3(sin(t) * 26.0 + sin(t * 2.3) * 9.0, 0.0, -46.0 + sin(t * 0.63 + 1.0) * 44.0)
		machine.lamps.targets[i] = global_transform * at
		var pod := machine.rig.bone_transform(HarrowLamps.PODS[i])
		var from := pod.origin - pod.basis.z
		var length := minf(from.distance_to(machine.lamps.spots[i]) * 1.06, machine.config.beam_length)
		machine.fx.show_beam(from, pod.basis, length, length * machine.config.beam_spread, machine.config.lamp_color * 1.5, BEAM_HAZE)
