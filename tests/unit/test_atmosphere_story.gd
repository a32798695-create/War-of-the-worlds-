extends AtmosphereCase
## The day from the first gauge to both endings, with and without people.


## People who can be counted and warned, without any crowd behind them.
class Townsfolk:
	extends PopulationProvider
	var active := 2400
	var evacuated := 0
	var captured := 0

	func get_initial_count() -> int:
		return 2400

	func get_active_count() -> int:
		return active

	func get_evacuated_count() -> int:
		return evacuated

	func get_captured_count() -> int:
		return captured

	func rally(_position: Vector3, _radius: float) -> int:
		return 40

	func get_hotspots(_max_results := 6) -> Array[Dictionary]:
		return [{"position": Vector3(30, 10, 30), "count": 60}]


func after_each() -> void:
	await stop()


func _look_at(at: Vector3) -> void:
	var to := at - player.get_eye_position()
	player.view.yaw = atan2(-to.x, -to.z)
	player.view.pitch = atan2(to.y, Vector2(to.x, to.z).length())


## Walk up to something and hold the key until it is used.
func _use(thing: Node3D, held: float) -> void:
	var spot := thing.global_position + Vector3(0.4, 0, 1.7)
	spot.y = Game.world.get_floor_height(spot.x, spot.z) + 0.05
	player.place(spot, 0.0)
	_look_at(thing.global_position + Vector3.UP * 0.7)
	await seconds(0.3)
	hold(&"interact")
	await seconds(held)
	hold(&"interact", false)
	await wait_physics(2)


func _step_to(event: EmergenceEvent, phase: EmergenceEvent.Phase) -> void:
	event.skip_to(phase)
	await wait_physics(3)


func _everything_is_written(stage: String) -> void:
	var tale := story()
	check(not tale.title.is_empty(), "%s has a goal" % stage)
	check(not tale.detail.is_empty(), "%s explains its goal" % stage)
	for text: String in [tale.title, tale.detail]:
		check(not text.contains("{") and not text.contains("%"), "%s: no blank left in '%s'" % [stage, text])


func test_from_first_gauge_to_the_road_out() -> void:
	await start(&"prologue")
	var tale := story()
	check_eq(tale.goal, &"readings", "it begins with the gauges")
	check(tale.gauges.size() >= 3, "gauges stand in the valley (%d)" % tale.gauges.size())
	_everything_is_written("the start")
	var goals := tale.get_goals()
	check_eq(goals.size(), 1, "the compass has one place to show")
	await seconds(4.0)
	check(tale.radio.said.size() >= 1, "the desk calls")
	for gauge in tale.gauges:
		check(player.reach != null and not gauge.is_done(), "still to be read")
		await _use(gauge, StoryGauge.HOLD + 0.4)
		check(gauge.is_done(), "%s has been read" % gauge.place)
	check_eq(tale.record.readings, tale.gauges.size(), "readings are counted")
	check_eq(tale.goal, &"green", "then the green")
	check(tale.radio.is_busy(), "the desk answers a reading")
	check_eq(Game.phase, Game.Phase.PROLOGUE, "no storm yet")
	# The storm comes by itself when the time is up.
	session.elapsed = Game.config.prologue_seconds - 0.5
	await seconds(1.0)
	var event := Emergence.primary
	check(event != null, "the event begins without help")
	if event == null:
		return
	_everything_is_written("the storm")
	for phase: int in [EmergenceEvent.Phase.YELLOW_CLOUDS, EmergenceEvent.Phase.LIGHTNING, EmergenceEvent.Phase.WAIT, EmergenceEvent.Phase.EMERGENCE]:
		for way in tale.exits:
			check(not way.is_open and way.get_prompt().is_empty(), "the road is still closed")
		await _step_to(event, phase as EmergenceEvent.Phase)
		_everything_is_written(EmergenceEvent.PHASE_NAMES[phase])
	await _step_to(event, EmergenceEvent.Phase.COMPLETE)
	check_eq(Game.phase, Game.Phase.INVASION, "invasion")
	check_eq(tale.goal, &"leave", "time to leave")
	_everything_is_written("the invasion")
	check(not tale.exits.is_empty() and tale.exits[0].is_open, "the road is open")
	await seconds(3.0)
	check(Game.is_in_session(), "nobody is pushed out")
	await _use(tale.exits[0], 1.7)
	check_eq(Game.phase, Game.Phase.ENDED, "over")
	check_eq(Game.outcome, &"escaped", "outcome")
	check_eq(int(Game.stats.readings), tale.gauges.size(), "the results know the readings")
	check(float(Game.stats.time) > 5.0, "and the time")
	await seconds(2.5)
	check(hud().stack.depth() > 0, "the results are shown")
	check(get_viewport().gui_get_focus_owner() != null, "with something to press")


