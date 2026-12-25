class_name PlayerFigure
extends Node3D
## The player as others see them, and as the camera behind does. It follows the body and shows the
## movement that fits what the body does; the body knows nothing about it.
##
## Without people in the world there is no figure (get_figure() is null), and nothing misses it.

## The clips of a jump are made for leaving the ground this fast and coming down the same way.
const JUMP := 4.3
## Faster than this over the ground, a jump is a leap.
const LEAP := 2.2
## How the lamp lies in the hand: the fingers go round it, the thumb points along it.
const GRIP := deg_to_rad(42.0)
## From between the feet: where the lamp is held, before the chest and to the right.
const LAMP_AT := Vector3(0.25, 0.0, -0.40)
const LAMP_UNDER_EYES := 0.40
## Where one stands beside a seat when climbing in begins: the clips are made for this place.
const BESIDE := Vector3(-0.95, -0.62, 0.05)
## Somebody who gets in from farther away is simply there.
const CARRY_MOST := 3.0

@export var body: PlayerBody
@export var view: PlayerView
@export var tools: PlayerTools
@export var reach: PlayerReach

var _figure: PersonFigure
var _yaw := 0.0
var _bank := 0.0
var _air := 0.0
var _jump: StringName = &""
var _land_left := 0.0
var _lamp_up := 0.0
var _hand_up := 0.0
var _hand_at := Transform3D.IDENTITY
var _gone := 0.0
var _dim := 0.0
## The seat under the figure; it stays there while climbing out, when the body has left it already.
var _seat: Node3D
var _seat_time := 0.0
var _out_left := 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_yaw = view.yaw
	_figure = Game.population.make_figure(-1)
	if _figure == null:
		set_process(false)
		return
	add_child(_figure)
	_figure.stand_on(_floor_at)
	body.jumped.connect(_on_jumped)
	body.landed.connect(_on_landed)
	body.seated.connect(_on_seated)
	body.exposure.taken.connect(_on_taken)
	tools.acted.connect(_figure.gesture)
	reach.used.connect(_on_used)
	settle()


## The figure itself, or null when there are no people.
func get_figure() -> PersonFigure:
	return _figure


## Stand where the body is, at once.
func settle() -> void:
	if _figure == null:
		return
	_yaw = view.yaw
	_bank = 0.0
	_seat = null
	_out_left = 0.0
	_figure.play(&"stand", 0.0)
	_put(Transform3D(Basis(Vector3.UP, _yaw), body.global_position))


## Where the lamp is held, -Z along its beam.
func get_lamp() -> Transform3D:
	var palm := _figure.get_hand(1)
	var ahead := _beam()
	return Transform3D(Basis.looking_at(ahead), palm.origin - palm.basis.x * 0.018 + ahead * 0.03)


func _process(delta: float) -> void:
	var shown := Game.view.shows_player() if Game.view else false
	if body.exposure.is_taken:
		# The light has taken them: only the specks are left.
		_gone += delta
		_figure.set_shown(shown and _gone < 0.32)
		return
	if _gone > 0.0:
		_gone = 0.0
		settle()
	# At the wheel one sees one's own arms.
	var drives := is_instance_valid(body.seat) and body.seat is DriverSeat and _seat_time > DriverSeat.GET_IN * 0.75
	_figure.set_shown(shown or drives, not shown)
	if is_instance_valid(_seat) and (body.seat or _out_left > 0.0):
		_ride(delta)
	else:
		if _seat != null or _out_left > 0.0:
			_step_away()
		_follow(delta)
	_use_hands(delta)
	# It takes a moment to walk out of the light.
	_dim = lerpf(_dim, Game.interiors.get_dimness(_figure.global_position + Vector3.UP) if Game.interiors else 0.0, 1.0 - exp(-7.0 * delta))
	_figure.set_dim(_dim)


# -- on foot ------------------------------------------------------------------------------------

func _follow(delta: float) -> void:
	var flat := Vector2(body.velocity.x, body.velocity.z)
	var speed := flat.length()
	var way := _face(flat, speed, delta)
	var at := body.get_global_transform_interpolated().origin + Vector3.UP * view.get_step_offset()
	_put(Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.BACK, _bank), at))
	_move(speed * way, delta)
	_look()


