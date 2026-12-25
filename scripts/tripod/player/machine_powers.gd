class_name MachinePowers
extends RefCounted
## What a machine can do besides walking, burning and sounding its horn: stamp a foot, go in long
## strides, and feel for what is around it. Each has its own rest.

signal changed(id: StringName)

## Stamping: seconds of rest, how far the ground gives way, and how far it frightens people.
const STOMP_RESTS := 8.0
const STOMP_CRUSH := 9.0
const STOMP_SCARES := 170.0
## Metres from its middle at which it can put a foot down on a place of the player's choice.
const REACHES := Vector2(18.0, 40.0)
## Waiting this long for the other feet to stand.
const GATHERS := 3.0
## Long strides: seconds of breath, seconds until it is back, and the least it takes to begin.
const BREATH := 12.0
const BREATH_BACK := 15.0
const BREATH_LEAST := 0.3
## Scan: metres, m/s of the light, seconds it is known what is there, seconds of rest.
const SCAN_REACH := 320.0
const SCAN_SPEED := 190.0
const SCAN_LASTS := 12.0
const SCAN_RESTS := 18.0
const SCAN_LIGHT := Color(0.16, 0.52, 1.0) * 1.1
const SHOCK_LIGHT := Color(0.52, 0.50, 0.46) * 0.16

enum Stomp { NONE, GATHER, RAISED, REST }

var stomp := Stomp.NONE
var striding := false
var breath := 1.0
## Seconds of rest left.
var stomp_wait := 0.0
var scan_wait := 0.0
## Seconds since the last scan, and what it found.
var scanned := INF
var found := 0

var _machine: Harrow
var _driver: MachineDriver
var _light: MachineWave
var _shock: MachineWave
var _clock := 0.0
var _leg := 0
var _towards := Vector3.INF
var _told := true
var _heard := 0


func _init(machine: Harrow, driver: MachineDriver, light: MachineWave, shock: MachineWave) -> void:
	_machine = machine
	_driver = driver
	_light = light
	_shock = shock
	machine.walk.foot_landed.connect(_on_foot_landed)


# --- Stamping ------------------------------------------------------------------------------------

## Lift the leg that is nearest to where the player looks, and bring it down with all the weight.
func start_stomp(towards: Vector3) -> bool:
	if stomp != Stomp.NONE or stomp_wait > 0.0:
		return false
	stomp = Stomp.GATHER
	_clock = 0.0
	_towards = towards
	stop_strides()
	_driver.busy = true
	_driver.answer(&"stomp")
	changed.emit(&"stomp")
	return true


func is_stomping() -> bool:
	return stomp != Stomp.NONE


func _advance_stomp(dt: float) -> void:
	_clock += dt
	var walk := _machine.walk
	match stomp:
		Stomp.GATHER:
			if walk.is_planted() and walk.velocity.length() < 1.5:
				var away := Vector2(_towards.x, _towards.z) - walk.body if _towards != Vector3.INF else HarrowLocomotion.direction(_driver.heading)
				_leg = walk.leg_towards(HarrowLocomotion.yaw_of(away))
				walk.stamp(_leg, _place_for(_leg, away))
				stomp = Stomp.RAISED
				_clock = 0.0
				Sfx.play_3d(&"machine_groan", _machine.shown.yoke.origin, 2.0, 0.8)
			elif _clock > GATHERS:
				_end_stomp(1.0)
		Stomp.RAISED:
			# The body goes up and back, away from the raised leg, and falls with it.
			var up := smoothstep(0.0, 0.5, walk.steps[_leg].progress) * (1.0 - smoothstep(0.62, 0.8, walk.steps[_leg].progress))
			var foot := walk.steps[_leg].foot.origin
			var out := (Vector2(foot.x, foot.z) - walk.body).normalized()
			_driver.crouch = -1.6 * up + 3.2 * smoothstep(0.7, 1.0, walk.steps[_leg].progress)
			_driver.lean = out * 0.13 * up
			if _clock > 5.0:
				_end_stomp(1.0)
		Stomp.REST:
			# It stands with bent knees for a moment before it goes on.
			_driver.crouch = 3.2 * (1.0 - smoothstep(0.0, 0.9, _clock))
			if _clock > 0.9:
				_end_stomp(STOMP_RESTS)


