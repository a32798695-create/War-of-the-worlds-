class_name HarrowRise
extends RefCounted
## The choreography of the emergence: how the machine stands a number of seconds
## into its 120 second rise.
##
## Everything here is a pure function of time, so the rise can begin anywhere, run
## fast or be skipped. In order: the body stirs in its shaft; one after another
## three feet burst out of the ground far from the centre, rear up and bite; they
## haul the body out, knees first, in slow strokes; the bell comes free and swings;
## the feet step in; slits, ring and lamps wake; the machine stands at its full
## height, exactly as the walking simulation takes it over.

const SECONDS := 120.0
const LEGS := 3
## Distance of the first bite from the centre, and of the feet at the end.
const REACH := 46.0
const STAND_RADIUS := 31.0
## When the tips of each foot break the surface, and seconds until it slams down.
const BURST: PackedFloat32Array = [31.0, 39.5, 48.0]
const GRIP := 5.4
## When each foot leaves its bite to step in, and how long it is in the air.
const STEP: PackedFloat32Array = [88.0, 95.5, 103.0]
const STEP_SECONDS := 5.4
## The bell leaves the ground about now.
const BELL_FREE := 87.0
const SLITS_FROM := 90.0
const SLIT_EVERY := 1.7
const LAMPS_AT: PackedFloat32Array = [95.0, 100.5]
const RING_TURN := -0.95
## Length of a foot folded to a spear, below the ankle.
const SPEAR := 6.0

## Yoke height over the site; the last value is replaced by the machine's own.
const _TIMES: PackedFloat32Array = [0.0, 14.0, 30.0, 37.0, 45.0, 54.0, 64.0, 74.0, 84.0, 90.0, 97.0, 107.0, 114.5, 120.0]
const _HEIGHTS: PackedFloat32Array = [-27.6, -26.0, -24.0, -22.6, -20.0, -16.0, -6.6, 6.0, 18.2, 23.0, 26.4, 29.8, 31.0, 31.0]

var _rig: HarrowRig
var _site := Vector3.ZERO
var _yaw := 0.0
var _seed := 0.0
## Ankle transforms of the first bite and of the final stance.
var bites: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
var stands: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
var _out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _heights := PackedFloat32Array()
var _slopes := PackedFloat32Array()
var _stance := 0.0
var _footing: HarrowFooting


## stance is how high the yoke of this machine stands over its feet.
func _init(rig: HarrowRig, site: Vector3, yaw: float, stance: float, seed_value: int) -> void:
	_rig = rig
	_site = site
	_yaw = yaw
	_stance = stance
	_seed = seed_value * 0.77
	_heights = _HEIGHTS.duplicate()
	_footing = HarrowFooting.new(HarrowConfig.new(), _rig, int(_seed))
	_footing.refresh(_site)
	for i in LEGS:
		bites[i] = _foothold(_direction(i), REACH)
		_out[i] = ((bites[i].origin - _site) * Vector3(1.0, 0.0, 1.0)).normalized()
	find_stands()


## Ground under the final stance. To be called again once the crater has its final
## rim, long before the first foot steps in.
func find_stands() -> void:
	var level := 0.0
	for i in LEGS:
		stands[i] = _foothold(_direction(i), STAND_RADIUS)
		level += (stands[i].origin.y - stands[i].basis.y.y * _rig.ankle_height - _site.y) / LEGS
	var top := level + _stance
	_heights[-1] = top
	_heights[-2] = top + 0.15
	_heights[-3] = top - 1.6
	_slopes = _monotone(_TIMES, _heights)


## The ground has given way by so much under the first hold or the last stand of a leg.
func sink(leg: int, at_stand: bool, depth: float) -> void:
	var holds := stands if at_stand else bites
	holds[leg].origin.y -= depth


func _direction(leg: int) -> Vector3:
	var a := _rig.leg_yaw[leg] + _yaw
	return Vector3(cos(a), 0.0, -sin(a))


## Solid ground, free of buildings, near a point on a leg's line.
func _foothold(out: Vector3, radius: float) -> Transform3D:
	var spot := _footing.clear_spot(_site + out * radius)
	var up := Vector3.UP.lerp(Game.world.get_normal(spot.x, spot.z), 0.75).normalized()
	var x := (out - up * out.dot(up)).normalized()
	return Transform3D(Basis(x, up, x.cross(up)), spot + up * _rig.ankle_height)


