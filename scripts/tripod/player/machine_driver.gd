class_name MachineDriver
extends MachineReins
## The player's hand on a machine: makes wishes for its legs, its bell and its lamps out of what
## stick and buttons say.
##
## The machine asks it in the place where others ask their brain. It knows nothing of screens and
## cameras, so tests steer it as a player would. An order is answered at once by everything that
## is light (steam, lamps, a servo, the crown), and then the great mass follows.

## A new order has been given.
signal answered(order: StringName)

## The stick pushed by a third, by two thirds and all the way: stalking, walking, hunting. m/s.
const PACES: Array[Vector2] = [Vector2(0.08, 0.0), Vector2(0.34, 4.0), Vector2(0.67, 8.0), Vector2(0.97, 13.0)]
const PACE_BACK := 5.0
const PACE_STRIDES := 17.0
## With the ray gathered it only creeps.
const PACE_ARMED := 4.0
## Fastest turn, rad/s, and how it builds up.
const TURN := 0.38
const TURN_GAIN := 0.55
## The outer leg of a turn has the longest way. It walks at most this fast (m/s), so many metres
## from the middle: the faster the machine, the wider its turns.
const OUTER := 16.5
const ARM := 27.0
## A hard turn costs this share of the speed.
const TURN_COSTS := 0.4
## Braking, m/s²: let go of the stick, or ordered to halt.
const COAST := 2.0
const HALT := 3.3
## It stands up to fire, so many metres: from there the ray passes over the nearest roofs.
const RISES := 3.8
## The bell looks at most this far away from where the machine goes, except to aim.
const ASIDE := 0.9

var machine: Harrow
var walk: HarrowSteered
var way := MachineWay.new()

## The stick: 1 all the way forward, and all the way to the right.
var forward := 0.0
var right := 0.0
## Told to stand. The stick has to be let go once before it counts again.
var halted := false
## 0 .. 1 of a long stride, as MachinePowers allows it.
var strides := 0.0
## It walks on without the stick, until this is pulled back.
var onwards := false
## Something else moves the body for a moment, e.g. a stomp: no walking.
var busy := false
## The world yaw it walks along. Never wrapped.
var heading := 0.0
var turning := 0.0
## Where the player looks, or INF. The bell and one lamp go after it.
var focus := Vector3.INF
## The bell turns all the way to the focus: the ray is being used.
var armed := false
## Metres to stand lower, on top of what the walk itself does, and where the bell leans.
var crouch := 0.0
var lean := Vector2.ZERO

var _clock := 0.0
var _risen := 0.0
var _still := 0.0
var _order := Vector2i.ZERO
var _dip := 0.0
var _puff := 0.0
var _let_go := true


func _init(of: Harrow) -> void:
	machine = of
	walk = of.walk
	walk.driven = true
	walk.brakes = COAST
	walk.ring_rate = 0.62
	walk.ring_gain = 0.8
	of.lamps.rate = 1.5
	of.lamps.gain = 4.2
	take(walk.face_yaw)


## Go on from here, looking along a yaw.
func take(yaw: float) -> void:
	heading = yaw
	turning = 0.0
	walk.heading = yaw
	walk.spin = 0.0
	walk.desired = Vector2.ZERO


## What the stick says, once per tick.
func steer(ahead: float, aside: float) -> void:
	forward = clampf(ahead, -1.0, 1.0)
	if onwards:
		onwards = forward > -0.2
		forward = 1.0 if onwards else forward
	right = signf(aside) * smoothstep(0.12, 1.0, absf(aside))
	if absf(forward) < 0.1 and right == 0.0:
		_let_go = true
	elif halted and _let_go:
		halted = false
	var order := Vector2i(int(signf(forward)) if absf(forward) > 0.1 else 0, int(signf(right)))
	if order != _order and not halted:
		_order = order
		if order != Vector2i.ZERO:
			answer(&"go")


## Stand, and stay where you stand.
func halt() -> void:
	halted = true
	_let_go = absf(forward) < 0.1 and right == 0.0
	_order = Vector2i.ZERO
	answer(&"halt")


## Everything light at once: steam from the joints, a servo, the dampers of the crown.
func answer(order: StringName) -> void:
	_dip = 1.0
	_puff = 1.0
	_still = 0.0
	Sfx.play_3d(&"machine_servo", machine.shown.yoke.origin, 2.0, 0.92 if order == &"halt" else 1.04)
	var leg := _clock_leg()
	var out := (machine.rig.hip[leg] - machine.rig.pivot) * Vector3(1.0, 0.0, 1.0)
	machine.fx.vent(machine.rig.hip[leg] + Vector3.DOWN, (out.normalized() + Vector3.DOWN * 0.4).normalized(), 1.2)
	answered.emit(order)


## Over the ground along the heading, below 0 backwards.
func get_speed() -> float:
	return walk.velocity.dot(HarrowLocomotion.direction(heading))