func test_who_is_done_early_does_not_wait() -> void:
	await start(&"prologue")
	var tale := story()
	player.place(tale.centre() + Vector3(12, 1, 0), 0.0)
	await seconds(StoryDirector.STORM_AFTER_HUM + 3.0)
	check(Emergence.primary == null, "standing on the green alone starts nothing")
	for gauge in tale.gauges:
		gauge.interact(player)
	check_eq(tale.goal, &"green", "every gauge is read")
	await seconds(StoryDirector.STORM_AFTER_HUM - 2.0)
	check(Emergence.primary == null, "a moment to feel the ground hum")
	await seconds(4.0)
	check(Emergence.primary != null, "then the storm, long before the time is up")
	check(session.elapsed < Game.config.prologue_seconds * 0.5, "it is still early")
	check_eq(Game.phase, Game.Phase.STORM, "phase")


func test_taken_twice_then_the_end() -> void:
	await start(&"invasion")
	await seconds(1.0)
	var beam := Node3D.new()
	session.add_child(beam)
	for round_ in 2:
		for i in 26:
			player.expose(0.2, beam)
			await seconds(0.1)
		check(player.exposure.is_taken, "taken")
		await seconds(4.0)
		check(hud().stack.depth() > 0, "a choice is offered")
		check(Game.is_in_session(), "the session waits for it")
		check(not get_tree().paused, "and the world does not stop")
		await tap(&"pause")
		check(hud().stack.depth() > 0, "it cannot be waved away")
		if round_ == 0:
			await tap(&"ui_accept")
			await seconds(0.5)
			check(not player.exposure.is_taken and player.can_move, "going on")
			check(hud().stack.depth() == 0, "the page is gone")
	await tap(&"ui_down")
	await tap(&"ui_accept")
	await seconds(1.5)
	check_eq(Game.outcome, &"captured", "outcome")
	check_eq(int(Game.stats.times_taken), 2, "taken twice")
	var freed := UiResults.rows(Game.stats, true).filter(func(row: Array) -> bool: return str(row[0]).contains("let you go"))
	check(freed.size() == 1 and int(freed[0][1]) == 1, "let go once")


func test_empty_valley_never_speaks_of_people() -> void:
	await start(&"storm")
	Game.population = PopulationProvider.new()
	session.add_child(Game.population)
	check_eq(Game.population.get_initial_count(), 0, "nobody lives here")
	var tale := story()
	var event := Emergence.primary
	var texts := PackedStringArray()
	for phase: int in range(EmergenceEvent.Phase.DARK_CLOUDS, EmergenceEvent.Phase.COMPLETE + 1):
		await _step_to(event, phase as EmergenceEvent.Phase)
		texts.append(tale.title + " " + tale.detail)
	for text in texts:
		check(not text.to_lower().contains("people"), "'%s'" % text)
	check((hud().get(&"_people") as Control).modulate.a < 0.01, "no counter for nobody")
	Game.end_session(&"escaped")
	for row: Array in UiResults.rows(Game.stats, false):
		check(not str(row[0]).to_lower().contains("people"), "no row about people: %s" % row[0])
	check(UiResults.rows(Game.stats, false).size() >= 2, "but time and distance")


func test_warning_people_counts() -> void:
	await start(&"storm")
	var folk := Townsfolk.new()
	session.add_child(folk)
	Game.population = folk
	var tale := story()
	tale.set_goal(&"warn")
	check(tale.detail.contains("["), "the key for shouting is named: %s" % tale.detail)
	check_eq(tale.get_goals().size(), 1, "the compass points at a crowd")
	await tap(&"shout")
	await seconds(1.2)
	check_eq(tale.record.warned, 40, "forty people heard it")
	folk.evacuated = 900
	folk.captured = 120
	folk.active = 1380
	Emergence.primary.skip_to(EmergenceEvent.Phase.COMPLETE)
	await seconds(1.5)
	check((hud().get(&"_people") as Control).modulate.a > 0.3, "the counter shows")
	Game.end_session(&"escaped")
	check_eq(int(Game.stats.evacuated), 900, "people out")
	check_eq(int(Game.stats.warned), 40, "people warned")
	check_eq(UiResults.rows(Game.stats, false).size() >= 5, true, "rows about people appear")


