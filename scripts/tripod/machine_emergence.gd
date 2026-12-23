class_name MachineEmergence
extends Node3D
## One emergence from the first lightning strike to the standing machine: ground,
## body, dust, light and sound, all read off the timeline of its event.
##
## Nothing here remembers how it got to a moment. The ground and the pose are pure
## functions of the seconds; single beats (a slab falls, a foot bursts out) happen
## when the clock passes them, and smoke that should already hang in the air when an
## event is entered in the middle is spawned with an age.

## lived is true when the last seconds were really played, not skipped.
signal stood_up(machine: Harrow, lived: bool)

## Seconds of smoke to make up for when a moment is entered directly.
const PREWARM := 13.0
## Dust hangs in the air longer than that.
const HISTORY := 18.0
const WAIT := EmergenceProfile.WAIT_SECONDS
const FAR := 1500.0
## Seconds the light in the crater takes to die once the machine stands free.
const AFTERGLOW := 24.0

enum Beat { TREMOR, KNOCK, FALL, BURST, SLAM, HAUL, FREE, LIFT, LAND, SLIT, LAMP }
enum Stream { WISP, JET, COLUMN, EMBER, SPILL, VEIL, PLUME }

@export var beats: MachineBeats

## Set before the node enters the tree.
var event: EmergenceEvent
var fx: MachineFx
var machine: Harrow

var rise: HarrowRise
var pose := HarrowPose.new()

@onready var ground := $Ground as MachineGround
@onready var _light := $Light as OmniLight3D

## Seconds since the machine has stood up.
var _cooled := 0.0

var _rng := RandomNumberGenerator.new()
## Beats as (seconds, kind, which), in order.
var _plan: Array[Vector3] = []
var _next := 0
## The streams of smoke, dust and earth: the moment they have run up to, and what
## each of them owes. Below nothing, so that they do not all begin at once.
var _poured := 0.0
var _owed := PackedFloat32Array([-0.6, -0.2, -0.9, -0.4, -0.7, -0.3, -0.1])
var _seconds := -INF
var _tone := Color(0.17, 0.12, 0.08)
var _rumble: AudioStreamPlayer3D
var _rumble_volume := 0.0
var _final_ground := false
var _done := false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.seed = event.profile.random_seed
	global_position = Vector3(event.site.position.x, Game.world.get_height(event.site.position.x, event.site.position.z), event.site.position.z)
	ground.setup(event.site.position, event.site.yaw)
	_tone = MachineFx.tone_of(Game.world.get_surface(ground.site.x, ground.site.z))
	_make_plan()
	Events.emergence_strike.connect(_on_strike)


func _make_plan() -> void:
	var t := -172.0
	var k := 0
	while t < -14.0:
		_plan.append(Vector3(t, Beat.TREMOR, k))
		_plan.append(Vector3(t + _rng.randf_range(4.0, 7.0), Beat.KNOCK, k))
		t += lerpf(19.0, 8.0, (t + 172.0) / 158.0) * _rng.randf_range(0.85, 1.15)
		k += 1
	for i in range(0, beats.falls.size(), MachineBeats.STRIDE):
		_plan.append(Vector3(beats.falls[i], Beat.FALL, i))
	for leg in HarrowRise.LEGS:
		_plan.append(Vector3(HarrowRise.BURST[leg], Beat.BURST, leg))
		_plan.append(Vector3(HarrowRise.BURST[leg] + HarrowRise.GRIP, Beat.SLAM, leg))
		_plan.append(Vector3(HarrowRise.STEP[leg], Beat.LIFT, leg))
		_plan.append(Vector3(HarrowRise.STEP[leg] + HarrowRise.STEP_SECONDS, Beat.LAND, leg))
	for i in 5:
		_plan.append(Vector3(54.4 + i * 5.8, Beat.HAUL, i))
	_plan.append(Vector3(HarrowRise.BELL_FREE, Beat.FREE, 0))
	for i in 8:
		_plan.append(Vector3(HarrowRise.SLITS_FROM + i * HarrowRise.SLIT_EVERY, Beat.SLIT, i))
	for i in 2:
		_plan.append(Vector3(HarrowRise.LAMPS_AT[i], Beat.LAMP, i))
	_plan.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)


