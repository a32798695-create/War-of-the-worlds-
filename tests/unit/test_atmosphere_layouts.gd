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
	for key: StringName in [&"drive_controls", &"tilt_zero", &"lessons"]:
		Settings.set_value(&"controls", key, Settings.DEFAULTS[&"controls"][key])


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
	await seconds(0.15)
	var first := Input.get_action_strength(&"steer_left")
	await seconds(0.6)
	var later := Input.get_action_strength(&"steer_left")
	check(first > 0.05 and first < 0.5, "a touch steers a little (%.2f)" % first)
	check_near(later, 1.0, 0.02, "resting on the arrow steers more and more")
	await slide(0, home + Vector2(130, 0), 4)
	await seconds(0.2)
	check(Input.get_action_strength(&"steer_right") > 0.1 and not Input.is_action_pressed(&"steer_left"), "sliding over steers the other way")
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
	await lift(0)
	for lesson: UiLessons.Lesson in [UiLessons.Lesson.RAY, UiLessons.Lesson.HORN]:
		check(UiLessons.is_learned(lesson), "who has done it needs no lesson")
	check(not UiLessons.is_learned(UiLessons.Lesson.GAZE) or not UiLessons.is_learned(UiLessons.Lesson.WALK), "the lessons of the others stay")


## A machine that does not obey before it is awake.
class Sleeper:
	extends MachinePlayer
	var awake := false

	func is_in_control() -> bool:
		return awake


## With keys a row of signs shows what the machine can do, but only while somebody steers it.
func test_the_row_of_keys_waits_for_the_machine() -> void:
	Game.choose_mode(Game.Mode.TRIPOD)
	await start(&"quiet")
	UiDevice.use(PlayerControls.Device.DESK)
	var leader := Game.player as MachinePlayer
	for i in 40:
		if leader.is_in_control():
			break
		await seconds(0.5)
	await seconds(0.1)
	var row := screen().find_children("*", "UiPowers", true, false)[0] as UiPowers
	check(leader.is_in_control() and row.visible, "a machine that obeys has its row of keys")
	var sleeper := Sleeper.new()
	row.player = sleeper
	row.update(0.1)
	check(not row.visible, "one that still wakes, or walks away at the end, has none")
	sleeper.awake = true
	row.update(0.1)
	check(row.visible, "until somebody steers it")
	UiDevice.use(PlayerControls.Device.TOUCH)
	row.update(0.1)
	check(not row.visible, "and fingers have buttons instead")
	row.player = leader
	sleeper.free()


## Steps and the ray are felt in the hand, as pulses with pauses and never as a hum; who switched it off
## feels nothing.
func test_the_hand_feels_the_machine() -> void:
	Game.choose_mode(Game.Mode.TRIPOD)
	await start(&"quiet")
	var leader := Game.player as MachinePlayer
	for i in 40:
		if leader.is_in_control():
			break
		await seconds(0.5)
	var buzz := screen().find_children("*", "UiBuzz", true, false)[0] as UiBuzz
	var felt: Array[Vector2] = []
	var clock := [0.0]
	buzz.motor = func(length: float, force: float) -> void:
		felt.append(Vector2(clock[0], length))
		check(force > 0.0 and force <= 1.0, "a force the motor knows (%.2f)" % force)
	var walk := func(length: float) -> void:
		for i in int(length * 60.0):
			await get_tree().physics_frame
			clock[0] += 1.0 / 60.0
	await walk.call(2.0)
	felt.clear()
	Input.action_press(&"machine_forward")
	await walk.call(8.0)
	Input.action_release(&"machine_forward")
	check(felt.size() >= 3, "its own steps are felt (%d in 8 s)" % felt.size())
	await walk.call(3.0)
	felt.clear()
	screen().find_children("*", "UiTouch", true, false)[0].call(&"send", &"machine_fire", true)
	await walk.call(5.0)
	screen().find_children("*", "UiTouch", true, false)[0].call(&"send", &"machine_fire", false)
	check(felt.size() >= 6, "the ray beats (%d in 5 s)" % felt.size())
	for i in range(1, felt.size()):
		var gap := felt[i].x - felt[i - 1].x
		check(gap > felt[i - 1].y * 1.9 and gap > 0.15, "with a pause after each beat (%.2f s after %.2f s)" % [gap, felt[i - 1].y])
	Settings.set_value(&"controls", &"vibration", false)
	felt.clear()
	Input.action_press(&"machine_forward")
	await walk.call(4.0)
	Input.action_release(&"machine_forward")
	check(felt.is_empty(), "switched off nothing is felt")
	Settings.set_value(&"controls", &"vibration", true)


## The page about the controls names every button of every layout.
func test_the_guide_explains_every_button() -> void:
	for kind: UiTouchLayouts.Kind in UiTouchLayouts.Kind.values():
		var told: Array = (UiTouchGuide.WORDS[kind] + UiTouchGuide.EVERYWHERE).map(func(line: Array) -> StringName: return line[0])
		var parts: Dictionary = UiTouchLayouts.PARTS[kind]
		for id: StringName in parts:
			var part: UiTouchLayouts.Part = parts[id]
			check(told.has(part.sign_) or part.action == &"interact", "%s is explained" % id)
		for id: StringName in UiTouchLayouts.EDGE:
			check(told.has((UiTouchLayouts.EDGE[id] as UiTouchLayouts.Part).sign_), "%s is explained" % id)


## Choosing to steer by tilting takes the way the phone is held as straight on.
func test_settings_for_the_driver() -> void:
	UiDevice.use(PlayerControls.Device.TOUCH)
	var stack := UiStack.new()
	add_child(stack)
	var page := UiSettings.new()
	page.start_page = &"touch"
	stack.push(page)
	await get_tree().process_frame
	UiTouchWheel.pretend_tilt = 11.0
	var rows: Dictionary = page.get(&"_rows")
	check(rows.has(&"drive_controls") and rows.has(&"steer_speed"), "the driver finds his settings under Touch")
	(rows[&"drive_controls"] as UiChoice)._step(-1)
	check_eq(int(Settings.get_value(&"controls", &"drive_controls")), int(UiTouchWheel.Way.TILT), "tilting is chosen")
	check_near(float(Settings.get_value(&"controls", &"tilt_zero")), 11.0, 0.01, "and straight on is where the phone was")
	page.show_page(&"camera")
	await get_tree().process_frame
	rows = page.get(&"_rows")
	for key: StringName in [&"human_view", &"drive_view", &"machine_view", &"human_distance", &"drive_distance", &"machine_distance"]:
		check(rows.has(key), "%s stands on the page of the camera" % key)
	stack.queue_free()
	await get_tree().process_frame


## A driver and a machine are told the first steps, each once.
func test_first_lessons_of_the_driver_and_the_machine() -> void:
	await _drive()
	var lessons := screen().get(&"_lessons") as UiLessons
	await seconds(2.2)
	check_eq(int(lessons.get(&"_current")), int(UiLessons.Lesson.GO), "the pedal comes first")
	await touch(1, button(&"go").spot)
	await seconds(1.4)
	await lift(1)
	check(UiLessons.is_learned(UiLessons.Lesson.GO), "a driver learns to drive")
	await seconds(2.0)
	check_eq(int(lessons.get(&"_current")), int(UiLessons.Lesson.STEER), "then to steer")
	await touch(0, pad().stick.home + Vector2(120, 0))
	await seconds(0.8)
	await lift(0)
	check(UiLessons.is_learned(UiLessons.Lesson.STEER), "and has learnt it")
	await seconds(1.6)
	check_eq(int(lessons.get(&"_current")), -1, "nothing more to say")
