extends AtmosphereCase
## Weather blends stay between their ends, and the sky follows the event.

var weather: WeatherAtmosphere


func before_each() -> void:
	await start(&"free_roam")
	weather = Game.weather as WeatherAtmosphere


func after_each() -> void:
	await stop()


func test_every_state_can_be_set() -> void:
	for state: StringName in WeatherAtmosphere.LOOKS:
		weather.set_weather(state, 0.0)
		await wait_physics(2)
		check_eq(weather.get_weather(), state, "state")
		for field: StringName in WeatherLook.FIELDS:
			check_eq(weather.look.get(field), WeatherAtmosphere.LOOKS[state].get(field), "%s of %s" % [field, state])


func test_blend_stays_between_its_ends() -> void:
	var order: Array[StringName] = [&"fair", &"rain", &"fog", &"clear", &"storm", &"overcast"]
	weather.set_weather(order[0], 0.0)
	for step in range(1, order.size()):
		var a := WeatherAtmosphere.LOOKS[order[step - 1]]
		var b := WeatherAtmosphere.LOOKS[order[step]]
		weather.set_weather(order[step], 3.0)
		var before := {}
		for i in 190:
			await get_tree().process_frame
			for field: StringName in [&"coverage", &"rain", &"land_visibility", &"exposure", &"wind", &"near_fog"]:
				var now := float(weather.look.get(field))
				var low := minf(a.get(field), b.get(field))
				var high := maxf(a.get(field), b.get(field))
				if now < low - 0.0001 * absf(low) - 0.0001 or now > high + 0.0001 * absf(high) + 0.0001:
					check(false, "%s = %.4f leaves %.4f..%.4f on the way to %s" % [field, now, low, high, order[step]])
				var up := float(b.get(field)) >= float(a.get(field))
				if before.has(field) and (now < before[field] - 0.0001 * absf(now) - 0.0001) == up and absf(now - before[field]) > 0.001 * absf(now) + 0.0001:
					check(false, "%s turns back on the way to %s" % [field, order[step]])
				before[field] = now
		check_near(weather.look.coverage, b.coverage, 0.0001, "arrives at %s" % order[step])


func test_ground_gets_wet_and_dries() -> void:
	weather.set_weather(&"rain", 0.0)
	await seconds(30.0)
	var wet := weather.wetness
	check(wet > 0.4 and wet <= 1.0, "wet after half a minute of rain (%.2f)" % wet)
	weather.set_weather(&"clear", 0.0)
	await seconds(20.0)
	check(weather.wetness < wet - 0.05, "drying (%.2f)" % weather.wetness)
	check(weather.wetness > 0.0, "but not at once")


func test_whole_day() -> void:
	weather.set_weather(&"fair", 0.0)
	var noon := 0.0
	var midnight := 1.0
	for quarter in 96:
		weather.set_time_of_day(quarter * 0.25)
		# The signal comes before the nodes have run, so the second one is needed.
		await get_tree().process_frame
		await get_tree().process_frame
		var l := weather.lighting
		var environment := l.holder.environment
		check(is_finite(l.sun.light_energy) and l.sun.light_energy >= 0.0 and l.sun.light_energy < 20.0, "sun energy %.2f at %.2f h" % [l.sun.light_energy, quarter * 0.25])
		check(l.darkness >= 0.0 and l.darkness <= 1.0, "darkness %.2f" % l.darkness)
		check(is_finite(environment.tonemap_exposure) and environment.tonemap_exposure > 0.05 and environment.tonemap_exposure < 40.0, "exposure %.2f at %.2f h" % [environment.tonemap_exposure, quarter * 0.25])
		if quarter == 48:
			noon = l.darkness
		if quarter == 0:
			midnight = l.darkness
	check(noon < 0.15, "noon is bright (%.2f)" % noon)
	check(midnight > 0.8, "midnight is dark (%.2f)" % midnight)


