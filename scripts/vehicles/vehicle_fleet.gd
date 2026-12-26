class_name VehicleFleet
extends VehicleProvider
## Everything that drives in the valley: offers parked cars to the player, takes one out of the world
## when it is entered and puts it back where it is left.

## Somebody on foot can use a car whose side is this near, metres.
const REACH := 2.1
## An empty car goes back into the world when the player is this far away.
const AWAY := 13.0
## One with dents, which a parked car of the world cannot show, stays out until he is this far away.
const AWAY_DENTED := 75.0
## So many of those at a time.
const DENTED := 5
## What stands so near the middle of a machine's foot is under it, metres.
const UNDERFOOT := 5.8
## The world feels for cars so much farther than a blow reaches; what strikes a roof does not strike the
## car beside the house.
const BESIDE := 1.6
const STOREY := 4.5
## Seconds between two looks round for cars.
const LOOK := 0.2

@export var kinds: Array[CarKind] = []
## Paint, inside, glass and shadow.
@export var bases: Array[ShaderMaterial] = []
@export var ride: CarRide
@export var traffic: VehicleTraffic
@export var dust: CarDust

## Cars that are out of the world at the moment.
var cars: Array[Car] = []

var _looks: Dictionary[StringName, CarLook] = {}
var _focus: Node3D
var _offer: WorldObject
var _wait := 0.0
## Dents and worn engines of cars that the world has at the moment, by id (CarDamage.save_state).
var _marks: Dictionary[int, PackedFloat32Array] = {}


func _ready() -> void:
	ride.started.connect(func(_car: Car) -> void: _set_offer(null))
	Events.machine_footfall.connect(_on_footfall)
	Events.blow_coming.connect(_on_blow)
	Events.object_hurt.connect(func(id: int, _burnt: float, wrecked: bool) -> void:
		if wrecked:
			_marks.erase(id))


func prepare() -> void:
	var paths: Dictionary[StringName, String] = {}
	for kind in kinds:
		var path := "res://models/vehicles/%s.res" % kind.shape.model
		paths[kind.shape.model] = path
		ResourceLoader.load_threaded_request(path)
	for kind in kinds:
		var path := paths[kind.shape.model]
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		_looks[kind.shape.model] = CarLook.new(kind, ResourceLoader.load_threaded_get(path) as WorldMeshLibrary, bases, _finishes())
		await get_tree().process_frame
	if traffic:
		await traffic.prepare()


## The material parked cars wear, with the pictures of the world.
func _finishes() -> ShaderMaterial:
	var probe := MeshInstance3D.new()
	Game.world.dress_object(probe, -1)
	var found := probe.material_override as ShaderMaterial
	probe.free()
	return found


func set_focus(node: Node3D) -> void:
	_focus = node


func get_focus() -> Node3D:
	return _focus


## How a model looks when it drives, or null when there is no such car.
func get_look(model: StringName) -> CarLook:
	return _looks.get(model) as CarLook


# --- What the player can do -----------------------------------------------------------------------------------

func get_offer() -> WorldObject:
	return _offer


func get_driven() -> Node3D:
	return ride.car if ride.phase == CarRide.Phase.DRIVE else null


func toggle_ride() -> bool:
	match ride.phase:
		CarRide.Phase.DRIVE:
			ride.leave()
			return true
		CarRide.Phase.NONE:
			if _offer == null or not _may_enter():
				return false
			var car := fetch(_offer.id)
			if car == null:
				return false
			ride.enter(car)
			_set_offer(null)
			return true
	return false


func get_vehicles() -> Array[Node3D]:
	var out: Array[Node3D] = []
	out.assign(cars)
	return out


func get_dashboard() -> Dictionary:
	var car := ride.car if ride.phase == CarRide.Phase.DRIVE else null
	if car == null:
		return {}
	return {
		"title": car.kind.title, "speed": car.speed, "gear": car.engine.gear if absf(car.speed) > 0.3 or car.pedal > 0.0 else 0,
		"revs": clampf(car.engine.revs / car.kind.top_revs, 0.0, 1.0), "lights": car.lamps.on, "handbrake": car.handbrake > 0.1,
		"braking": car.is_braking, "condition": car.get_condition(), "slip": clampf(car.slide / 5.0, 0.0, 1.0),
	}


