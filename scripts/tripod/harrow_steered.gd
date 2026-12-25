class_name HarrowSteered
extends HarrowLocomotion
## The walk of a machine under somebody's hand: it turns on the spot, brakes hard, goes in long
## low strides, stamps one foot, and treads on a house when it is told to.
##
## Every machine walks with this class. Until `driven` is set it does exactly what
## HarrowLocomotion does, to the last bit.

## A swinging foot has reached the roof of the house it is about to come down on.
signal roof_touched(leg: int, at: Vector3)

## Strength of a foot that comes down on a house, and of one that is stamped. Above 1 the world
## lets a house under it fall.
const TREAD := 1.2
const STAMP := 1.6
const STAMP_LIFT := 17.0
const STAMP_SECONDS := 2.1
## The feet stand so much farther apart in long strides, metres.
const SPREAD := 5.0
## A foot is lifted before it comes closer to its own hip than this, seen from above.
const HIP_ROOM := 9.5

## True while a hand steers.
var driven := false
## Where forward is: a world yaw that is never wrapped.
var heading := 0.0
## How fast the hand turns it now, rad/s. On the spot the whole stance goes round with it.
var spin := 0.0
## 0 usual steps .. 1 long strides.
var stretch := 0.0
## Whether feet may come down on houses.
var treads := false

## m/s²: pulling away, braking, and how fast it stops drifting sideways after a turn.
var drive := 1.7
var brakes := 2.3
var grip := 3.0
## Fastest turn of the stance, rad/s, and how quickly it builds up; the same for the bell.
var spin_limit := 0.30
var spin_gain := 0.45
var ring_rate := 0.42
var ring_gain := 0.30

## What is under each foot on its way: the top of a house it will tread down, or -INF.
var _roof := PackedFloat32Array([-INF, -INF, -INF])
var _stamping := -1


## Lift one leg as high as it goes and bring it down with all the weight, where it stands or at
## `spot`. The others keep still meanwhile: set `hold`. False while another foot is in the air.
func stamp(leg: int, spot := Vector3.INF) -> bool:
	if not is_planted():
		return false
	var step := steps[leg]
	var target := step.foot
	if spot != Vector3.INF:
		target = _foothold(spot, Game.world.get_normal(spot.x, spot.z), body)
	var out := Vector3(target.origin.x - body.x, 0.0, target.origin.z - body.y).normalized()
	step.begin(target, STAMP_SECONDS, STAMP_LIFT, 0.55, out * 3.5, 0.35)
	_stamping = leg
	_since_lift = 0.0
	return true


## The leg that is being stamped, or -1.
func get_stamping() -> int:
	return _stamping


## The leg that points most nearly along a world yaw.
func leg_towards(angle: float) -> int:
	var way := direction(angle)
	var best := 0
	var most := -INF
	for i in LEGS:
		var foot := steps[i].foot.origin
		var share := (Vector2(foot.x, foot.z) - body).normalized().dot(way)
		if share > most:
			most = share
			best = i
	return best


func _advance(dt: float) -> void:
	super(dt)
	if not driven:
		return
	for i in LEGS:
		var step := steps[i]
		if _roof[i] > -INF and step.state == HarrowStep.State.SWINGING and step.progress > 0.6 and step.foot.origin.y - _rig.ankle_height < _roof[i]:
			_roof[i] = -INF
			roof_touched.emit(i, step.to.origin - step.to.basis.y * _rig.ankle_height)


# --- Driving -------------------------------------------------------------------
func _drive(dt: float) -> void:
	if not driven:
		super(dt)
		return
	# Along the heading it speeds up and brakes, across it the feet hold it back: it goes where
	# it looks, and swings wide when it is fast.
	var ahead := direction(heading)
	var aside := Vector2(-ahead.y, ahead.x)
	var want := Vector2.ZERO if hold else desired * _brake
	velocity = ahead * _towards(velocity.dot(ahead), want.dot(ahead), dt) + aside * move_toward(velocity.dot(aside), want.dot(aside), grip * dt)
	center += velocity * dt
	var want_rate := clampf(spin + _misaligned() * 0.8, -spin_limit, spin_limit)
	yaw_rate = move_toward(yaw_rate, 0.0 if hold else want_rate * _brake, spin_gain * dt)
	yaw += yaw_rate * dt


func _towards(speed: float, goal: float, dt: float) -> float:
	var slower := absf(goal) < absf(speed) or goal * speed < 0.0
	return move_toward(speed, goal, (brakes if slower else drive) * dt)


## Ground speed of a foot's home that goes round with the stance.
static func _round(arm: Vector2, rate: float) -> Vector2:
	return Vector2(arm.y, -arm.x) * rate


# --- Stepping --------------------------------------------------------------------
func _home(leg: int, at: Vector2, turn: float) -> Vector2:
	var home := super(leg, at, turn)
	return home + (home - at).normalized() * SPREAD * stretch if stretch > 0.0 else home


func _half_sweep(speed: float) -> float:
	return _config.at(_config.gait_sweep, speed) * (0.5 + 0.14 * stretch)