func test_rooms_are_dimmer_and_the_eye_opens() -> void:
	weather.set_weather(&"overcast", 0.0)
	weather.set_time_of_day(14.0)
	await wait_physics(2)
	var l := weather.lighting
	var environment := l.holder.environment
	l.update(14.0, weather.look, weather.storm, 1.0, 0.0, Vector3.ZERO)
	var exposure := environment.tonemap_exposure
	var sky := environment.ambient_light_sky_contribution
	var flat := environment.ambient_light_energy * (1.0 - sky)
	l.update(14.0, weather.look, weather.storm, 1.0, 1.0, Vector3.ZERO)
	check_near(environment.ambient_light_sky_contribution / sky, 0.58, 0.01, "sky light that reaches a room")
	check_near(environment.ambient_light_energy * (1.0 - environment.ambient_light_sky_contribution) / flat, 0.58, 0.01, "flat light that reaches a room")
	check(environment.tonemap_exposure > exposure and environment.tonemap_exposure < exposure * 1.4, "the eye opens a little")


func test_clock_runs() -> void:
	weather.set_time_of_day(15.2)
	await seconds(10.0)
	check_near((weather.get_time_of_day() - 15.2) * 60.0, 1.2, 0.05, "minutes that pass in ten seconds")


func test_sky_follows_the_event() -> void:
	var storm := weather.storm
	var event := session.begin_emergence()
	await get_tree().process_frame
	check(storm.cover < 0.05, "it begins with an open sky")
	event.advance(event.get_phase_duration() * 0.5)
	await get_tree().process_frame
	check(storm.cover > 0.2 and storm.cover < 0.95, "half way the black cloud covers a part (%.2f)" % storm.cover)
	check_near(storm.yellow, 0.0, 0.001, "nothing yellow yet")
	event.skip_to(EmergenceEvent.Phase.YELLOW_CLOUDS)
	event.advance(event.get_phase_duration() * 0.8)
	await get_tree().process_frame
	check(storm.cover > 0.99 and storm.yellow > 0.9, "yellow inside a closed black sky")
	check(storm.spin_speed > 0.0, "turning")
	check_eq(weather.get_weather(), &"storm", "reported as a storm")
	check(weather.get_darkness() > 0.35, "the light has drained (%.2f)" % weather.get_darkness())
	check(weather.get_wind_strength() > 0.6, "gale (%.2f)" % weather.get_wind_strength())
	event.skip_to(EmergenceEvent.Phase.WAIT)
	event.advance(172.0)
	await get_tree().process_frame
	check(storm.hush > 0.9 and storm.wind < 0.3, "the held breath before the ground opens")
	check_near(weather.power_left(), 0.0, 0.001, "the power is gone")
	event.skip_to(EmergenceEvent.Phase.EMERGENCE)
	event.advance(60.0)
	await get_tree().process_frame
	check(storm.ember > 0.6 and storm.dust_wall > 0.5, "lit from below inside a wall of dust")
	event.skip_to(EmergenceEvent.Phase.COMPLETE)
	await seconds(90.0)
	check(storm.aftermath > 0.99, "lasting dusk")
	check_eq(weather.get_weather(), &"unnatural", "reported as unnatural")
	check(storm.cover > 0.7, "the lid stays")


func test_reduced_flashes_keep_the_power_cut_calm() -> void:
	Settings.set_value(&"gameplay", &"reduce_flashes", true)
	var event := session.begin_emergence()
	event.skip_to(EmergenceEvent.Phase.WAIT)
	var changes := 0
	var before := weather.power_left()
	for i in 120:
		await get_tree().process_frame
		if absf(weather.power_left() - before) > 0.05:
			changes += 1
		before = weather.power_left()
	Settings.set_value(&"gameplay", &"reduce_flashes", false)
	check(changes <= 1, "lamps go out once instead of flickering (%d changes)" % changes)


func test_remote_storm_moves_the_vortex() -> void:
	session.begin_emergence().skip_to(EmergenceEvent.Phase.COMPLETE)
	weather.storm.invasion_time = 400.0
	await get_tree().process_frame
	var site := SiteInfo.make(&"emergence", "Far", Vector3(900, 0, -700), 30.0)
	var event := Emergence.begin_remote(site, Game.config.emergence_profile)
	var bolts := weather.lightning.bolts_fired
	var guard := 0
	while event.phase <= EmergenceEvent.Phase.LIGHTNING and guard < 60 * 300:
		await get_tree().process_frame
		guard += 1
	check_eq(weather.lightning.bolts_fired - bolts, 26, "a remote site gets its 26 bolts")
	check_near(Vector2(weather.storm.center.x, weather.storm.center.z).distance_to(Vector2(900, -700)), 0.0, 1.0, "the vortex stands over it")