## m/s for a push of the stick.
static func pace_of(push: float) -> float:
	var much := absf(push)
	for i in range(1, PACES.size()):
		if much <= PACES[i].x:
			return maxf(remap(much, PACES[i - 1].x, PACES[i].x, PACES[i - 1].y, PACES[i].y), 0.0)
	return PACES[-1].y


func advance(dt: float) -> void:
	_clock += dt
	var stands := halted or busy
	_turn(0.0 if stands and not armed else right, dt)
	var speed := 0.0
	if not stands:
		speed = pace_of(forward) * (1.0 - TURN_COSTS * absf(right) * smoothstep(0.3, 0.8, absf(forward)))
		if forward < 0.0:
			speed = -minf(speed, PACE_BACK)
		elif strides > 0.0:
			speed = lerpf(speed, PACE_STRIDES, strides * smoothstep(0.3, 0.7, forward))
		if armed:
			speed = clampf(speed, -PACE_ARMED, PACE_ARMED)
	walk.brakes = HALT if halted else COAST
	walk.stretch = move_toward(walk.stretch, strides, 0.8 * dt)
	walk.desired = way.round_things(walk.body, HarrowLocomotion.direction(heading) * speed, walk.brakes, walk.footing, dt)
	walk.hold = busy or armed and speed == 0.0 and turning == 0.0 and walk.velocity.length_squared() < 0.6
	_still = _still + dt if walk.velocity.length_squared() < 0.3 and turning == 0.0 else 0.0
	_carry(dt)


func _turn(push: float, dt: float) -> void:
	var most := clampf((OUTER - walk.velocity.length()) / ARM, 0.06, TURN)
	# It turns no faster than its legs come round.
	most *= clampf(remap(-walk.get_lag() * signf(push), 0.35, 0.8, 1.0, 0.0), 0.0, 1.0)
	var gain := TURN_GAIN * (1.6 if push == 0.0 else 1.0)
	# A yaw grows to the left.
	turning = move_toward(turning, -push * most, gain * dt)
	heading += turning * dt
	walk.heading = heading
	walk.spin = turning


## Bell, lamps, height and temper.
func _carry(dt: float) -> void:
	var face := heading + turning * 1.1
	if focus != Vector3.INF:
		var off := angle_difference(heading, atan2(walk.body.x - focus.x, walk.body.y - focus.z))
		face = heading + (off if armed else clampf(off, -ASIDE, ASIDE))
	elif _still > 7.0:
		# Left alone it looks round by itself, and shifts a foot now and then.
		face += sin((_still - 7.0) * 0.23) * 0.8
		if fmod(_still, 23.0) < dt:
			walk.shuffle()
	walk.face_goal = walk.face_yaw + angle_difference(walk.face_yaw, face)
	_dip = move_toward(_dip, 0.0, 1.5 * dt)
	_puff = move_toward(_puff, 0.0, 2.2 * dt)
	var settled := 1.4 * smoothstep(1.2, 3.5, _still)
	# In long strides it stands high, or its legs could not pass under it.
	_risen = move_toward(_risen, 1.0 if armed else 0.0, dt * 0.8)
	walk.crouch = 1.3 * sin(_dip * PI) + settled * (1.0 - _risen) - 1.5 * walk.stretch - RISES * smoothstep(0.0, 1.0, _risen) + crouch
	# It leans into where it wants to go.
	var push := (walk.desired - walk.velocity) * 0.012
	walk.bell_lean = walk.bell_lean.move_toward((push + lean).limit_length(0.16), 0.5 * dt)
	var hot := clampf(walk.velocity.length() / 26.0 + (0.45 if armed else 0.0) + 0.35 * walk.stretch + 0.3 * _puff, 0.05, 1.0)
	machine.breath.agitation = move_toward(machine.breath.agitation, hot, (3.0 if hot > machine.breath.agitation else 0.3) * dt)
	walk.pose.caps = maxf(move_toward(walk.pose.caps, 0.0, 0.9 * dt), 0.75 * _puff)
	_point_lamps()


func _point_lamps() -> void:
	var lamps := machine.lamps
	lamps.sweep_range = 70.0 + 3.0 * walk.velocity.length()
	if focus == Vector3.INF:
		lamps.targets[0] = Vector3.INF
		lamps.targets[1] = Vector3.INF
		return
	var round := Vector3(cos(_clock * 0.8), 0.0, sin(_clock * 0.8))
	if armed:
		lamps.targets[0] = focus
		lamps.targets[1] = focus + round * 11.0
		return
	# Side by side they light a whole street.
	var aside := (focus - machine.global_position).cross(Vector3.UP).normalized() * 13.0
	lamps.targets[0] = focus - aside + round * 4.0
	lamps.targets[1] = focus + aside - round * 5.0


## A different leg each time.
func _clock_leg() -> int:
	return int(_clock * 7.3) % HarrowRig.LEGS