func test_free_roam_waits_to_be_asked() -> void:
	await start(&"free_roam")
	session.elapsed = Game.config.prologue_seconds + 100.0
	await seconds(3.0)
	check(Emergence.primary == null, "no storm by itself")
	check_eq(story().goal, &"walk", "a line of welcome")
	await seconds(13.0)
	check(story().title.is_empty(), "that goes away")
	UiHud.skip_ahead()
	await wait_physics(2)
	check(Emergence.primary != null and Emergence.primary.phase == EmergenceEvent.Phase.DARK_CLOUDS, "until the pause menu starts it")
	check(not story().title.is_empty(), "then there is a goal")


func test_every_chapter_lands_in_its_place() -> void:
	var expected: Dictionary[StringName, Array] = {
		&"storm": [Game.Phase.STORM, &"clear"], &"lightning": [Game.Phase.STORM, &"clear"],
		&"wait": [Game.Phase.WAIT, &"quiet"], &"emergence": [Game.Phase.EMERGENCE, &"run"],
		&"invasion": [Game.Phase.INVASION, &"leave"],
	}
	for chapter: StringName in expected:
		await start(chapter)
		check_eq(Game.phase, expected[chapter][0], "phase of %s" % chapter)
		check_eq(story().goal, expected[chapter][1], "goal of %s" % chapter)
		_everything_is_written(chapter)
		await stop()


func test_lines_have_no_blanks() -> void:
	await start(&"free_roam")
	var tale := story()
	var texts: Array[String] = [StoryLines.LATE_READING, StoryLines.ANOTHER_SITE, StoryLines.WARNED_SOME, StoryLines.WARNED_MANY, StoryLines.NEARLY_OUT]
	texts.append_array(StoryLines.READINGS)
	for stage: int in StoryLines.STAGES:
		var last := -INF
		for cue: Array in StoryLines.STAGES[stage]:
			check(float(cue[0]) >= last, "cues of stage %d are in order" % stage)
			last = cue[0]
			check(cue[1] in [&"clear", &"broken", &"lost", &"note", &"alert"], "known kind %s" % cue[1])
			texts.append(cue[2])
	for text in texts:
		var filled := tale.fill(text)
		check(not filled.contains("{") and not filled.contains("}"), filled)
		check(StoryRadio.seconds_for(filled) >= 3.0, "time to read '%s'" % filled)


func test_sites_are_usable() -> void:
	await start(&"free_roam")
	var tale := story()
	var spots: Array[Vector3] = []
	for gauge in tale.gauges:
		var at := gauge.global_position
		check(Game.world.get_water_depth(at.x, at.z) <= 0.0, "a gauge stands dry")
		check_near(at.y, Game.world.get_floor_height(at.x, at.z), 0.35, "a gauge stands on the ground")
		for other in spots:
			check(other.distance_to(at) > 40.0, "gauges stand apart")
		spots.append(at)
	check(not StorySites.supplies().is_empty(), "there are supplies somewhere")
	check(not tale.exits.is_empty(), "there is a way out")


## Boxes, gauges and barriers stand all over the valley, but nobody can see a box
## three kilometres away.
func test_small_things_end_in_the_distance() -> void:
	await start(&"prologue")
	var tale := story() as StoryDirector
	var things: Array[Node] = []
	things.append_array(tale.boxes)
	things.append_array(tale.gauges)
	things.append_array(tale.exits)
	check(tale.boxes.size() > 0 and tale.gauges.size() > 0 and tale.exits.size() > 0, "all three kinds are there")
	for thing in things:
		for part: Node in thing.find_children("*", "GeometryInstance3D", true, false):
			var end := (part as GeometryInstance3D).visibility_range_end
			check(end > 0.0 and end <= (90.0 if thing is PlayerSupplyBox else 320.0), "%s ends after %.0f m" % [part.name, end])
