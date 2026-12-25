class_name HarrowLocomotion
extends RefCounted
## Walks the machine: decides which foot steps when and where, carries the yoke
## over the feet that bear weight, and swings the bell beneath it.
##
## Input is a wanted ground velocity and a facing. Output is a HarrowPose per
## tick. Nothing here touches nodes, so tests can run hours of walking at once.
## Ground positions are Vector2(x, z).

signal foot_landed(leg: int, strength: float)
signal foot_lifted(leg: int)

const LEGS := 3
const SIXTH := PI / 3.0
## Folded blades hang this far below the ankle.
const FOOT_HANG := 6.0
## Lowest point of the bell below the yoke at rest.
const BELL_DROP := 21.2
## Most seconds the springs of the body may move on by at once. They burst at about three times that.
const LONGEST := 0.14

var pose := HarrowPose.new()
var steps: Array[HarrowStep] = [HarrowStep.new(), HarrowStep.new(), HarrowStep.new()]
var footing: HarrowFooting

## Wanted velocity over the ground, m/s.
var desired := Vector2.ZERO
## World yaw the bell should face. Yaws are never wrapped, so they stay continuous.
var face_goal := 0.0
## Where the bell axis should lean, metres per metre in world x and z.
var bell_lean := Vector2.ZERO
## Metres to stand lower than usual.
var crouch := 0.0
## While true no foot is lifted and the machine brakes to a halt.
var hold := false

var center := Vector2.ZERO
var velocity := Vector2.ZERO
var yaw := 0.0
var yaw_rate := 0.0
var face_yaw := 0.0
var face_rate := 0.0
var body := Vector2.ZERO
var height := 0.0
## Ground height under the feet that carry the machine.
var ground := 0.0
## How close any planted leg is to the end of its reach: 1 is a full stride.
var strain := 0.0

var _config: HarrowConfig
var _rig: HarrowRig
var _leg_yaw := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _body_velocity := Vector2.ZERO
var _height_velocity := 0.0
var _tilt := Vector2.ZERO
var _tilt_velocity := Vector2.ZERO
var _swing := Vector2.ZERO
var _swing_velocity := Vector2.ZERO
var _align := 0.0
var _aligned := false
var _since_lift := 10.0
var _brake := 1.0
var _obstacle := -INF
var _obstacle_age := 1.0
## Hinge-to-ankle distance of each leg on the ground.
var _span := PackedFloat32Array([40.0, 40.0, 40.0])
# Personality.
var _stance := 0.0
var _radius := PackedFloat32Array([0.0, 0.0, 0.0])
var _pace := 1.0
var _shuffle := -1


func _init(config: HarrowConfig, rig: HarrowRig, seed_value: int) -> void:
	_config = config
	_rig = rig
	_leg_yaw = rig.leg_yaw
	_rng.seed = seed_value
	footing = HarrowFooting.new(config, rig, seed_value)
	_stance = rig.rest_height + _rng.randf_range(-0.8, 1.2)
	_pace = _rng.randf_range(0.93, 1.08)
	for i in LEGS:
		_radius[i] = rig.foot_radius + _rng.randf_range(-1.2, 1.4)


## Stand here at once with every foot on the ground.
func place(at: Vector3, heading: float) -> void:
	center = Vector2(at.x, at.z)
	yaw = heading
	face_yaw = heading
	face_goal = heading
	footing.refresh(at)
	var middle := Vector3(at.x, Game.world.get_height(at.x, at.z) + _stance, at.z)
	for i in LEGS:
		var home := _home(i, center, yaw)
		footing.choose(Vector3(home.x, 0.0, home.y), middle, Vector3.INF, Vector3.INF)
		steps[i].place(_foothold(footing.spot, footing.normal, center))
	_settle()


## Take over from a pose somebody else produced, exactly where it stands.
func adopt(from: HarrowPose) -> void:
	pose.copy_from(from)
	yaw = from.yoke.basis.get_euler().y
	center = Vector2(from.yoke.origin.x, from.yoke.origin.z)
	body = center
	face_yaw = yaw + from.ring
	face_goal = face_yaw
	for i in LEGS:
		steps[i].place(from.feet[i])
	footing.refresh(from.yoke.origin)
	_settle()
	height = from.yoke.origin.y
	var up := from.yoke.basis.y
	_tilt = Vector2(up.x, up.z) / up.y
	_swing = from.swing
	_write()


