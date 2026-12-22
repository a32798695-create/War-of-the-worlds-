extends TestCase
## A phone may close the game at any moment. Continuing has to give back the exact
## place in the event, and a damaged file must never stop the game.

const FILE := "user://test_session.dat"

var _usual := SavedSession.path
var _strikes := 0


func before_each() -> void:
	SavedSession.path = FILE
	SavedSession.clear()
	_strikes = 0
	Events.emergence_strike.connect(_on_strike)


func after_each() -> void:
	Events.emergence_strike.disconnect(_on_strike)
	SavedSession.clear()
	SavedSession.path = _usual
	Game.keeps_session = false
	Game.resume_state = {}
	Emergence.reset()


func _on_strike(_event: EmergenceEvent, _index: int, _total: int, _position: Vector3) -> void:
	_strikes += 1


func _site() -> SiteInfo:
	return SiteInfo.make(&"emergence", "Test", Vector3(10, 2, 30), 40.0)


## Run an event for a while, save it, and go on with a new one.
func _interrupt(seconds: float) -> EmergenceEvent:
	var first := EmergenceEvent.new(_site())
	first.start()
	first.advance(seconds)
	SavedSession.write({"event": first.save_state()})
	var second := EmergenceEvent.new(_site())
	second.continue_from(SavedSession.read().event)
	check_eq(second.phase, first.phase, "same phase after %.0f s" % seconds)
	check_near(second.phase_time, first.phase_time, 1e-6, "same second in it")
	check_eq(second.strikes_done, first.strikes_done, "same number of strikes behind it")
	return second


func _finish(event: EmergenceEvent) -> void:
	var guard := 0
	while event.is_running() and guard < 100000:
		event.advance(1.0 / 60.0)
		guard += 1


func test_the_wait_is_180_seconds_even_when_interrupted() -> void:
	var whole := EmergenceEvent.new(_site())
	whole.start()
	_finish(whole)
	for seconds: float in [40.0, 100.0, whole.wait_started_at - 20.0, whole.wait_started_at + 1.0, whole.wait_started_at + 179.0, whole.rise_started_at + 60.0]:
		_strikes = 0
		var event := _interrupt(seconds)
		_finish(event)
		check_eq(_strikes, 26, "26 strikes in both halves together, cut at %.0f s" % seconds)
		check_near(event.event_time, whole.event_time, 1e-4, "the whole event is as long as without a break")


func test_cut_in_the_middle_of_the_lightning() -> void:
	var event := EmergenceEvent.new(_site())
	event.skip_to(EmergenceEvent.Phase.LIGHTNING, 0.5)
	check(event.strikes_done > 5 and event.strikes_done < 26, "half way through the strikes (%d done)" % event.strikes_done)
	var done := event.strikes_done
	_finish(event)
	check_eq(_strikes, 26 - done, "only the remaining strikes fall")
	event = EmergenceEvent.new(_site())
	event.skip_to(EmergenceEvent.Phase.LIGHTNING, 1.0)
	_strikes = 0
	_finish(event)
	check_eq(_strikes, 1, "the last strike is always seen")


func test_round_trip_keeps_every_kind_of_value() -> void:
	var state := {"a": 1, "b": 2.5, "c": Vector3(1, 2, 3), "d": PackedVector3Array([Vector3.ONE]), "e": INF, "f": {"g": [true, &"x"]}}
	check_eq(SavedSession.write(state), OK, "written")
	check_eq(SavedSession.read(), state, "the same comes back")
	check(SavedSession.exists(), "there is something to continue")
	SavedSession.clear()
	check(not SavedSession.exists(), "cleared")