## Seconds into the rise at this rendered frame, negative while it waits.
func get_seconds() -> float:
	var lag := (Engine.get_physics_interpolation_fraction() - 1.0) * get_physics_process_delta_time()
	match event.phase:
		EmergenceEvent.Phase.WAIT:
			return minf(event.phase_time + lag, WAIT) - WAIT
		EmergenceEvent.Phase.EMERGENCE:
			return clampf(event.phase_time + lag, 0.0, HarrowRise.SECONDS)
		EmergenceEvent.Phase.COMPLETE:
			return HarrowRise.SECONDS
	return -INF


## The moment the last frame has shown.
func get_shown_seconds() -> float:
	return _seconds


func _physics_process(_delta: float) -> void:
	# Spread the reading of the terrain over a quarter of a second.
	if ground.read_land(4):
		set_physics_process(false)


func _process(delta: float) -> void:
	if _done:
		_cool_down(delta)
		return
	match event.phase:
		EmergenceEvent.Phase.LIGHTNING:
			if event.strikes_done > 0:
				ground.show_strikes(event.strikes_done, maxf(event.phase_time - event.get_strike_time(event.strikes_done), 0.0))
		EmergenceEvent.Phase.WAIT, EmergenceEvent.Phase.EMERGENCE:
			show_moment(get_seconds(), delta)


## The event has ended: stand up whatever the last frame showed.
func finish() -> void:
	if _done:
		return
	var lived := _seconds > HarrowRise.SECONDS - 1.0
	show_moment(HarrowRise.SECONDS, 0.0)
	_done = true
	set_process(lived)
	_light.visible = lived
	if _rumble:
		_rumble.queue_free()
		_rumble = null
	for i in 8:
		machine.breath.slits[i] = 1.0
	machine.breath.smoke = 1.0
	machine.lamps.reset(event.site.yaw)
	machine.lamps.light_now()
	machine.start_from(pose)
	stood_up.emit(machine, lived)


## Show the ground and the machine as they are at a moment.
func show_moment(t: float, delta: float) -> void:
	var entered := _seconds == -INF
	var from := _seconds
	_seconds = t
	var quake := _quake(t)
	ground.show_time(t, quake, rise.height_at(t) if rise else -30.0)
	if rise == null:
		# The machine waits below from the first moment on: no hitch when it moves.
		rise = HarrowRise.new(machine.rig, ground.site, event.site.yaw, machine.walk.get_stance(), machine.seed_value)
	if not _final_ground and ground.is_shaped():
		_final_ground = true
		rise.find_stands()
	if entered:
		from = maxf(t - PREWARM, -WAIT)
		_poured = maxf(t - HISTORY, -WAIT)
		while _next < _plan.size() and _plan[_next].x < from:
			_next += 1
	_show_machine(t, delta, entered)
	_show_light(t)
	_let_rumble(t)
	_threaten(t, delta)
	while _next < _plan.size() and _plan[_next].x <= t:
		_beat(_plan[_next].y as int as Beat, int(_plan[_next].z), t - _plan[_next].x, _plan[_next].x)
		_next += 1
	if global_position.distance_to(Game.get_focus_position()) < FAR:
		_pour(t)


func _show_machine(t: float, delta: float, entered: bool) -> void:
	machine.visible = t > 9.0
	if not machine.visible:
		return
	rise.pose_at(t, pose)
	for i in 8:
		machine.breath.slits[i] = HarrowRise.slit(i, t)
	for i in 2:
		machine.lamps.power[i] = HarrowRise.lamp(i, t)
	machine.breath.smoke = smoothstep(43.0, 62.0, t)
	machine.breath.agitation = 0.7 * smoothstep(43.0, 60.0, t) * (1.0 - smoothstep(100.0, 119.0, t))
	machine.model.set_soil(HarrowRise.soil(t))
	machine.global_position = ground.site
	machine.model.update_lod(Game.get_focus_position())
	machine.show_pose(pose)
	if entered and t > 45.0:
		for k in 20:
			machine.breath.advance(0.25, machine.rig, fx, ground.site.y, machine.tier, 5.0 - k * 0.25)
	machine.show_effects(delta)


