class_name CarBody
extends RigidBody3D
## A car that moves: a body on four springs, an engine, tyres that hold as well as the ground lets
## them. Whoever drives sets `pedal`, `brake`, `back`, `wheel` and `handbrake`; everything else
## follows from the forces.

## The body was struck: where, and by how many m/s it was thrown out of its way.
signal struck(at: Vector3, change: Vector3)

## Half the weight of a cubic metre of air.
const AIR := 0.6
## Drift, in radians, from which the driver of rear wheels eases off.
const EASES := 0.09
## Tyres pull this high above the road, as a share of the height of the centre of mass. Links of an
## axle carry the rest: without them a car leans like a boat.
const LINK := 0.35
## Nobody drives backwards faster than this.
const BACKWARDS := 7.0
## Hold of a road tyre on each WorldProvider.Surface, what is left of it when it slides, and how
## heavily it rolls (shares of the load).
const GROUND: Array[Vector3] = [
	Vector3(0.62, 0.86, 0.045), Vector3(0.70, 0.88, 0.032), Vector3(0.60, 0.86, 0.060), Vector3(0.82, 0.86, 0.030),
	Vector3(0.52, 0.92, 0.110), Vector3(0.70, 0.88, 0.026), Vector3(1.02, 0.80, 0.012), Vector3(0.98, 0.80, 0.013),
	Vector3(0.56, 0.90, 0.080), Vector3(0.45, 0.90, 0.150), Vector3(0.80, 0.80, 0.016), Vector3(0.70, 0.75, 0.014),
	Vector3(0.80, 0.85, 0.030), Vector3(0.80, 0.80, 0.014)]
## What rain takes of it on hard and on soft ground.
const WET_ROAD := 0.24
const WET_SOIL := 0.34
## On the layer of things that lie about; stopped by houses, things, the player, people, machines,
## trunks and posts.
const LAYER := 1 << 1
const MASK := 1 << 0 | 1 << 1 | 1 << 2 | 1 << 3 | 1 << 4 | 1 << 6 | 1 << 9

@export var kind: CarKind

# --- What the driver does ------------------------------------------------------------------------
var pedal := 0.0
var brake := 0.0
## The pedal for going backwards; brakes as long as the car rolls forwards.
var back := 0.0
## -1 left .. 1 right.
var wheel := 0.0
var handbrake := 0.0
## Brakes by itself, 0..1, against its driver's will: somebody is in the way (CarWatch).
var held := 0.0

# --- What the car does ---------------------------------------------------------------------------
var engine: CarEngine
var steering := CarSteering.new()
## Front left, front right, rear left, rear right.
var wheels: Array[CarWheel] = []
## m/s forwards, below 0 backwards.
var speed := 0.0
## Whether the brake lamps are lit, and those for going backwards.
var is_braking := false
var is_backing := false
## Wheels on the ground.
var footing := 0
## 0 .. 1: how much of the hold of the tyres is used, and how fast they slide (m/s).
var strain := 0.0
var slide := 0.0
## Seconds since it last moved.
var rested := 0.0
## The hill is too steep for what the engine gives: the brakes hold the car although a pedal is down.
var is_beaten := false

## Angle between where the rear wheels point and where they go.
var _drift := 0.0
var _expected := Vector3.INF
var _turn := 0
var _centre := Vector3.ZERO
## The way it was last driven, 1 forwards or -1, and whether it stands on its own brakes.
var _way := 1
var _stands := false


## Builds the springs, the engine and the solid shapes of a kind.
func setup(of: CarKind) -> void:
	kind = of
	var s := kind.shape
	mass = kind.mass
	# Air and road slow it down, nothing else does.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.05
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var share := kind.front_share
	_centre = Vector3(0.0, kind.mass_height, s.rear_axle - (s.rear_axle - s.front_axle) * share)
	center_of_mass = _centre
	var part := kind.mass / 12.0
	inertia = Vector3(part * (s.size.z * s.size.z + 1.0), part * (s.size.z * s.size.z + s.size.x * s.size.x) * 0.95, part * (s.size.x * s.size.x + 1.2))
	collision_layer = LAYER
	collision_mask = MASK
	contact_monitor = true
	max_contacts_reported = 6
	# Sheet metal slides along walls; tyres have their own hold.
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.25
	engine = CarEngine.new(kind)
	steering.lock = kind.lock
	steering.wheelbase = s.wheelbase()
	steering.track = s.front_half * 2.0
	wheels.clear()
	var own: Array[RID] = [get_rid()]
	for i in 4:
		var front := i < 2
		var w := CarWheel.new(s.hub(i), s.wheel_radius, own)
		w.set_spring(kind.mass * (share if front else 1.0 - share) * 0.5, kind.front_beat if front else kind.rear_beat, kind.damping, kind.bump)
		w.inertia = 9.0 * s.wheel_radius * s.wheel_radius * 1.25
		w.road_grip = kind.road_grip
		w.soft_grip = kind.soft_grip
		wheels.append(w)
	_build_hull()


