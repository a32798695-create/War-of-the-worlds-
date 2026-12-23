class_name MachineStreams
extends RefCounted
## Smoke, dust, sparks and falling earth that never stop for long while a machine
## comes out of the ground. Everything is a matter of the second of the rise, so the
## air looks the same however one gets to a moment.

enum Stream { WISP, JET, COLUMN, EMBER, SPILL, VEIL, PLUME }

## Seconds the dust hangs in the air: what is made up for after a skip.
const HISTORY := 18.0

var ground: MachineGround
var machine: Harrow
var pose: HarrowPose
var fx: MachineFx

var _tone: Color
var _rng := RandomNumberGenerator.new()
## The moment the streams have run up to, and what each of them owes. Below nothing
## at first, so that they do not all begin at once.
var _poured := 0.0
var _owed := PackedFloat32Array([-0.6, -0.2, -0.9, -0.4, -0.7, -0.3, -0.1])


## tone is the colour of the soil at the site.
func _init(emergence: MachineEmergence, tone: Color, seed_value: int) -> void:
	ground = emergence.ground
	machine = emergence.machine
	pose = emergence.pose
	fx = emergence.fx
	_tone = tone
	_rng.seed = seed_value


func begin(t: float) -> void:
	_poured = t


## Puffs and pieces a second at a moment of the rise, with every effect switched on.
static func rate(kind: Stream, t: float) -> float:
	match kind:
		Stream.WISP:
			return 0.5 * smoothstep(-178.0, -150.0, t) * (1.0 - smoothstep(-9.0, -5.0, t))
		Stream.JET:
			return 3.0 * smoothstep(0.0, 4.0, t) * (1.0 - smoothstep(20.0, 34.0, t))
		Stream.COLUMN:
			return (2.6 * smoothstep(12.0, 22.0, t) - 1.4 * smoothstep(46.0, 80.0, t)) * (1.0 - smoothstep(90.0, 114.0, t))
		Stream.PLUME:
			return (2.3 * smoothstep(2.0, 13.0, t) - 1.0 * smoothstep(50.0, 78.0, t)) * (1.0 - smoothstep(84.0, 108.0, t))
		Stream.EMBER:
			return 9.0 * smoothstep(1.0, 9.0, t) * (1.0 - smoothstep(40.0, 70.0, t))
		Stream.SPILL:
			return 22.0 * smoothstep(52.0, 60.0, t) * (1.0 - smoothstep(84.0, 112.0, t))
		Stream.VEIL:
			return 1.8 * smoothstep(50.0, 58.0, t) * (1.0 - smoothstep(88.0, 108.0, t))
	return 0.0


## Give out what has come due since the last picture. The rates are added up over the
## time: to ask only the rate of the moment when the next puff is due would let a
## stream that begins gently sleep through the whole rise.
func pour(t: float) -> void:
	var from := maxf(_poured, t - HISTORY)
	_poured = t
	while from < t:
		var step := minf(t - from, 0.25)
		for k in _owed.size():
			var kind := k as Stream
			# The pillar tells the whole town where to look: it may never get thin.
			var share := maxf(fx.share(), 0.6) if kind == Stream.PLUME else fx.share()
			_owed[kind] += rate(kind, from) * share * step
			while _owed[kind] > 0.0:
				_owed[kind] -= _rng.randf_range(0.5, 1.5)
				var when := from + _rng.randf() * step
				_emit(kind, t - when, when)
		from += step


func _emit(kind: Stream, age: float, when: float) -> void:
	var site := ground.site
	match kind:
		Stream.WISP:
			fx.puff(fx.burnt, _spot(2.0, 24.0), Vector3.UP * 1.2, site.y - 1.0, 0.7, age, 0.45)
		Stream.JET:
			fx.puff(fx.pit_dust, _spot(2.0, 23.0), Vector3.UP * _rng.randf_range(3.0, 9.0), site.y - 1.0, _rng.randf_range(0.5, 0.9), age, 0.8)
		Stream.COLUMN:
			var at := site + _around() * 12.0 * sqrt(_rng.randf()) + Vector3.DOWN * 3.0
			fx.puff(fx.pit_dust, at, _around() * 1.5 + Vector3.UP * _rng.randf_range(6.0, 13.0), site.y - 20.0, _rng.randf_range(1.2, 1.9), age, 0.9, -0.8 * MachineGround.light_below(when) * _rng.randf_range(0.6, 1.0))
		Stream.PLUME:
			# The pillar one sees over the roofs: few, large, slow, taller by the second.
			# Some stay low, some shoot up, so that it stands on the ground.
			var grown := smoothstep(1.0, 20.0, when)
			var force := _rng.randf()
			var at := site + _around() * 9.0 * sqrt(_rng.randf()) + Vector3.UP * 2.0
			fx.puff(fx.pit_dust, at, _around() + Vector3.UP * (5.0 + (7.0 + 16.0 * grown) * force), site.y - 1.0, (0.7 + 0.5 * grown) * (0.8 + 0.5 * force), age, 1.0, -0.9 * MachineGround.light_below(when) * _rng.randf_range(0.6, 1.0))
		Stream.EMBER:
			if age < 0.5:
				fx.spark(_spot(1.0, 22.0), Vector3(_rng.randfn(), _rng.randf_range(4.0, 12.0), _rng.randfn()), 0.05, Color(1.0, 0.42, 0.10) * _rng.randf_range(0.6, 1.6), _rng.randf_range(1.2, 3.0), 2.0, 0.8)
		Stream.SPILL:
			# From the deck, the hips and the knees, whatever is out of the ground.
			var leg := _rng.randi() % HarrowRise.LEGS
			var u := _rng.randf()
			var from: Vector3 = machine.rig.hip[leg].lerp(machine.rig.knee[leg], u) if _rng.randf() < 0.6 else pose.yoke.origin + _around() * _rng.randf_range(4.0, 9.0)
			if from.y < site.y:
				return
			var out := Vector2(from.x - site.x, from.z - site.z).length()
			fx.chunk(from, Vector3(_rng.randfn(), -1.0, _rng.randfn()), 0.08 + 0.45 * pow(_rng.randf(), 3.0), _tone, site.y if out > MachineGround.RADIUS else site.y - 30.0, 5.0, 0.2, age)
		Stream.VEIL:
			var from := pose.yoke.origin + _around() * _rng.randf_range(3.0, 11.0)
			fx.puff(fx.pit_dust, from, Vector3.DOWN * _rng.randf_range(3.0, 7.0), site.y - 8.0, _rng.randf_range(0.5, 0.9), age, 0.55)


func _around() -> Vector3:
	var a := _rng.randf() * TAU
	return Vector3(cos(a), 0.0, sin(a))


func _spot(near: float, far: float) -> Vector3:
	return ground.spot(_around() * lerpf(near, far, sqrt(_rng.randf())))
