class_name VehicleTraffic
extends Node
## The other cars on the roads round the player. They are parked cars of the valley, taken from where
## nobody can see it, and they go on along the roads, on the right, as fast as one drives there. When a
## machine comes near they are left where they stand; from the invasion on nobody sets out any more.

const KINDS: Array[StringName] = [&"car", &"pickup", &"van", &"utility"]
## Cars that drive at a time, by level of quality.
const MOST: Array[int] = [3, 5, 7, 8]
## They come into the picture's world between these two distances from the player, and leave it here.
const INNER := 150.0
const OUTER := 330.0
const GONE := 430.0
## Abandoned cars that keep their open door; those beyond stand in the world like any parked one.
const LEFT_MOST := 12
const LEFT_FAR := 170.0
## A machine this near, or this near and in sight, and everybody leaves his car.
const TERROR := 130.0
const SIGHT := 240.0

@export var fleet: VehicleFleet

var cars: Array[TrafficCar] = []

var _parked: WorldMeshLibrary
var _graph: RoadGraph
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _rng := RandomNumberGenerator.new()
var _driver := TrafficDriver.new(self)
## Car -> the last two points of its way.
var _ends: Dictionary[TrafficCar, Vector2i] = {}
var _turn := 0
var _wait := 2.0
## Cars that stand open on the roads while they are out of sight and the world has them: place, and
## whether the lamps are on.
var _open: Dictionary[int, Array] = {}
var _strewn := false
var _strew_left := 0


func _ready() -> void:
	Events.machine_footfall.connect(_on_footfall)
	Events.alarm_raised.connect(_on_alarm)
	Events.object_hurt.connect(func(id: int, _burnt: float, _wrecked: bool) -> void: _open.erase(id))
	Events.game_phase_changed.connect(func(phase: int, _was: int) -> void:
		if phase == Game.Phase.INVASION and not _strewn:
			_strewn = true
			_strew_left = [14, 22, 30, 36][clampi(Settings.level(), 0, 3)])


func prepare() -> void:
	_rng.seed = 4711
	_parked = load("res://models/world/kit/vehicles.res") as WorldMeshLibrary
	_graph = Game.world.get_road_graph()
	if _graph == null:
		return
	for i in _graph.points.size():
		var cell := _cell(_graph.points[i])
		if not _cells.has(cell):
			_cells[cell] = PackedInt32Array()
		_cells[cell].append(i)
		if i % 1500 == 1499:
			await get_tree().process_frame


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / 128.0), floori(at.z / 128.0))


func _physics_process(delta: float) -> void:
	var focus := fleet.get_focus()
	if _graph == null or focus == null:
		return
	_turn += 1
	if not cars.is_empty():
		var car := cars[_turn % cars.size()]
		if car.state != TrafficCar.State.LEFT:
			look_ahead(car, delta * cars.size())
		car.show_for(_eye())
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.6
		_manage(focus.global_position)


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else fleet.get_focus().global_position


# --- The road ahead ------------------------------------------------------------------------------------------------

## What a driver does with one look: more road, others and people on it, and machines.
func look_ahead(car: TrafficCar, again := 0.1) -> void:
	if car.left_ahead() < 150.0:
		_go_on(car)
	_driver.look(car, again)
	car.lights = Game.weather.get_darkness() > 0.35
	var machine := Game.machines.get_nearest(car.global_position) if Game.machines else null
	if machine:
		var far := machine.global_position.distance_to(car.global_position)
		if far < TERROR or (far < SIGHT and Game.world.has_line_of_sight(car.global_position + Vector3.UP * 1.3, machine.global_position + Vector3.UP * 22.0)):
			_scare(car)


## Of two cars whose ways cross: the one on the wider road, else the one that comes from the right.
func goes_first(other: TrafficCar, car: TrafficCar) -> bool:
	var wide := _graph.half[_ends[other].x] - _graph.half[_ends[car].x]
	if absf(wide) > 0.4:
		return wide > 0.0
	return (other.global_position - car.global_position).dot(car.global_basis.x) > 0.0


## Half the width of the road at a place.
func half_at(at: Vector3) -> float:
	var i := _graph.nearest_point(at, 2)
	return _graph.half[i] if i >= 0 else 3.0


## Another piece of road at the end of its way: mostly straight on, sometimes round a corner.
func _go_on(car: TrafficCar) -> void:
	var ends := _ends[car]
	var points := PackedVector3Array()
	var fast := PackedFloat32Array()
	for n in 14:
		var next := _choose(ends.x, ends.y)
		if next < 0:
			break
		points.append(_lane(ends.x, ends.y, next))
		fast.append(_graph.pace[ends.y] * 0.94)
		ends = Vector2i(ends.y, next)
	_ends[car] = ends
	if not points.is_empty():
		car.go_on(points, fast)
		car.unseen = 0.0


func _lane(before: int, at: int, after: int) -> Vector3:
	var way := _graph.points[after] - _graph.points[before]
	way.y = 0.0
	return _graph.lane_at(at, way.normalized())


