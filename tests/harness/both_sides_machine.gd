class_name BothSidesMachine
extends RefCounted
## The machine's side of BothSides: every button of its layout has to do what it says.

var _main: BothSides
var _hand: Fingers
var _player: MachinePlayer
var _left_at := Vector3.ZERO


func _init(main: BothSides) -> void:
	_main = main
	_hand = main.hand


func play() -> void:
	_player = Game.player as MachinePlayer
	_main.expect(await _main.until(_player.is_in_control, 90.0), "one leads it")
	await _main.wait(0.5)
	var machine := _player.get_machine()
	_main.expect(_hand.get_pad() != null and _hand.get_pad().kind == UiTouchLayouts.Kind.MACHINE, "the controls of a machine lie on the picture")
	await _main.picture("machine")
	var from := machine.global_position
	_hand.walk(Vector2(0.0, 1.0))
	await _main.wait(8.0)
	_main.expect(_player.get_speed() > 7.0 and machine.global_position.distance_to(from) > 20.0, "the stick walks it at %.1f m/s, %.0f m far" % [_player.get_speed(), machine.global_position.distance_to(from)])
	await _main.picture("strides")
	var course := await _course(machine)
	_hand.walk(Vector2(0.8, 0.7))
	await _main.wait(6.0)
	# To the right as seen from above.
	var turned := rad_to_deg(course.signed_angle_to(await _course(machine), Vector3.DOWN))
	_main.expect(turned > 20.0, "sideways it goes round to the right by %.0f degrees" % turned)
	_hand.walk(Vector2(0.0, -1.0))
	_main.expect(await _main.until(func() -> bool: return _player.get_speed() < -2.0, 14.0), "back")
	_hand.lift(Fingers.WALK)
	_main.expect(await _main.until(func() -> bool: return absf(_player.get_speed()) < 0.4, 14.0), "without a thumb it stops")
	var yaw := Game.view.yaw
	for k in 40:
		_hand.look(Vector2(-1.0, 0.1))
		await _main.tick()
	_hand.lift(Fingers.LOOK)
	_main.expect(absf(angle_difference(Game.view.yaw, yaw)) > 0.3, "a sliding thumb looks around")
	await _buttons()
	await _ray()
	await _views()
	_left_at = machine.global_position


## Which way it walks, seen over a second.
func _course(machine: Node3D) -> Vector3:
	var from := machine.global_position
	await _main.wait(1.0)
	return ((machine.global_position - from) * Vector3(1.0, 0.0, 1.0)).normalized()


func _buttons() -> void:
	var was: StringName = _player.get_horn_signal().id
	await _hand.tap_button(&"signal")
	_main.expect(_player.get_horn_signal().id != was, "another signal: %s" % _player.get_horn_signal().title)
	await _hand.tap_button(&"horn")
	_main.expect(_is_used(&"horn"), "the horn sounds")
	await _main.picture("horn")
	var lit := _is_active(&"lamps")
	await _hand.tap_button(&"lamps")
	await _main.wait(0.3)
	_main.expect(_is_active(&"lamps") != lit, "the searchlights answer")
	await _hand.tap_button(&"lamps")
	await _hand.tap_button(&"scan")
	await _main.wait(1.2)
	_main.expect(_is_used(&"scan"), "the scan runs over the ground")
	await _main.picture("scan")
	await _hand.tap_button(&"stomp")
	_main.expect(_is_used(&"stomp"), "it stamps")
	await _main.wait(7.0)
	await _hand.tap_button(&"stride")
	_main.expect(_is_active(&"stride"), "long strides")
	await _main.wait(5.0)
	await _hand.tap_button(&"halt")
	_main.expect(await _main.until(func() -> bool: return absf(_player.get_speed()) < 0.4, 14.0), "halt")


func _ray() -> void:
	await _main.until(func() -> bool: return _player.get_weapon_state() == MachinePlayer.Weapon.READY, 20.0)
	for k in 30:
		_hand.look(Vector2(0.0, 0.4))
		await _main.tick()
	_hand.lift(Fingers.LOOK)
	_main.expect(_hand.press_button(&"fire"), "the weapon has its button")
	_main.expect(await _main.until(func() -> bool: return _player.get_weapon_state() == MachinePlayer.Weapon.FIRING, 6.0), "held, the blue ray breaks out")
	var aim := _player.get_aim()
	await _main.picture("ray")
	for k in 60:
		_hand.look(Vector2(0.4, 0.0))
		await _main.tick()
	_hand.lift(Fingers.LOOK)
	_main.expect(_player.get_aim().distance_to(aim) > 4.0, "the other thumb leads it (%.0f m)" % _player.get_aim().distance_to(aim))
	_hand.lift(Fingers.PRESS)
	_main.expect(await _main.until(func() -> bool: return _player.get_weapon_state() == MachinePlayer.Weapon.COOLING, 6.0), "let go, it ends and cools down (%.1f s)" % _player.get_weapon_wait())
	_main.expect(await _main.until(func() -> bool: return _player.get_weapon_state() == MachinePlayer.Weapon.READY, 20.0), "and is ready again")


func _views() -> void:
	var seen: Array[StringName] = [Game.view.get_mode()]
	for k in Game.view.get_modes().size():
		await _hand.tap_button(&"view")
		await _main.wait(1.5)
		if not seen.has(Game.view.get_mode()):
			seen.append(Game.view.get_mode())
			await _main.picture("view_%s" % Game.view.get_mode())
	_main.expect(seen.size() == 3, "three cameras: %s" % ", ".join(seen))
	var far := float(Settings.get_value(&"gameplay", &"machine_distance"))
	await _hand.pinch(0.5)
	_main.expect(not is_equal_approx(far, float(Settings.get_value(&"gameplay", &"machine_distance"))), "two fingers set the distance: %.2f" % float(Settings.get_value(&"gameplay", &"machine_distance")))
	Settings.set_value(&"gameplay", &"machine_distance", 1.0)


func goes_on() -> void:
	_player = Game.player as MachinePlayer
	_main.expect(_player != null and await _main.until(_player.is_in_control, 90.0), "one leads the machine again")
	if _player == null or _left_at == Vector3.ZERO:
		return
	_main.expect(_player.get_machine().global_position.distance_to(_left_at) < 25.0, "near the place where it was left (%.0f m)" % _player.get_machine().global_position.distance_to(_left_at))
	await _main.picture("machine_again")


func _ability(id: StringName) -> Dictionary:
	for one in _player.get_abilities():
		if one.id == id:
			return one
	return {}


func _is_active(id: StringName) -> bool:
	return _ability(id).get("active", false)


## It is going on, or has just been used and has to rest.
func _is_used(id: StringName) -> bool:
	var one := _ability(id)
	return one.get("active", false) or not one.get("ready", true)
