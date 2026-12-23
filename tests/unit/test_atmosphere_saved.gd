extends AtmosphereCase
## A day that was put away in the middle goes on with the same errand: what was
## read, carried and known is still there, and nothing is said twice.

var _file := SavedSession.path


func before_each() -> void:
	SavedSession.path = "user://test_atmosphere_session.dat"
	SavedSession.clear()


func after_each() -> void:
	await stop()
	SavedSession.clear()
	SavedSession.path = _file
	Game.keeps_session = false
	Game.resume_state = {}


## Close the app and come back.
func _interrupt(chapter: StringName) -> void:
	var state := session.save_state()
	check_eq(SavedSession.write(state), OK, "the day is stored")
	var size := FileAccess.get_file_as_bytes(SavedSession.path).size()
	check(size < 8192, "in a few kilobytes (%d bytes)" % size)
	await stop()
	Game.resume_state = SavedSession.read()
	check_eq(Game.resume_state, state, "and comes back as it was")
	await start(chapter)


func test_the_surveyor_keeps_what_they_carry() -> void:
	await start(&"free_roam")
	var tools := player.tools
	tools.flares = 5
	tools.cells = 0
	tools.water = 2
	tools.charge = 0.37
	tools.set_lamp(true)
	player.view.yaw = 1.3
	player.view.pitch = -0.2
	player.crouched = true
	player.stamina = 0.4
	player.travelled = 812.0
	player.exposure.times_taken = 2
	player.exposure.safe_position = Vector3(4, 5, 6)
	await _interrupt(&"free_roam")
	tools = player.tools
	check_eq([tools.flares, tools.cells, tools.water, tools.light_on], [5, 0, 2, true], "the same things, and the lamp still on")
	check_near(tools.charge, 0.37, 0.01, "charge of the lamp")
	check_near(player.view.yaw, 1.3, 0.001, "heading")
	check_near(player.view.pitch, -0.2, 0.001, "pitch")
	check(player.stamina < 0.6 and player.travelled >= 812.0, "breath and distance")
	check_eq(player.exposure.times_taken, 2, "how often the light had them")
	check_eq(player.exposure.safe_position, Vector3(4, 5, 6), "the last safe place")


func test_taken_and_put_away_comes_back_free() -> void:
	await start(&"free_roam")
	player.exposure.safe_position = player.global_position
	player.expose(1.0, null)
	player.exposure.ratio = 0.999
	await wait_physics(4)
	check(player.exposure.is_taken, "the light has the player")
	await _interrupt(&"free_roam")
	check(not player.exposure.is_taken and player.can_move, "after the pause the player stands free again")
	check_eq(player.exposure.times_taken, 1, "and it still counts")


func test_the_errand_goes_on() -> void:
	await start(&"prologue")
	var tale := story()
	await seconds(4.0)
	check(tale.radio.said.size() >= 1, "the desk has called")
	tale.gauges[1].interact(player)
	tale.gauges[2].interact(player)
	tale.boxes[0].interact(player)
	var places: Array = tale.gauges.map(func(gauge: StoryGauge) -> Vector3: return gauge.position)
	# Far away from the start, where other ground would be free.
	player.place(Vector3(150, Game.world.get_floor_height(150, -120) + 0.1, -120))
	await _interrupt(&"prologue")
	tale = story()
	check_eq(tale.gauges.map(func(gauge: StoryGauge) -> Vector3: return gauge.position), places, "the gauges stand where they stood")
	check_eq(tale.gauges.map(func(gauge: StoryGauge) -> bool: return gauge.is_done()), [false, true, true, false], "two of them are read")
	check(tale.boxes[0].is_open() and tale.boxes[0].get_prompt().is_empty(), "the box stays open and empty")
	check(not tale.boxes[1].is_open(), "the others are shut")
	check_eq([tale.goal, tale.record.readings], [&"readings", 2], "still the gauges, two done")
	check(tale.detail.contains("2 of 4"), "and it says so: %s" % tale.detail)
	await seconds(4.0)
	check_eq(tale.radio.said.size(), 0, "the first call is not repeated")


func test_lines_of_the_past_stay_in_the_past() -> void:
	await start(&"storm")
	var event := Emergence.primary
	event.skip_to(EmergenceEvent.Phase.LIGHTNING, 0.5)
	await seconds(3.0)
	var strikes := event.strikes_done
	check_eq(story().goal, &"away", "the strikes have a goal of their own")
	check(strikes > 7 and strikes < 20, "in the middle of the lightning (%d strikes)" % strikes)
	await _interrupt(&"storm")
	var tale := story()
	var heard: Array[String] = []
	var note := func(text: String, _seconds: Variant) -> void: heard.append(text)
	Events.caption.connect(note)
	Events.notice.connect(note)
	await seconds(1.5)
	Events.caption.disconnect(note)
	Events.notice.disconnect(note)
	for text in heard:
		check(not text.contains("That is seven") and not text.contains("same place"), "not said again: %s" % text)
	check_eq(tale.goal, &"away", "the goal of this moment")
	check_eq(Emergence.primary.phase, EmergenceEvent.Phase.LIGHTNING, "the strikes go on")


func test_the_sky_after_the_rise_goes_on_changing() -> void:
	await start(&"invasion")
	var sky := Game.weather as WeatherAtmosphere
	await wait_physics(3)
	sky.storm.invasion_time = 140.0
	sky.wetness = 0.6
	sky.set_time_of_day(17.4)
	await wait_physics(3)
	var cover := sky.storm.cover
	var open := story().exits.all(func(way: StoryExit) -> bool: return way.is_open)
	check(open, "the roads are open")
	await _interrupt(&"invasion")
	sky = Game.weather as WeatherAtmosphere
	await wait_physics(3)
	check(sky.storm.invasion_time > 139.0, "the dusk is as old as it was (%.0f s)" % sky.storm.invasion_time)
	check_near(sky.storm.cover, cover, 0.05, "with the same clouds")
	check(sky.wetness > 0.55, "over wet ground")
	check(story().exits.all(func(way: StoryExit) -> bool: return way.is_open), "and the roads are still open")
	check_eq(story().goal, &"leave", "the goal is to leave")


func test_storing_is_quick() -> void:
	await start(&"invasion")
	await wait_physics(5)
	var best := INF
	for i in 20:
		var from := TestCase.work_clock()
		player.save_state()
		story().save_state()
		Game.weather.save_state()
		best = minf(best, TestCase.work_clock() - from)
	check(best < 400.0, "player, story and weather take %.0f microseconds" % best)
