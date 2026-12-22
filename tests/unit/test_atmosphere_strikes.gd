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


## On a steep slope, from many heights: the bolt ends on the spot, never dips into
## the hill, and every branch hangs on something.
func test_bolts_reach_the_spot_on_a_slope() -> void:
	var relief := WeatherRelief.new()
	var side := WeatherRelief.CELLS + 1
	var heights := PackedFloat32Array()
	for i in side * side:
		heights.append(0.35 * WeatherRelief.STEP * (i % side - WeatherRelief.CELLS / 2.0))
	relief.set(&"_heights", heights)
	relief.set(&"_corner", Vector2.ONE * WeatherRelief.CELLS * WeatherRelief.STEP * -0.5)
	for number in 12:
		var bolt := WeatherBolt.build(number, Vector3(180.0 - 30.0 * number, 500.0 + 50.0 * number, 90.0), Vector3.ZERO, 0.8 + 0.08 * number, relief)
		check(bolt.channel[-1] == Vector3.ZERO, "bolt %d ends on the spot (%s)" % [number, bolt.channel[-1]])
		var points: PackedVector3Array = bolt.arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = bolt.arrays[Mesh.ARRAY_INDEX]
		var deepest := 0.0
		for at in points:
			deepest = minf(deepest, at.y - relief.height(at.x, at.z))
		check(deepest > -0.01, "bolt %d stays above the hill (%.2f m)" % [number, deepest])
		# The foot is steep and close to the spot, whatever the hill does.
		var widest := 0.0
		for at in bolt.channel:
			if at.y < 60.0:
				widest = maxf(widest, Vector2(at.x, at.z).length())
		check(widest < 45.0, "bolt %d comes down over the spot (%.0f m aside)" % [number, widest])
		# Pieces of the ribbon that no triangle joins to the piece before start on
		# another piece.
		var joined: Dictionary[int, bool] = {}
		for i in order:
			joined[i] = true
		check_eq(joined.size(), points.size(), "every point of bolt %d is drawn" % number)


## A phone draws everything with programs made for the number of lights. Nothing in
## the storm may change that number, or the whole valley stumbles at once.
func test_the_number_of_lights_never_changes() -> void:
	var event := session.begin_emergence()
	var lights := get_tree().root.find_children("*", "DirectionalLight3D", true, false)
	check_eq(lights.size(), 1, "one light carries sun, moon, storm and flashes")
	var environment := (Game.weather as WeatherAtmosphere).lighting.holder.environment
	for phase in range(EmergenceEvent.Phase.DARK_CLOUDS, EmergenceEvent.Phase.EMERGENCE + 1):
		event.skip_to(phase, 0.5)
		for i in 40:
			await get_tree().process_frame
			if not (lights[0] as DirectionalLight3D).visible or environment.fog_sun_scatter <= 0.001:
				check(false, "phase %d, picture %d" % [phase, i])
				return
	var lamps := (Game.weather as Node).find_children("*", "OmniLight3D", true, false)
	check_eq(lamps.size(), 0, "no lamp comes on for a strike")


func _seeded(number: int) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	return dice
