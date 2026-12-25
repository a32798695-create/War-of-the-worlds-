class_name MachineTrigger
extends RefCounted
## The player's finger on the ray. A tap lets a whole burst go, and a second tap ends it early.
## Whoever still holds on when the ray breaks out guides it for as long as they hold.
##
## The ray itself is that of every machine (HarrowWeapon), only quicker: it gathers in less time,
## follows the gaze, and the less it has burnt the sooner it is ready again.

signal changed(state: MachinePlayer.Weapon)

const CHARGE := 2.3
const BURNS := 7.0
## Seconds of cooling after a short touch and after a whole burst.
const COOLS := Vector2(3.0, 9.0)
## m/s over the ground, how it gathers speed, and rad/s seen from the machine.
const CRAWL := 27.0
const CRAWL_GAIN := 42.0
const SWEEP := 0.36

var weapon: HarrowWeapon
## How long the ray of the present burst has burnt, seconds.
var burnt := 0.0
## People who have risen into the light, over the whole session.
var taken := 0

var _machine: Harrow
var _held := false
var _was := HarrowWeapon.Phase.READY
var _counted := 0


func _init(machine: Harrow) -> void:
	_machine = machine
	weapon = machine.brain.weapon
	weapon.charge_seconds = CHARGE
	weapon.fire_seconds = BURNS
	weapon.cooldown_seconds = COOLS.y
	weapon.crawl = CRAWL
	weapon.crawl_gain = CRAWL_GAIN
	weapon.sweep_rate = SWEEP
	weapon.warning = 0.2
	_was = weapon.phase


## The button goes down.
func press(at: Vector3) -> void:
	match weapon.phase:
		HarrowWeapon.Phase.READY:
			_held = true
			burnt = 0.0
			_counted = 0
			weapon.charge(MachineAim.within_range(_machine, at))
		HarrowWeapon.Phase.CHARGE, HarrowWeapon.Phase.FIRE:
			_held = false
			weapon.stop()
		_:
			Sfx.play_ui(&"weapon_refused")


## The button comes up.
func release() -> void:
	if _held and weapon.phase == HarrowWeapon.Phase.FIRE:
		weapon.stop()
	_held = false


## Once per step of the machine, before the weapon moves on.
func advance(dt: float, at: Vector3) -> void:
	if weapon.is_busy():
		weapon.target = MachineAim.within_range(_machine, at)
	if weapon.phase == HarrowWeapon.Phase.FIRE:
		burnt += dt
		taken += weapon.taken - _counted
		_counted = weapon.taken
	if weapon.phase == _was:
		return
	_was = weapon.phase
	if _was == HarrowWeapon.Phase.CLOSE:
		weapon.cooldown_seconds = lerpf(COOLS.x, COOLS.y, clampf(burnt / BURNS, 0.0, 1.0))
	elif _was == HarrowWeapon.Phase.READY:
		Sfx.play_3d(&"weapon_ready", _machine.shown.yoke.origin)
	changed.emit(get_state())


func is_open() -> bool:
	return weapon.is_busy()


func get_state() -> MachinePlayer.Weapon:
	return int(weapon.phase) as MachinePlayer.Weapon


## 0 .. 1 of the present state.
func get_share() -> float:
	match weapon.phase:
		HarrowWeapon.Phase.CHARGE:
			return clampf(weapon.time / weapon.charge_seconds, 0.0, 1.0)
		HarrowWeapon.Phase.FIRE:
			return clampf(weapon.time / weapon.fire_seconds, 0.0, 1.0)
		HarrowWeapon.Phase.CLOSE:
			return clampf(weapon.time / HarrowWeapon.CLOSE_SECONDS, 0.0, 1.0)
		HarrowWeapon.Phase.COOL:
			return clampf(weapon.time / weapon.cooldown_seconds, 0.0, 1.0)
	return 1.0


## Seconds until it can be fired again.
func get_wait() -> float:
	match weapon.phase:
		HarrowWeapon.Phase.CHARGE:
			return weapon.charge_seconds - weapon.time + weapon.fire_seconds + HarrowWeapon.CLOSE_SECONDS + COOLS.y
		HarrowWeapon.Phase.FIRE:
			return weapon.fire_seconds - weapon.time + HarrowWeapon.CLOSE_SECONDS + COOLS.y
		HarrowWeapon.Phase.CLOSE:
			return HarrowWeapon.CLOSE_SECONDS - weapon.time + weapon.cooldown_seconds
	return weapon.get_wait()
