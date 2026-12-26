class_name CarRescue
extends RefCounted
## Nobody is stuck for ever: a car that lies on its roof or its side is put back on its wheels, one that
## can go neither forwards nor back is set beside whatever holds it, deep water carries it a little and
## brakes it, and at the edge of the map it is turned back.

## Seconds a car lies still before it is turned, and hangs with the pedal down before it is freed.
const LIES := 1.4
const HANGS := 3.2
## How long it takes to be put back.
const TURN := 0.9
## The car stays this far inside the edge that stops somebody on foot.
const INSIDE := 4.0

var _still := 0.0
var _held := 0.0
var _turning := -1.0
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _splashed := false
var _over := false


func is_busy() -> bool:
	return _turning >= 0.0


## It lies on its side or its roof and will be turned in a moment.
func is_waiting() -> bool:
	return _still > 0.0 and _over


func look(car: Car, delta: float) -> void:
	if _turning >= 0.0:
		_turn(car, delta)
		return
	_mind_edge(car)
	_wade(car, delta)
	var slow := car.linear_velocity.length() < 0.5 and car.angular_velocity.length() < 0.5
	_still = _still + delta if slow else 0.0
	_over = car.global_basis.y.y < 0.45
	if _still > LIES and _over:
		_begin(car, _upright(car, car.global_position))
		return
	var tries := (car.pedal > 0.5 or car.back > 0.5) and car.held < 0.5 and car.engine.running and not car.is_beaten
	_held = _held + delta if slow and tries else maxf(_held - delta * 2.0, 0.0)
	if _held > HANGS:
		_held = 0.0
		var free := _find_room(car)
		if free != Transform3D.IDENTITY:
			_begin(car, free)


func _begin(car: Car, to: Transform3D) -> void:
	_still = 0.0
	_turning = 0.0
	_from = car.global_transform
	_to = to
	car.freeze = true


func _turn(car: Car, delta: float) -> void:
	_turning += delta / TURN
	var share := smoothstep(0.0, 1.0, _turning)
	var at := _from.interpolate_with(_to, share)
	at.origin.y += sin(share * PI) * 0.5
	car.global_transform = at
	if _turning >= 1.0:
		_turning = -1.0
		var was_on := car.is_on
		var gear := car.engine.running
		car.put(_to)
		car.engine.running = gear and was_on
		car.release()


## On its wheels, where it lies, looking the way it looked.
func _upright(car: Car, at: Vector3) -> Transform3D:
	var ahead := -car.global_basis.z
	ahead.y = 0.0
	if ahead.length() < 0.2:
		ahead = car.global_basis.y
		ahead.y = 0.0
	var up := Game.world.get_normal(at.x, at.z)
	var floor_ := Game.world.get_floor_height(at.x, at.z)
	return Transform3D(Basis.looking_at(ahead.normalized(), up if up.y > 0.7 else Vector3.UP), Vector3(at.x, floor_ + 0.12, at.z))


## The nearest place where nothing solid is in the car.
func _find_room(car: Car) -> Transform3D:
	var space := car.get_world_3d().direct_space_state
	var s := car.kind.shape.size
	var box := BoxShape3D.new()
	box.size = Vector3(s.x + 0.2, s.y - 0.55, s.z + 0.2)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = Car.TIGHT | 1 << 3 | 1 << 4
	query.exclude = [car.get_rid()]
	for far: float in [0.8, 1.6, 2.6, 4.0, 6.0]:
		for i in 10:
			var a := TAU * i / 10.0
			var at := car.global_position + car.global_basis.z * cos(a) * far + car.global_basis.x * sin(a) * far
			var to := _upright(car, at)
			if absf(to.origin.y - car.global_position.y) > 2.0 or Game.world.get_water_depth(at.x, at.z) > 0.5:
				continue
			query.transform = to * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5 + box.size.y * 0.5, 0.0))
			if Car.is_free(space, query):
				return to
	return Transform3D.IDENTITY


func _mind_edge(car: Car) -> void:
	var most := Game.world.get_half_extent() - PlayerBody.EDGE - INSIDE
	for axis: int in [0, 2]:
		var over := absf(car.global_position[axis]) - most
		if over <= 0.0:
			continue
		var out := signf(car.global_position[axis])
		var pace := car.linear_velocity
		if pace[axis] * out > 0.0:
			pace[axis] = 0.0
		pace[axis] -= out * minf(over * 0.4, 1.5)
		car.linear_velocity = pace


## Water slows the car and lifts it a little.
func _wade(car: Car, delta: float) -> void:
	var level := Game.world.get_water_height(car.global_position.x, car.global_position.z)
	var depth := level - car.global_position.y
	if level == WorldProvider.NO_WATER or depth < 0.12 or depth > 30.0:
		_splashed = false
		return
	var pace := car.linear_velocity
	if not _splashed and pace.length() > 2.5 and depth > 0.2:
		_splashed = true
		Sfx.play_3d(&"car_splash", car.global_position, clampf(pace.length() - 12.0, -9.0, 2.0))
	var deep := minf(depth, 1.6)
	car.linear_velocity -= Vector3(pace.x, pace.y * 0.5, pace.z) * minf(deep * 0.9 * delta, 0.5)
	car.linear_velocity.y += 9.81 * minf(deep / 1.8, 0.8) * delta