func _schedule(dt: float) -> void:
	if not driven:
		super(dt)
		return
	_since_lift += dt
	footing.refresh(Vector3(center.x, 0.0, center.y))
	var airborne := 0
	var worst := 0.0
	var pick := -1
	var pick_speed := 0.0
	var fastest := 0.0
	strain = 0.0
	for i in LEGS:
		var step := steps[i]
		var home := _home(i, center, yaw)
		# A turn carries every leg along a circle: for the leg it is a walk like any other.
		var flow := velocity + _round(home - center, yaw_rate)
		var speed := flow.length()
		fastest = maxf(fastest, speed)
		if step.state != HarrowStep.State.PLANTED:
			airborne += 1
			continue
		var moves := speed > 0.4
		var foot := Vector2(step.foot.origin.x, step.foot.origin.z)
		var off := foot - home
		var along := off.dot(flow / speed) if moves else 0.0
		var aside := (off - flow / speed * along).length() if moves else off.length()
		var far := 1.0 + (foot.distance_to(body) - 41.0 - 6.0 * stretch) * 0.25
		# A foot that ends up under its own hip could not be lifted any more.
		var pin := _rig.pin_of(i, pose.yoke)
		var folded := 1.0 + maxf((_rig.reach.x + 2.4 - _span[i]) * 0.3, (HIP_ROOM - foot.distance_to(Vector2(pin.x, pin.z))) * 0.14)
		var need := maxf(maxf(maxf(-along / maxf(_half_sweep(speed), 3.6), aside / (5.5 if moves else 4.4)), far), folded)
		strain = maxf(strain, maxf(maxf(-along / (13.0 + 4.0 * stretch), aside / 10.0), maxf(far, folded)))
		if need > worst and step.stance_time > 0.3:
			worst = need
			pick = i
			pick_speed = speed
	_brake = clampf(remap(strain, 1.0, 1.7, 1.0, 0.15), 0.15, 1.0)
	if hold:
		return
	var moving := fastest > 0.4
	if _shuffle >= 0 and airborne == 0 and not moving:
		pick = _shuffle
		worst = 2.0
	var seconds := _config.at(_config.gait_swing, fastest) * _pace * (1.0 + 0.12 * stretch)
	var spacing := (2.0 * _half_sweep(fastest) / fastest + seconds) / 3.0 if moving else seconds + 0.7
	spacing = lerpf(spacing, minf(spacing, seconds + 0.2), clampf(worst - 1.0, 0.0, 1.0))
	var allowed := 1 if spacing > seconds + _config.at(_config.gait_unload, fastest) else 2
	var bar := lerpf(1.0, 0.12 if moving else 0.8, clampf((_since_lift - spacing) / spacing, 0.0, 1.0))
	if pick >= 0 and airborne < allowed and _since_lift >= spacing * 0.93 and worst >= bar:
		_begin_step(pick, pick_speed, seconds)


## Puts the foot where its home will be half a stance after it has landed, whether the machine
## walks, turns or does both.
func _begin_step(leg: int, speed: float, seconds: float) -> void:
	if not driven or _shuffle >= 0:
		super(leg, speed, seconds)
		return
	var unload := _config.at(_config.gait_unload, speed)
	var ahead := center
	var v := velocity
	var turn := yaw
	var rate := yaw_rate
	var goal_rate := clampf(spin, -spin_limit, spin_limit)
	var slice := (seconds + unload) / 6.0
	for k in 6:
		v = v.move_toward(desired, (brakes if desired.length_squared() < v.length_squared() else drive) * slice)
		rate = move_toward(rate, goal_rate, spin_gain * slice)
		ahead += v * slice
		turn += rate * slice
	var later := (v + _round(_home(leg, ahead, turn) - ahead, rate)).length()
	var wanted := _home(leg, ahead, turn)
	if later > 0.4:
		var half := minf(_half_sweep(later) / later, 2.4)
		wanted = _home(leg, ahead + v * half, turn + rate * half)
	_send(leg, wanted, ahead, turn, later, speed, seconds, unload)


func _send(leg: int, wanted: Vector2, ahead: Vector2, turn: float, later: float, speed: float, seconds: float, unload: float) -> void:
	footing.treads = driven and treads
	super(leg, wanted, ahead, turn, later, speed, seconds, unload)
	_roof[leg] = footing.roof_under(steps[leg].to.origin) if footing.treads else -INF
	footing.treads = false
	if driven:
		_swing_wide(leg, ahead, turn)


## Half way through a step the foot is high and passes its own hip. Lead it past in a bow that is
## wide enough for the folded leg, however the machine turns meanwhile.
func _swing_wide(leg: int, ahead: Vector2, turn: float) -> void:
	var step := steps[leg]
	var there := center.lerp(ahead, 0.55)
	var yoke := Transform3D(Basis(Vector3.UP, lerpf(yaw, turn, 0.55)), Vector3(there.x, height, there.y))
	var pin := _rig.pin_of(leg, yoke)
	var middle := (step.from.origin + step.to.origin) * 0.5
	var out := Vector3(middle.x - pin.x, 0.0, middle.z - pin.z)
	var need := _rig.least_beside(pin.y - middle.y - step.apex) + 2.0
	var home := Vector3(pin.x - there.x, 0.0, pin.z - there.y).normalized()
	var have := out.length()
	# Close to the hip itself only the direction of the leg tells where outside is.
	var beside := (out / maxf(have, 0.01)).lerp(home, 1.0 - smoothstep(4.0, 12.0, have)).normalized()
	step.bow = beside * maxf(need - out.dot(beside), 0.8 + step.apex * 0.13)


func _strength_of(leg: int) -> float:
	if leg == _stamping:
		_stamping = -1
		return STAMP
	return super(leg)


func _turn_ring(dt: float) -> void:
	if not driven:
		super(dt)
		return
	var error := angle_difference(face_yaw, face_goal)
	var limit := minf(ring_rate, sqrt(2.0 * ring_gain * absf(error)) * 0.8)
	face_rate = move_toward(face_rate, signf(error) * limit, ring_gain * dt)
	face_yaw += face_rate * dt
