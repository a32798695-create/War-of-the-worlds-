extends FingerCase
## Playing with fingers: several at once, lost ones, and the phone taking the
## screen away. Nothing may ever stay pressed.

const STEERING: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump", &"crouch", &"interact", &"binoculars",
]
const THUMB := Vector2(330, 760)
const LOOKING := Vector2(1150, 420)


func before_each() -> void:
	await start(&"free_roam")
	player.place(Vector3(60, Game.world.get_floor_height(60, 92) + 0.05, 92), 0.0)
	UiDevice.use(PlayerControls.Device.TOUCH)
	await seconds(0.5)


func after_each() -> void:
	await stop()


func _pressed() -> String:
	var found := PackedStringArray()
	for action in STEERING:
		if Input.is_action_pressed(action):
			found.append(action)
	return ", ".join(found)


func _all_free(when: String) -> void:
	check_eq(_pressed(), "", "nothing stays pressed after %s" % when)
	check_eq(pad().count_fingers(), 0, "no finger is left over after %s" % when)


func _pace() -> float:
	return player.get_ground_speed()


func test_walk_and_look_at_the_same_time() -> void:
	await touch(0, THUMB)
	await slide(0, THUMB + Vector2(0, -UiTouchStick.RING))
	await seconds(0.8)
	check_near(_pace(), 3.2, 0.25, "a full push walks")
	var yaw := player.view.yaw
	var pitch := player.view.pitch
	await touch(1, LOOKING)
	await slide(1, LOOKING + Vector2(260, 60), 12)
	await seconds(0.2)
	var turned := rad_to_deg(angle_difference(player.view.yaw, yaw))
	check(turned > 15.0 and turned < 60.0, "dragging right turns right while walking (%.1f degrees)" % turned)
	check(player.view.pitch < pitch, "dragging down looks down")
	check_near(_pace(), 3.2, 0.3, "and the walk goes on")
	await slide(0, THUMB + Vector2(0, -UiTouchStick.RING * 0.45))
	await seconds(0.8)
	check(_pace() > 0.7 and _pace() < 1.7, "half a push strolls (%.2f m/s)" % _pace())
	check_eq(player.pace, PlayerBody.Pace.STROLL, "which is quieter")
	await lift(0)
	var still := player.view.yaw
	await slide(1, LOOKING + Vector2(100, 60), 8)
	await seconds(0.3)
	check(player.view.yaw > still + 0.05, "the other finger still looks")
	check(_pace() < 0.05, "and the walk has ended")
	await lift(1)
	_all_free("two fingers")


func test_quick_swipes_turn_further() -> void:
	var turns: Array[float] = []
	for frames: int in [90, 6]:
		var before := player.view.yaw
		await touch(3, LOOKING)
		await slide(3, LOOKING + Vector2(300, 0), frames)
		await lift(3)
		await seconds(0.3)
		turns.append(rad_to_deg(angle_difference(player.view.yaw, before)))
	check(turns[0] > 12.0, "a slow drag aims (%.1f degrees)" % turns[0])
	check(turns[1] > turns[0] * 1.5, "a swipe over the same way turns further (%.1f degrees)" % turns[1])


func test_run_locks_and_a_tap_ends_it() -> void:
	await touch(0, THUMB)
	await slide(0, THUMB + Vector2(0, -UiTouchStick.RING * 1.6))
	check(pad().stick.running, "past the ring the run locks")
	await lift(0)
	await seconds(1.4)
	check_near(_pace(), 6.1, 0.5, "the run goes on without a thumb")
	var jump := button(&"jump").spot
	await touch(1, jump)
	await seconds(0.12)
	check(not player.is_on_floor(), "jumping works in the middle of a run")
	check(Input.is_action_pressed(&"sprint"), "and the run is still on")
	await lift(1)
	await seconds(1.0)
	await poke(Vector2(200, 700))
	await seconds(0.8)
	check(_pace() < 0.05, "a tap on the left ends the run")
	_all_free("a locked run")
	await touch(0, THUMB)
	await slide(0, THUMB + Vector2(0, -UiTouchStick.RING * 1.6))
	await slide(0, THUMB + Vector2(0, -40))
	check(not pad().stick.running, "pulling back ends it as well")
	await lift(0)


