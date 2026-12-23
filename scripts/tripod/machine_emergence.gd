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
const WAIT := EmergenceProfile.WAIT_SECONDS
const FAR := 1500.0
## Seconds the light in the crater takes to die once the machine stands free.
const AFTERGLOW := 24.0

enum Beat { TREMOR, KNOCK, BLOW, FALL, BURST, SLAM, HAUL, FREE, LIFT, LAND, SLIT, LAMP }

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
var _streams: MachineStreams
var _bursts: MachineBursts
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
	_bursts = MachineBursts.new(self, _tone, _rng)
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
	for i in MachineGround.BLOWS.size():
		_plan.append(Vector3(MachineGround.BLOWS[i].x, Beat.BLOW, i))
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
	var jumped := entered or absf(t - from) > 3.0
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
		_streams = MachineStreams.new(self, _tone, _rng.randi())
		_streams.begin(maxf(t - MachineStreams.HISTORY, -WAIT))
		while _next < _plan.size() and _plan[_next].x < from:
			_next += 1
	_show_machine(t, delta, jumped)
	_show_light(t)
	_let_rumble(t)
	_threaten(t, delta)
	while _next < _plan.size() and _plan[_next].x <= t:
		_beat(_plan[_next].y as int as Beat, int(_plan[_next].z), t - _plan[_next].x, _plan[_next].x)
		_next += 1
	if global_position.distance_to(Game.get_focus_position()) < FAR:
		_streams.pour(t)


## jumped: the last picture showed another time, so the smoke needs a past.
func _show_machine(t: float, delta: float, jumped: bool) -> void:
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
	if jumped and t > 45.0:
		machine.breath.plume.restart()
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
			Beat.BLOW:
				sum += 1.4 * exp(-age * 1.6)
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
	_bursts.strike(at, float(index) / total)


# --- Beats --------------------------------------------------------------------------------
func _beat(kind: Beat, which: int, age: float, when: float) -> void:
	if age > PREWARM:
		return
	var site := ground.site
	match kind:
		Beat.TREMOR:
			var strength := _tremor_strength(when)
			_bursts.hop(int(14.0 * strength), 1.0, age)
			if age < 0.5:
				Events.camera_shake.emit(site, 0.30 * strength, 170.0, 1.6)
			_bursts.sound(&"ground_rumble_hit", site, lerpf(-9.0, 0.0, strength), age)
		Beat.KNOCK:
			_bursts.sound(&"machine_knock", site + Vector3.DOWN * 12.0, lerpf(-10.0, 0.0, _tremor_strength(when)), age)
		Beat.BLOW:
			_bursts.blow(MachineGround.BLOWS[which].y, age)
		Beat.FALL:
			_bursts.fall(which, age)
		Beat.BURST:
			_bursts.burst(which, age)
		Beat.SLAM, Beat.LAND:
			if age < 0.5:
				var last := kind != Beat.SLAM
				rise.sink(which, last, machine.land(rise.stands[which] if last else rise.bites[which], 0.95 if last else 1.3))
		Beat.HAUL:
			_bursts.shed(18, age)
			_bursts.strain(0.20, age)
			_bursts.sound(&"machine_groan", pose.yoke.origin, 2.0, age, 0.85 + 0.05 * which)
			_bursts.sound(&"machine_servo", pose.yoke.origin, 0.0, age, 0.75)
		Beat.FREE:
			_bursts.shed(40, age)
			_bursts.strain(0.38, age)
			_bursts.sound(&"machine_groan", pose.yoke.origin, 4.0, age, 0.7)
			_bursts.sound(&"debris_fall", site, 0.0, age)
		Beat.LIFT:
			_bursts.sound(&"machine_servo", rise.bites[which].origin, 0.0, age, 0.8)
		Beat.SLIT:
			_bursts.sound(&"machine_slit", pose.yoke.origin + Vector3.DOWN * 14.0, 0.0, age, 0.9 + 0.03 * which)
		Beat.LAMP:
			_bursts.sound(&"machine_lamp", pose.yoke.origin + Vector3.DOWN * 8.0, 0.0, age)