func test_damaged_files_are_ignored() -> void:
	SavedSession.write({"a": 1})
	var good := FileAccess.get_file_as_bytes(FILE)
	var samples: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray([1]), PackedByteArray([255, 255, 255, 127, 0, 0, 0, 0, 0, 0]),
		good.slice(0, good.size() / 2), "no such thing at all, just text".to_utf8_buffer()]
	for bytes in samples:
		var file := FileAccess.open(FILE, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		check(not SavedSession.exists(), "%d damaged bytes are not a session" % bytes.size())
	var other := FileAccess.open(FILE, FileAccess.WRITE)
	other.store_var({"version": 999, "state": {"a": 1}})
	other.close()
	check(not SavedSession.exists(), "nor is one from another version")


func _open(resume: Dictionary) -> GameSession:
	Game.resume_state = resume
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	# The chapter begins right after that signal.
	await get_tree().physics_frame
	return session


func test_three_machines_come_back_from_their_events() -> void:
	var first := Emergence.begin_primary(_site())
	first.skip_to(EmergenceEvent.Phase.COMPLETE)
	var second := Emergence.begin_remote(SiteInfo.make(&"emergence", "Two", Vector3(900, 0, 0)))
	second.skip_to(EmergenceEvent.Phase.COMPLETE)
	var third := Emergence.begin_remote(SiteInfo.make(&"emergence", "Three", Vector3(0, 0, 900)))
	third.skip_to(EmergenceEvent.Phase.EMERGENCE, 0.4)
	await wait_physics(2)
	var states := Emergence.save_state()
	check_eq(states.size(), 3, "finished and running events are both kept")
	var height := third.get_rise_progress()
	Emergence.reset()
	var completed: Array[Vector3] = []
	var note := func(event: EmergenceEvent) -> void: completed.append(event.position())
	Events.emergence_completed.connect(note)
	Emergence.continue_from(states, func(at: Vector3) -> SiteInfo: return SiteInfo.make(&"emergence", "", at), EmergenceProfile.new())
	Events.emergence_completed.disconnect(note)
	check_eq(completed, [Vector3(10, 2, 30), Vector3(900, 0, 0)] as Array[Vector3], "both finished events say so again")
	check_eq(Emergence.active.size(), 1, "the third is still rising")
	check_near(Emergence.active[0].get_rise_progress(), height, 0.001, "from the same height")
	check(Emergence.primary != null and Emergence.primary.phase == EmergenceEvent.Phase.COMPLETE, "the first one is still the main event")


func _shut(session: GameSession) -> void:
	session.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Game.set_phase(Game.Phase.MENU)


func test_a_whole_session_goes_on() -> void:
	Game.chapter = &"wait"
	var session := await _open({})
	Emergence.primary.advance(73.0)
	var away := Game.world.get_sites(&"emergence")[0].position + Vector3(90, 0, 40)
	away.y = Game.world.get_floor_height(away.x, away.z) + 0.1
	Game.player.global_position = away
	await wait_physics(30)
	Game.keeps_session = true
	session.notification(NOTIFICATION_APPLICATION_PAUSED)
	var where := Game.player.global_position
	var left := EmergenceProfile.WAIT_SECONDS - Emergence.primary.phase_time
	var hour := Game.weather.get_time_of_day()
	await _shut(session)
	check(Game.has_saved_session(), "leaving the app saved it")

	session = await _open(SavedSession.read())
	check_eq(Game.phase, Game.Phase.WAIT, "still waiting")
	check_near(EmergenceProfile.WAIT_SECONDS - Emergence.primary.phase_time, left, 0.1, "the same time is left")
	check_near(Game.weather.get_time_of_day(), hour, 0.02, "the same hour")
	check(Game.player.global_position.distance_to(where) < 1.5, "the player stands where they stood")
	check_eq(Emergence.active.size(), 1, "one event is running")
	Game.end_session(&"escaped")
	check(not Game.has_saved_session(), "a finished session is not offered again")
	await _shut(session)


func test_tools_and_tests_leave_no_session_behind() -> void:
	Game.chapter = &"storm"
	var session := await _open({})
	session.keep()
	check(not SavedSession.exists(), "only sessions a player started are kept")
	await _shut(session)