## Where the foot comes down: where the player looks, if this leg gets there, or where it stood.
func _place_for(leg: int, away: Vector2) -> Vector3:
	var far := away.length()
	var foot := _machine.walk.steps[leg].foot.origin
	var out := Vector2(foot.x, foot.z) - _machine.walk.body
	if _towards == Vector3.INF or far < REACHES.x or far > REACHES.y or absf(out.angle_to(away)) > 0.75:
		return Vector3.INF
	var at := Vector3(_towards.x, 0.0, _towards.z)
	at.y = Game.world.get_height(at.x, at.z)
	return at if Game.world.get_normal(at.x, at.z).y > 0.8 and Game.world.get_water_depth(at.x, at.z) < 4.0 else Vector3.INF


func _end_stomp(rest: float) -> void:
	stomp = Stomp.NONE
	stomp_wait = rest
	_driver.busy = false
	_driver.crouch = 0.0
	_driver.lean = Vector2.ZERO
	changed.emit(&"stomp")


func _on_foot_landed(leg: int, _strength: float) -> void:
	if stomp != Stomp.RAISED or leg != _leg:
		return
	stomp = Stomp.REST
	_clock = 0.0
	var foot := _machine.walk.steps[leg].foot
	_shake_ground(foot.origin - foot.basis.y * _machine.rig.ankle_height)


## A stamped foot: a house under it falls, trees and lamp posts around it go down, dust runs away
## over the ground, and everybody who feels it runs.
func _shake_ground(at: Vector3) -> void:
	Sfx.play_3d(&"stomp" if Sfx.has_sound(&"stomp") else &"ground_rumble_hit", at, 3.0)
	Game.world.apply_impact(at, STOMP_CRUSH, HarrowSteered.STAMP, &"foot")
	Events.ground_impact.emit(at, 16.0, 1.0)
	Game.population.raise_alarm(at, STOMP_SCARES, 1.0)
	Events.camera_shake.emit(at, 1.5, 320.0, 1.4)
	_shock.run(at, SHOCK_LIGHT, 3.0, 0.0)
	var fx := _machine.fx
	var world := Game.world
	if world.get_water_depth(at.x, at.z) > 0.3:
		return
	var many := int(ceilf(26.0 * fx.share()))
	for k in many:
		var a := TAU * k / many
		var out := Vector3(cos(a), 0.0, sin(a))
		var from := at + out * 6.0
		from.y = world.get_height(from.x, from.z) + 0.6
		fx.puff(fx.dust, from, out * 15.0 + Vector3.UP * 2.2, from.y - 0.8, 2.1, 0.0, 0.85)


# --- Long strides ----------------------------------------------------------------------------------

## Begin, or stop before the breath is out. It strides on by itself, and the stick only steers.
func toggle_strides() -> bool:
	if striding:
		stop_strides()
		return true
	if not _can_stride():
		return false
	striding = true
	_driver.halted = false
	_driver.onwards = true
	_driver.answer(&"stride")
	Sfx.play_3d(&"stride_wind" if Sfx.has_sound(&"stride_wind") else &"machine_vent", _machine.get_crown(), 2.0)
	changed.emit(&"stride")
	return true


## Not with the ray out, nor with a foot in the air.
func _can_stride() -> bool:
	return breath >= BREATH_LEAST and stomp == Stomp.NONE and not _driver.armed


func stop_strides() -> void:
	if striding:
		striding = false
		_driver.onwards = false
		changed.emit(&"stride")


