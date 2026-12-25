extends FingerCase
## The pages on a phone: everything can be reached with one finger, nothing is too
## small or outside the glass, and the app may be interrupted at any time.

const SCREENS: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(2520, 1080), Vector2i(1920, 1440)]
const SAVED := "user://test_session.dat"

var _usual := SavedSession.path


func before_each() -> void:
	UiDevice.use(PlayerControls.Device.TOUCH)
	SavedSession.path = SAVED
	SavedSession.clear()


func after_each() -> void:
	SavedSession.clear()
	SavedSession.path = _usual
	await stop()


func _settle(frames := 26) -> void:
	for i in frames:
		await get_tree().process_frame


func _middle(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _entry(page: Node, caption: String) -> UiEntry:
	for node in page.find_children("*", "UiEntry", true, false):
		if (node as UiEntry).caption == caption and (node as UiEntry).is_visible_in_tree():
			return node
	return null


func _press(page: Node, caption: String) -> void:
	var entry := _entry(page, caption)
	check(entry != null, "there is an entry \"%s\"" % caption)
	if entry:
		await poke(_middle(entry))
		await _settle()


## Every page on every screen: words large enough, targets as wide as a thumb,
## nothing under a camera hole or the bar at the bottom.
func test_pages_fit_every_glass() -> void:
	await start(&"free_roam")
	var by_foot := {"people": 400, "evacuated": 120, "warned": 60, "taken": 20, "time": 900.0, "distance": 5200.0, "readings": 2, "readings_total": 3, "times_taken": 1}
	var by_machine := {"people": 1400, "evacuated": 1120, "warned": 660, "taken": 120, "left": 160, "time": 4900.0, "distance": 15200.0, "steps": 1382, "houses": 12, "burnt": 48, "others": 2}
	SavedSession.write({"chapter": "storm", "weather": {"hour": 15.7}})
	for glass in SCREENS:
		UiSafe.margins = Vector4(100, 0, 60, 50)
		var box := SubViewport.new()
		box.size = glass
		box.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(box)
		var stack := UiStack.new()
		stack.set_process(false)
		box.add_child(stack)
		var map := UiMap.new()
		map.setup(hud().knowledge, hud().objective)
		var question := UiQuestion.new()
		var pages: Array[UiScreen] = [UiHome.new(), UiModes.new(), UiChapters.new(), UiCredits.new(), UiPause.new(), map, UiCapture.new(), UiResults.new(), UiReport.new(), question]
		var march := UiResults.new()
		for id: StringName in UiSettings.PAGES.slice(0, -1):
			var settings := UiSettings.new()
			settings.start_page = id
			pages.append(settings)
		pages.append(march)
		for page in pages:
			Game.outcome = &"done" if page == march else &"escaped"
			Game.stats = by_machine if page == march else by_foot
			stack.push(page)
			if page == question:
				question.ask("Begin a new day?", "You left one unfinished: The Emergence, 16:24. It will be lost.", "Keep it", "Begin anew", Callable())
			await _settle(3)
			_measure(page, Rect2(Vector2.ZERO, glass), "%s at %d x %d" % [page.get_script().get_global_name(), glass.x, glass.y])
			stack.pop()
		box.queue_free()
		await get_tree().process_frame


func _measure(page: UiScreen, glass: Rect2, what: String) -> void:
	var free := UiSafe.area(glass.size).grow(1.0)
	for node in page.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		var name_ := "%s: %s" % [what, control.accessibility_name if not control.accessibility_name.is_empty() else str(control.get_class())]
		if control is Label:
			check((control as Label).get_theme_font_size(&"font_size") >= 36, "%s is large enough to read" % (control as Label).text)
			name_ = "%s: \"%s\"" % [what, (control as Label).text.left(30)]
		elif control is BaseButton or control is UiRow:
			check(control.size.y >= 146.0 and control.size.x >= 116.0, "%s is as large as a thumb (%s)" % [name_, control.size])
		else:
			continue
		var in_list := false
		var parent := control.get_parent()
		while parent and parent != page:
			in_list = in_list or parent is ScrollContainer
			parent = parent.get_parent()
		var rect := control.get_global_rect()
		if in_list:
			rect = Rect2(rect.position.x, free.position.y + 2.0, rect.size.x, 2.0)
		check(rect.size == Vector2.ZERO or free.encloses(rect), "%s stays on the glass (%s in %s)" % [name_, rect, free])


func test_lists_follow_the_finger() -> void:
	await start(&"free_roam")
	var stack := hud().stack
	await tap(&"pause")
	var settings := (hud().get(&"_pause") as UiPause).settings
	settings.start_page = &"graphics"
	stack.push(settings)
	UiDevice.use(PlayerControls.Device.TOUCH)
	await _settle()
	var scroll: UiScroll = settings.get(&"_scroll")
	var rows: Dictionary = settings.get(&"_rows")
	var row: UiRow = rows[&"auto_resolution"]
	var before: bool = Settings.gfx(&"auto_resolution")
	var on_arrow := row.get_global_rect().position + row.value_area().position + Vector2(row.value_area().size.x - 30.0, row.size.y * 0.5)
	# Pull the list with the finger on an arrow: the list moves, the value does not.
	await touch(0, on_arrow)
	await slide(0, on_arrow - Vector2(0, 260), 10)
	check_near(scroll.scroll_vertical, 260.0, 30.0, "the list went along with the finger")
	var at := scroll.scroll_vertical
	await lift(0)
	await _settle(10)
	check(scroll.scroll_vertical > at + 20, "and glides on after a flick (%d to %d)" % [at, scroll.scroll_vertical])
	await _settle(200)
	check_eq(Settings.gfx(&"auto_resolution"), before, "nothing was changed by it")
	scroll.scroll_vertical = 0
	await _settle(4)
	# A tap on the arrow does change it.
	on_arrow = row.get_global_rect().position + row.value_area().position + Vector2(row.value_area().size.x - 30.0, row.size.y * 0.5)
	await poke(on_arrow)
	check(Settings.gfx(&"auto_resolution") != before, "a tap changes the value")
	Settings.set_value(&"graphics", &"auto_resolution", before)
	# A pull to the side moves a slider and not the list.
	settings.show_page(&"touch")
	await _settle(4)
	var slider: UiRow = (settings.get(&"_rows") as Dictionary)[&"touch_size"]
	var left := slider.get_global_rect().position + slider.value_area().position + Vector2(60.0, slider.size.y * 0.5)
	var was := float(Settings.get_value(&"controls", &"touch_size"))
	await touch(0, left)
	await slide(0, left + Vector2(330, 12), 10)
	await lift(0)
	check(float(Settings.get_value(&"controls", &"touch_size")) != was, "a pull to the side moves the slider")
	check_eq(scroll.scroll_vertical, 0, "while the list stays")
	Settings.set_value(&"controls", &"touch_size", was)


func test_map_by_finger() -> void:
	await start(&"free_roam")
	await _settle()
	await poke(button(&"map").spot)
	await _settle()
	var map := hud().stack.top() as UiMap
	check(map != null, "the button opens the map")
	if map == null:
		return
	await _settle(40)
	var from: Vector2 = map.get(&"_centre")
	var scale_: float = map.get(&"_scale")
	await touch(0, Vector2(1100, 600))
	await slide(0, Vector2(1000, 550), 6)
	check(((map.get(&"_centre") as Vector2) - from).distance_to(Vector2(100, 50) * scale_) < 2.0, "the sheet goes along with the finger")
	await touch(1, Vector2(1200, 550))
	await slide(1, Vector2(1400, 550), 6)
	check_near(map.get(&"_scale"), scale_ * 0.5, scale_ * 0.06, "two fingers apart come closer")
	await lift(0)
	await lift(1)
	for sign_: Node in map.find_children("*", "UiSignButton", true, false):
		var one := sign_ as UiSignButton
		if one.sign_ == &"back":
			continue
		var closer: float = map.get(&"_goal_scale")
		await poke(_middle(one))
		await _settle(4)
		match one.sign_:
			&"plus":
				check(float(map.get(&"_goal_scale")) < closer, "plus comes closer")
			&"minus":
				check(float(map.get(&"_goal_scale")) > closer, "minus goes back")
			&"here":
				check((map.get(&"_centre") as Vector2).distance_to(Vector2(player.global_position.x, player.global_position.z)) < 1.0, "the cross finds the player")
	var back := map.find_children("*", "UiSignButton", true, false)[0] as UiSignButton
	if hud().stack.top() == map:
		await poke(_middle(back))
		await _settle()
	check_eq(hud().stack.depth(), 0, "the arrow at the top closes it")
	check(player.can_move, "and the player walks again")


func test_photo_mode_by_thumbs() -> void:
	await start(&"free_roam")
	hud().stack.push(hud().get(&"_photo"))
	await _settle()
	var photo := hud().stack.top() as UiPhoto
	var signs: Dictionary = photo.get(&"_signs")
	var camera := get_viewport().get_camera_3d()
	var from := camera.global_transform
	await touch(0, Vector2(300, 800))
	await slide(0, Vector2(300, 690), 6)
	await touch(1, Vector2(1200, 400))
	await slide(1, Vector2(1400, 400), 6)
	await _settle(20)
	check(camera.global_position.distance_to(from.origin) > 0.2, "one thumb flies")
	check(camera.global_basis.z.angle_to(from.basis.z) > 0.1, "the other one looks around at the same time")
	await lift(0)
	var wide := camera.fov
	await touch(2, Vector2(1300, 700))
	await slide(2, Vector2(1100, 1000), 6)
	check(camera.fov < wide - 2.0, "two fingers apart come closer")
	await lift(1)
	await lift(2)
	var height := camera.global_position.y
	await touch(0, (signs[&"up"] as UiTouchButton).spot)
	await _settle(20)
	await lift(0)
	check(camera.global_position.y > height + 0.1, "a button flies up")
	await poke((signs[&"close"] as UiTouchButton).spot)
	await _settle()
	check_eq(hud().stack.depth(), 0, "and one gives the game back")
	check(not get_tree().paused and player.can_move, "which goes on")


## The back gesture does what Escape does and never ends a running game.
func test_back_gesture() -> void:
	await start(&"free_roam")
	var back := func() -> void:
		get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	back.call()
	await _settle()
	check(hud().stack.top() is UiPause and get_tree().paused, "from the game to the pause page")
	await _press(hud().stack.top(), "Settings")
	check(hud().stack.top() is UiSettings, "settings are open")
	back.call()
	await _settle()
	check(hud().stack.top() is UiPause, "back from the settings")
	await _press(hud().stack.top(), "Leave for the main menu")
	check(hud().stack.top() is UiQuestion, "leaving asks first")
	back.call()
	await _settle()
	check(hud().stack.top() is UiPause and Game.is_in_session(), "going back means no")
	back.call()
	await _settle()
	check(hud().stack.depth() == 0 and not get_tree().paused, "and once more goes on with the game")


## A phone call in the middle of a run: time stands still and nothing is held.
func test_app_goes_away_and_comes_back() -> void:
	await start(&"storm")
	await touch(0, Vector2(300, 800))
	await slide(0, Vector2(300, 560), 6)
	await seconds(0.3)
	check(player.velocity.length() > 1.0, "running")
	var event := Emergence.primary
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await _settle()
	var at := event.event_time
	check(hud().stack.top() is UiPause and get_tree().paused, "the game waits")
	check(not Input.is_action_pressed(&"sprint") and not Input.is_action_pressed(&"move_forward"), "nothing is held down")
	await _settle(30)
	check_near(event.event_time, at, 0.0001, "the storm does too")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	await _settle()
	check(get_tree().paused, "it does not start again by itself")
	await _press(hud().stack.top(), "Resume")
	check(not get_tree().paused and hud().stack.depth() == 0, "a tap goes on")


func test_menu_offers_the_interrupted_day() -> void:
	var open := func() -> UiMainMenu:
		var menu := (load(Game.MENU_SCENE) as PackedScene).instantiate() as UiMainMenu
		add_child(menu)
		return menu
	var menu: UiMainMenu = open.call()
	await _settle()
	check(_entry(menu.home, "Continue") == null, "nothing to continue without a stored day")
	menu.queue_free()
	await _settle(2)
	SavedSession.write({"chapter": "storm", "weather": {"hour": 15.7}})
	menu = open.call()
	await _settle()
	var entry := _entry(menu.home, "Continue")
	check(entry != null and entry.note == "The Storm, 15:42", "Continue says where it goes on")
	check(entry != null and entry.global_position.x < _entry(menu.home, "Play").global_position.x, "it stands before Play")
	await _press(menu.home, "Play")
	check(menu.stack.top() == menu.modes, "Play asks for the side")
	await _press(menu.modes, "Chapters")
	check(menu.stack.top() == menu.chapters, "and each side shows its chapters")
	await _press(menu.chapters, "The Wait")
	check(menu.stack.top() == menu.chapters, "a finger picks a chapter first")
	check_eq(menu.chapters.get(&"_picked"), &"wait", "it is picked")
	await _press(menu.chapters, "Begin")
	check(menu.stack.top() == menu.question, "beginning anew asks before the stored day is lost")
	await _press(menu.question, "Keep it")
	check(menu.stack.top() == menu.chapters and Game.has_saved_session(), "and keeps it if you say so")
	menu.go_back()
	await _settle()
	check(menu.stack.top() == menu.modes, "the back gesture leads to the sides")
	menu.go_back()
	await _settle()
	menu.go_back()
	await _settle()
	check(menu.stack.top() == menu.question, "the back gesture asks at the first page")
	menu.go_back()
	await _settle()
	check(menu.stack.top() == menu.home, "and going back means stay")
	menu.queue_free()
	await _settle(2)


func test_no_key_names_under_fingers() -> void:
	await start(&"storm")
	for id: StringName in StoryLines.GOALS:
		story().set_goal(id)
		check(not (story().title + story().detail).contains("["), "%s names no key" % id)
	UiDevice.use(PlayerControls.Device.DESK)
	story().set_goal(&"warn")
	check(story().detail.contains("[") or not story().has_people(), "keys are named on a computer")
	UiDevice.use(PlayerControls.Device.TOUCH)
	await _settle(4)
	for page: Node in hud().stack.get_children():
		for hints in page.find_children("*", "UiHints", true, false):
			check(not (hints as UiHints).visible, "no line of keys on %s" % page.get_class())