## Fill `pose` for t seconds into the rise.
func pose_at(t: float, pose: HarrowPose) -> void:
	t = clampf(t, 0.0, SECONDS)
	var load := Vector3.ZERO
	var total := 0.0
	var dip := 0.0
	var sway := Vector2.ZERO
	for i in LEGS:
		var bite := BURST[i] + GRIP
		var share := smoothstep(bite, bite + 1.6, t) * (1.0 - smoothstep(STEP[i] - 0.8, STEP[i], t) * (1.0 - smoothstep(STEP[i] + STEP_SECONDS, STEP[i] + STEP_SECONDS + 1.0, t)))
		load += _out[i] * share
		total += share
		dip += _ring_out(t - bite, 0.55, 5.2, 1.9) + _ring_out(t - STEP[i] - STEP_SECONDS, 0.7, 4.4, 1.5)
		var flat := Vector2(_out[i].x, _out[i].z)
		sway += flat * _ring_out(t - STEP[i] - STEP_SECONDS, 0.035, 0.944, 0.2)
	load /= maxf(total, 1.0)
	var hauled := smoothstep(54.0, 90.0, t)
	var shift := load * lerpf(1.0, 3.2, hauled) * (1.0 - smoothstep(108.0, 119.0, t))
	var h := _curve(t) + _strokes(t) - dip
	# The body works itself loose: heavy trembling while it breaks the ground.
	var shake := tremble(t) * 0.05
	var jolt := Vector3(sin(t * 23.0 + _seed), sin(t * 31.0) * 1.4, sin(t * 27.0 + 2.0)) * shake
	var lean := -load * lerpf(0.035, 0.055, hauled) * (1.0 - smoothstep(108.0, 119.0, t))
	lean += Vector3(sin(t * 0.61 + _seed), 0.0, cos(t * 0.47)) * 0.018 * smoothstep(2.0, 20.0, t) * (1.0 - smoothstep(98.0, 116.0, t))
	var up := (Vector3.UP + lean).normalized()
	pose.yoke = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _yaw), _site + shift + jolt + Vector3.UP * h)
	for i in LEGS:
		_foot_at(i, t, pose)

	# The bell is wedged in the shaft until it comes free; then it swings and settles.
	var free := t - BELL_FREE
	sway += Vector2(-_out[1].z, _out[1].x) * _ring_out(free, 0.13, 0.944, 0.17) * smoothstep(0.0, 4.0, free)
	pose.swing = sway * (1.0 - smoothstep(112.0, 119.5, t))
	pose.ring = RING_TURN * _ease((t - 105.0) / 13.0)
	pose.shutters = 0.0
	pose.mount = 0.0
	pose.aim = Vector3.DOWN
	var spin := maxf(t - SLITS_FROM, 0.0)
	pose.rotor = 0.05 * spin * spin
	pose.caps = 0.32 * smoothstep(40.0, 50.0, t) + 0.68 * smoothstep(115.0, 119.0, t)
	for k in 2:
		var wake := _ease((t - LAMPS_AT[k] + 1.0) / 8.0)
		var yaw := _yaw + HarrowLamps.SIDE[k] * lerpf(1.0, 0.4, wake)
		var pitch := lerpf(-1.45, HarrowLamps.REST_PITCH, wake)
		pose.lamp_rail[k] = 0.0
		pose.lamp_aim[k] = Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


## One foot: creeping up under the surface, the burst, the rearing claw, the bite,
## and much later the step to its final place.
func _foot_at(i: int, t: float, pose: HarrowPose) -> void:
	var bite := bites[i]
	var burst := BURST[i]
	if t >= burst + GRIP:
		var p := (t - STEP[i]) / STEP_SECONDS
		if p <= 0.0:
			pose.feet[i] = bite
			pose.blades[i] = 1.0 + _flex(t - burst - GRIP)
		elif p >= 1.0:
			pose.feet[i] = stands[i]
			pose.blades[i] = 1.0 + _flex(t - STEP[i] - STEP_SECONDS)
		else:
			pose.feet[i] = HarrowStep.swing(bite, stands[i], p, 7.5, Vector3.ZERO)
			pose.blades[i] = HarrowStep.blade_spread(p)
		return
	var out := _out[i]
	var low := bite.origin.y - _rig.ankle_height
	var ankle: Vector3
	var turn := PI
	var spread := 0.0
	if t < burst:
		var u := smoothstep(0.0, 1.0, t / burst)
		ankle = bite.origin + out * lerpf(2.6, 0.6, u)
		ankle.y = low + lerpf(-9.5, -SPEAR - 0.6, u)
	else:
		# Up like a spear, then the wrist turns over and the claw comes down.
		var rise := clampf((t - burst) / 2.9, 0.0, 1.0)
		var fall := clampf((t - burst - 2.3) / (GRIP - 2.3), 0.0, 1.0)
		ankle = bite.origin + out * 0.6 * (1.0 - smoothstep(0.0, 1.0, (t - burst) / GRIP))
		var top := low + 6.4
		ankle.y = lerpf(low - SPEAR - 0.6, top, 1.0 - pow(1.0 - rise, 2.3))
		ankle.y += 1.5 * sin(fall * PI * 0.9) - (top - bite.origin.y + 1.5 * sin(PI * 0.9)) * fall * fall * fall
		turn = PI * (1.0 - _ease(fall * 1.12))
		spread = smoothstep(0.35, 0.86, fall)
	pose.feet[i] = Transform3D(Basis(bite.basis.z, turn) * bite.basis, ankle)
	pose.blades[i] = spread