func _show_light(t: float) -> void:
	_light.position.y = clampf(rise.height_at(t) - 12.0, -19.0, -4.0)
	_shine(MachineGround.light_below(t))


## The crater goes dark only after the machine has left it.
func _cool_down(delta: float) -> void:
	_cooled += delta
	var left := maxf(1.0 - _cooled / AFTERGLOW, 0.0)
	_shine(MachineGround.light_below(HarrowRise.SECONDS + _cooled) * left * left)
	set_process(left > 0.0)


func _shine(power: float) -> void:
	_light.visible = power > 0.01
	_light.light_energy = power * 9.0
	if _light.visible:
		# The air over the opening is full of it.
		fx.show_glow(ground.site + Vector3.UP * 2.0, 27.0, Color(0.20, 0.36, 0.62) * (0.42 * power), 0.0)


## The long rumble that carries the whole rise, louder the more the ground works.
func _let_rumble(t: float) -> void:
	var loud := smoothstep(-172.0, -60.0, t) * 0.22 * (1.0 - smoothstep(-13.0, -5.0, t))
	if t >= 0.0:
		loud = smoothstep(0.0, 9.0, t) * lerpf(0.55, 1.0, clampf(rise.tremble(t), 0.0, 1.0)) * (1.0 - smoothstep(104.0, 119.0, t))
	if loud < 0.01:
		if _rumble:
			_rumble.queue_free()
			_rumble = null
		return
	if _rumble == null:
		_rumble = Sfx.attach(&"ground_rumble", self)
		if _rumble == null:
			return
		_rumble_volume = _rumble.volume_db
	_rumble.volume_db = _rumble_volume + linear_to_db(loud)


## Nobody walks through the opening ground unharmed: whoever stays in the pit is
## taken, but has time to run from the first heave on.
func _threaten(t: float, delta: float) -> void:
	var player := Game.player
	if player == null or t < 12.0 or t > 112.0 or not player.has_method(&"expose"):
		return
	var off := player.global_position - ground.site
	if Vector2(off.x, off.z).length() < MachineGround.RADIUS - 3.0 and off.y < 6.0:
		player.call(&"expose", 0.42 * delta, machine)


## Shaking of the ground in metres.
func _quake(t: float) -> float:
	var sum := 0.0
	for k in range(maxi(_next - 6, 0), _next):
		var beat := _plan[k]
		var age := t - beat.x
		match beat.y as int as Beat:
			Beat.TREMOR:
				sum += _tremor_strength(beat.x) * exp(-age * 1.2)
			Beat.BURST, Beat.SLAM:
				sum += 1.2 * exp(-age * 2.0)
			Beat.FALL:
				sum += 0.25 * exp(-age * 3.0)
	return 0.045 * (sum + (rise.tremble(t) if rise else 0.0))


static func _tremor_strength(t: float) -> float:
	return lerpf(0.35, 1.0, clampf(1.0 + t / WAIT, 0.0, 1.0))