func _choose(before: int, at: int) -> int:
	var came := (_graph.points[at] - _graph.points[before]).normalized()
	var best := -1
	var most := -INF
	for next in _graph.neighbors(at):
		if next == before or not _graph.may_drive(at, next):
			continue
		var straight := came.dot((_graph.points[next] - _graph.points[at]).normalized())
		if straight < -0.1:
			continue
		var wish := straight + _graph.half[next] * 0.04 + _rng.randf() * 0.75
		if wish > most:
			most = wish
			best = next
	return best


# --- Who drives ----------------------------------------------------------------------------------------------------

func _manage(here: Vector3) -> void:
	var driving := 0
	var left := 0
	for car: TrafficCar in cars.duplicate():
		var far := car.global_position.distance_to(here)
		if car.state == TrafficCar.State.LEFT:
			left += 1
			if car.is_empty() and far > LEFT_FAR and not _is_seen(car.global_position):
				var record := [car.global_position, car.lights]
				var id := car.id
				give_back(car, car.global_transform)
				if not cars.has(car):
					_open[id] = record
			continue
		driving += 1
		if far > GONE or car.left_ahead() < 8.0 or (car.speed < 0.1 and far > OUTER):
			if not _is_seen(car.global_position) and not _send(car, here):
				give_back(car, car.home)
	_open_near(here, LEFT_MOST - left)
	if _strew_left > 0:
		_strew_left -= 1
		_strew(here)
	elif driving < MOST[clampi(Settings.level(), 0, 3)] and may_drive():
		_set_out(here)


## Cars that were left on the road stand there with their door open again when the player comes back.
func _open_near(here: Vector3, most: int) -> void:
	for id: int in _open.keys():
		if most <= 0:
			return
		if (_open[id][0] as Vector3).distance_to(here) > LEFT_FAR - 25.0:
			continue
		var record := _open[id]
		_open.erase(id)
		var object := Game.world.get_object(id)
		if object == null or not object.is_sound() or fleet.get_look(object.model) == null or object.place.origin.distance_to(record[0]) > 1.0:
			continue
		var place := object.place
		var model := object.model
		if Game.world.take_object(id):
			var car := bring(id, model)
			car.lights = record[1]
			car.stand_left(place, 1.0)
			most -= 1
			return


## The player takes a car that somebody has left.
func hand_over(id: int) -> TrafficCar:
	for car in cars:
		if car.id == id and car.is_empty():
			let_go(car)
			return car
	return null


## Somebody runs into it: it is no longer a car of the traffic.
func let_go(car: TrafficCar) -> void:
	cars.erase(car)
	_ends.erase(car)


func may_drive() -> bool:
	return Game.phase in [Game.Phase.PROLOGUE, Game.Phase.STORM, Game.Phase.WAIT]