# --- Curves for effects, light and sound ----------------------------------------------
## 0..1 how hard the ground and the machine shake.
func tremble(t: float) -> float:
	var v := smoothstep(0.0, 6.0, t) * 0.55 + 0.45 * smoothstep(12.0, 18.0, t)
	return v * (1.0 - 0.75 * smoothstep(70.0, 92.0, t)) * (1.0 - smoothstep(104.0, 118.0, t))


## Yoke height over the site without the small motions.
func height_at(t: float) -> float:
	return _curve(clampf(t, 0.0, SECONDS))


## Brightness 0..1 of a furnace slit: a stutter, then it catches.
static func slit(i: int, t: float) -> float:
	# Opposite faces light in turn.
	var order := (i * 5) % 8
	var x := t - SLITS_FROM - order * SLIT_EVERY
	if x <= 0.0:
		return 0.0
	var stutter := 0.5 + 0.5 * sin(x * 31.0) * exp(-x * 2.2)
	return smoothstep(0.0, 1.5, x) * lerpf(stutter, 1.0, smoothstep(0.4, 1.4, x)) * (1.0 + 0.8 * exp(-pow((x - 1.3) * 1.8, 2.0)))


static func lamp(i: int, t: float) -> float:
	var x := t - LAMPS_AT[i]
	if x <= 0.0:
		return 0.0
	return smoothstep(0.0, 1.6, x) * (0.75 + 0.25 * smoothstep(1.6, 4.0, x) + 0.2 * sin(x * 40.0) * exp(-x * 3.0))


## Fresh earth on the hull, 0..1. It pours off once the body is out.
static func soil(t: float) -> float:
	return lerpf(1.0, 0.22, smoothstep(50.0, 116.0, t))


static func _ring_out(t: float, size: float, rate: float, decay: float) -> float:
	return size * sin(rate * t) * exp(-decay * t) if t > 0.0 else 0.0


static func _flex(t: float) -> float:
	var f := clampf(1.0 - t / 0.45, 0.0, 1.0)
	return 0.16 * f * sin(f * PI)


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## The legs pull in strokes, never stopping between them.
static func _strokes(t: float) -> float:
	return -0.62 * sin((t - 55.0) * TAU / 5.8) * smoothstep(54.0, 60.0, t) * (1.0 - smoothstep(80.0, 86.0, t))


func _curve(t: float) -> float:
	var k := 0
	while k < _TIMES.size() - 2 and t > _TIMES[k + 1]:
		k += 1
	var w := _TIMES[k + 1] - _TIMES[k]
	var x := clampf((t - _TIMES[k]) / w, 0.0, 1.0)
	var x2 := x * x
	var x3 := x2 * x
	return _heights[k] * (2.0 * x3 - 3.0 * x2 + 1.0) + _slopes[k] * w * (x3 - 2.0 * x2 + x) + _heights[k + 1] * (3.0 * x2 - 2.0 * x3) + _slopes[k + 1] * w * (x3 - x2)


## Slopes of a smooth curve that never turns back between its points.
static func _monotone(x: PackedFloat32Array, y: PackedFloat32Array) -> PackedFloat32Array:
	var n := x.size()
	var m := PackedFloat32Array()
	m.resize(n)
	for i in range(1, n - 1):
		var a := (y[i] - y[i - 1]) / (x[i] - x[i - 1])
		var b := (y[i + 1] - y[i]) / (x[i + 1] - x[i])
		m[i] = 2.0 * a * b / (a + b) if a * b > 0.0 else 0.0
	m[0] = (y[1] - y[0]) / (x[1] - x[0])
	m[n - 1] = 0.0
	return m