# --- Lightning ---------------------------------------------------------------------------
func _on_strike(struck: EmergenceEvent, index: int, total: int, at: Vector3) -> void:
	if struck != event:
		return
	ground.read_land()
	var world := Game.world
	var grown := float(index) / total
	# The scorch grows in small stamps: a wide one costs the terrain many pixels.
	var a := _rng.randf() * TAU
	var r := 22.0 * grown * sqrt(_rng.randf())
	for spot: Vector3 in [at, at + Vector3(cos(a), 0.0, sin(a)) * r]:
		world.apply_impact(Vector3(spot.x, world.get_height(spot.x, spot.z), spot.z), 5.0 + 4.0 * grown, 0.8, &"strike")
	var share := fx.share()
	var base := Vector3(at.x, ground.site.y, at.z)
	for k in int(ceilf(26.0 * share)):
		var out := _around()
		fx.chunk(base + out * _rng.randf_range(0.2, 3.0), out * _rng.randf_range(2.0, 10.0) + Vector3.UP * _rng.randf_range(6.0, 17.0), 0.08 + 0.5 * pow(_rng.randf(), 3.0), _tone * 0.6, base.y, _rng.randf_range(4.0, 8.0))
	for k in int(ceilf(8.0 * share)):
		var out := _around()
		fx.puff(fx.burnt, base + out * _rng.randf_range(0.5, 4.0) + Vector3.UP * 0.6, out * 5.0 + Vector3.UP * _rng.randf_range(2.0, 7.0), base.y, 0.8 + 0.5 * grown, 0.0, 1.0, 0.5 * _rng.randf())
	for k in int(26.0 * share):
		var out := _around()
		fx.spark(base + Vector3.UP * 0.3, out * _rng.randf_range(3.0, 14.0) + Vector3.UP * _rng.randf_range(3.0, 15.0), 0.045, Color(1.0, 0.42, 0.12) * _rng.randf_range(0.4, 1.3), _rng.randf_range(0.4, 1.5), MachineFx.GRAVITY, 0.6, 0.03)
	_sound(&"ground_crack", base, lerpf(-6.0, 0.0, grown), 0.0)


# --- Beats --------------------------------------------------------------------------------
func _beat(kind: Beat, which: int, age: float, when: float) -> void:
	if age > PREWARM:
		return
	var site := ground.site
	match kind:
		Beat.TREMOR:
			var strength := _tremor_strength(when)
			_hop(int(14.0 * strength), age)
			if age < 0.5:
				Events.camera_shake.emit(site, 0.30 * strength, 170.0, 1.6)
			_sound(&"ground_rumble_hit", site, lerpf(-9.0, 0.0, strength), age)
		Beat.KNOCK:
			_sound(&"machine_knock", site + Vector3.DOWN * 12.0, lerpf(-10.0, 0.0, _tremor_strength(when)), age)
		Beat.FALL:
			_fall(which, age)
		Beat.BURST:
			_burst(which, age)
		Beat.SLAM, Beat.LAND:
			if age < 0.5:
				machine.land(rise.bites[which] if kind == Beat.SLAM else rise.stands[which], 1.3 if kind == Beat.SLAM else 0.95)
		Beat.HAUL:
			_shed(18, age)
			_sound(&"machine_groan", pose.yoke.origin, 2.0, age, 0.85 + 0.05 * which)
			_sound(&"machine_servo", pose.yoke.origin, 0.0, age, 0.75)
		Beat.FREE:
			_shed(40, age)
			_sound(&"machine_groan", pose.yoke.origin, 4.0, age, 0.7)
			_sound(&"debris_fall", site, 0.0, age)
		Beat.LIFT:
			_sound(&"machine_servo", rise.bites[which].origin, 0.0, age, 0.8)
		Beat.SLIT:
			_sound(&"machine_slit", pose.yoke.origin + Vector3.DOWN * 14.0, 0.0, age, 0.9 + 0.03 * which)
		Beat.LAMP:
			_sound(&"machine_lamp", pose.yoke.origin + Vector3.DOWN * 8.0, 0.0, age)


## Clods jump on the shaking ground.
func _hop(count: int, age: float) -> void:
	for k in int(ceilf(count * fx.share())):
		var at := _spot(3.0, 26.0)
		fx.chunk(at + Vector3.UP * 0.1, Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.5 + Vector3.UP * _rng.randf_range(1.2, 3.0), _rng.randf_range(0.06, 0.20), _tone * 0.5, at.y, _rng.randf_range(3.0, 5.0), 0.35, age)


## A slab breaks away: dust from its edges, crumbs after it, a thud from below.
func _fall(i: int, age: float) -> void:
	var at := ground.global_transform * Vector3(beats.falls[i + 1], 0.0, beats.falls[i + 2])
	for k in int(ceilf(3.0 * fx.share())):
		var out := _around()
		fx.puff(fx.pit_dust, at + out * 1.6, out * 1.5 + Vector3.UP * _rng.randf_range(1.0, 4.0), at.y - 14.0, _rng.randf_range(0.7, 1.2), age)
	for k in int(8.0 * fx.share()):
		var out := _around()
		fx.chunk(at + out * _rng.randf_range(0.5, 2.6), out * 1.5 + Vector3.UP * _rng.randf_range(0.0, 3.0), _rng.randf_range(0.12, 0.6), _tone, at.y - 40.0, 3.5, 0.2, age)
	if age < 0.5:
		Events.camera_shake.emit(at, 0.25, 120.0, 0.7)
	_sound(&"ground_crack" if i % 3 == 0 else &"ground_collapse", at, _rng.randf_range(-5.0, 0.0), age, _rng.randf_range(0.85, 1.1))