## Zero every spring at the target it is pulled to.
func _settle() -> void:
	velocity = Vector2.ZERO
	yaw_rate = 0.0
	face_rate = 0.0
	_body_velocity = Vector2.ZERO
	_height_velocity = 0.0
	_tilt_velocity = Vector2.ZERO
	_swing_velocity = Vector2.ZERO
	_since_lift = 10.0
	_obstacle_age = 1.0
	_support()
	body = center
	height = ground + _stance
	_write()


func tick(dt: float) -> void:
	var parts := maxi(ceili(dt / LONGEST), 1)
	for part in parts:
		_advance(dt / parts)
	_write()


func _advance(dt: float) -> void:
	_drive(dt)
	_schedule(dt)
	for i in LEGS:
		var step := steps[i]
		var was := step.state
		if step.advance(dt):
			_on_landed(i)
		elif was == HarrowStep.State.UNLOADING and step.state == HarrowStep.State.SWINGING:
			foot_lifted.emit(i)
	_carry_body(dt)
	_swing_bell(dt)
	_turn_ring(dt)


## Ask for one idle step that shifts the stance a little.
func shuffle() -> void:
	_shuffle = _rng.randi() % LEGS


## How high the yoke of this machine stands over its feet at rest.
func get_stance() -> float:
	return _stance


func is_planted() -> bool:
	return steps[0].state == HarrowStep.State.PLANTED and steps[1].state == HarrowStep.State.PLANTED and steps[2].state == HarrowStep.State.PLANTED


## Unit ground direction of a yaw (0 looks to -Z).
static func direction(angle: float) -> Vector2:
	return Vector2(-sin(angle), -cos(angle))


