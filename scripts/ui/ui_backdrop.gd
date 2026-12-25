class_name UiBackdrop
extends Node3D
## The valley behind the main menu: one place above Fennick, shown under the sky
## of whichever chapter the player is looking at. The camera breathes and leans a
## little towards the pointer.
##
## Everything here together, with its shadows but without the machine, stays below
## 0.4 million triangles on a phone.

## Lightning struck; power 0..1 for the pen line under the title.
signal thundered(power: float)

## The machine team's own display piece is used as soon as it exists.
const DISPLAY := "res://scenes/tripod/harrow_display.tscn"
const MACHINE := "res://scenes/ui/menu_machine.tscn"
## Clumps of grass by model: how many, and from where to where they stand (metres).
const TUFTS: Array[Array] = [[1500, 1.5, 17.0], [1500, 1.5, 17.0], [4800, 14.0, 62.0]]
## Where the storm turns, far enough ahead to stand inside the picture.
const STORM := Vector3(860.0, 0.0, -2050.0)
## The sky for each page. phase and progress of an emergence, hour, everyday
## weather, mist, and whether the machine stands in the field.
const MOMENTS: Dictionary[StringName, Dictionary] = {
	&"": {"phase": EmergenceEvent.Phase.LIGHTNING, "at": 0.55, "hour": 17.1, "look": &"fair", "mist": 0.42, "machine": true, "bolts": 1.0},
	&"prologue": {"hour": 15.2, "look": &"fair", "mist": 0.0, "machine": false},
	&"storm": {"phase": EmergenceEvent.Phase.DARK_CLOUDS, "at": 0.72, "hour": 15.6, "look": &"fair", "mist": 0.0, "machine": false},
	&"wait": {"phase": EmergenceEvent.Phase.WAIT, "at": 0.62, "hour": 16.0, "look": &"fair", "mist": 0.35, "machine": false},
	&"emergence": {"phase": EmergenceEvent.Phase.EMERGENCE, "at": 0.5, "hour": 16.4, "look": &"fair", "mist": 0.2, "machine": false},
	&"invasion": {"phase": EmergenceEvent.Phase.EMERGENCE, "at": 0.97, "hour": 17.6, "look": &"fair", "mist": 0.5, "machine": true},
	&"free_roam": {"hour": 18.15, "look": &"fair", "mist": 0.12, "machine": false},
	&"rising": {"phase": EmergenceEvent.Phase.EMERGENCE, "at": 0.62, "hour": 16.4, "look": &"fair", "mist": 0.3, "machine": false},
	&"march": {"phase": EmergenceEvent.Phase.EMERGENCE, "at": 0.97, "hour": 16.9, "look": &"fair", "mist": 0.4, "machine": true},
	&"quiet": {"hour": 15.6, "look": &"fair", "mist": 0.05, "machine": true},
}

@export var atmosphere: WeatherAtmosphere
@export var camera: Camera3D
@export var tufts: MultiMeshInstance3D
## Where the machine stands, turned the way it should face.
@export var machine_spot: Marker3D
## Everything that has to be set down on the field.
@export var grounded: Array[Node3D] = []
## Weathered wood and stone. Rough as they are, the engine would still mirror the
## bright horizon along their edges.
@export var dull: Array[Node3D] = []
@export var tuft_model: PackedScene
## Height and growth of the field, baked together with the model.
@export var field_map: Image

var _moment: Dictionary = MOMENTS[&""]
var _machine: Node3D
var _hour := 17.1
var _clock := 0.0
var _next_bolt := 3.5
var _lean := Vector2.ZERO
var _rest: Transform3D


