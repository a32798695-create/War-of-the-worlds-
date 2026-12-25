extends RefCounted
## Two thumbs on the glass of a phone play the machine: every button of the touch layout has to do
## what it says. The touches go into the engine as a phone sends them.

var _tour: MachineTour


func _init(tour: MachineTour) -> void:
	_tour = tour


func play() -> void:
	var will := _tour.will
	Input.emulate_touch_from_mouse = true
	_finger(0, Vector2(8, 8), true)
	_finger(0, Vector2(8, 8), false)
	await _tour.wait(0.6)
	var pads := _tour.get_tree().root.find_children("*", "UiTouch", true, false)
	_tour.expect(UiDevice.is_touch() and not pads.is_empty(), "the game shows its buttons for thumbs")
	if pads.is_empty():
		return
	var pad := pads[0] as UiTouch
	_tour.expect(pad.is_active(), "and they can be used")
	# The left thumb pushes the stick away from itself.
	var home := pad.stick.home
	_finger(1, home, true)
	for k in 20:
		_drag(1, home + Vector2(0.0, -16.0 * k))
		await _tour.wait(0.05)
	await _tour.wait(6.0)
	_tour.expect(will.get_speed() > 7.0, "stick: it walks at %.1f m/s" % will.get_speed())
	var heading := will.view.yaw
	var middle := Vector2(pad.size.x * 0.6, pad.size.y * 0.3)
	_finger(2, middle, true)
	for k in 12:
		_drag(2, middle + Vector2(-14.0 * k, 0.0))
		await _tour.wait(0.03)
	_finger(2, middle + Vector2(-154.0, 0.0), false)
	_tour.expect(absf(will.view.yaw - heading) > 0.1, "a finger turns the picture by %.0f degrees" % rad_to_deg(absf(will.view.yaw - heading)))
	await _touch(pad, &"stride")
	_tour.expect(will.powers.striding, "long strides begin")
	await _tour.wait(1.0)
	await _touch(pad, &"halt")
	_tour.expect(will.driver.halted, "halt")
	_finger(1, home, false)
	await _tour.wait(4.0)
	_tour.expect(absf(will.get_speed()) < 0.5, "it stands")
	var was: StringName = will.get_horn_signal().id
	await _touch(pad, &"signal")
	_tour.expect(will.get_horn_signal().id != was, "another signal: %s" % will.get_horn_signal().title)
	await _touch(pad, &"horn")
	_tour.expect(will.horn.is_sounding(), "the horn")
	await _touch(pad, &"lamps")
	_tour.expect(not _tour.machine.lamps.lit, "the lamps")
	await _touch(pad, &"lamps")
	await _touch(pad, &"scan")
	_tour.expect(will.powers.scanned < 1.0, "the scan")
	await _touch(pad, &"stomp")
	_tour.expect(will.powers.is_stomping(), "the stomp")
	await _tour.until(func() -> bool: return not will.powers.is_stomping(), 9.0)
	# The thumb that fires also aims.
	var fire := pad.get_button(&"fire")
	_finger(3, fire.spot, true)
	_tour.expect(await _tour.until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.FIRING, 5.0), "the ray breaks out while the thumb stays")
	var before := will.get_aim()
	for k in 20:
		_drag(3, fire.spot + Vector2(-12.0 * k, -3.0 * k))
		await _tour.wait(0.05)
	_tour.expect(will.get_aim().distance_to(before) > 5.0, "sliding, it leads the ray %.0f m" % will.get_aim().distance_to(before))
	_tour.expect(will.get_weapon_state() == MachinePlayer.Weapon.FIRING, "which goes on burning")
	_finger(3, fire.spot + Vector2(-228.0, -57.0), false)
	_tour.expect(await _tour.until(func() -> bool: return will.get_weapon_state() == MachinePlayer.Weapon.COOLING, 5.0), "and ends when the thumb leaves")
	var shown := pad.get_button(&"fire").share
	_tour.expect(shown > 0.0 and shown < 1.0, "the button shows the rest (%.2f)" % shown)
	Input.emulate_touch_from_mouse = false


func _touch(pad: UiTouch, id: StringName) -> void:
	var at := pad.get_button(id).spot
	_finger(5, at, true)
	await _tour.wait(0.08)
	_finger(5, at, false)
	await _tour.wait(0.08)


func _finger(index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _on_glass(at)
	event.pressed = down
	Input.parse_input_event(event)


func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _on_glass(at)
	Input.parse_input_event(event)


## From the coordinates of the pad to those of the screen.
func _on_glass(at: Vector2) -> Vector2:
	return _tour.get_viewport().get_final_transform() * at