static func yaw_of(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


# --- Driving -------------------------------------------------------------------
func _drive(dt: float) -> void:
	var want := Vector2.ZERO if hold else desired * _brake
	var rate := _config.braking if want.length_squared() < velocity.length_squared() else _config.acceleration
	velocity = velocity.move_toward(want, rate * dt)
	center += velocity * dt
	var want_rate := clampf(_misaligned() * 0.8, -_config.turn_rate, _config.turn_rate)
	yaw_rate = move_toward(yaw_rate, 0.0 if hold else want_rate * _brake, _config.turn_acceleration * dt)
	yaw += yaw_rate * dt


## How far the stance has to turn until the legs stand well for the course it walks.
func _misaligned() -> float:
	if velocity.length_squared() <= 0.5:
		_aligned = false
		return 0.0
	# Three legs look alike every 60 degrees: align with the nearest of the
	# six and keep it until the course has really changed. Looking at where it
	# wants to go keeps a reversal from dragging the whole stance round.
	var course := yaw_of(desired if desired.length_squared() > 1.0 else velocity)
	if not _aligned or absf(angle_difference(yaw, course + _align)) > SIXTH * 0.72:
		_align = roundf(angle_difference(course, yaw) / SIXTH) * SIXTH
		_aligned = true
	return angle_difference(yaw, course + _align)


# --- Stepping --------------------------------------------------------------------
func _home(leg: int, at: Vector2, heading: float) -> Vector2:
	var a := _leg_yaw[leg] + heading
	return at + Vector2(cos(a), -sin(a)) * _radius[leg]


## Ankle transform for a foot standing on `spot`, first blade pointing away from
## the machine and the sole leaning with the slope.
func _foothold(spot: Vector3, normal: Vector3, middle: Vector2) -> Transform3D:
	var up := Vector3.UP.lerp(normal, 0.75).normalized()
	var out := Vector3(spot.x - middle.x, 0.0, spot.z - middle.y)
	var x := (out - up * out.dot(up)).normalized()
	return Transform3D(Basis(x, up, x.cross(up)), spot + up * _rig.ankle_height)


func _schedule(dt: float) -> void:
	_since_lift += dt
	footing.refresh(Vector3(center.x, 0.0, center.y))
	var speed := velocity.length()
	var moving := speed > 0.4
	var go := velocity / speed if moving else Vector2.ZERO
	var sweep := _config.at(_config.gait_sweep, speed)
	var half := maxf(sweep * 0.5, 3.6)
	var airborne := 0
	var worst := 0.0
	var pick := -1
	strain = 0.0
	for i in LEGS:
		var step := steps[i]
		if step.state != HarrowStep.State.PLANTED:
			airborne += 1
			continue
		var foot := Vector2(step.foot.origin.x, step.foot.origin.z)
		var off := foot - _home(i, center, yaw)
		var along := off.dot(go)
		var aside := (off - go * along).length()
		var far := 1.0 + (foot.distance_to(body) - 41.0) * 0.25
		# A leg that is folding up under its hip on a slope wants to step soon.
		var folded := 1.0 + (_rig.reach.x + 2.4 - _span[i]) * 0.3
		var need := maxf(maxf(maxf(-along / half, aside / (5.5 if moving else 4.4)), far), folded)
		strain = maxf(strain, maxf(maxf(-along / 13.0, aside / 10.0), maxf(far, folded)))
		if need > worst and step.stance_time > 0.3:
			worst = need
			pick = i
	# A machine never outruns its own legs.
	_brake = clampf(remap(strain, 1.0, 1.7, 1.0, 0.15), 0.15, 1.0)
	if hold:
		return
	if _shuffle >= 0 and airborne == 0 and not moving:
		pick = _shuffle
		worst = 2.0
	var seconds := _config.at(_config.gait_swing, speed) * _pace
	var spacing := (sweep / speed + seconds) / 3.0 if moving else seconds + 0.7
	# A leg left far behind does not wait for the rhythm of a slow walk.
	spacing = lerpf(spacing, minf(spacing, seconds + 0.2), clampf(worst - 1.0, 0.0, 1.0))
	# One leg at a time for as long as the rhythm leaves room for it.
	var allowed := 1 if spacing > seconds + _config.at(_config.gait_unload, speed) else 2
	var bar := lerpf(1.0, 0.12 if moving else 0.8, clampf((_since_lift - spacing) / spacing, 0.0, 1.0))
	if pick >= 0 and airborne < allowed and _since_lift >= spacing * 0.93 and worst >= bar:
		_begin_step(pick, speed, seconds)


func _begin_step(leg: int, speed: float, seconds: float) -> void:
	var unload := _config.at(_config.gait_unload, speed)
	# Run the drive ahead to where the machine will be when this foot lands.
	var ahead := center
	var v := velocity
	var slice := (seconds + unload) / 6.0
	for k in 6:
		v = v.move_toward(desired, _config.acceleration * slice)
		ahead += v * slice
	var heading := yaw + yaw_rate * (seconds + unload) * 0.8
	var later := v.length()
	var wanted := _home(leg, ahead, heading)
	if later > 0.4:
		wanted += v / later * _config.at(_config.gait_sweep, later) * 0.5
	if _shuffle >= 0:
		wanted += Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.5, 2.6)
		_shuffle = -1
	_send(leg, wanted, ahead, heading, later, speed, seconds, unload)


