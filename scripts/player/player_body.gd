class_name PlayerBody
extends CharacterBody3D
## The surveyor on foot. This node owns movement, stance, stamina and water;
## view, tools, feet and exposure are children that read from it.
##
## Other teams rely on get_detectability(), expose() and get_eye_position().
##
## Whoever sits in a car is still this body: sit_down() hands it over to the seat, stand_up()
## gives it back. Everything that follows the player goes on working.

signal landed(speed: float)
signal jumped
signal stance_changed(crouched: bool)
## Sits down on something, or stands up again (null).
signal seated(on: Node3D)

enum Pace { STILL, STROLL, WALK, RUN, CROUCH, SWIM }

## Somebody who sits has the hips this far above the point this node marks.
const SEAT_HEIGHT := 0.55
## And the eyes this far above the hips.
const SEAT_EYE := 0.66
## Nobody comes closer to the edge of the map than this.
const EDGE := 30.0

@export_group("Speed")
@export var stroll_speed := 1.7
@export var walk_speed := 3.2
@export var run_speed := 6.1
@export var crouch_speed := 1.5
@export var swim_speed := 1.5
@export var acceleration := 15.0
@export var braking := 19.0
@export var air_acceleration := 3.5
@export_group("Body")
@export var stand_height := 1.78
@export var crouch_height := 1.12
@export var stand_eye := 1.66
@export var crouch_eye := 0.98
@export var jump_speed := 4.3
@export var gravity := 12.5
## Kerbs, stairs and fallen branches up to this height are simply walked over.
@export var step_height := 0.42
@export_group("Stamina")
@export var run_seconds := 13.0
@export var recover_seconds := 8.0

@export_group("Parts")
@export var shape: CollisionShape3D
@export var view: PlayerView
@export var tools: PlayerTools
@export var exposure: PlayerExposure
@export var feet: PlayerFeet
@export var hands: PlayerHands
@export var reach: PlayerReach
@export var figure: PlayerFigure

## False while a reading, a menu or an ending holds the player.
var can_move := true
## What the player sits in, or null. Movement, tools and reach rest meanwhile.
var seat: Node3D
var crouched := false
var pace := Pace.STILL
## 0 spent .. 1 fresh.
var stamina := 1.0
var winded := false
## Depth of water round the body in metres, and whether the feet have left the bed.
var water_depth := 0.0
var swimming := false
var surface: WorldProvider.Surface = WorldProvider.Surface.GRASS
## Metres covered on foot this session.
var travelled := 0.0
## Machines seen or heard, and where.
var knowledge := UiKnowledge.new()

var _capsule: CapsuleShape3D
var _height := 1.78
var _fall_speed := 0.0
var _was_on_floor := true
var _rest := 0.0
var _probe := 0.0
var _snap := 0.35
## Metres left to carry the body level after it was lifted onto an edge.
var _carry := 0.0
var _loud_until := 0.0
var _clock := 0.0


func _ready() -> void:
	add_to_group(&"player")
	_capsule = shape.shape as CapsuleShape3D
	_height = stand_height
	_snap = floor_snap_length
	_resize(stand_height)
	Events.player_rallied.connect(func(_at: Vector3, _radius: float) -> void: _loud_until = _clock + 4.0)


## 0 hidden .. 1 obvious: what a searching machine can make of the player.
func get_detectability() -> float:
	if exposure.is_taken:
		return 0.0
	var world := Game.world
	var seen: float = [0.42, 0.55, 0.72, 1.0, 0.36, 0.30][pace]
	if seat:
		# A car standing at the kerb is one of many; one that drives is seen and heard.
		seen = lerpf(0.25, 1.0, smoothstep(0.5, 14.0, get_ground_speed()))
	if crouched and pace == Pace.STILL:
		seen = 0.18
	seen *= lerpf(1.0, 0.55, Game.weather.get_darkness())
	if world.is_sheltered(get_eye_position()):
		seen *= 0.12
	elif world.get_biome(global_position.x, global_position.z) == WorldProvider.Biome.FOREST:
		seen *= 0.55
	elif crouched and surface == WorldProvider.Surface.FIELD:
		seen *= 0.45
	if tools and tools.light_on:
		seen += 0.10 + 0.40 * Game.weather.get_darkness()
	if _clock < _loud_until:
		seen += 0.3
	return clampf(seen, 0.03, 1.0)