func test_finger_over_the_edge_and_canceled() -> void:
	await touch(0, Vector2(90, 700))
	await slide(0, Vector2(-60, 690))
	await lift(0)
	await seconds(0.1)
	_all_free("a finger over the edge")
	var flares := player.tools.flares
	button(&"flare").wanted = true
	button(&"flare").shown = 1.0
	await touch(2, button(&"flare").spot)
	await lift(2, true)
	await seconds(0.1)
	check_eq(player.tools.flares, flares, "a touch taken back by the system throws nothing")
	# The same number again without ever having been lifted.
	await touch(0, THUMB)
	_down.erase(0)
	await touch(0, LOOKING)
	await lift(0)
	await seconds(0.1)
	_all_free("a lost end")


func test_five_fingers() -> void:
	var places: Array[Vector2] = [THUMB, LOOKING, button(&"jump").spot, Vector2(1000, 200), Vector2(150, 300)]
	for i in 5:
		await touch(i, places[i])
	for i in 5:
		await slide(i, places[i] + Vector2(30 * i - 50, -40), 3)
	check_eq(pad().count_fingers(), 5, "all five are followed")
	for i: int in [2, 0, 4, 1, 3]:
		await lift(i)
	await seconds(0.1)
	_all_free("five fingers")


func test_leaving_the_app_with_fingers_down() -> void:
	for what: int in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		await touch(0, THUMB)
		await slide(0, THUMB + Vector2(0, -UiTouchStick.RING * 1.6))
		await touch(1, button(&"crouch").spot)
		get_tree().root.propagate_notification(what)
		await get_tree().process_frame
		_all_free("leaving the app")
		check(get_tree().paused, "the game waits")
		check_eq(hud().stack.depth(), 1, "behind one page")
		# The fingers come off while the page is open.
		await lift(0)
		await lift(1)
		hud().stack.clear()
		await seconds(0.2)
		_all_free("coming back")


func test_rotating_the_phone() -> void:
	for covered: Vector4 in [Vector4(96, 0, 0, 40), Vector4(0, 0, 96, 40)]:
		await touch(0, THUMB)
		UiSafe.pretend = covered
		UiSafe.refresh(get_viewport(), true)
		await get_tree().process_frame
		_all_free("turning the phone")
		await lift(0)
		var free := UiSafe.area(pad().size)
		for id: StringName in UiTouchLayouts.places(UiTouchLayouts.Kind.FOOT, pad().size, covered, 1.0, false):
			if id == &"stick":
				continue
			var one := button(id)
			var box := Rect2(one.spot, Vector2.ZERO).grow(one.radius) if one.words.is_empty() else one.face()
			check(free.encloses(box), "%s is inside the free area with %s covered" % [id, covered])


func test_buttons_keep_apart_at_every_size() -> void:
	for kind: int in UiTouchLayouts.Kind.values():
		for area: Vector2 in [Vector2(1920, 1080), Vector2(2340, 1080), Vector2(2400, 1080), Vector2(2520, 1080), Vector2(1920, 1440)]:
			for grown: float in [0.8, 1.0, 1.3]:
				for left: bool in [false, true]:
					_check_gaps(kind, area, grown, left, false)
	_check_gaps(UiTouchLayouts.Kind.DRIVE, Vector2(2400, 1080), 1.3, false, true)


func _check_gaps(kind: UiTouchLayouts.Kind, area: Vector2, grown: float, left: bool, tilted: bool) -> void:
	var covered := Vector4(90, 0, 40, 40)
	var spots := UiTouchLayouts.places(kind, area, covered, grown, left, tilted)
	var free := Rect2(covered.x, covered.y, area.x - covered.x - covered.z, area.y - covered.y - covered.w)
	for a: StringName in spots:
		var here := Vector2(spots[a].x, spots[a].y)
		if a != &"stick" or not tilted:
			check(free.encloses(Rect2(here, Vector2.ZERO).grow(spots[a].z)), "%s lies on the free glass at %s, size %.1f" % [a, area, grown])
		for b: StringName in spots:
			if a >= b or a in [&"use", &"ride"] or b in [&"use", &"ride"] or (tilted and &"stick" in [a, b]):
				continue
			var gap := here.distance_to(Vector2(spots[b].x, spots[b].y)) - spots[a].z - spots[b].z
			check(gap > 4.0, "%s and %s do not touch at %s, size %.1f (%.0f)" % [a, b, area, grown, gap])


