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
## Half the width of the way a car needs.
const HALF := 1.05

@export var fleet: VehicleFleet

var cars: Array[TrafficCar] = []

var _parked: WorldMeshLibrary
var _graph: RoadGraph
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _rng := RandomNumberGenerator.new()
## Car -> the last two points of its way.
var _ends: Dictionary[TrafficCar, Vector2i] = {}
var _turn := 0
var _wait := 2.0
var _strewn := false
var _strew_left := 0


func _ready() -> void:
	Events.machine_footfall.connect(_on_footfall)
	Events.alarm_raised.connect(_on_alarm)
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
			look_ahead(car)
		car.show_for(_eye())
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.6
		_manage(focus.global_position)


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else fleet.get_focus().global_position


# --- The road ahead ------------------------------------------------------------------------------------------------

## What a driver sees: the road, those before him, people, and machines.
func look_ahead(car: TrafficCar) -> void:
	if car.left_ahead() < 130.0:
		_go_on(car)
	var s := car.kind.shape
	var nose := s.size.z * 0.5 + s.front_axle
	var stop := car.speed * car.speed / 7.0 + car.speed * 0.5 + 5.0
	car.gap = INF
	var waited := car.person < INF
	car.person = INF
	for other in _obstacles(car, stop + 18.0):
		var far := _meets(car, nose, stop + 14.0, other[0], other[1], other[2], other[3])
		if other[4]:
			car.person = minf(car.person, far)
		elif far < car.gap:
			car.gap = far
			car.leading = maxf((other[2] as Vector3).dot(-car.global_basis.z), 0.0)
	var front := car.place_at(nose)
	Game.population.make_way(front, car.place_at(nose + maxf(car.speed, 2.0) * 2.6), HALF + 0.1, 2.6)
	# From near to far, so that it is known how much road is left before the first of them.
	var brakes := car.speed * car.speed / 9.0 + car.speed * 0.3 + (3.2 if waited else 1.8)
	for far: float in [brakes * 0.35, brakes * 0.65, brakes]:
		if Game.population.make_way(front, car.place_at(nose + far), HALF + 0.1, far / maxf(car.speed, 2.0)) > 0:
			car.person = minf(car.person, maxf(far - brakes * 0.33, 0.5))
			break
	car.lights = Game.weather.get_darkness() > 0.35
	var machine := Game.machines.get_nearest(car.global_position) if Game.machines else null
	if machine:
		var far := machine.global_position.distance_to(car.global_position)
		if far < TERROR or (far < SIGHT and Game.world.has_line_of_sight(car.global_position + Vector3.UP * 1.3, machine.global_position + Vector3.UP * 22.0)):
			_scare(car)


## Metres until the car would touch something that is `half` wide and long, INF when it never does.
## With `crosses` it counts where that will be by then, not only where it is.
func _meets(car: TrafficCar, nose: float, reach: float, place: Transform3D, half: Vector2, pace: Vector3, crosses: bool) -> float:
	var inside := place.affine_inverse()
	var run := inside.basis * pace
	for i in int(reach / 2.0):
		var far := i * 2.0 + 1.0
		var at := inside * car.place_at(nose + far)
		if absf(at.y) > 2.5:
			continue
		if absf(at.x) < half.x + HALF and absf(at.z) < half.y + 0.4:
			return maxf(far - 1.0, 0.1)
		if crosses:
			at -= run * (far / maxf(car.speed, 3.0))
			if absf(at.x) < half.x + HALF and absf(at.z) < half.y + 2.5:
				return maxf(far - 4.0, 0.1)
	return INF