func _advance_strides(dt: float) -> void:
	var walk := _machine.walk
	if striding and (_driver.halted or _driver.armed or not _driver.onwards):
		stop_strides()
	breath = clampf(breath + (-dt / BREATH if striding else dt / BREATH_BACK), 0.0, 1.0)
	if striding and breath <= 0.0:
		stop_strides()
		_machine.fx.vent(_machine.get_crown(), Vector3.UP, 1.6)
	_driver.strides = 1.0 if striding else 0.0
	# In a hurry it does not look for a free place among the houses.
	walk.treads = striding


# --- Scan --------------------------------------------------------------------------------------------

func start_scan() -> bool:
	if scan_wait > 0.0:
		return false
	scan_wait = SCAN_RESTS
	scanned = 0.0
	_told = false
	_heard = 0
	var at := _machine.global_position
	Sfx.play_3d(&"scan_pulse" if Sfx.has_sound(&"scan_pulse") else &"machine_knock", at + Vector3.UP * 12.0, 3.0)
	_light.speed = SCAN_SPEED
	_light.reach = SCAN_REACH
	_light.run(at, SCAN_LIGHT)
	_driver.answer(&"scan")
	changed.emit(&"scan")
	return true


## True while it is known what is around.
func is_scan_known() -> bool:
	return scanned < SCAN_LASTS


func _advance_scan(dt: float) -> void:
	scanned += dt
	var front := scanned * SCAN_SPEED
	if _told or scanned == INF:
		return
	# A few answers on the way out, and the whole when the light has run out.
	if _heard < 3 and front > SCAN_REACH * (0.25 + 0.25 * _heard):
		_heard += 1
		if Game.population.count_in_radius(_machine.global_position, front) > 0:
			Sfx.play_3d(&"scan_hit" if Sfx.has_sound(&"scan_hit") else &"machine_lamp", _machine.shown.yoke.origin, -4.0, 1.0 + 0.12 * _heard)
	if front >= SCAN_REACH:
		_told = true
		found = count_around(_machine.global_position, SCAN_REACH)
		Events.machine_scanned.emit(_machine, _machine.global_position, SCAN_REACH, found)


## People, vehicles and other machines within a radius.
func count_around(at: Vector3, radius: float) -> int:
	var near := func(node: Node3D) -> bool: return node != _machine and node.global_position.distance_to(at) < radius
	return Game.population.count_in_radius(at, radius) + Game.vehicles.get_vehicles().filter(near).size() + Game.machines.get_machines().filter(near).size()


# --- All of them ---------------------------------------------------------------------------------------

func advance(dt: float) -> void:
	stomp_wait = maxf(stomp_wait - dt, 0.0)
	scan_wait = maxf(scan_wait - dt, 0.0)
	if stomp != Stomp.NONE:
		_advance_stomp(dt)
	_advance_strides(dt)
	_advance_scan(dt)


## As MachinePlayer.get_abilities() describes them.
func get_entries() -> Array[Dictionary]:
	return [
		{"id": &"scan", "action": &"machine_scan", "title": "Scan", "ready": scan_wait <= 0.0, "active": is_scan_known(), "share": 1.0 - scan_wait / SCAN_RESTS},
		{"id": &"stomp", "action": &"machine_stomp", "title": "Stomp", "ready": stomp == Stomp.NONE and stomp_wait <= 0.0, "active": stomp != Stomp.NONE, "share": 1.0 - stomp_wait / STOMP_RESTS},
		{"id": &"stride", "action": &"machine_stride", "title": "Long strides", "ready": striding or _can_stride(), "active": striding, "share": breath},
	]


func save_state() -> Dictionary:
	return {"breath": breath, "stomp": stomp_wait, "scan": scan_wait}


func load_state(state: Dictionary) -> void:
	breath = state.get("breath", 1.0)
	stomp_wait = state.get("stomp", 0.0)
	scan_wait = state.get("scan", 0.0)