## The lower part up to the windows, and the cabin. Rounded corners slide along a wall instead of
## catching on it.
func _build_hull() -> void:
	for points: PackedVector3Array in [kind.shape.hull_low, kind.shape.hull_high]:
		if points.size() < 4:
			continue
		var form := ConvexPolygonShape3D.new()
		form.points = points
		var part := CollisionShape3D.new()
		part.shape = form
		add_child(part)
	# Something round where each wheel is: kerbs pass under it, walls and steps stop the car.
	for i in 4:
		var hub := kind.shape.hub(i)
		var ball := SphereShape3D.new()
		ball.radius = kind.shape.wheel_radius * 0.78
		var part := CollisionShape3D.new()
		part.shape = ball
		part.position = Vector3(hub.x - signf(hub.x) * (ball.radius - kind.shape.wheel_width * 0.5), hub.y + 0.05, hub.z)
		add_child(part)


## Put somewhere at rest. The wheels stand on the ground there.
func put(at: Transform3D) -> void:
	global_transform = at
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	speed = 0.0
	rested = 0.0
	_way = 1
	_stands = false
	_expected = Vector3.INF
	steering.reset()
	engine.reset()
	for w in wheels:
		w.reset()
	reset_physics_interpolation()


func let_go() -> void:
	pedal = 0.0
	brake = 0.0
	back = 0.0
	wheel = 0.0


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if wheels.is_empty():
		return
	var step := state.step
	var body := state.transform
	var middle := body.origin + state.center_of_mass
	var velocity := state.linear_velocity
	var spin := state.angular_velocity
	_notice_blow(state, velocity, middle)
	speed = velocity.dot(-body.basis.z)
	rested = 0.0 if velocity.length_squared() > 0.02 or spin.length_squared() > 0.02 else rested + step
	_steer(body, velocity, spin, middle, step)
	_feel(state.get_space_state(), body, step)
	var push := _drive_and_brake(step)
	var total := Vector3.ZERO
	var high := body.basis.y * (kind.mass_height * LINK)
	strain = 0.0
	slide = 0.0
	for i in 4:
		var w := wheels[i]
		var arm := w.at - middle
		var at_road := velocity + spin.cross(arm)
		var tyre := w.pull(at_road, push[i], push[i + 4], step)
		if not w.touching:
			continue
		strain = maxf(strain, w.strain)
		slide = maxf(slide, w.slide)
		state.apply_force(tyre, w.at + high - body.origin)
		state.apply_force(w.normal * w.load, w.at - body.origin)
		total += tyre + w.normal * w.load
	var wind := -velocity * velocity.length() * AIR * kind.drag
	state.apply_central_force(wind)
	total += wind
	_steady(state, body, spin, step)
	_expected = velocity + (total / mass + state.total_gravity) * step


func _steer(body: Transform3D, velocity: Vector3, spin: Vector3, middle: Vector3, step: float) -> void:
	var s := kind.shape
	var turned := spin.dot(body.basis.y)
	var aside := velocity.dot(body.basis.x)
	var ahead := maxf(absf(speed), 1.0)
	# The ends of the car move sideways as its middle does and as it turns.
	var front := atan2(-aside + turned * (_centre.z - s.front_axle), ahead)
	var rear := atan2(-aside - turned * (s.rear_axle - _centre.z), ahead)
	_drift = rear if absf(speed) > 1.5 else 0.0
	steering.turn(wheel, speed, front, rear, minf(wheels[0].grip, wheels[1].grip), step)
	wheels[0].angle = steering.of(false)
	wheels[1].angle = steering.of(true)


func _feel(space: PhysicsDirectSpaceState3D, body: Transform3D, step: float) -> void:
	# One wheel in turn looks what it stands on.
	_turn = (_turn + 1) & 3
	_look_down(wheels[_turn])
	footing = 0
	for w in wheels:
		w.feel(space, body, step)
		footing += int(w.touching)
	for axle in 2:
		var left := wheels[axle * 2]
		var right := wheels[axle * 2 + 1]
		var lean := (left.lift - right.lift) * left.spring * (kind.front_bar if axle == 0 else kind.rear_bar)
		if left.touching:
			left.load = maxf(left.load + lean, 0.0)
		if right.touching:
			right.load = maxf(right.load - lean, 0.0)


func _look_down(w: CarWheel) -> void:
	if not w.touching:
		return
	w.surface = Game.world.get_surface(w.at.x, w.at.z)
	var ground := GROUND[w.surface]
	var hard := w.surface == WorldProvider.Surface.ASPHALT or w.surface == WorldProvider.Surface.CONCRETE
	var wet := Game.weather.get_rain()
	w.grip = ground.x * (w.road_grip if hard else w.soft_grip) * (1.0 - wet * (WET_ROAD if hard else WET_SOIL))
	w.slippery = ground.y
	w.rolling = ground.z * (1.0 + (0.0 if hard else wet))