## Find ground for a foot near `wanted` and set it moving. ahead, heading, later: where the
## machine will be, how it will stand and how fast it will go when the foot lands; speed: how fast
## it goes now.
func _send(leg: int, wanted: Vector2, ahead: Vector2, heading: float, later: float, speed: float, seconds: float, unload: float) -> void:
	var step := steps[leg]
	var other_a := steps[(leg + 1) % LEGS].to.origin
	var other_b := steps[(leg + 2) % LEGS].to.origin
	# The deck rides over the feet; the ground under the middle may be a crater.
	var deck := _stance + _config.at(_config.gait_height, later)
	for i in LEGS:
		var home := _home(i, ahead, heading)
		deck += Game.world.get_height(home.x, home.y) / LEGS
	var middle := Vector3(ahead.x, deck, ahead.y)
	var from := step.foot.origin
	footing.choose(Vector3(wanted.x, 0.0, wanted.y), middle, other_a, other_b)
	var target := _foothold(footing.spot, footing.normal, ahead)
	# Over a house the foot goes straight up, across and down again.
	var high := smoothstep(8.0, 12.0, footing.measure_climb(from, target.origin, _rig.ankle_height, FOOT_HANG))
	if high > 0.0 and footing.measure_climb(from, target.origin, _rig.ankle_height, FOOT_HANG, high) > _config.highest_step:
		# Too tall to step over in one go: take a shorter step on this side.
		var short := wanted.lerp(Vector2(from.x, from.z), 0.55)
		footing.choose(Vector3(short.x, 0.0, short.y), middle, other_a, other_b)
		target = _foothold(footing.spot, footing.normal, ahead)
		footing.measure_climb(from, target.origin, _rig.ankle_height, FOOT_HANG, high)
	var apex := clampf(footing.climb, _config.at(_config.gait_lift, speed), _config.highest_step)
	var distance := Vector2(target.origin.x - from.x, target.origin.z - from.z).length()
	# Short steps are quicker but never hurried; high ones take longer.
	seconds *= clampf(0.72 + distance / 70.0 + (apex - 7.0) * 0.02, 0.75, 1.3)
	seconds = maxf(seconds, apex * high * 0.2)
	var out := ((from + target.origin) * 0.5 - middle) * Vector3(1.0, 0.0, 1.0)
	step.begin(target, seconds, apex, unload, out.normalized() * (0.8 + apex * 0.13), high)
	_since_lift = 0.0


## How hard a foot comes down, 1 for the hardest step of a hunt.
func _strength_of(leg: int) -> float:
	return clampf(0.62 + velocity.length() * 0.03 + (steps[leg].apex - 7.0) * 0.02, 0.6, 1.0)


func _on_landed(leg: int) -> void:
	var step := steps[leg]
	var strength := _strength_of(leg)
	_height_velocity -= _config.impact_dip * strength
	var out := Vector2(step.foot.origin.x, step.foot.origin.z) - body
	_tilt_velocity += out.normalized() * 0.045 * strength
	foot_landed.emit(leg, strength)


# --- Body --------------------------------------------------------------------------
## Average the feet by load. Returns their ground position and stores the height.
func _support() -> Vector2:
	var total := 0.0
	var at := Vector2.ZERO
	var level := 0.0
	for step: HarrowStep in steps:
		var foot := step.foot
		total += step.weight
		at += Vector2(foot.origin.x, foot.origin.z) * step.weight
		level += (foot.origin.y - foot.basis.y.y * _rig.ankle_height) * step.weight
	if total > 0.05:
		ground = level / total
		return at / total
	return center


func _carry_body(dt: float) -> void:
	var speed := velocity.length()
	var over := _support()
	var shift := ((over - center) * _config.at(_config.gait_shift, speed)).limit_length(_config.shift_limit)
	var w := _config.yoke_stiffness
	var acceleration := (center + shift - body) * w * w + (velocity - _body_velocity) * 2.0 * _config.yoke_damping * w
	_body_velocity += acceleration * dt
	body += _body_velocity * dt
	_swing_velocity -= acceleration * _config.pendulum_drive / _config.pendulum_length * dt

	_obstacle_age += dt
	if _obstacle_age > 0.3:
		_obstacle_age = 0.0
		var ahead := body + velocity * 2.2
		_obstacle = maxf(footing.highest_near(Vector3(body.x, 0.0, body.y), 8.0), footing.highest_near(Vector3(ahead.x, 0.0, ahead.y), 10.0))
	var stand := ground + _stance + _config.at(_config.gait_height, speed) - crouch
	stand = clampf(_obstacle + BELL_DROP + _config.bell_clearance, stand, maxf(stand, ground + _stance + _config.extra_height))
	stand = minf(stand, _knee_ceiling())
	# The deck rides up over a planted leg and sinks as the next one takes over.
	var ride := 0.0
	for step: HarrowStep in steps:
		if step.state == HarrowStep.State.SWINGING:
			ride += sin(step.progress * PI) * 0.45
	var b := _config.bounce_stiffness
	_height_velocity += ((stand + ride - height) * b * b - _height_velocity * 2.0 * _config.bounce_damping * b) * dt
	height += _height_velocity * dt

	# Lean with the slope, into the acceleration, and towards a missing foot.
	var a := steps[0].to.origin
	var n := (steps[1].to.origin - a).cross(steps[2].to.origin - a)
	var lean := acceleration * 0.012
	if absf(n.y) > 1.0:
		lean += Vector2(n.x, n.z) / n.y * _config.slope_follow
	for i in LEGS:
		var foot := steps[i].foot.origin
		lean += (Vector2(foot.x, foot.z) - body).normalized() * (1.0 - steps[i].weight) * 0.032
	_tilt_velocity += ((lean.limit_length(_config.tilt_limit) - _tilt) * 7.8 - _tilt_velocity * 2.7) * dt
	_tilt += _tilt_velocity * dt
	_keep_reach()