func expose(amount: float, source: Node3D) -> void:
	exposure.expose(amount, source)


func get_eye_position() -> Vector3:
	if seat:
		return global_position + Vector3.UP * (SEAT_HEIGHT + SEAT_EYE)
	return global_position + Vector3.UP * (_height - (stand_height - stand_eye))


## Current speed over the ground in m/s.
func get_ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## On the ground, or on the way over an edge.
func has_footing() -> bool:
	return is_on_floor() or _carry > 0.0


## Sit down: in a car (a DriverSeat) or on any chair (a node whose origin is where the hips rest
## and whose -Z looks ahead).
func sit_down(on: Node3D) -> void:
	seat = on
	velocity = Vector3.ZERO
	_carry = 0.0
	crouched = false
	_height = stand_height
	_resize(_height)
	shape.set_deferred(&"disabled", true)
	if tools.light_on:
		tools.set_lamp(false)
	pace = Pace.STILL
	swimming = false
	seated.emit(on)


## Back on the own feet: the place on the ground, and where to look.
func stand_up(at: Vector3, yaw := NAN) -> void:
	if seat == null:
		return
	seat = null
	shape.set_deferred(&"disabled", false)
	_set_down(at, yaw)
	seated.emit(null)


## Put the player somewhere at rest, e.g. after being taken.
func place(at: Vector3, yaw := NAN) -> void:
	if seat:
		stand_up(at, yaw)
	else:
		_set_down(at, yaw)
	figure.settle()


func _set_down(at: Vector3, yaw: float) -> void:
	velocity = Vector3.ZERO
	global_position = at
	if not is_nan(yaw):
		view.set_heading(yaw)
	reset_physics_interpolation()
	view.settle()


## What a stored day needs to put the same person back. The session keeps the place.
func save_state() -> Dictionary:
	return {
		"yaw": view.yaw, "pitch": view.pitch, "crouched": crouched, "stamina": stamina, "travelled": travelled,
		"tools": tools.save_state(), "exposure": exposure.save_state(), "machines": knowledge.save_state(),
	}


## Runs when the machines stand again, so that what is known about them fits.
func load_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	view.yaw = state.yaw
	view.pitch = state.pitch
	crouched = state.crouched
	stamina = state.stamina
	travelled = state.travelled
	_height = crouch_height if crouched else stand_height
	_resize(_height)
	tools.load_state(state.tools)
	knowledge.load_state(state.machines)
	view.settle()
	figure.settle()
	exposure.load_state(state.exposure)


func _physics_process(delta: float) -> void:
	_clock += delta
	_sense_ground(delta)
	if seat:
		_ride(delta)
		return
	var wish := _wish()
	_choose_pace(wish)
	_change_height(delta)
	if swimming:
		_swim(wish, delta)
	else:
		_walk(wish, delta)
	var before := global_position
	_fall_speed = -velocity.y
	if swimming or wish.length_squared() < 0.01:
		_carry = 0.0
	elif has_footing():
		_step_up(delta)
	floor_snap_length = 0.0 if _carry > 0.0 else _snap
	move_and_slide()
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	travelled += moved
	# Counts down a little even when stuck, so nobody hangs in the air.
	_carry = maxf(_carry - maxf(moved, delta * 0.8), 0.0)
	_land()
	_breathe(delta)
	_keep_inside()


