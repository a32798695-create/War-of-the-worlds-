extends TestCase
## The director's brief: 26 strikes on one spot, 180 s wait, 120 s rise.

var _strikes: Array[Dictionary] = []
var _phases: PackedInt32Array = []


func before_each() -> void:
	_strikes.clear()
	_phases.clear()
	Events.emergence_strike.connect(_on_strike)
	Events.emergence_phase_changed.connect(_on_phase)


func after_each() -> void:
	Events.emergence_strike.disconnect(_on_strike)
	Events.emergence_phase_changed.disconnect(_on_phase)


func _on_strike(event: EmergenceEvent, index: int, total: int, position: Vector3) -> void:
	_strikes.append({"index": index, "total": total, "position": position, "at": event.event_time})


func _on_phase(_event: EmergenceEvent, phase: int, _previous: int) -> void:
	_phases.append(phase)


func _site() -> SiteInfo:
	return SiteInfo.make(&"emergence", "Test", Vector3(120, 8, -40), 40.0)


func _check_result(event: EmergenceEvent) -> void:
	check_eq(_strikes.size(), 26, "number of strikes")
	for i in _strikes.size():
		check_eq(_strikes[i].index, i + 1, "strike order")
		check_eq(_strikes[i].total, 26, "strike total")
		check_eq(_strikes[i].position, Vector3(120, 8, -40), "strike location")
		if i > 0:
			check(_strikes[i].at > _strikes[i - 1].at, "strikes are spread over time")
	check_near(event.wait_started_at - event.last_strike_at, 0.0, 1e-6, "wait begins at the 26th strike")
	check_near(event.rise_started_at - event.last_strike_at, 180.0, 1e-6, "seconds from 26th strike to emergence")
	check_near(event.rise_ended_at - event.rise_started_at, 120.0, 1e-6, "seconds of emergence")
	check_eq(event.phase, EmergenceEvent.Phase.COMPLETE, "final phase")


func test_exact_timing_at_60_hz() -> void:
	var event := EmergenceEvent.new(_site())
	event.start()
	var guard := 0
	while event.is_running() and guard < 200000:
		event.advance(1.0 / 60.0)
		guard += 1
	_check_result(event)
	check_eq(_phases, PackedInt32Array([1, 2, 3, 4, 5, 6]), "phases run in order, once each")


func test_exact_timing_with_uneven_frames() -> void:
	var event := EmergenceEvent.new(_site())
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	event.start()
	var guard := 0
	while event.is_running() and guard < 200000:
		event.advance(rng.randf_range(0.001, 0.4))
		guard += 1
	_check_result(event)


func test_one_huge_step_skips_nothing() -> void:
	var event := EmergenceEvent.new(_site())
	event.start()
	event.advance(100000.0)
	_check_result(event)


func test_remote_event_skips_weather_only() -> void:
	var event := EmergenceEvent.new(_site(), null, false)
	event.start()
	check_eq(event.phase, EmergenceEvent.Phase.LIGHTNING, "remote events start at the lightning")
	while event.is_running():
		event.advance(0.05)
	_check_result(event)


func test_director_runs_in_real_physics_time() -> void:
	# Through the autoload, sped up, measured in physics ticks.
	var profile := EmergenceProfile.new()
	profile.dark_clouds_seconds = 10.0
	profile.yellow_clouds_seconds = 10.0
	Engine.time_scale = 20.0
	Engine.max_physics_steps_per_frame = 60
	var event := Emergence.begin_primary(_site(), profile)
	var measured := {"wait": 0.0, "rise": 0.0}
	while event.is_running():
		await get_tree().physics_frame
		var delta := get_physics_process_delta_time()
		if event.phase == EmergenceEvent.Phase.WAIT:
			measured.wait += delta
		elif event.phase == EmergenceEvent.Phase.EMERGENCE:
			measured.rise += delta
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 6
	_check_result(event)
	check_near(measured.wait, 180.0, 0.7, "measured wait in game seconds")
	check_near(measured.rise, 120.0, 0.7, "measured rise in game seconds")
	Emergence.reset()
