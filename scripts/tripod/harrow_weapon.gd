class_name HarrowWeapon
extends RefCounted
## The blue ray: opens the bell, gathers light, burns a line over the ground and
## closes again.
##
## The ray is heavy. It lands short of its target, picks up speed and chases it no
## faster than a person can run, so whoever moves early and breaks the line of
## sight gets away. Logic runs in physics ticks and leaves two impact points for
## the frames between.

enum Phase { READY, CHARGE, FIRE, CLOSE, COOL }

## Fastest the ray crawls over the ground, m/s, and how it gathers speed.
const CRAWL := 9.0
const CRAWL_GAIN := 11.0
const CLOSE_SECONDS := 1.9
## The player feels the heat within this many metres.
const NEAR_MISS := 8.0

var phase := Phase.READY
## Seconds in this phase.
var time := 0.0
## Where the ray should go. Keep it current while firing.
var target := Vector3.INF
## Where it lands now: on the ground, or on a wall in its way.
var impact := Vector3.ZERO
var power := 0.0
## People taken by the current burst.
var taken := 0

# --- What this ray is like. The player's is quicker (MachineTrigger); all others are the same. ---
var charge_seconds := 0.0
var fire_seconds := 0.0
var cooldown_seconds := 0.0
## Fastest the ray crawls over the ground, m/s, how it gathers speed, and the fastest it sweeps
## seen from the machine, rad/s.
var crawl := CRAWL
var crawl_gain := CRAWL_GAIN
var sweep_rate := 0.0
## How far short of its target it lands first: 1 a fair warning, 0 right on it.
var warning := 1.0

var _machine: Harrow
var _config: HarrowConfig
var _ray: MachineRay
var _rng := RandomNumberGenerator.new()
var _before := Vector3.ZERO
## Where it would land if no building stood in the way.
var _spot := Vector3.ZERO
var _speed := Vector2.ZERO
var _swept_from := Vector3.ZERO
var _sweep_due := 0.0
## How far along its way the ray gets, 1 all the way to the ground.
var _wall_share := 1.0
var _burn_due := 0.0
var _burnt_at := Vector3.INF
var _sound_due := 0.0
var _rotor_speed := 0.0
var _loop: AudioStreamPlayer3D


func _init(machine: Harrow, ray: MachineRay) -> void:
	_machine = machine
	_config = machine.config
	_ray = ray
	_rng.seed = machine.seed_value * 7 + 1
	charge_seconds = _config.charge_seconds
	fire_seconds = _config.fire_seconds
	cooldown_seconds = _config.cooldown_seconds
	sweep_rate = _config.beam_rate


func is_ready() -> bool:
	return phase == Phase.READY


func is_busy() -> bool:
	return phase == Phase.CHARGE or phase == Phase.FIRE


## How far the ray still is from where it should go, on the ground.
func get_gap() -> float:
	return Vector2(target.x - _spot.x, target.z - _spot.z).length()


## Seconds until it can fire again.
func get_wait() -> float:
	return cooldown_seconds - time if phase == Phase.COOL else 0.0


## Continue a saved game with this many seconds of cooling left.
func cool(seconds: float) -> void:
	if seconds > 0.0:
		phase = Phase.COOL
		time = cooldown_seconds - seconds


## Open the bell and gather light. The ray breaks out after the charge.
func charge(at: Vector3) -> void:
	if phase != Phase.READY:
		return
	target = at
	taken = 0
	_enter(Phase.CHARGE)
	Events.machine_weapon_charging.emit(_machine, charge_seconds)
	Sfx.play_3d(&"machine_shutters", _machine.rig.emitter_tip)
	Sfx.play_3d(&"beam_charge", _machine.rig.emitter_tip)


## Stop at once, e.g. because there is nothing left to burn.
func stop() -> void:
	if phase == Phase.CHARGE:
		_enter(Phase.CLOSE)
	elif phase == Phase.FIRE:
		time = maxf(time, fire_seconds - 0.45)


func _enter(next: Phase) -> void:
	phase = next
	time = 0.0


