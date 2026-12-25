extends AtmosphereCase
## Every page opens, can be walked through with keys alone, and closes again
## without ever leaving the focus nowhere.

const PAD := {JOY_BUTTON_DPAD_DOWN: &"ui_down", JOY_BUTTON_A: &"ui_accept", JOY_BUTTON_B: &"ui_cancel"}


func after_each() -> void:
	await stop()


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _settle() -> void:
	for i in 24:
		await get_tree().process_frame


## Walk down through a page and back up; the focus must stay on it.
func _walk(page: UiScreen, what: String, presses := 60) -> void:
	await _settle()
	check(page.is_open and page.visible, "%s is open" % what)
	var seen: Dictionary[Control, bool] = {}
	for action: StringName in [&"ui_down", &"ui_up"]:
		for i in presses:
			var here := _focus()
			if here == null or not page.is_ancestor_of(here):
				check(false, "%s lost the focus after %d x %s" % [what, i, action])
				return
			seen[here] = true
			await tap(action)
	check(not seen.is_empty(), "%s has something to press" % what)


func test_main_menu_pages() -> void:
	var menu := (load(Game.MENU_SCENE) as PackedScene).instantiate()
	add_child(menu)
	await _settle()
	var stack: UiStack = menu.find_children("*", "UiStack", true, false)[0] if not menu.find_children("*", "UiStack", true, false).is_empty() else null
	check(stack != null, "the menu keeps its pages in a stack")
	if stack == null:
		menu.queue_free()
		return
	var home := stack.top()
	await _walk(home, "home", 6)
	await tap(&"ui_cancel")
	await _settle()
	check_eq(stack.top(), home, "home cannot be closed")
	# Open each entry of the first page in turn, except the one that quits.
	var entries := home.find_children("*", "UiEntry", true, false)
	check(entries.size() >= 5, "Play, Settings, Controls, Credits, Exit")
	for node: Node in entries:
		var entry := node as UiEntry
		if entry.caption.contains("Exit") or not entry.is_visible_in_tree():
			continue
		entry.grab_focus()
		await tap(&"ui_accept")
		await _settle()
		check(stack.depth() == 2, "%s opens a page" % entry.caption)
		var page := stack.top()
		if page != home:
			await _walk(page, entry.caption, 40)
			await tap(&"ui_cancel")
			await _settle()
		check_eq(stack.top(), home, "%s closes again" % entry.caption)
		check_eq(_focus(), entry, "the focus returns to %s" % entry.caption)
	menu.queue_free()
	await _settle()


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame


func _copy_report(page: UiReport) -> void:
	var words := (page.get(&"_words") as Label).text
	check(words.length() > 40 and words == Game.report.text(), "the report says something: %s" % words.left(60))
	var button := page.get(&"_copy") as UiEntry
	check_eq(_focus(), button, "the button to copy has the focus")
	await tap(&"ui_accept")
	check_eq(button.caption, "Copied", "it says that it worked")
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		check_eq(DisplayServer.clipboard_get(), words, "the clipboard holds the report")
	for i in 150:
		await get_tree().process_frame
	check_eq(button.caption, "Copy", "and offers it again")


func test_settings_pages_change_and_keep_focus() -> void:
	await start(&"free_roam")
	var stack := hud().stack
	await tap(&"pause")
	await _settle()
	var settings := (hud().get(&"_pause") as UiPause).settings
	stack.push(settings)
	await _settle()
	for id: StringName in UiSettings.PAGES.slice(0, -1):
		check_eq(settings.get(&"_page"), id, "the page turned")
		await _walk(settings, "settings page %s" % id, 30)
		await _key(KEY_E)
		await _settle()
	# After the last one comes the report, which lies on top of the settings.
	var report := stack.top() as UiReport
	check(report != null, "the report opens above the settings")
	if report:
		await _copy_report(report)
		await tap(&"ui_cancel")
		await _settle()
	check_eq(stack.top(), settings, "and leads back to them")
	check_eq(settings.get(&"_page"), &"gameplay", "to the page before it")
	var before := float(Settings.gfx(&"fov"))
	Settings.set_value(&"graphics", &"fov", before + 5.0)
	check_near(Settings.gfx(&"fov"), before + 5.0, 0.01, "a value changes at once")
	Settings.set_value(&"graphics", &"fov", before)
	await tap(&"ui_cancel")
	await _settle()
	check(stack.top() is UiPause, "back at the pause page")
	await tap(&"ui_cancel")
	await _settle()
	check_eq(stack.depth(), 0, "back in the game")
	check(not get_tree().paused, "which goes on")


func test_pause_stops_the_world() -> void:
	await start(&"storm")
	var event := Emergence.primary
	await tap(&"pause")
	await _settle()
	check(get_tree().paused, "paused")
	check(not player.can_move, "the player stands still")
	var at := event.event_time
	var hour := Game.weather.get_time_of_day()
	await _walk(hud().stack.top(), "pause", 10)
	check_near(event.event_time, at, 0.0001, "the storm waits")
	check_near(Game.weather.get_time_of_day(), hour, 0.0001, "so does the clock")
	await tap(&"pause")
	await _settle()
	check(not get_tree().paused and player.can_move, "the same key goes on")


func test_map_does_not_stop_the_world() -> void:
	await start(&"invasion")
	await tap(&"map")
	await _settle()
	check(hud().stack.depth() == 1 and not get_tree().paused, "the map is open and time runs")
	check(not player.can_move, "nobody walks while reading it")
	check(_focus() != null, "it has the focus")
	check(get_viewport().disable_3d, "nobody draws the valley behind the sheet")
	await tap(&"map")
	check(not get_viewport().disable_3d, "it is there again at once")
	await _settle()
	check(hud().stack.depth() == 0 and player.can_move, "the same key closes it")
	await tap(&"map")
	await _settle()
	for i in 6:
		player.expose(0.2, null)
		await seconds(0.1)
	check_eq(hud().stack.depth(), 0, "the beam makes the player put it away")