func _ready() -> void:
	_rest = camera.transform
	_rest.origin.y += height_at(_rest.origin.x, _rest.origin.z)
	camera.make_current()
	Game.weather = atmosphere
	atmosphere.clock_scale = 0.0
	for node: Node3D in grounded:
		node.position.y += height_at(node.position.x, node.position.z)
	for node: Node3D in dull:
		for part: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := (part as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				var material := mesh.surface_get_material(i) as StandardMaterial3D
				if material:
					material.metallic_specular = 0.1
	place_machine(DISPLAY if ResourceLoader.exists(DISPLAY) else MACHINE)
	_plant()
	_begin(MOMENTS[&""], 0.0)
	Events.lightning_struck.connect(func(_position: Vector3, intensity: float) -> void: thundered.emit(intensity))


func _exit_tree() -> void:
	if Game.weather == atmosphere:
		Game.clear_services()


## Show the sky and the field as they are when a chapter begins. An unknown or
## empty id brings back the opening view.
func show_chapter(id: StringName) -> void:
	var wanted: Dictionary = MOMENTS.get(id, MOMENTS[&""])
	if wanted != _moment:
		_begin(wanted, 1.3)


## Stand a machine in the field.
func place_machine(path: String) -> void:
	if _machine:
		_machine.queue_free()
	_machine = (load(path) as PackedScene).instantiate() as Node3D
	machine_spot.position.y = height_at(machine_spot.position.x, machine_spot.position.z)
	var standing := _machine as UiMenuMachine
	if standing:
		standing.ground = height_at
		standing.viewer = _rest.origin
	machine_spot.add_child(_machine)


## Another page hides it, or has gone again.
func rest(on: bool) -> void:
	process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if not on:
		Game.weather = atmosphere


func _begin(moment: Dictionary, seconds: float) -> void:
	_moment = moment
	atmosphere.set_weather(moment.look, seconds * 2.0)
	if moment.has("phase"):
		atmosphere.storm.stage(moment.phase, moment.at, STORM, seconds)
	else:
		atmosphere.storm.stage(EmergenceEvent.Phase.DARK_CLOUDS, 0.0, STORM, seconds)
	if seconds <= 0.0:
		_hour = moment.hour
		atmosphere.extra_mist = moment.mist
	_next_bolt = minf(_next_bolt, 2.5)


func _process(delta: float) -> void:
	_clock += delta
	var ease_ := 1.0 - exp(-delta * 1.1)
	_hour = lerpf(_hour, _moment.hour, ease_)
	atmosphere.set_time_of_day(_hour)
	atmosphere.extra_mist = lerpf(atmosphere.extra_mist, _moment.mist, ease_)
	if _machine:
		_machine.visible = _moment.machine
	_next_bolt -= delta
	if _moment.has("bolts") and _next_bolt <= 0.0:
		_next_bolt = randf_range(5.0, 13.0)
		var bearing := randf_range(-0.42, 0.62)
		var away := randf_range(1500.0, 3600.0)
		atmosphere.strike_lightning(Vector3(sin(bearing) * away, 20.0, -cos(bearing) * away), randf_range(0.55, 1.0))
	_move_camera(delta)


func _move_camera(delta: float) -> void:
	var view := get_viewport().get_visible_rect().size
	var pointer := Vector2.ZERO
	if not UiDevice.is_pad() and not UiDevice.is_touch():
		pointer = ((get_viewport().get_mouse_position() / view) * 2.0 - Vector2.ONE).clampf(-1.0, 1.0)
	_lean = _lean.lerp(pointer, 1.0 - exp(-delta * 2.0))
	var drift := Vector3(sin(_clock * 0.071) * 0.55, sin(_clock * 0.113) * 0.07, cos(_clock * 0.053) * 0.5)
	drift += Vector3(_lean.x * 0.42, -_lean.y * 0.14, 0.0)
	var turn := Basis.from_euler(Vector3(deg_to_rad(-_lean.y * 0.7 + sin(_clock * 0.091) * 0.25), deg_to_rad(-_lean.x * 1.1 + sin(_clock * 0.047) * 0.5), 0.0))
	camera.transform = Transform3D(_rest.basis * turn, _rest.origin + _rest.basis * drift)
	# Keep the framing on wide and on square screens.
	camera.fov = clampf(46.0 * pow((16.0 / 9.0) / maxf(view.aspect(), 0.5), 0.35), 40.0, 60.0)


## Height of the field. The map covers x -64..64, z 0..-128.
func height_at(x: float, z: float) -> float:
	var c := _map_at(x, z)
	return (c.r8 * 256 + c.g8) / 65535.0 * 16.0 - 8.0


func _map_at(x: float, z: float) -> Color:
	var n := field_map.get_width()
	return field_map.get_pixel(clampi(int((x + 64.0) / 128.0 * n), 0, n - 1), clampi(int(-z / 128.0 * n), 0, n - 1))


## Scatter the long grass, dense in front of the camera and thinner behind. The
## last model is the simple one for the distance.
func _plant() -> void:
	var source := tuft_model.instantiate()
	var meshes: Array[Mesh] = []
	for part: Node in source.find_children("*", "MeshInstance3D", true, false):
		meshes.append((part as MeshInstance3D).mesh)
	source.free()
	var dice := RandomNumberGenerator.new()
	dice.seed = 26
	var holders: Array[MultiMeshInstance3D] = [tufts]
	while holders.size() < meshes.size():
		var twin := tufts.duplicate() as MultiMeshInstance3D
		tufts.get_parent().add_child(twin)
		holders.append(twin)
	for k in meshes.size():
		var crowd := MultiMesh.new()
		crowd.transform_format = MultiMesh.TRANSFORM_3D
		crowd.use_custom_data = true
		crowd.mesh = meshes[k]
		crowd.instance_count = roundi(TUFTS[k][0] * clampf(float(Settings.gfx(&"vegetation")), 0.2, 1.3))
		for i in crowd.instance_count:
			crowd.set_instance_transform(i, _spot(dice, TUFTS[k][1], TUFTS[k][2]))
			crowd.set_instance_custom_data(i, Color(dice.randf(), 0, 0))
		holders[k].multimesh = crowd


func _spot(dice: RandomNumberGenerator, from: float, to: float) -> Transform3D:
	for attempt in 12:
		var away := from + (to - from) * pow(dice.randf(), 1.3)
		var bearing := dice.randf_range(-0.86, 0.86)
		var at := Vector3(sin(bearing) * away, 0.0, -cos(bearing) * away)
		var grows := _map_at(at.x, at.z).b
		if dice.randf() > grows:
			continue
		at.y = height_at(at.x, at.z)
		var size := dice.randf_range(0.65, 1.25) * lerpf(0.55, 1.0, grows)
		return Transform3D(Basis.from_euler(Vector3(0, dice.randf() * TAU, 0)).scaled(Vector3(1.15, 1.0, 1.15) * size), at)
	return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -5, 0))