func _unhandled_input(event: InputEvent) -> void:
	var car := get_driven() as Car
	if car == null:
		return
	if event.is_action_pressed(&"vehicle_lights"):
		car.lamps.toggle()
		Sfx.play_3d(&"indicator", car.global_transform * car.seat.position, -6.0, 1.3)
	elif event.is_action_pressed(&"vehicle_horn"):
		Sfx.play_3d(car.kind.horn, car.global_transform * car.kind.shape.head_lamp)


# --- Cars in and out of the world ----------------------------------------------------------------------------------

## The car that drives for an object of the world: the one that is out already, or a new one that takes
## the place of the parked one without anybody noticing.
func fetch(id: int) -> Car:
	for car in cars:
		if car.id == id:
			return car
	var left := traffic.hand_over(id) if traffic else null
	if left:
		return _take_over(left)
	var object := Game.world.get_object(id)
	if object == null or not _looks.has(object.model) or not object.is_sound():
		return null
	var at := object.place
	if not Game.world.take_object(id):
		return null
	return bring(id, object.model, at)


## The car goes on as a body of its own: same place, doors and lamps.
func _take_over(other: TrafficCar) -> Car:
	other.collision_layer = 0
	var car := bring(other.id, other.kind.shape.model, other.global_transform)
	car.model.clear = 1.0
	car.model.doors.x = other.door
	car.door_goal.x = other.door
	if other.lights:
		car.lamps.toggle()
	other.queue_free()
	return car


## A car of the traffic is about to be struck: from now on it can be shoved, dented and turned over. Its
## driver, if he is still in it, gets out when it stands.
func let_loose(other: TrafficCar) -> Car:
	if not traffic.cars.has(other):
		return null
	var pace := -other.global_basis.z * other.speed
	var was_manned := not other.is_empty()
	var figure := other.take_driver()
	traffic.let_go(other)
	var car := _take_over(other)
	if was_manned:
		car.carry(figure)
	car.release()
	car.linear_velocity = pace
	return car


## A new car, engine off. id: which object of the world it stands for, or below -1 for one that is none.
func bring(id: int, of: StringName, at: Transform3D) -> Car:
	var car := Car.new()
	car.dress_up(_looks[of], id)
	car.freeze = true
	car.model.clear = 0.0
	car.dust = dust
	car.fleet = self
	add_child(car)
	car.put(at.orthonormalized())
	car.handbrake = 1.0
	if _marks.has(id):
		car.damage.load_state(_marks[id])
		_marks.erase(id)
	cars.append(car)
	return car


## Back into the world, where it stands.
func return_car(car: Car) -> void:
	# If the world does not take it now it stays a car of its own, and nobody loses it.
	if Game.world.place_object(car.id, car.global_transform):
		if car.damage.is_marked():
			_marks[car.id] = car.damage.save_state()
		if dust:
			dust.forget(car)
		cars.erase(car)
		car.queue_free()


func _physics_process(delta: float) -> void:
	for car in cars:
		car.model.clear = move_toward(car.model.clear, 1.0, delta * 2.2)
	_wait -= delta
	if _wait > 0.0 or _focus == null:
		return
	_wait = LOOK
	_look_round()
	var here := _focus.global_position
	var dented := 0
	for car: Car in cars.duplicate():
		if car == ride.car or car.id < 0 or car.is_manned or not car.is_parked():
			continue
		var marked := car.damage.is_marked()
		dented += int(marked)
		if car.global_position.distance_to(here) > (AWAY_DENTED if marked and dented <= DENTED else AWAY):
			return_car(car)
	_bring_dented(here)


## Cars with dents are cars of their own again when somebody comes near.
func _bring_dented(here: Vector3) -> void:
	for id in _marks:
		var object := Game.world.get_object(id)
		if object == null or not object.is_sound():
			continue
		if object.place.origin.distance_to(here) < AWAY_DENTED - 12.0 and cars.size() < DENTED:
			var car := fetch(id)
			if car:
				car.model.clear = 0.0
			return


func _on_footfall(_machine: Node3D, at: Vector3, _strength: float) -> void:
	_strike(at, UNDERFOOT)


