extends AtmosphereCase
## One bolt for each strike, at the given place, and never another.

var _struck: Array[Vector3] = []


func before_each() -> void:
	_struck.clear()
	Events.lightning_struck.connect(_note)
	await start(&"free_roam")


func after_each() -> void:
	Events.lightning_struck.disconnect(_note)
	Settings.set_value(&"gameplay", &"reduce_flashes", false)
	await stop()


func _note(position: Vector3, _power: float) -> void:
	_struck.append(position)


func test_one_bolt_per_strike_in_real_time() -> void:
	var lightning := (Game.weather as WeatherAtmosphere).lightning
	var event := session.begin_emergence()
	event.skip_to(EmergenceEvent.Phase.LIGHTNING)
	var spot := event.position()
	var brightest := 0.0
	var guard := 0
	while event.phase == EmergenceEvent.Phase.LIGHTNING and guard < 60 * 400:
		await get_tree().process_frame
		guard += 1
		brightest = maxf(brightest, lightning.flash.w)
		if lightning.bolts_fired != event.strikes_done:
			check(false, "bolts %d, strikes %d" % [lightning.bolts_fired, event.strikes_done])
			break
	check_eq(lightning.bolts_fired, 26, "bolts drawn")
	check_eq(_struck.size(), 26, "strikes reported")
	for at: Vector3 in _struck:
		check(at.is_equal_approx(spot), "every bolt lands on the site")
	check(brightest > 0.8, "strikes light the scene (%.2f)" % brightest)
	await seconds(20.0)
	check_eq(lightning.bolts_fired, 26, "none in the wait")
	check_near(lightning.flash.w, 0.0, 0.001, "no light is left on")


func test_catching_up_draws_each_strike_once() -> void:
	var lightning := (Game.weather as WeatherAtmosphere).lightning
	var event := session.begin_emergence()
	event.skip_to(EmergenceEvent.Phase.LIGHTNING)
	event.advance(event.get_phase_duration() + 1.0)
	check_eq(event.strikes_done, 26, "one long step contains every strike")
	check_eq(lightning.bolts_fired, 26, "and draws each of them once")


func test_the_last_strike_is_the_greatest() -> void:
	var last := WeatherLightning.power_of(26, 26)
	for i in range(1, 26):
		check(WeatherLightning.power_of(i, 26) < last, "strike %d is weaker than the last" % i)
		check(WeatherLightning.power_of(i, 26) > 0.5, "strike %d can be seen" % i)


func test_reduced_flashes_are_gentle() -> void:
	var weather := Game.weather as WeatherAtmosphere
	var peaks: Array[float] = []
	var jumps: Array[float] = []
	for gentle: bool in [false, true]:
		Settings.set_value(&"gameplay", &"reduce_flashes", gentle)
		weather.lightning.set(&"_rng", _seeded(5))
		weather.strike_lightning(Vector3(0, 0, 0), 1.0)
		var peak := 0.0
		var jump := 0.0
		var before := 0.0
		for i in 150:
			await get_tree().process_frame
			var now := weather.lightning.flash.w
			peak = maxf(peak, now)
			jump = maxf(jump, absf(now - before))
			before = now
		peaks.append(peak)
		jumps.append(jump)
	check(peaks[1] < peaks[0] * 0.5, "peak %.2f against %.2f" % [peaks[1], peaks[0]])
	check(jumps[1] < jumps[0] * 0.35, "largest change per frame %.2f against %.2f" % [jumps[1], jumps[0]])


func _seeded(number: int) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	return dice
