extends FingerCase
## The page where the side is chosen, with a thumb, with keys and with a gamepad. The choice is
## remembered, and each side has its own chapters and its own interrupted day.

const HUMAN := 0
const TRIPOD := 1

var menu: UiMainMenu
## What the page asked the menu for.
var asked: Array[String] = []


## Of this run alone: other runs at the same time must not write into it.
var _file := "user://test_modes_%d.cfg" % OS.get_process_id()


func before_each() -> void:
	Settings.path = _file
	for side in [HUMAN, TRIPOD]:
		SavedSession.clear(side)
	Game.choose_mode(Game.Mode.HUMAN)
	await _open()


func after_each() -> void:
	await _close()
	for side in [HUMAN, TRIPOD]:
		SavedSession.clear(side)
	Game.choose_mode(Game.Mode.HUMAN)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_file))
	await stop()


func _settle(frames := 40) -> void:
	for i in frames:
		await get_tree().process_frame


func _open() -> void:
	menu = (load(Game.MENU_SCENE) as PackedScene).instantiate() as UiMainMenu
	add_child(menu)
	await _settle(4)
	# Nothing may start a session here: only listen to what the page asks for.
	asked.clear()
	for link: Dictionary in menu.modes.begun.get_connections() + menu.modes.resumed.get_connections():
		(link.signal as Signal).disconnect(link.callable as Callable)
	menu.modes.begun.connect(func(chapter: StringName) -> void: asked.append("begin %s" % chapter))
	menu.modes.resumed.connect(func() -> void: asked.append("resume"))
	menu.stack.push(menu.modes)
	await _settle()


func _close() -> void:
	if is_instance_valid(menu):
		menu.queue_free()
		await _settle(3)


func _card(side: int) -> UiModeCard:
	return menu.modes.get_card(side)


## A free place on the picture of a card, away from its entries.
func _on_picture(side: int) -> Vector2:
	var box := _card(side).get_global_rect()
	return box.position + box.size * Vector2(0.5, 0.25)


func test_a_thumb_takes_a_side() -> void:
	UiDevice.use(PlayerControls.Device.TOUCH)
	await _settle(4)
	check(_card(HUMAN).size.x > _card(TRIPOD).size.x * 1.2, "the chosen side stands larger")
	await poke(_on_picture(TRIPOD))
	await _settle(50)
	check_eq(Game.mode, Game.Mode.TRIPOD, "touching the other card takes its side")
	check(_card(TRIPOD).size.x > _card(HUMAN).size.x * 1.2, "which stands larger now")
	check(asked.is_empty(), "nothing begins yet")
	await poke(_card(TRIPOD).go.get_global_rect().get_center())
	await _settle(4)
	check_eq(asked, ["begin rising"] as Array[String], "Begin starts the machine's first chapter")
	await poke(_card(TRIPOD).chapters.get_global_rect().get_center())
	await _settle()
	check(menu.stack.top() == menu.chapters, "its chapters are one touch away")
	menu.go_back()
	await _settle()
	check(menu.stack.top() == menu.modes, "the back gesture returns to the cards")
	menu.go_back()
	await _settle()
	check(menu.stack.top() == menu.home, "and then to the first page")


func test_keys_and_gamepad_take_a_side() -> void:
	check(_card(HUMAN).go.has_focus(), "the chosen side has the focus")
	await tap(&"ui_right")
	check(_card(HUMAN).chapters.has_focus(), "beside it are the chapters")
	await tap(&"ui_right")
	await _settle(50)
	check_eq(Game.mode, Game.Mode.TRIPOD, "further to the right stands the machine")
	check(_card(TRIPOD).go.has_focus(), "with the focus on what goes on")
	await tap(&"ui_left")
	await _settle(50)
	check_eq(Game.mode, Game.Mode.HUMAN, "to the left the person")
	await tap(&"ui_accept")
	check_eq(asked, ["begin prologue"] as Array[String], "choosing goes on")
	for code: JoyButton in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A]:
		for down: bool in [true, false]:
			var event := InputEventJoypadButton.new()
			event.button_index = code
			event.pressed = down
			Input.parse_input_event(event)
			await _settle(2)
		await _settle(50)
	check_eq(Game.mode, Game.Mode.TRIPOD, "a gamepad walks over to the machine")
	check_eq(asked, ["begin prologue", "begin rising"] as Array[String], "and its lower button goes on")
	await tap(&"ui_cancel")
	await _settle()
	check(menu.stack.top() == menu.home, "going back works")