## Mechanical stops: no leg on the ground may fold or stretch past its travel, so
## the deck gives way just far enough. Does nothing on ordinary ground.
func _keep_reach() -> void:
	for i in LEGS:
		var step := steps[i]
		if step.state == HarrowStep.State.SWINGING:
			_span[i] = _rig.reach.y
			continue
		var gap := _rig.hinge_of(i, _deck(), step.foot.origin) - step.foot.origin
		var span := gap.length()
		_span[i] = span
		var push := gap * (clampf(span, _rig.reach.x, _rig.reach.y) / span - 1.0)
		if push == Vector3.ZERO:
			continue
		body += Vector2(push.x, push.z)
		height += push.y
		var way := push.normalized()
		var into := minf(_body_velocity.x * way.x + _height_velocity * way.y + _body_velocity.y * way.z, 0.0)
		_body_velocity -= Vector2(way.x, way.z) * into
		_height_velocity -= way.y * into


func _deck() -> Transform3D:
	var up := Vector3(_tilt.x, 1.0, _tilt.y).normalized()
	return Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw), Vector3(body.x, height, body.y))


## Highest the yoke may stand so that no femur sinks below the lowest femur
## angle: the knees above the body are the machine's outline.
func _knee_ceiling() -> float:
	var top := INF
	for step: HarrowStep in steps:
		# A foot on its way down counts where it is going to stand.
		var at := step.to.origin if step.state == HarrowStep.State.SWINGING and step.progress > 0.35 else step.foot.origin
		var flat := Vector2(at.x, at.z).distance_to(body)
		top = minf(top, at.y + _rig.highest_yoke(flat, _config.lowest_femur))
	return top


func _swing_bell(dt: float) -> void:
	var stiffness := 9.81 / _config.pendulum_length
	# Rubber stops push back harder as the bell nears the end of its travel.
	var stop := 1.0 + 6.0 * smoothstep(_config.swing_limit * 0.6, _config.swing_limit, _swing.length())
	_swing_velocity += ((bell_lean - _swing) * stiffness * stop - _swing_velocity * 2.0 * _config.pendulum_damping * sqrt(stiffness * stop)) * dt
	_swing += _swing_velocity * dt


func _turn_ring(dt: float) -> void:
	var error := angle_difference(face_yaw, face_goal)
	# Brake in time: the fastest rate that can still stop at the goal.
	var limit := minf(_config.ring_rate, sqrt(2.0 * _config.ring_acceleration * absf(error)) * 0.8)
	face_rate = move_toward(face_rate, signf(error) * limit, _config.ring_acceleration * dt)
	face_yaw += face_rate * dt


# --- Output ------------------------------------------------------------------------
func _write() -> void:
	pose.yoke = _deck()
	for i in LEGS:
		var step := steps[i]
		pose.feet[i] = step.foot
		pose.blades[i] = step.blades
		if step.state != HarrowStep.State.PLANTED:
			pose.feet[i].origin = _rig.clear_of_hip(i, pose.yoke, step.foot.origin)
	pose.ring = face_yaw - yaw
	pose.swing = _swing
