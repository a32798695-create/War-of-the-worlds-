extends FingerCase
## The three layouts under the thumbs: each comes by itself, and every button does what it shows.

const THUMB := Vector2(330, 760)


## A car that only knows that somebody sits in it.
class Ride:
	extends VehicleProvider
	var sits := Node3D.new()
	var driven := false
	var toggled := 0
	var shows := {"title": "Car", "speed": 11.0, "gear": 2, "revs": 0.5, "lights": false, "handbrake": false, "braking": false, "condition": 1.0, "slip": 0.0}

	func _ready() -> void:
		add_child(sits)

	func get_driven() -> Node3D:
		return sits if driven else null

	func get_dashboard() -> Dictionary:
		return shows if driven else {}

	func toggle_ride() -> bool:
		toggled += 1
		driven = not driven
		return true


## Hears every action that nobody else has used.
class Ears:
	extends Node
	var heard: Array[String] = []

	func _input(event: InputEvent) -> void:
		if event is InputEventAction:
			heard.append("%s %s" % [(event as InputEventAction).action, "down" if event.is_pressed() else "up"])


var ride: Ride
var ears: Ears
var _before: VehicleProvider


func before_each() -> void:
	ears = Ears.new()
	add_child(ears)


func after_each() -> void:
	if _before:
		Game.vehicles = _before
		_before = null
	if is_instance_valid(ride):
		ride.queue_free()
	ears.queue_free()
	await stop()
	Game.choose_mode(Game.Mode.HUMAN)
	UiTouchWheel.pretend_tilt = INF
	Settings.set_value(&"controls", &"drive_controls", 0)


func _walk() -> void:
	await start(&"free_roam")
	player.place(Vector3(60, Game.world.get_floor_height(60, 92) + 0.05, 92), 0.0)
	_before = Game.vehicles
	ride = Ride.new()
	add_child(ride)
	Game.vehicles = ride
	UiDevice.use(PlayerControls.Device.TOUCH)
	await seconds(0.5)


func _drive() -> void:
	await _walk()
	ride.driven = true
	await seconds(0.5)


## Touch a button, look what is pressed meanwhile, and let go.
func _try(id: StringName) -> void:
	var part: UiTouchLayouts.Part = null
	for parts: Dictionary in UiTouchLayouts.PARTS + [UiTouchLayouts.EDGE]:
		if parts.has(id):
			part = parts[id]
	var one := button(id)
	check(one.visible and one.wanted, "%s is on the glass" % id)
	check(maxf(one.radius, 75.0) * 2.0 >= 150.0, "%s is as wide as a thumb" % id)
	ears.heard.clear()
	await touch(0, one.spot)
	await seconds(0.1)
	match part.how:
		UiTouchLayouts.How.HOLD:
			check(Input.is_action_pressed(part.action), "%s holds %s" % [id, part.action])
		UiTouchLayouts.How.SEND:
			check(ears.heard.has("%s down" % part.action), "%s sends %s as long as it is held (%s)" % [id, part.action, ears.heard])
		UiTouchLayouts.How.TAP:
			check(ears.heard.is_empty(), "%s waits until the finger leaves" % id)
	await lift(0)
	await seconds(0.1)
	check(not Input.is_action_pressed(part.action), "%s lets go of %s" % [id, part.action])
	if part.how != UiTouchLayouts.How.HOLD:
		check(ears.heard.has("%s up" % part.action), "%s sends the end of %s" % [id, part.action])


func test_the_car_brings_its_own_buttons() -> void:
	await _walk()
	check_eq(pad().kind, UiTouchLayouts.Kind.FOOT, "somebody on foot has the buttons for walking")
	await touch(0, THUMB)
	await slide(0, THUMB + Vector2(0, -UiTouchStick.RING))
	await seconds(0.2)
	check(Input.is_action_pressed(&"move_forward"), "and walks")
	ride.driven = true
	await seconds(0.4)
	check_eq(pad().kind, UiTouchLayouts.Kind.DRIVE, "in the car those for driving come")
	check(not Input.is_action_pressed(&"move_forward"), "and the walk has ended")
	check(not button(&"jump").wanted and button(&"go").wanted, "jumping makes room for the pedals")
	await lift(0)
	await _try(&"leave")
	check_eq(ride.toggled, 1, "the door sign gets out")
	await seconds(0.4)
	check_eq(pad().kind, UiTouchLayouts.Kind.FOOT, "and the buttons for walking are back")
	check(button(&"jump").wanted and not button(&"go").wanted, "all of them")


func test_every_button_of_the_driver_works() -> void:
	await _drive()
	for id: StringName in UiTouchLayouts.PARTS[UiTouchLayouts.Kind.DRIVE]:
		if id != &"leave":
			await _try(id)
	await _try(&"view")