## Turn to where the way goes. Whoever carries a lit lamp keeps the chest to where it shines and walks
## backwards rather than turning away. Returns 1 forwards, -1 backwards.
func _face(flat: Vector2, speed: float, delta: float) -> float:
	var want := _yaw
	var way := 1.0
	var aims := tools.light_on or view.raising_glasses
	if speed > 0.3:
		want = atan2(-flat.x, -flat.y)
		if aims and absf(angle_difference(view.yaw, want)) > 1.9:
			want += PI
			way = -1.0
	elif aims and absf(angle_difference(_yaw, view.yaw)) > 0.9:
		want = view.yaw
	var before := _yaw
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-delta * (11.0 if speed > 0.3 else 6.0)))
	var turned := angle_difference(before, _yaw) / maxf(delta, 0.001)
	# Into the bend, as everybody who runs.
	_bank = lerpf(_bank, clampf(turned * speed * 0.012, -0.17, 0.17), 1.0 - exp(-delta * 7.0))
	return way


func _move(speed: float, delta: float) -> void:
	_land_left = maxf(_land_left - delta, 0.0)
	if body.swimming:
		_air = 0.0
		_jump = &""
		if absf(speed) > 0.35:
			_figure.play(&"swim", 0.5, clampf(absf(speed) / body.swim_speed, 0.6, 1.2))
		else:
			_figure.play(&"swim_idle", 0.6)
		_figure.stand_on(Callable())
		return
	if not body.has_footing():
		_air += delta
		_figure.stand_on(Callable())
		if _jump != &"" and body.velocity.y > -JUMP * 1.2:
			_figure.hold(_jump, clampf(0.5 - body.velocity.y / (2.0 * JUMP), 0.0, 1.0), 0.08)
		elif _jump != &"" or _air > 0.18:
			_jump = &""
			_figure.play(&"fall", 0.3)
		return
	_air = 0.0
	_jump = &""
	_figure.stand_on(_floor_at)
	if _land_left > 0.0 and absf(speed) < 1.2:
		return
	if body.crouched:
		if absf(speed) > 0.2:
			_figure.play(&"crouch_walk", 0.28, clampf(speed / 1.2, -1.6, 1.6))
		else:
			_figure.play(&"crouch", 0.3)
	else:
		_figure.walk(speed)


## Eyes go where the camera looks, as far as a neck allows, and the chest helps when there is something
## to aim. Nobody turns the head to see a camera that looks them in the face.
func _look() -> void:
	var turn := angle_difference(_yaw, view.yaw)
	var chest := 0.0
	if tools.light_on or view.raising_glasses:
		chest = clampf(turn, -1.0, 1.0)
	_figure.turn_chest(chest)
	var ahead := 1.0 - smoothstep(1.5, 2.1, absf(turn))
	_figure.look((turn - chest) * ahead, view.pitch * 0.75 * ahead)


# -- in a seat ------------------------------------------------------------------------------------

func _ride(delta: float) -> void:
	_seat_time += delta
	var seat := _seat.get_global_transform_interpolated().orthonormalized()
	var upright := Basis(Vector3.UP, seat.basis.get_euler().y)
	var driver := _seat as DriverSeat
	# Shares of the way in: 0 on the ground beside the car .. 1 in the seat.
	var inside := 1.0
	if driver:
		if _out_left > 0.0:
			_out_left -= delta
			inside = smoothstep(0.25, 0.75, _out_left / DriverSeat.GET_OUT)
		else:
			inside = smoothstep(0.25, 0.75, _seat_time / DriverSeat.GET_IN)
	var turn := upright.slerp(seat.basis, inside)
	var at := seat.origin - turn.y * PlayerBody.SEAT_HEIGHT
	if driver:
		at += turn * (driver.beside - BESIDE) * (1.0 - inside)
	_put(Transform3D(turn, at))
	_yaw = seat.basis.get_euler().y
	_bank = 0.0
	if driver and _out_left <= 0.0 and _seat_time > DriverSeat.GET_IN:
		_figure.hold(&"drive", 0.5 + 0.5 * clampf(driver.steer, -1.0, 1.0), 0.2)
	var turned := angle_difference(_yaw, view.yaw)
	_figure.turn_chest(0.0)
	_figure.look(turned * (1.0 - smoothstep(1.0, 1.7, absf(turned))) * 0.8, 0.0)


