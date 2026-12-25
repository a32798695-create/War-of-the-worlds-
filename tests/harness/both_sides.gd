class_name BothSides
extends Node
## Plays the whole game with nothing but fingers on the glass, as somebody does who has just installed
## it: from the main menu to the people's side, into a house and up its stairs, into a car, along the
## road and out again, back to the menu, over to the machine with all its weapons, and back again to
## go on with both days where they were left. Use through tools/common/both_sides.sh.
##
## Options: --acts=people,house,car,machine,again (default: all, in this order); with a screen also
## --pictures=/abs/folder. Every line of the result begins with SIDES.

## Pixels of the design a thumb slides to turn the view by one radian; measured as it goes.
const SLIDE := 420.0
## A cottage beside the start, with the way through it in its own frame, and a car near by.
const COTTAGE := 6099
const CAR := 6123

var hand: Fingers
var people: BothSidesPeople
var machine: BothSidesMachine

var _acts: PackedStringArray = ["people", "house", "car", "machine", "again"]
var _pictures := ""
var _shots := 0
var _checks := 0
var _faults := PackedStringArray()
var _drawn := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	# Nobody's own choices are read or changed, and no interrupted day is lost.
	Settings.path = "user://tool_settings.cfg"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--acts="):
			_acts = argument.get_slice("=", 1).split(",")
		elif argument.begins_with("--pictures=") and DisplayServer.get_name() != "headless":
			_pictures = argument.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(_pictures)
	Settings.set_quality(Settings.Quality.MEDIUM)
	Settings.set_value(&"graphics", &"auto_resolution", false)
	Engine.max_physics_steps_per_frame = 64
	# The scenes come and go; this stays.
	get_tree().current_scene = null
	if not _pictures.is_empty():
		await ViewPoint.first_frame(self)
		ViewPoint.draw(false)
	hand = Fingers.new(self)
	people = BothSidesPeople.new(self)
	machine = BothSidesMachine.new(self)
	get_tree().change_scene_to_file(Game.MENU_SCENE)
	await wait(2.0)
	hand.wake()
	for act in _acts:
		say("--- %s" % act)
		await call(&"_act_" + act)
	say("%d checks, %d faults" % [_checks, _faults.size()])
	for fault in _faults:
		say("fault: %s" % fault)
	print("SIDES %s" % ("WELL" if _faults.is_empty() else "NOT WELL"))
	get_tree().quit(0 if _faults.is_empty() else 1)


# --- The acts ------------------------------------------------------------------------------------------------

func _act_people() -> void:
	await _choose_side(Game.Mode.HUMAN)
	await hand.tap_words("Chapters")
	await wait(0.8)
	await hand.tap_words("Free Roam")
	await wait(0.4)
	await picture("chapters")
	await _begin("Begin")
	expect(Game.player is PlayerBody, "one plays a person")
	await people.first_steps()


func _act_house() -> void:
	if not Game.is_in_session():
		await _act_people()
	await people.visit(COTTAGE)


func _act_car() -> void:
	if not Game.is_in_session():
		await _act_people()
	await people.drive(CAR)
	await _leave_for_menu()


func _act_machine() -> void:
	await _choose_side(Game.Mode.TRIPOD)
	await hand.tap_words("Chapters")
	await wait(0.8)
	await hand.tap_words("The March")
	await wait(0.4)
	await _begin("Begin")
	expect(Game.player is MachinePlayer, "one is a machine")
	await machine.play()
	await _leave_for_menu()


## Both interrupted days go on where they were left, and the game remembers whose side it was.
func _act_again() -> void:
	var last := Game.mode
	Settings.save_settings()
	Game.mode = (Game.Mode.HUMAN if last == Game.Mode.TRIPOD else Game.Mode.TRIPOD) as Game.Mode
	Settings.load_settings()
	expect(int(Settings.get_value(&"gameplay", &"mode")) == last, "the side chosen last is remembered")
	Game.mode = int(Settings.get_value(&"gameplay", &"mode")) as Game.Mode
	# Only the sides that were played in this run have a day to go on with.
	for side: Game.Mode in [Game.Mode.TRIPOD, Game.Mode.HUMAN]:
		if not SavedSession.exists(side):
			continue
		if hand.find_words("Play") == null:
			await _leave_for_menu()
		await _choose_side(side)
		await _begin("Continue")
		if side == Game.Mode.TRIPOD:
			await machine.goes_on()
		else:
			await people.goes_on()


func _choose_side(side: Game.Mode) -> void:
	await hand.tap_words("Play")
	await wait(1.2)
	var card := hand.find_control("UiModeCard", func(c: Control) -> bool: return c.accessibility_name == ["HUMAN", "TRIPOD"][side])
	expect(card != null, "the page with the two cards is open")
	if card == null:
		return
	if Game.mode != side:
		await hand.tap_control(card)
		await wait(0.8)
	expect(Game.mode == side, "the side %s is chosen" % card.accessibility_name)
	await picture("cards")


func _begin(word: String) -> void:
	await hand.tap_words(word)
	var ready_ := [false]
	Events.session_ready.connect(func() -> void: ready_[0] = true, CONNECT_ONE_SHOT)
	await wait(0.6)
	if hand.find_words("Begin anew"):
		await hand.tap_words("Begin anew")
	# By the clock on the wall: without a picture a second of play is over in no time.
	var began := Time.get_ticks_msec()
	while not ready_[0] and Time.get_ticks_msec() - began < 240000:
		await get_tree().process_frame
	expect(ready_[0], "the valley is there after %.0f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	# Until the curtain has gone.
	await until(func() -> bool: return get_tree().root.find_children("*", "UiLoading", true, false).is_empty(), 10.0)
	await wait(0.5)


func _leave_for_menu() -> void:
	hand.lift_all()
	await hand.tap_button(&"pause")
	await wait(0.8)
	expect(get_tree().paused, "the game waits")
	await picture("paused")
	await hand.tap_words("Leave for the main menu")
	await wait(0.8)
	await hand.tap_words("Leave")
	expect(await until(func() -> bool: return hand.find_words("Play") != null, 30.0), "back at the main menu")
	await wait(1.0)


# --- What everybody needs --------------------------------------------------------------------------------------

func wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await tick()
		left -= 1.0 / Engine.physics_ticks_per_second


## False when it has not become true within these seconds of play.
func until(done: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		if done.call():
			return true
		await tick()
		left -= 1.0 / Engine.physics_ticks_per_second
	return done.call()


func tick() -> void:
	await get_tree().physics_frame
	if _pictures.is_empty():
		return
	_drawn += 1.0 / Engine.physics_ticks_per_second
	if _drawn > 1.0:
		_drawn = 0.0
		await ViewPoint.draw_empty()


func expect(good: bool, what: String) -> void:
	_checks += 1
	say("%s %s" % ["ok   " if good else "FAULT", what])
	if not good:
		_faults.append(what)


func say(what: String) -> void:
	print("SIDES %s" % what)


func picture(what: String) -> void:
	if _pictures.is_empty():
		return
	ViewPoint.draw(true)
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_pictures.path_join("%02d_%s.png" % [_shots, what]))
	_shots += 1
	ViewPoint.draw(false)