func advance(dt: float) -> void:
	time += dt
	var pose := _machine.walk.pose
	match phase:
		Phase.CHARGE:
			_open(pose, time)
			_rotor_speed = move_toward(_rotor_speed, 15.0, 5.0 * dt)
			_turn_emitter(pose, _first_impact(), dt)
			if time >= charge_seconds:
				_break_out()
		Phase.FIRE:
			_open(pose, 10.0)
			_burn(dt)
			_turn_emitter(pose, impact, dt * 6.0)
			if time >= fire_seconds:
				_go_out()
		Phase.CLOSE:
			var left := 1.0 - time / CLOSE_SECONDS
			pose.shutters = minf(pose.shutters, smoothstep(0.0, 0.55, left))
			pose.mount = minf(pose.mount, smoothstep(0.35, 1.0, left))
			pose.caps = minf(pose.caps, left)
			_rotor_speed = move_toward(_rotor_speed, 0.0, 6.0 * dt)
			_machine.breath.core = maxf(_machine.breath.core - dt * 1.4, 0.0)
			_machine.breath.rings = maxf(_machine.breath.rings - dt, 0.0)
			if time >= CLOSE_SECONDS:
				pose.shutters = 0.0
				pose.mount = 0.0
				pose.caps = 0.0
				_enter(Phase.COOL)
		Phase.COOL:
			if time >= cooldown_seconds:
				_enter(Phase.READY)
	pose.rotor += _rotor_speed * dt


func _open(pose: HarrowPose, t: float) -> void:
	# The petals open in step with the light, however long it takes to gather.
	t *= _config.charge_seconds / charge_seconds
	pose.shutters = maxf(pose.shutters, smoothstep(0.0, 1.5, t))
	pose.mount = maxf(pose.mount, smoothstep(0.8, 2.5, t))
	pose.caps = maxf(pose.caps, smoothstep(0.4, 1.4, t))
	var share := clampf(t / _config.charge_seconds, 0.0, 1.0)
	_machine.breath.rings = share
	_machine.breath.core = share * share


## Turn the emitter towards a point, never above the horizon.
func _turn_emitter(pose: HarrowPose, at: Vector3, dt: float) -> void:
	var way := at - (pose.yoke.origin + Vector3.DOWN * 22.0)
	way.y = minf(way.y, -0.05 * Vector2(way.x, way.z).length())
	var goal := way.normalized()
	pose.aim = pose.aim.slerp(goal, clampf(dt * 1.6, 0.0, 1.0)).normalized() if pose.aim.dot(goal) > -0.99 else goal


## The ray touches the ground on this side of its target first: fair warning.
func _first_impact() -> Vector3:
	var own := _machine.global_position
	var way := target - own
	way.y = 0.0
	var short := clampf(way.length() * 0.38, 9.0, 34.0) * warning
	var at := target - way.normalized().rotated(Vector3.UP, 0.45 * signf(sin(_machine.seed_value * 1.7 + taken))) * short
	at.y = Game.world.get_height(at.x, at.z)
	return at


func _break_out() -> void:
	_spot = _first_impact()
	impact = _first_wall(_machine.rig.emitter_tip, _spot)
	_before = impact
	_swept_from = impact
	_speed = Vector2.ZERO
	_sweep_due = 0.0
	_burn_due = 0.0
	_sound_due = 0.0
	_enter(Phase.FIRE)
	Events.machine_weapon_fired.emit(_machine, _machine.rig.emitter_tip, impact)
	Events.camera_shake.emit(impact, 0.5, 110.0, 0.6)
	_loop = Sfx.attach(&"beam_loop", _machine)
	if _loop:
		_loop.top_level = true


func _go_out() -> void:
	power = 0.0
	_enter(Phase.CLOSE)
	_ray.put_out()
	if _loop:
		_loop.queue_free()
		_loop = null
	Sfx.play_3d(&"beam_stop", impact)
	Sfx.play_3d(&"machine_shutters", _machine.rig.emitter_tip, -4.0, 0.92)
	Events.machine_weapon_stopped.emit(_machine)
	for i in 3:
		var way := Vector3(_rng.randfn(), 0.4, _rng.randfn()).normalized()
		_machine.fx.vent(_machine.rig.emitter_tip + Vector3.UP * 5.0, way, 1.3)