func _on_seated(on: Node3D) -> void:
	_figure.stand_on(Callable())
	_jump = &""
	if on:
		var was := _figure.global_transform
		_seat = on
		_seat_time = 0.0
		_out_left = 0.0
		if on is DriverSeat:
			_figure.play(&"get_in", 0.3, 1.0, 0.0)
		else:
			_seat_time = DriverSeat.GET_IN
			_figure.play(&"sit", 0.5)
		_ride(0.0)
		_carry(was)
	elif is_instance_valid(_seat) and _seat is DriverSeat and _seat.global_position.distance_to(body.global_position) < CARRY_MOST:
		_out_left = DriverSeat.GET_OUT
		_figure.play(&"get_out", 0.12, 1.0, 0.0)
	else:
		_out_left = 0.0


## Both feet are on the ground again: from now on the body leads.
func _step_away() -> void:
	var was := _figure.global_transform
	_seat = null
	_out_left = 0.0
	_put(Transform3D(Basis(Vector3.UP, _yaw), body.get_global_transform_interpolated().origin))
	_figure.play(&"stand", 0.3, 1.0, 0.0)
	_carry(was)


func _carry(was: Transform3D) -> void:
	if was.origin.distance_to(_figure.global_position) < CARRY_MOST:
		_figure.carry(was)


# -- what happens to it -------------------------------------------------------------------------------

func _on_jumped() -> void:
	_jump = &"leap" if body.get_ground_speed() > LEAP else &"jump"


func _on_landed(speed: float) -> void:
	if _seat == null and speed > 2.5 and body.get_ground_speed() < 1.2 and not body.swimming:
		_land_left = 0.5
		_figure.play(&"land", 0.07, 1.0, 0.0)


func _on_taken() -> void:
	_gone = 0.001
	Game.population.scatter_light(_figure.global_position, 1.0)


## The right hand goes to what is used, if it can get there.
func _on_used(thing: Node3D) -> void:
	_figure.gesture(&"reach")
	var at := thing.global_position + Vector3.UP * 0.4
	var eyes := body.get_eye_position()
	at.y = clampf(at.y, eyes.y - 0.75, eyes.y + 0.1)
	var way := at - (eyes - Vector3.UP * 0.35)
	_hand_at = Transform3D(Basis.looking_at(way.normalized()), eyes - Vector3.UP * 0.35 + way.limit_length(0.62))
	_hand_up = 1.0


func _use_hands(delta: float) -> void:
	_lamp_up = move_toward(_lamp_up, 1.0 if tools.light_on and _seat == null and not body.swimming else 0.0, delta * 3.6)
	_hand_up = move_toward(_hand_up, 0.0, delta * 1.6)
	if _lamp_up > 0.0:
		var ahead := _beam()
		var level := Basis(Vector3.UP, _yaw + clampf(angle_difference(_yaw, view.yaw), -1.5, 1.5))
		var at := body.get_eye_position() - Vector3.UP * LAMP_UNDER_EYES + level * LAMP_AT + ahead * 0.06
		at += _figure.global_position - body.global_position
		var up := (Vector3.UP - ahead * ahead.y).normalized()
		var fingers := ahead * cos(GRIP) - up * sin(GRIP)
		_figure.lead_hand(1, Transform3D(Basis.looking_at(fingers, ahead), at), smoothstep(0.0, 1.0, _lamp_up))
	else:
		_figure.lead_hand(1, _hand_at, smoothstep(0.0, 0.7, _hand_up) if _seat == null else 0.0)


## Where the lamp shines.
func _beam() -> Vector3:
	return -tools.global_basis.z


func _put(to: Transform3D) -> void:
	_figure.global_transform = to


## The ground under a foot: a floor of a house, a bridge, or the land.
func _floor_at(place: Vector3) -> float:
	var indoors := Game.interiors.get_floor_height(place + Vector3.UP * 0.4)
	return indoors if indoors > -INF else Game.world.get_floor_height(place.x, place.z)