func test_a_thumb_slides_from_pedal_to_pedal() -> void:
	await _drive()
	await touch(0, button(&"go").spot)
	await seconds(0.1)
	check(Input.is_action_pressed(&"drive_accelerate"), "the thumb accelerates")
	var yaw := Game.view.yaw
	await slide(0, button(&"brake").spot)
	await seconds(0.1)
	check(not Input.is_action_pressed(&"drive_accelerate") and Input.is_action_pressed(&"drive_brake"), "and brakes without leaving the glass")
	check_near(Game.view.yaw, yaw, 0.001, "without turning the view")
	await lift(0)
	check(not Input.is_action_pressed(&"drive_brake"), "nothing stays pressed")


func test_steering_by_arrows() -> void:
	await _drive()
	var home := pad().stick.home
	await touch(0, home + Vector2(-120, 0))
	await wait_physics(2)
	var first := Input.get_action_strength(&"steer_left")
	await seconds(0.6)
	var later := Input.get_action_strength(&"steer_left")
	check(first > 0.2 and first < 0.7, "a touch steers a little (%.2f)" % first)
	check_near(later, 1.0, 0.02, "resting on the arrow steers more and more")
	await slide(0, home + Vector2(130, 0), 4)
	await seconds(0.1)
	check(Input.get_action_strength(&"steer_right") > 0.2 and not Input.is_action_pressed(&"steer_left"), "sliding over steers the other way")
	await lift(0)
	await seconds(0.5)
	check(not Input.is_action_pressed(&"steer_right"), "and the car goes straight on afterwards")


func test_steering_with_the_wheel_and_by_tilting() -> void:
	await _drive()
	Settings.set_value(&"controls", &"drive_controls", 1)
	await seconds(0.2)
	var home := pad().stick.home
	await touch(0, home + Vector2(-190, 0))
	await slide(0, home + Vector2(-150, -120), 6)
	await seconds(0.1)
	var some := Input.get_action_strength(&"steer_right")
	check(some > 0.2 and some < 0.7, "the thumb takes the rim along, clockwise is right (%.2f)" % some)
	await lift(0)
	await seconds(0.5)
	check(not Input.is_action_pressed(&"steer_right"), "the wheel springs back")
	Settings.set_value(&"controls", &"drive_controls", 2)
	UiTouchWheel.pretend_tilt = -14.0
	await seconds(0.8)
	check_near(Input.get_action_strength(&"steer_left"), 0.48, 0.1, "tilting the phone to the left steers left")
	Settings.set_value(&"controls", &"tilt_zero", -14.0)
	await seconds(0.8)
	check(Input.get_action_strength(&"steer_left") < 0.02, "whatever tilt is chosen as straight on")
	check(button(&"brake").spot.x < pad().size.x * 0.5, "the free hand gets the brake")
	await _try(&"brake")
	Settings.set_value(&"controls", &"tilt_zero", 0.0)


func test_every_button_of_the_machine_works() -> void:
	Game.choose_mode(Game.Mode.TRIPOD)
	await start(&"quiet")
	UiDevice.use(PlayerControls.Device.TOUCH)
	var leader := Game.player as MachinePlayer
	check(leader != null, "a machine is played")
	for i in 40:
		if leader.is_in_control():
			break
		await seconds(0.5)
	await seconds(0.5)
	check(leader.is_in_control(), "and obeys")
	check_eq(pad().kind, UiTouchLayouts.Kind.MACHINE, "its buttons came by themselves")
	for id: StringName in UiTouchLayouts.PARTS[UiTouchLayouts.Kind.MACHINE]:
		await _try(id)
	var home := pad().stick.home
	await touch(0, home)
	await slide(0, home + Vector2(0, -UiTouchStick.RING))
	await seconds(0.1)
	check(Input.is_action_pressed(&"machine_forward"), "the stick walks")
	await slide(0, home + Vector2(0, -UiTouchStick.RING * 2.0))
	await lift(0)
	await seconds(0.1)
	check(Input.is_action_pressed(&"machine_forward"), "pushed past the ring it goes on by itself")
	await _try(&"halt")
	check(not Input.is_action_pressed(&"machine_forward"), "until it is told to halt")
	await _try(&"view")
	ears.heard.clear()
	await touch(0, button(&"fire").spot)
	await seconds(0.2)
	screen().step_away()
	await seconds(0.2)
	screen().stack.pop()
	await seconds(0.3)
	check(ears.heard.has("machine_fire up"), "a page that opens takes the finger off the trigger")
	await lift(0)
	for i in 60:
		if leader.get_weapon_state() == MachinePlayer.Weapon.READY:
			break
		await seconds(0.5)
	check_eq(leader.get_weapon_state(), MachinePlayer.Weapon.READY, "and the ray rests again")
	# The engine makes a mouse out of every finger, and the left button of a mouse fires.
	await touch(0, Vector2(1150, 420))
	await seconds(0.3)
	check_eq(leader.get_weapon_state(), MachinePlayer.Weapon.READY, "a finger that only looks around does not fire")