func test_the_side_is_remembered() -> void:
	menu.modes.choose(TRIPOD)
	await _settle(50)
	Settings.save_settings()
	await _close()
	Settings.set_value(&"gameplay", &"mode", 0)
	Settings.load_settings()
	check_eq(int(Settings.get_value(&"gameplay", &"mode")), TRIPOD, "the settings file knows the side")
	await _open()
	check(_card(TRIPOD).size.x > _card(HUMAN).size.x * 1.2, "the machine stands in front when the menu opens again")
	check(_card(TRIPOD).go.has_focus(), "and has the focus")


func test_each_side_has_its_own_day_and_chapters() -> void:
	await _close()
	SavedSession.write({"chapter": "march", "weather": {"hour": 16.9}}, Game.Mode.TRIPOD)
	await _open()
	check_eq(_card(HUMAN).go.caption, "Begin", "a person begins anew")
	check_eq(_card(TRIPOD).go.caption, "Continue", "the machine goes on with its day")
	check(_card(TRIPOD).go.note.contains("March"), "and says where (%s)" % _card(TRIPOD).go.note)
	menu.modes.choose(TRIPOD)
	await _settle(50)
	_card(TRIPOD).go.pressed.emit()
	check_eq(asked, ["resume"] as Array[String], "Continue goes on")
	menu.stack.push(menu.chapters)
	await _settle(4)
	check_eq(menu.chapters.get(&"_picked"), &"rising", "the machine has its own chapters")
	menu.stack.pop()
	menu.modes.choose(HUMAN)
	await _settle(50)
	menu.stack.push(menu.chapters)
	await _settle(4)
	check_eq(menu.chapters.get(&"_picked"), &"prologue", "and the person has the others")


func _count_loose() -> int:
	return roundi(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


## Whoever leaves the game in the middle of the building must not leave a loose node behind: outside the
## editor the engine crashes over it.
func test_the_town_holds_nothing_loose_while_it_is_built() -> void:
	for i in 900:
		if menu.modes.views.is_showing():
			break
		await get_tree().process_frame
		OS.delay_msec(10)
	# Whatever else is out of the tree while the menu is open.
	var others := _count_loose()
	var stage := (load(UiModeViews.STAGE) as PackedScene).instantiate() as UiModeStage
	stage.by_itself = false
	stage.town.slice = -1.0
	var before := _count_loose()
	menu.add_child(stage)
	var most := 0
	stage.build()
	for i in 900:
		if stage.is_built:
			break
		await get_tree().process_frame
		most = maxi(most, _count_loose())
	check(stage.is_built and stage.town.get_child_count() > 60, "a second evening is built, a little in each picture (%d things)" % stage.town.get_child_count())
	check(before > others and most <= others, "and holds no node that belongs to nobody meanwhile (%d, without it %d, before it was added %d)" % [most, others, before])
	stage.queue_free()
	await _settle(3)


func test_the_living_pictures_wake_and_rest() -> void:
	var views := menu.modes.views
	for i in 900:
		if views.is_showing():
			break
		await get_tree().process_frame
		OS.delay_msec(10)
	check(views.is_showing(), "the evening behind the cards appears")
	await _settle(60)
	check(_card(HUMAN).shown > 0.95 and _card(TRIPOD).shown > 0.95, "on both cards")
	check(Game.weather != menu.backdrop.atmosphere, "its weather is the one that counts now")
	menu.stack.push(menu.chapters)
	await _settle()
	check(Game.weather == menu.backdrop.atmosphere, "behind another page it rests, and the valley of the menu is back")
	menu.stack.pop()
	await _settle()
	check(views.is_showing(), "it comes back with the page")