func test_glasses_by_tap_hold_and_pinch() -> void:
	var glasses := button(&"glasses").spot
	await poke(glasses)
	await seconds(0.5)
	check(player.view.zoom > 0.9, "a tap raises the glasses")
	var before := player.view.magnification
	await touch(1, LOOKING)
	await touch(2, LOOKING + Vector2(120, 0))
	await slide(2, LOOKING + Vector2(420, 0))
	check(player.view.magnification > before + 0.3, "spreading two fingers brings things closer")
	await slide(2, LOOKING + Vector2(60, 0))
	check(player.view.magnification < before + 0.2, "and closing them takes it back")
	await lift(1)
	await lift(2)
	await poke(glasses)
	await seconds(0.5)
	check(player.view.zoom < 0.1, "the next tap lowers them")
	await touch(1, glasses)
	await seconds(0.7)
	check(player.view.zoom > 0.9, "holding raises them too")
	await lift(1)
	await seconds(0.5)
	check(player.view.zoom < 0.1, "until the finger leaves")
	_all_free("the glasses")


func test_tools_show_when_they_are_of_use() -> void:
	await seconds(0.3)
	for id: StringName in [&"lamp", &"flare", &"shout", &"drink", &"use"]:
		check(not button(id).wanted, "%s stays away on a quiet day" % id)
	for id: StringName in [&"jump", &"crouch", &"glasses", &"map", &"pause"]:
		check(button(id).wanted, "%s is there" % id)
	Game.weather.set_time_of_day(23.5)
	await seconds(0.6)
	check(button(&"lamp").wanted and button(&"flare").wanted, "lamp and flares come with the dark")
	await poke(button(&"lamp").spot)
	check(player.tools.light_on, "the lamp button switches the lamp")
	player.tools.flares = 1
	await poke(button(&"flare").spot)
	await seconds(0.3)
	check_eq(player.tools.flares, 0, "the flare flies")
	check(not button(&"flare").wanted, "and without flares there is no button")
	player.stamina = 0.2
	await seconds(0.2)
	check(button(&"drink").wanted, "water is offered to the breathless")


func test_action_button_says_what_it_does() -> void:
	var gauge: StoryGauge = story().gauges[0]
	var at := gauge.global_position
	player.place(Vector3(at.x, at.y + 0.1, at.z + 1.8), 0.0)
	await seconds(0.6)
	var use := button(&"use")
	check(use.wanted and use.words == "Read the gauge", "the button names the action (%s)" % use.words)
	await touch(4, use.face().get_center())
	await seconds(1.0)
	check(use.share > 0.05, "it shows how far the reading is")
	await seconds(StoryGauge.HOLD)
	await lift(4)
	check(gauge.is_done(), "holding it reads the gauge")
	_all_free("a reading")


func test_keys_hide_the_controls_and_a_touch_brings_them_back() -> void:
	await poke(LOOKING)
	await seconds(0.6)
	check(pad().visible, "fingers see the controls")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F9
	key.pressed = true
	Input.parse_input_event(key)
	await seconds(1.0)
	check(not UiDevice.is_touch() and not pad().visible, "a key hides them")
	await touch(0, THUMB)
	await slide(0, THUMB + Vector2(0, -UiTouchStick.RING))
	await seconds(0.8)
	check(_pace() > 2.5, "the first touch already walks")
	await lift(0)


func test_buttons_reach_the_pages() -> void:
	await poke(button(&"map").spot)
	await seconds(0.3)
	check(hud().stack.top() is UiMap, "the map button opens the map")
	hud().stack.clear()
	await seconds(0.3)
	await poke(button(&"pause").spot)
	await seconds(0.3)
	check(hud().stack.top() is UiPause, "the pause button opens the menu")
	check(not pad().is_active(), "the thumbs do not steer below a page")
