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

@export var fleet: VehicleFleet

var cars: Array[TrafficCar] = []

var _roads: TrafficRoads
var _driver := TrafficDriver.new(self)
var _flight := TrafficFlight.new(self)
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
	Events.alarm_raised.connect(_on_alarm)
	Events.object_hurt.connect(func(id: int, _burnt: float, _wrecked: bool) -> void: _open.erase(id))
	Events.game_phase_changed.connect(func(phase: int, _was: int) -> void:
		if phase == Game.Phase.INVASION and not _strewn:
			_strewn = true
			_strew_left = [14, 22, 30, 36][clampi(Settings.level(), 0, 3)])


func prepare() -> void:
	var graph := Game.world.get_road_graph()
	if graph == null:
		return
	var roads := TrafficRoads.new(graph)
	await roads.survey(get_tree())
	_roads = roads


func _physics_process(delta: float) -> void:
	var focus := fleet.get_focus()
	if _roads == null or focus == null:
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
	_flight.look(car)


## Of two cars whose ways cross: the one on the wider road, else the one that comes from the right.
func goes_first(other: TrafficCar, car: TrafficCar) -> bool:
	var half := _roads.graph.half
	var wide := half[_ends[other].x] - half[_ends[car].x]
	if absf(wide) > 0.4:
		return wide > 0.0
	return (other.global_position - car.global_position).dot(car.global_basis.x) > 0.0


## Half the width of the road at a place.
func half_at(at: Vector3) -> float:
	return _roads.half_at(at)


## Metres that are free behind a car, up to `reach`.
func room_behind(car: TrafficCar, reach: float) -> float:
	return _driver.room_behind(car, reach)


## Another piece of road at the end of its way.
func _go_on(car: TrafficCar) -> void:
	var points := PackedVector3Array()
	var fast := PackedFloat32Array()
	_ends[car] = _roads.go_on(_ends[car], 14, points, fast)
	if not points.is_empty():
		car.go_on(points, fast)
		car.unseen = 0.0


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
	_flight.warn(here, _roads)
	if _strew_left > 0:
		_strew_left -= 1
		_strew(here)
	elif driving < MOST[clampi(Settings.level(), 0, 3)] and may_drive():
		if not TrafficFlight.is_machine() or not _flight.pull_out(here, _roads):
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


## On foot nobody sets out any more once the machines walk. In their own game people flee in their cars.
func may_drive() -> bool:
	if TrafficFlight.is_machine():
		return Game.phase not in [Game.Phase.MENU, Game.Phase.LOADING, Game.Phase.ENDED]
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
	var at := _roads.graph.points[road.x]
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
	car.dress_up(fleet.get_look(model), object)
	add_child(car)
	cars.append(car)
	_ends[car] = Vector2i(-1, -1)
	return car


## A parked car pulls out into the lane beside it. road: two points of that lane behind it.
func begin_at_kerb(object: WorldObject, road: Vector2i) -> bool:
	var place := object.place
	var id := object.id
	var model := object.model
	var points := PackedVector3Array([_roads.lane(road.x, road.x, road.y)])
	var fast := PackedFloat32Array([_roads.graph.pace[road.x]])
	var ends := _roads.go_on(road, 16, points, fast)
	if points.size() < 8 or not Game.world.take_object(id):
		return false
	var car := bring(id, model)
	car.home = place
	_ends[car] = ends
	if car.pull_out(TrafficWay.new(points, fast), place):
		return true
	give_back(car, place)
	return false


## A car that is out of sight comes round again somewhere else.
func _send(car: TrafficCar, here: Vector3) -> bool:
	var road := _find_road(here) if may_drive() else Vector2i(-1, -1)
	return road.x >= 0 and _begin(car, road)


func _begin(car: TrafficCar, road: Vector2i) -> bool:
	var points := PackedVector3Array([_roads.lane(road.x, road.x, road.y)])
	var fast := PackedFloat32Array([_roads.graph.pace[road.x]])
	var ends := _roads.go_on(road, 16, points, fast)
	if points.size() < 5:
		return false
	_ends[car] = ends
	car.start(TrafficWay.new(points, fast), fast[0] * 0.8)
	car.unseen = 0.0
	return true


## Two points of a road out of sight, that lead roughly towards the player and where nobody is.
func _find_road(here: Vector3) -> Vector2i:
	var graph := _roads.graph
	for attempt in 6:
		var i := _roads.somewhere(here, INNER + 30.0, OUTER - 30.0)
		if i < 0:
			continue
		var at := graph.points[i]
		var far := at.distance_to(here)
		if far < INNER or far > OUTER or _is_seen(at) or _is_taken(at):
			continue
		for next in graph.neighbors(i):
			if graph.may_drive(i, next) and (graph.points[next] - at).dot(here - at) > 0.0:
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

func _on_alarm(at: Vector3, radius: float, level: float) -> void:
	if level < 0.5:
		return
	for car in cars:
		if car.global_position.distance_to(at) < minf(radius, TrafficFlight.sight()):
			_flight.scare(car)


## A foot, the ray or the ground itself strikes a car. The world crushes or burns what stands there in the
## same moment, so it gets the car back. Nobody is in it any more.
func strike(at: Vector3, reach: float) -> void:
	for car: TrafficCar in cars.duplicate():
		if VehicleFleet.is_struck(car.global_position, at, reach):
			car.leave_now(at, reach + 1.5)
			give_back(car, car.global_transform)


## Cars left on the roads before the player gets there: at the side, across the lane, at odd angles.
func _strew(here: Vector3) -> void:
	var graph := _roads.graph
	var rng := _roads.rng
	for attempt in 8:
		var i := _roads.somewhere(here, INNER, 1500.0)
		if i < 0:
			continue
		var at := graph.points[i]
		if graph.half[i] < 2.6 or at.distance_to(here) < INNER or _is_seen(at):
			continue
		for next in graph.neighbors(i):
			if not graph.may_drive(i, next):
				continue
			for object in Game.world.find_objects(KINDS, at, 380.0):
				if object.moved or not object.is_sound() or object.place.origin.distance_to(here) < INNER or _is_seen(object.place.origin):
					continue
				var way := (graph.points[next] - at).normalized()
				# Farther out than one drives: past it there is room for a car.
				var place := graph.lane_at(i, way) + way.cross(Vector3.UP) * (graph.half[i] * 0.5 - 0.7)
				place.y = Game.world.get_floor_height(place.x, place.z)
				var turn := Basis.looking_at(way.rotated(Vector3.UP, rng.randfn(0.0, 0.28)), Game.world.get_normal(place.x, place.z))
				# Most left in a hurry: door open, some with their lamps still on.
				if Game.world.place_object(object.id, Transform3D(turn, place)) and rng.randf() < 0.7:
					_open[object.id] = [place, rng.randf() < 0.6]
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