## The ray, a stamped foot, the ground that opens: whatever the world is about to feel.
func _on_blow(at: Vector3, radius: float, kind: StringName) -> void:
	if kind != &"bump":
		_strike(at, radius + BESIDE)


## The world crushes or burns what stands in it. So it gets every car within reach back in the moment
## before; whoever sits in one is beside it then, unhurt.
func _strike(at: Vector3, reach: float) -> void:
	for car: Car in cars.duplicate():
		if not is_struck(car.global_position, at, reach):
			continue
		if car == ride.car:
			var beside := ride.escape(at, reach + 1.5)
			ride.drop()
			Game.player.place(beside)
			Events.vehicle_crashed.emit(car, car.global_position, 1.0)
		if car.id >= 0:
			return_car(car)
		else:
			cars.erase(car)
			car.queue_free()
	if traffic:
		traffic.strike(at, reach)


static func is_struck(car: Vector3, at: Vector3, reach: float) -> bool:
	return Vector2(car.x - at.x, car.z - at.z).length() < reach and absf(car.y - at.y) < STOREY


func _may_enter() -> bool:
	var player := _focus as PlayerBody
	return player != null and player.seat == null and player.can_move and not player.exposure.is_taken and not player.swimming


func _look_round() -> void:
	if ride.is_busy() or not _may_enter():
		_set_offer(null)
		return
	var here := _focus.global_position
	var best: WorldObject = null
	var nearest := REACH
	for car in cars:
		var far := _distance(here, car.global_transform, car.kind.shape.size)
		if far < nearest and car.is_upright() and car.engine.health > CarDamage.DIES and not car.is_manned:
			nearest = far
			best = car.describe()
	for car in traffic.cars if traffic else ([] as Array[TrafficCar]):
		var far := _distance(here, car.global_transform, car.kind.shape.size)
		if far < nearest and car.state == TrafficCar.State.LEFT and car.is_empty():
			nearest = far
			best = car.describe()
	for object in Game.world.find_objects([&"car", &"pickup", &"van", &"utility"], here, 5.0):
		if not _looks.has(object.model) or not object.is_sound() or object.place.basis.y.normalized().y < 0.8:
			continue
		var far := _distance(here, object.place, object.size)
		if far < nearest:
			nearest = far
			best = object
	_set_offer(best)


## From a point to the side of a car, on the flat.
func _distance(from: Vector3, at: Transform3D, size: Vector3) -> float:
	var here := at.affine_inverse() * from
	if absf(here.y) > 2.0:
		return INF
	return Vector2(maxf(absf(here.x) - size.x * 0.5, 0.0), maxf(absf(here.z) - size.z * 0.5, 0.0)).length()


func _set_offer(object: WorldObject) -> void:
	if (_offer.id if _offer else -1) == (object.id if object else -1):
		return
	_offer = object
	offer_changed.emit(object)


# --- A stored day -----------------------------------------------------------------------------------------------------

func save_state() -> Dictionary:
	var state := {}
	var others := traffic.save_state() if traffic else {}
	if not others.is_empty():
		state["traffic"] = others
	if not _marks.is_empty():
		state["marks"] = _marks.duplicate()
	if cars.is_empty():
		return state
	var out: Array = []
	var player := Game.player as PlayerBody
	for car in cars:
		out.append({"id": car.id, "model": car.look.kind.shape.model, "at": car.global_transform, "marks": car.damage.save_state(),
			"driven": player != null and player.seat == car.seat, "lights": car.lamps.on})
	state["cars"] = out
	return state


func load_state(state: Dictionary) -> void:
	if traffic:
		traffic.load_state(state.get("traffic", {}))
	_marks.assign(state.get("marks", {}))
	for one: Dictionary in state.get("cars", []):
		if not _looks.has(StringName(str(one.model))):
			continue
		# While it was out of the world, the stored world had it no longer: first it stands there again.
		if not Game.world.place_object(one.id, one.at) or not Game.world.take_object(one.id):
			continue
		var car := bring(one.id, StringName(str(one.model)), one.at)
		car.damage.load_state(one.get("marks", PackedFloat32Array()))
		car.release()
		if one.lights:
			car.lamps.toggle()
		if one.driven:
			ride.enter_now(car)