## The seat carries the body. Its speed is known to everybody who asks for it.
func _ride(delta: float) -> void:
	if not is_instance_valid(seat):
		stand_up(global_position + Vector3.UP * 0.3)
		return
	var hips := seat.global_position - Vector3.UP * SEAT_HEIGHT
	velocity = (hips - global_position) / maxf(delta, 0.001)
	if velocity.length() > 90.0:
		velocity = Vector3.ZERO
	global_position = hips
	swimming = false
	_breathe(delta)


func _sense_ground(delta: float) -> void:
	_probe -= delta
	if _probe > 0.0:
		return
	_probe = 0.08
	var at := global_position
	var indoors := Game.interiors.get_surface(at + Vector3.UP * 0.2)
	if indoors >= 0:
		surface = indoors as WorldProvider.Surface
		water_depth = 0.0
		swimming = false
		return
	surface = Game.world.get_surface(at.x, at.z)
	var level := Game.world.get_water_height(at.x, at.z)
	water_depth = maxf(level - at.y, 0.0) if level > WorldProvider.NO_WATER else 0.0
	if Game.world.get_floor_height(at.x, at.z) > Game.world.get_height(at.x, at.z) + 0.5 and at.y > level + 0.2:
		water_depth = 0.0
	swimming = water_depth > (1.32 if not swimming else 1.18)


func _wish() -> Vector3:
	if not can_move:
		return Vector3.ZERO
	var stick := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var heading := Basis(Vector3.UP, view.yaw)
	return heading * Vector3(stick.x, 0.0, stick.y)


func _choose_pace(wish: Vector3) -> void:
	if can_move:
		_read_stance()
	if swimming:
		pace = Pace.SWIM
	elif wish.length_squared() < 0.01:
		pace = Pace.STILL
	elif crouched:
		pace = Pace.CROUCH
	elif _wants_run(wish):
		pace = Pace.RUN
	elif Input.is_action_pressed(&"stroll") or wish.length() * walk_speed < stroll_speed:
		pace = Pace.STROLL
	else:
		pace = Pace.WALK


var _run_held := false


func _wants_run(wish: Vector3) -> bool:
	# Under a thumb the stick itself says how long to run.
	if Settings.get_value(&"controls", &"toggle_sprint") and not UiDevice.is_touch():
		if Input.is_action_just_pressed(&"sprint"):
			_run_held = not _run_held
	else:
		_run_held = Input.is_action_pressed(&"sprint")
	var ahead := wish.dot(-Basis(Vector3.UP, view.yaw).z)
	return _run_held and not winded and ahead > 0.2 and water_depth < 0.75


func _read_stance() -> void:
	var wants := crouched
	if Settings.get_value(&"controls", &"toggle_crouch") or UiDevice.is_touch():
		if Input.is_action_just_pressed(&"crouch"):
			wants = not crouched
	else:
		wants = Input.is_action_pressed(&"crouch")
	if crouched and Input.is_action_just_pressed(&"sprint"):
		wants = false
	if wants != crouched and (wants or _has_headroom()) and not swimming:
		crouched = wants
		stance_changed.emit(crouched)
	elif swimming and crouched:
		crouched = false