func _burn(dt: float) -> void:
	power = smoothstep(0.0, 0.3, time) * smoothstep(0.0, 0.4, fire_seconds - time)
	_before = impact
	var gap := Vector2(target.x - _spot.x, target.z - _spot.z)
	var limit := minf(crawl, sweep_rate * _machine.global_position.distance_to(_spot) + 3.0)
	_speed = _speed.move_toward(gap.limit_length(1.0) * minf(limit, gap.length() * 2.2 + 1.0), crawl_gain * dt)
	_spot += Vector3(_speed.x, 0.0, _speed.y) * dt
	_spot.y = Game.world.get_height(_spot.x, _spot.z)
	_sweep_due -= dt
	if _sweep_due <= 0.0:
		_sweep_due += 0.12
		var reach := _first_wall(_machine.rig.emitter_tip, _spot)
		_wall_share = 1.0 if reach == _spot else _machine.rig.emitter_tip.distance_to(reach) / maxf(_machine.rig.emitter_tip.distance_to(_spot), 1.0)
		if Game.population:
			taken += Game.population.capture_along(_swept_from, reach, _config.beam_radius)
		_swept_from = reach
		_scatter()
	impact = _machine.rig.emitter_tip.lerp(_spot, _wall_share) if _wall_share < 1.0 else _spot
	_expose_player(dt)
	_burn_due -= dt
	if _burn_due <= 0.0 and power > 0.5 and (_burnt_at == Vector3.INF or _burnt_at.distance_to(impact) > 1.3):
		_burn_due = 0.16
		_burnt_at = impact
		Game.world.apply_impact(impact, 2.6, 0.8, &"beam")
	_sound_due -= dt
	if _sound_due <= 0.0:
		_sound_due = _rng.randf_range(0.45, 0.8)
		Sfx.play_3d(&"beam_impact", impact)
		Events.camera_shake.emit(impact, 0.22, 60.0, 0.5)


## The ray ends at the first wall in its way.
func _first_wall(from: Vector3, to: Vector3) -> Vector3:
	var world := Game.world
	if world.has_line_of_sight(from, to + Vector3.UP * 0.6):
		return to
	var clear := 0.0
	var blocked := 1.0
	for k in 6:
		var middle := (clear + blocked) * 0.5
		if world.has_line_of_sight(from, from.lerp(to, middle)):
			clear = middle
		else:
			blocked = middle
	return from.lerp(to, clear)


## Heat reaches the player from the whole length of the ray, most where it lands.
func _expose_player(dt: float) -> void:
	var player := Game.player
	if player == null or not player.has_method(&"expose") or power < 0.3:
		return
	var chest := player.global_position + Vector3.UP
	var near := Geometry3D.get_closest_point_to_segment(chest, _machine.rig.emitter_tip, impact)
	var d := near.distance_to(chest)
	var rate := 0.0
	if d < _config.beam_radius:
		rate = _config.exposure_rate * lerpf(1.0, 0.45, d / _config.beam_radius)
	elif d < NEAR_MISS:
		rate = 0.10 * (1.0 - (d - _config.beam_radius) / (NEAR_MISS - _config.beam_radius))
	if rate > 0.0 and Game.world.has_line_of_sight(_machine.rig.emitter_tip, chest):
		player.call(&"expose", rate * power * dt, _machine)


## Sparks, molten crumbs and steam where the ray lands.
func _scatter() -> void:
	var fx := _machine.fx
	var some := fx.share() * power * (1.0 if _machine.tier == Harrow.Tier.NEAR else 0.5)
	for k in int(ceilf(7.0 * some)):
		var way := Vector3(_rng.randfn(), 0.0, _rng.randfn()).normalized()
		fx.spark(impact + Vector3.UP * 0.2, way * _rng.randf_range(3.0, 11.0) + Vector3.UP * _rng.randf_range(4.0, 14.0), 0.05, Color(0.55, 0.78, 1.0) * _rng.randf_range(0.5, 1.5), _rng.randf_range(0.4, 1.2))
	if _rng.randf() < 0.55 * some:
		fx.puff(fx.burnt, impact + Vector3.UP * 0.8, Vector3(_rng.randfn(), _rng.randf_range(2.0, 5.0), _rng.randfn()), impact.y, _rng.randf_range(0.7, 1.1), 0.0, 0.8, -0.35)
	if _rng.randf() < 0.5 * some:
		var way := Vector3(_rng.randfn(), 0.0, _rng.randfn()).normalized()
		fx.chunk(impact, way * _rng.randf_range(2.0, 6.0) + Vector3.UP * _rng.randf_range(4.0, 9.0), _rng.randf_range(0.08, 0.3), Color(0.06, 0.05, 0.05), impact.y, 4.0)


## Draw this frame.
func show(delta: float) -> void:
	if phase == Phase.CHARGE:
		_ray.gather(_machine.rig.emitter_tip, clampf(time / charge_seconds, 0.0, 1.0), _machine.fx, delta)
		return
	if phase != Phase.FIRE:
		return
	var t := Engine.get_physics_interpolation_fraction()
	if _loop:
		# The roar comes from the stretch of the ray that is closest to the listener.
		_loop.global_position = Geometry3D.get_closest_point_to_segment(Game.get_focus_position(), _machine.rig.emitter_tip, impact)
	_ray.shine(_machine.rig.emitter_tip, _before.lerp(impact, t), power, _machine.fx, delta)