## A foot comes through the surface.
func _burst(leg: int, age: float) -> void:
	var spot := rise.bites[leg].origin
	spot.y -= machine.rig.ankle_height
	for k in int(64.0 * fx.share()):
		var out := _around()
		fx.chunk(spot + out * _rng.randf_range(0.2, 2.6), out * _rng.randf_range(0.8, 7.0) + Vector3.UP * _rng.randf_range(8.0, 23.0), 0.2 + 1.7 * pow(_rng.randf(), 3.0), _tone, spot.y, _rng.randf_range(7.0, 12.0), 0.2, age)
	for k in int(ceilf(10.0 * fx.share())):
		var out := _around()
		fx.puff(fx.dust, spot + out * _rng.randf_range(0.5, 2.5), out * _rng.randf_range(3.0, 7.0) + Vector3.UP * _rng.randf_range(2.0, 6.0), spot.y - 0.3, _rng.randf_range(1.1, 1.9), age)
	# The fountain: a narrow jet of earth and steam, far above the roofs.
	for k in int(ceilf(12.0 * fx.share())):
		fx.puff(fx.pit_dust, spot + _around() * 0.8, _around() * _rng.randf_range(0.0, 1.6) + Vector3.UP * lerpf(8.0, 30.0, k / (12.0 * fx.share())), spot.y - 0.3, _rng.randf_range(0.45, 0.8), age, 0.95)
	if age < 0.5:
		Events.camera_shake.emit(spot, 1.0, 240.0, 1.5)
		Events.ground_impact.emit(spot, 7.0, 1.0)
	_sound(&"ground_collapse", spot, 4.0, age, 0.8)
	_sound(&"debris_fall", spot, 2.0, age)


## Earth breaks off the body and falls back.
func _shed(count: int, age: float) -> void:
	var low := ground.site.y - 30.0
	for k in int(count * fx.share()):
		var out := _around()
		var at := pose.yoke.origin + out * _rng.randf_range(4.0, 12.0) + Vector3.UP * _rng.randf_range(-3.0, 3.0)
		fx.chunk(at, out * _rng.randf_range(0.0, 2.0), 0.1 + 0.8 * pow(_rng.randf(), 3.0), _tone, low if out.length() * 12.0 < 20.0 else ground.site.y, 6.0, 0.2, age)


# --- Streams ----------------------------------------------------------------------------------
## Smoke, dust, sparks and falling earth that never stop for long.
## Puffs and pieces a second at a moment of the rise, with every effect switched on.
static func _rate(kind: Stream, t: float) -> float:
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
func _pour(t: float) -> void:
	var from := maxf(_poured, t - HISTORY)
	_poured = t
	while from < t:
		var step := minf(t - from, 0.25)
		for kind: Stream in Stream.values():
			# The pillar tells the whole town where to look: it may never get thin.
			var share := maxf(fx.share(), 0.6) if kind == Stream.PLUME else fx.share()
			_owed[kind] += _rate(kind, from) * share * step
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


# --- Helpers ----------------------------------------------------------------------------------------
func _around() -> Vector3:
	var a := _rng.randf() * TAU
	return Vector3(cos(a), 0.0, sin(a))


## A point on the ground between two distances from the centre.
func _spot(near: float, far: float) -> Vector3:
	var at := ground.site + _around() * lerpf(near, far, sqrt(_rng.randf()))
	at.y = ground.site.y + ground.land_at(at.x, at.z)
	return at


func _sound(id: StringName, at: Vector3, volume: float, age: float, pitch := 1.0) -> void:
	if age < 0.5:
		Sfx.play_3d(id, at, volume, pitch)