## What the engine gives each wheel, and then how hard each is braked, in newton metres.
func _drive_and_brake(step: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(8)
	var give := 0.0
	var stop := maxf(brake, held)
	var wish := signi(engine.gear)
	if back > 0.05 and pedal < 0.05:
		if speed > 0.8:
			stop = maxf(stop, back)
		else:
			wish = -1
			give = back * (1.0 - smoothstep(BACKWARDS * 0.8, BACKWARDS, -speed))
	elif pedal > 0.05:
		if speed < -0.8:
			stop = maxf(stop, pedal)
		else:
			wish = 1
			give = pedal
	elif absf(speed) < 0.6:
		wish = 0
	is_braking = stop > 0.05
	is_backing = wish < 0
	if stop > 0.05:
		give = 0.0
	var from := 2 if kind.drive == CarKind.Drive.REAR else 0
	var to := 2 if kind.drive == CarKind.Drive.FRONT else 4
	var spinning := 0.0
	var hold_all := 0.0
	for i in range(from, to):
		spinning += wheels[i].spin / (to - from)
		hold_all += wheels[i].grip * wheels[i].load * wheels[i].radius
	var torque := engine.work(give, spinning, wish, step)
	var hold := _holds(give, torque, wish)
	# A foot that feels when the wheels begin to spin.
	var most := maxf(hold_all, kind.mass * 0.4) * 1.12
	torque = clampf(torque, -most, most) * (1.0 - handbrake * 0.7)
	if kind.drive != CarKind.Drive.FRONT and give > 0.0:
		# And that lifts as the tail comes round, or driven rear wheels would spin the car.
		torque *= 1.0 - 0.9 * smoothstep(EASES, EASES * 2.6, absf(_drift))
	var heavy := engine.flywheel(spinning, give) / (to - from)
	for i in range(from, to):
		out[i] = torque / (to - from)
		wheels[i].geared = heavy
	var bite := kind.brakes * mass * 9.81 * kind.shape.wheel_radius * 0.5
	for i in 4:
		var w := wheels[i]
		var front := i < 2
		var force := bite * (kind.front_brakes if front else 1.0 - kind.front_brakes)
		var use := stop * force
		if use > 0.0 and absf(speed) > 2.0:
			# Brakes that let go before a wheel locks.
			use = minf(use, w.grip * w.load * w.radius * (0.93 if w.slide < 1.0 else 0.6))
		if hold:
			use = maxf(use, force)
		if not front:
			use = maxf(use, handbrake * bite * 0.75)
		out[i + 4] = use
	return out


## Nobody rolls down a hill who does not want to. With no foot on a pedal the car brakes by itself as soon
## as it stands, or rolls against the way it was driven; and it lets go when the engine pulls harder
## than the hill.
func _holds(give: float, torque: float, wish: int) -> bool:
	var slow := absf(speed) < 0.35
	is_beaten = false
	if give > 0.02:
		_stands = false
		_way = wish
		var hill := mass * 9.81 * wheels[2].ahead.y * wheels[2].radius
		is_beaten = slow and (torque - hill) * wish < 0.0
		return is_beaten
	if slow:
		_stands = true
	elif absf(speed) > 2.5:
		_stands = false
	return _stands or (speed * _way < 0.0 and absf(speed) < 4.0)


## Takes a little of the turn away when the tail comes round faster than the driver steers, and
## calms a car in the air.
func _steady(state: PhysicsDirectBodyState3D, body: Transform3D, spin: Vector3, step: float) -> void:
	if footing == 0:
		state.angular_velocity = spin * (1.0 - 0.6 * step)
		return
	if footing < 3 or absf(speed) < 5.0:
		return
	var turned := spin.dot(body.basis.y)
	var hold := minf(wheels[2].grip, wheels[3].grip)
	var most := hold * 9.81 / absf(speed)
	var meant := clampf(speed * tan(steering.asked) / (steering.wheelbase * (1.0 + speed * speed / 700.0)), -most, most)
	var over := turned - meant
	if turned * over <= 0.0 or absf(over) < 0.08:
		return
	var calm := (absf(over) - 0.08) * 2.4 * (1.0 - 0.8 * handbrake)
	var limit := hold * mass * 9.81 * steering.wheelbase * 0.16
	state.apply_torque(body.basis.y * -signf(over) * minf(calm * inertia.y, limit))


## Whatever changed the way of the car that was neither tyre nor spring nor wind was a blow.
func _notice_blow(state: PhysicsDirectBodyState3D, velocity: Vector3, middle: Vector3) -> void:
	if _expected == Vector3.INF:
		return
	var change := velocity - _expected
	if change.length_squared() < 0.36 or state.get_contact_count() == 0:
		return
	var at := middle
	var deepest := -1.0
	for i in state.get_contact_count():
		var force := state.get_contact_impulse(i).length_squared()
		if force > deepest:
			deepest = force
			at = state.get_contact_local_position(i)
	struck.emit(at, change)