func test_names_on_the_map_leave_each_other_room() -> void:
	await start(&"free_roam")
	await tap(&"map")
	await _settle()
	var map := hud().stack.top() as UiMap
	var marks := map.find_children("*", "UiMapMarks", true, false)[0] as UiMapMarks
	for zoom: float in [0.6, 1.0, 1.6, 2.6, 4.0, 6.0]:
		for middle: Vector2 in [Vector2(-200, 430), Vector2(1000, -600), Vector2(2700, 200)]:
			map.set(&"_goal_scale", zoom)
			map.set(&"_scale", zoom)
			map.set(&"_centre", middle)
			for frame in 3:
				await get_tree().process_frame
			var names: Array[Array] = marks.get(&"_names")
			var boxes: Array[Rect2] = []
			for name_ in names:
				var high := UiStyle.font_size(name_[0])
				boxes.append(Rect2(name_[1] - Vector2(0, high * 0.5), Vector2(UiStyle.text_width(name_[0], name_[2]), high)))
			for i in boxes.size():
				for k in i:
					check(not boxes[i].intersects(boxes[k]), "%s lies on %s at %.1f metres per pixel" % [names[i][2], names[k][2], zoom])
	await tap(&"map")
	await _settle()


## Who leaves a car finds it on the map, also after a break; who takes it again does not.
func test_cars_that_were_left_stand_on_the_map() -> void:
	await start(&"free_roam")
	var knowledge := hud().knowledge
	var cars: Array[Node3D] = []
	for i in 5:
		var car := Node3D.new()
		add_child(car)
		car.global_position = player.global_position + Vector3(30.0 * (i + 1), 0.0, 20.0)
		cars.append(car)
	await tap(&"map")
	await _settle()
	var map := hud().stack.top() as UiMap
	var legend := map.find_children("*", "UiMapMarks", true, false)[0].get_parent().find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is UiMapMarks.Legend)[0] as UiMapMarks.Legend
	check(not legend.get(&"_rows").has(&"car"), "no car yet, and nothing about cars in the key")
	await tap(&"map")
	await _settle()
	for car in cars:
		Events.vehicle_left.emit(car)
	check_eq(knowledge.cars.size(), UiKnowledge.CARS, "the latest ones are remembered")
	check(knowledge.cars[-1].is_equal_approx(cars[4].global_position), "the last one last")
	await tap(&"map")
	await _settle()
	check(legend.get(&"_rows").has(&"car"), "now the key explains the sign")
	await tap(&"map")
	await _settle()
	var later := UiKnowledge.new()
	later.load_state(knowledge.save_state())
	check(later.cars == knowledge.cars, "they are still there after a break")
	Events.vehicle_entered.emit(cars[4])
	check_eq(knowledge.cars.size(), UiKnowledge.CARS - 1, "the one that is driven is not left any more")
	for car in cars:
		car.queue_free()


func test_photo_mode_gives_everything_back() -> void:
	await start(&"free_roam")
	var camera := get_viewport().get_camera_3d()
	await tap(&"photo_mode")
	await _settle()
	check(get_tree().paused, "time stands still")
	check(get_viewport().get_camera_3d() != camera, "a free camera")
	var from := get_viewport().get_camera_3d().global_position
	hold(&"move_back")
	hold(&"jump")
	await _settle()
	hold(&"move_back", false)
	hold(&"jump", false)
	check(get_viewport().get_camera_3d().global_position.distance_to(from) > 0.3, "that flies")
	await tap(&"ui_cancel")
	await _settle()
	check_eq(get_viewport().get_camera_3d(), camera, "the player's own eyes again")
	check(not get_tree().paused and player.can_move, "and time goes on")
	check_eq(hud().stack.depth(), 0, "nothing left open")


func test_gamepad_works_the_menus() -> void:
	await start(&"free_roam")
	var press := func(button: JoyButton) -> void:
		for down: bool in [true, false]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			event.pressed = down
			event.pressure = 1.0 if down else 0.0
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			await get_tree().process_frame
	await press.call(JOY_BUTTON_START)
	await _settle()
	check(UiDevice.is_pad(), "labels switch to the pad")
	check(hud().stack.depth() == 1, "Start opens the pause page")
	var first := _focus()
	await press.call(JOY_BUTTON_DPAD_DOWN)
	check(_focus() != null and _focus() != first, "the cross moves the focus")
	await press.call(JOY_BUTTON_B)
	await _settle()
	check_eq(hud().stack.depth(), 0, "B goes back")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SHIFT
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await get_tree().process_frame
	check(not UiDevice.is_pad(), "and back to keys")
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)


func test_nothing_is_left_behind() -> void:
	await start(&"free_roam")
	for action: StringName in [&"pause", &"map"]:
		await tap(action)
		await _settle()
		await tap(&"ui_cancel")
		await _settle()
	await stop()
	await _settle()
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	await start(&"free_roam")
	await stop()
	await _settle()
	var after := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	check(after <= before, "a session leaves no orphans (%d more)" % int(after - before))


## The motion capture database asks for these two sentences, word for word.
func test_credits_hold_what_was_asked_for() -> void:
	check(UiCredits.TEXT.contains("The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217."), "the sentences of the motion capture database")
	for name_: String in ["Godot Engine", "Jolt Physics", "MakeHuman", "Barlow", "B612", "Wyzowl"]:
		check(UiCredits.TEXT.contains(name_), "%s is named" % name_)