func _is_seen(at: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null or at.distance_to(camera.global_position) > 380.0 or not camera.is_position_in_frustum(at + Vector3.UP):
		return false
	return Game.world.has_line_of_sight(camera.global_position, at + Vector3.UP * 1.3)


## Somebody drives off with a parked car from where the player cannot see it.
func _set_out(here: Vector3) -> void:
	var road := _find_road(here)
	if road.x < 0:
		return
	var at := _graph.points[road.x]
	for object in Game.world.find_objects(KINDS, at, 260.0):
		if object.moved or not object.is_sound() or fleet.get_look(object.model) == null or object.place.origin.distance_to(here) < INNER or _is_seen(object.place.origin):
			continue
		var place := object.place
		var model := object.model
		if not Game.world.take_object(object.id):
			continue
		var car := bring(object.id, model)
		car.home = place
		if not _begin(car, road):
			give_back(car, place)
		return


func bring(object: int, model: StringName) -> TrafficCar:
	var car := TrafficCar.new()
	car.dress_up(fleet.get_look(model), _parked.mesh(model), object)
	add_child(car)
	cars.append(car)
	_ends[car] = Vector2i(-1, -1)
	return car


## A car that is out of sight comes round again somewhere else.
func _send(car: TrafficCar, here: Vector3) -> bool:
	var road := _find_road(here) if may_drive() else Vector2i(-1, -1)
	return road.x >= 0 and _begin(car, road)


func _begin(car: TrafficCar, road: Vector2i) -> bool:
	var points := PackedVector3Array([_lane(road.x, road.x, road.y)])
	var fast := PackedFloat32Array([_graph.pace[road.x]])
	var ends := road
	for n in 16:
		var next := _choose(ends.x, ends.y)
		if next < 0:
			break
		points.append(_lane(ends.x, ends.y, next))
		fast.append(_graph.pace[ends.y] * 0.94)
		ends = Vector2i(ends.y, next)
	if points.size() < 5:
		return false
	_ends[car] = ends
	car.start(TrafficWay.new(points, fast), fast[0] * 0.8)
	car.unseen = 0.0
	return true


## Two points of a road out of sight, that lead roughly towards the player and where nobody is.
func _find_road(here: Vector3) -> Vector2i:
	for attempt in 6:
		var a := _rng.randf() * TAU
		var spot := here + Vector3(sin(a), 0.0, cos(a)) * _rng.randf_range(INNER + 30.0, OUTER - 30.0)
		var cell: PackedInt32Array = _cells.get(_cell(spot), PackedInt32Array())
		if cell.is_empty():
			continue
		var i := cell[_rng.randi() % cell.size()]
		var at := _graph.points[i]
		var far := at.distance_to(here)
		if far < INNER or far > OUTER or _is_seen(at) or _is_taken(at):
			continue
		for next in _graph.neighbors(i):
			if _graph.may_drive(i, next) and (_graph.points[next] - at).dot(here - at) > 0.0:
				return Vector2i(i, next)
	return Vector2i(-1, -1)


func _is_taken(at: Vector3) -> bool:
	for car in cars:
		if car.global_position.distance_to(at) < 45.0:
			return true
	for car in fleet.cars:
		if car.global_position.distance_to(at) < 45.0:
			return true
	return false


## Out of the traffic and into the world, at this place.
func give_back(car: TrafficCar, at: Transform3D) -> void:
	if car.id >= 0 and not Game.world.place_object(car.id, at):
		return
	drop(car)


func drop(car: TrafficCar) -> void:
	let_go(car)
	car.queue_free()


# --- When the machines come -----------------------------------------------------------------------------------------

func _scare(car: TrafficCar) -> void:
	var i := _graph.nearest_point(car.global_position, 2) if _graph else -1
	car.flee(_graph.half[i] * 0.5 if i >= 0 else 1.6)


func _on_alarm(at: Vector3, radius: float, level: float) -> void:
	if level < 0.5:
		return
	for car in cars:
		if car.global_position.distance_to(at) < minf(radius, SIGHT):
			_scare(car)


## A foot comes down on a car. The world flattens what stands there in the same moment, so it gets the
## car back. Nobody is in it any more.
func _on_footfall(_machine: Node3D, at: Vector3, _strength: float) -> void:
	for car: TrafficCar in cars.duplicate():
		if Vector2(car.global_position.x - at.x, car.global_position.z - at.z).length() < VehicleFleet.UNDERFOOT:
			car.leave_now(at, VehicleFleet.UNDERFOOT + 1.5)
			give_back(car, car.global_transform)


## Cars left on the roads before the player gets there: at the side, across the lane, at odd angles.
func _strew(here: Vector3) -> void:
	for attempt in 8:
		var a := _rng.randf() * TAU
		var spot := here + Vector3(sin(a), 0.0, cos(a)) * _rng.randf_range(INNER, 1500.0)
		var cell: PackedInt32Array = _cells.get(_cell(spot), PackedInt32Array())
		if cell.is_empty():
			continue
		var i := cell[_rng.randi() % cell.size()]
		var at := _graph.points[i]
		if _graph.half[i] < 2.6 or at.distance_to(here) < INNER or _is_seen(at):
			continue
		for next in _graph.neighbors(i):
			if not _graph.may_drive(i, next):
				continue
			for object in Game.world.find_objects(KINDS, at, 380.0):
				if object.moved or not object.is_sound() or object.place.origin.distance_to(here) < INNER or _is_seen(object.place.origin):
					continue
				var way := (_graph.points[next] - at).normalized()
				# Farther out than one drives: past it there is room for a car.
				var place := _graph.lane_at(i, way) + way.cross(Vector3.UP) * (_graph.half[i] * 0.5 - 0.7)
				place.y = Game.world.get_floor_height(place.x, place.z)
				var turn := Basis.looking_at(way.rotated(Vector3.UP, _rng.randfn(0.0, 0.28)), Game.world.get_normal(place.x, place.z))
				# Most left in a hurry: door open, some with their lamps still on.
				if Game.world.place_object(object.id, Transform3D(turn, place)) and _rng.randf() < 0.7:
					_open[object.id] = [place, _rng.randf() < 0.6]
				return


# --- A stored day --------------------------------------------------------------------------------------------------

func save_state() -> Dictionary:
	var out := {}
	if _strewn:
		out["strewn"] = _strew_left
	var home: Array = []
	var left: Array = []
	for car in cars:
		if car.state == TrafficCar.State.LEFT:
			left.append([car.id, car.global_transform, car.look.kind.shape.model, car.lights])
		else:
			home.append([car.id, car.home])
	for id in _open:
		left.append([id, _open[id][0], &"", _open[id][1]])
	if not home.is_empty():
		out["home"] = home
	if not left.is_empty():
		out["left"] = left
	return out


func load_state(state: Dictionary) -> void:
	for car: TrafficCar in cars.duplicate():
		drop(car)
	_open.clear()
	_strewn = state.has("strewn")
	_strew_left = state.get("strewn", 0)
	# Who was on the road is parked at home again; others will drive soon.
	for one: Array in state.get("home", []):
		Game.world.place_object(one[0], one[1])
	for one: Array in state.get("left", []):
		if one[1] is Transform3D:
			Game.world.place_object(one[0], one[1])
			_open[one[0]] = [(one[1] as Transform3D).origin, one[3]]
		else:
			_open[one[0]] = [one[1], one[3]]