## Whatever may stand in the way within so many metres: its place, half width and length, its speed,
## whether it comes from the side and goes first, and whether it is somebody on foot.
func _obstacles(car: TrafficCar, reach: float) -> Array[Array]:
	var out: Array[Array] = []
	var here := car.global_position
	for other in cars:
		if other != car and other.global_position.distance_to(here) < reach + 4.0:
			var pace := -other.global_basis.z * other.speed
			var crosses := other.speed > 1.0 and absf(other.global_basis.z.dot(car.global_basis.z)) < 0.8 and _goes_first(other, car)
			out.append([other.global_transform, Vector2(other.kind.shape.size.x, other.kind.shape.size.z) * 0.5, pace, crosses, false])
	for own in fleet.cars:
		if own.global_position.distance_to(here) < reach + 4.0:
			var pace := own.linear_velocity
			var crosses := pace.length() > 1.0 and absf(own.global_basis.z.dot(car.global_basis.z)) < 0.8
			out.append([own.global_transform, Vector2(own.kind.shape.size.x, own.kind.shape.size.z) * 0.5, pace, crosses, false])
	var player := fleet.get_focus() as PlayerBody
	if player and player.seat == null and player.global_position.distance_to(here) < reach:
		out.append([Transform3D(Basis.IDENTITY, player.global_position), Vector2(0.6, 0.6), player.velocity, player.velocity.length() > 0.5, true])
	return out


## Of two cars whose ways cross: the one on the wider road, else the one that comes from the right.
func _goes_first(other: TrafficCar, car: TrafficCar) -> bool:
	var wide := _graph.half[_ends[other].x] - _graph.half[_ends[car].x]
	if absf(wide) > 0.4:
		return wide > 0.0
	return (other.global_position - car.global_position).dot(car.global_basis.x) > 0.0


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
			if far > LEFT_FAR and (left > LEFT_MOST or far > 320.0) and not _is_seen(car.global_position):
				give_back(car, car.global_transform)
			continue
		driving += 1
		if far > GONE or car.left_ahead() < 8.0 or (car.speed < 0.1 and far > OUTER):
			if not _is_seen(car.global_position) and not _send(car, here):
				give_back(car, car.home)
	if _strew_left > 0:
		_strew_left -= 1
		_strew(here)
	elif driving < MOST[clampi(Settings.level(), 0, 3)] and may_drive():
		_set_out(here)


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
	car.start(points, fast, fast[0] * 0.8)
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
func give_back(car: TrafficCar, at: Transform3D, wrecked := false) -> void:
	if car.id >= 0 and not Game.world.place_object(car.id, at, wrecked):
		return
	drop(car)


func drop(car: TrafficCar) -> void:
	cars.erase(car)
	_ends.erase(car)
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


## A foot flattens the car it comes down on. Nobody is in it any more.
func _on_footfall(_machine: Node3D, at: Vector3, _strength: float) -> void:
	for car: TrafficCar in cars.duplicate():
		if Vector2(car.global_position.x - at.x, car.global_position.z - at.z).length() < 4.4:
			car.leave_now(at, 5.6)
			give_back(car, car.global_transform, true)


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
				Game.world.place_object(object.id, Transform3D(turn, place))
				return


# --- A stored day --------------------------------------------------------------------------------------------------

func save_state() -> Dictionary:
	var out := {"strewn": _strewn, "strew_left": _strew_left}
	var drives: Array = []
	var left: Array = []
	for car in cars:
		if car.state == TrafficCar.State.DRIVES:
			drives.append([car.id, car.home])
		else:
			left.append([car.id, car.global_transform, car.look.kind.shape.model, car.lights])
	if not drives.is_empty():
		out["drives"] = drives
	if not left.is_empty():
		out["left"] = left
	return out


func load_state(state: Dictionary) -> void:
	for car: TrafficCar in cars.duplicate():
		drop(car)
	_strewn = state.get("strewn", false)
	_strew_left = state.get("strew_left", 0)
	# Who was on the road is parked at home again; others will drive soon.
	for one: Array in state.get("drives", []):
		Game.world.place_object(one[0], one[1])
	for one: Array in state.get("left", []):
		if fleet.get_look(StringName(str(one[2]))) and Game.world.take_object(one[0]):
			var car := bring(one[0], StringName(str(one[2])))
			car.lights = one[3]
			car.stand_left(one[1], 1.0)