func _walk(wish: Vector3, delta: float) -> void:
	var speed: float = [0.0, walk_speed, walk_speed, run_speed, crouch_speed, 0.0][pace]
	if pace == Pace.STROLL:
		# A stick pushed only half way strolls as well, without a jump in speed.
		wish = wish.limit_length(stroll_speed / walk_speed)
	speed *= lerpf(1.0, 0.42, smoothstep(0.25, 1.2, water_depth))
	if is_on_floor():
		# Climbing costs speed; going down gives a little back.
		var climb := wish.normalized().dot(Vector3(get_floor_normal().x, 0.0, get_floor_normal().z))
		speed *= clampf(1.0 + climb * 1.1, 0.45, 1.06)
	speed *= lerpf(1.0, 0.75, exposure.ratio)
	var goal := wish * speed
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var rate := air_acceleration
	if has_footing():
		rate = acceleration if goal.length_squared() > flat.length_squared() * 0.8 else braking
	flat = flat.move_toward(goal, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if _carry > 0.0 and velocity.y <= 0.0:
		velocity.y = 0.0
	elif not is_on_floor():
		velocity.y -= gravity * delta
	elif can_move and Input.is_action_just_pressed(&"jump") and stamina > 0.06:
		if crouched and _has_headroom():
			crouched = false
			stance_changed.emit(false)
		elif not crouched:
			velocity.y = jump_speed * (1.0 if water_depth < 0.5 else 0.6)
			stamina = maxf(stamina - 0.07, 0.0)
			jumped.emit()


## Breaststroke: the head stays up, movement is slow and tiring.
func _swim(wish: Vector3, delta: float) -> void:
	var float_line := Game.world.get_water_height(global_position.x, global_position.z) - 1.34
	var goal := wish * swim_speed
	velocity.x = move_toward(velocity.x, goal.x, 4.0 * delta)
	velocity.z = move_toward(velocity.z, goal.z, 4.0 * delta)
	velocity.y = lerpf(velocity.y, (float_line - global_position.y) * 3.0, 1.0 - exp(-delta * 5.0))


## Lift the body over low edges: up, forward until its middle is over the edge,
## and down again if there is floor. It is then carried level across the edge,
## because a round foot resting on a corner would slide off.
func _step_up(delta: float) -> void:
	var ahead := Vector3(velocity.x, 0.0, velocity.z) * delta
	if ahead.length_squared() < 0.000001 or velocity.y > 0.1:
		return
	var blocked := KinematicCollision3D.new()
	if not test_move(global_transform, ahead, blocked):
		return
	if blocked.get_normal().angle_to(Vector3.UP) < floor_max_angle:
		return
	var rise := Vector3.UP * step_height
	if test_move(global_transform, rise):
		return
	var above := global_transform.translated(rise)
	var across := ahead.normalized() * maxf(ahead.length(), _capsule.radius * 0.8)
	if test_move(above, across):
		return
	var down := KinematicCollision3D.new()
	if not test_move(above.translated(across), -rise, down):
		return
	if down.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return
	var lift := step_height + down.get_travel().y
	if lift > 0.02:
		global_position.y += lift
		_carry = across.length() + 0.05
		view.soften_step(lift)


func _land() -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor and _fall_speed > 1.5:
		landed.emit(_fall_speed)
		if _fall_speed > 7.0:
			velocity.x *= 0.35
			velocity.z *= 0.35
	_was_on_floor = on_floor


func _breathe(delta: float) -> void:
	if pace == Pace.RUN and get_ground_speed() > walk_speed:
		stamina = maxf(stamina - delta / run_seconds, 0.0)
		_rest = 0.9
	elif pace == Pace.SWIM:
		stamina = maxf(stamina - delta / 70.0, 0.0)
	else:
		_rest -= delta
		if _rest <= 0.0:
			var ease := 1.0 if pace == Pace.STILL else 0.7
			stamina = minf(stamina + delta / recover_seconds * ease * tools.refreshment(), 1.0)
	if stamina <= 0.0:
		winded = true
		_run_held = false
	elif stamina > 0.28:
		winded = false


func _change_height(delta: float) -> void:
	var goal := crouch_height if crouched else stand_height
	if not is_equal_approx(_height, goal):
		_height = move_toward(_height, goal, delta * 3.4)
		_resize(_height)


func _resize(height: float) -> void:
	_capsule.height = height
	shape.position.y = height * 0.5


func _has_headroom() -> bool:
	return not test_move(global_transform, Vector3.UP * (stand_height - _height + 0.03))


## Never fall out of the world, and turn back at its edge.
func _keep_inside() -> void:
	var limit := Game.world.get_half_extent() - EDGE
	global_position.x = clampf(global_position.x, -limit, limit)
	global_position.z = clampf(global_position.z, -limit, limit)
	var ground := Game.world.get_height(global_position.x, global_position.z)
	if global_position.y < ground - 2.5:
		global_position.y = ground + 0.1
		velocity.y = 0.0
