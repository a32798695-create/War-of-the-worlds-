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
			for field: StringName in [&"coverage", &"rain", &"land_visibility", &"exposure", &"wind", &"mist"]:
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
		check(is_finite(l.key.light_energy) and l.key.light_energy >= 0.0 and l.key.light_energy < 20.0, "light energy %.2f at %.2f h" % [l.key.light_energy, quarter * 0.25])
		check(l.darkness >= 0.0 and l.darkness <= 1.0, "darkness %.2f" % l.darkness)
		check(is_finite(l.exposure) and l.exposure > 0.05 and l.exposure < 40.0, "exposure %.2f at %.2f h" % [l.exposure, quarter * 0.25])
		if quarter == 48:
			noon = l.darkness
		if quarter == 0:
			midnight = l.darkness
	check(noon < 0.15, "noon is bright (%.2f)" % noon)
	check(midnight > 0.8, "midnight is dark (%.2f)" % midnight)


## Where the finest zone of the shadow map ends, shadows change their edges; five metres away
## the side of a parked car was half in the shade and half in the sun.
func test_shadows_stay_the_same_up_close() -> void:
	var before := int(Settings.gfx(&"quality"))
	var key := weather.lighting.key
	for quality: int in [Settings.Quality.LOW, Settings.Quality.MEDIUM, Settings.Quality.HIGH, Settings.Quality.ULTRA]:
		Settings.set_quality(quality)
		weather.lighting.apply_settings()
		check(key.directional_shadow_mode != DirectionalLight3D.SHADOW_ORTHOGONAL, "level %d: near shadows have a zone of their own" % quality)
		check(key.directional_shadow_max_distance * key.directional_shadow_split_1 >= 8.0, "level %d: the finest zone reaches past a parked car" % quality)
		check(key.directional_shadow_blend_splits, "level %d: one zone fades into the next" % quality)
		check(key.shadow_normal_bias >= 2.0, "level %d: a wall the sun brushes does not shade itself" % quality)
	Settings.set_quality(before)
	weather.lighting.apply_settings()


func test_the_eye_adapts_to_the_shade() -> void:
	weather.set_weather(&"overcast", 0.0)
	weather.set_time_of_day(14.0)
	await wait_physics(2)
	var l := weather.lighting
	var environment := l.holder.environment
	l.update(14.0, weather.look, weather.storm, 1.0, 0.0, Vector3.ZERO)
	var exposure := l.exposure
	var sky := environment.ambient_light_sky_contribution
	var flat := environment.ambient_light_energy / exposure * (1.0 - sky)
	l.update(14.0, weather.look, weather.storm, 1.0, 1.0, Vector3.ZERO)
	var room := environment.ambient_light_sky_contribution / sky
	check(room > 0.5 and room < 0.85, "less sky light reaches a room or a wood (%.2f)" % room)
	check_near(environment.ambient_light_energy / l.exposure * (1.0 - environment.ambient_light_sky_contribution) / flat, room, 0.01, "as much of the flat light")
	var opened := l.exposure / exposure
	check(opened > 1.2 and opened < 1.7, "the eye opens, and the street outside dazzles (%.2f)" % opened)
	check(room * opened > 0.95 and room * opened < 1.2, "what lies in the shade can be made out as well as outside (%.2f)" % (room * opened))
	check_near((l.holder.camera_attributes as CameraAttributesPractical).exposure_multiplier, l.exposure, 0.0001, "the camera gets it")


func test_the_pupil_is_slow() -> void:
	var air := weather.air
	var before := [air.indoors, air.pupil]
	air.indoors = 1.0
	air.pupil = 1.0
	# Nothing covers the eye in this test: both go back, the pupil later.
	air.update(1.0, weather.look, weather.storm, weather.wind, Color.WHITE, 0.0, Vector3(0.0, 500.0, 0.0))
	check(air.indoors < 0.2, "rain is heard and seen at once")
	check(air.pupil > 0.5 and air.pupil < 0.8, "the eye needs longer (%.2f)" % air.pupil)
	air.indoors = before[0]
	air.pupil = before[1]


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
	check_near(weather.get_power(), 0.0, 0.001, "the power is gone")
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
	var before := weather.get_power()
	for i in 120:
		await get_tree().process_frame
		if absf(weather.get_power() - before) > 0.05:
			changes += 1
		before = weather.get_power()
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


## Open ground must stay readable through the whole event by day, and what stands
## upright must get far less light than the ground, or the machine melts into the
## sky. Pictures of the valley were judged at these values.
func test_a_storm_can_be_read() -> void:
	for moment: Array in [["dark clouds", 1, 0.93], ["yellow clouds", 2, 0.8], ["lightning", 3, 0.5], ["wait", 4, 0.5], ["end of the wait", 4, 0.95], ["rise", 5, 0.6], ["after it", 6, 0.0]]:
		weather.set_time_of_day(16.5)
		weather.storm.stage(moment[1], moment[2], Vector3(80.0, 0.0, -60.0))
		for i in 3:
			await get_tree().process_frame
		var l := weather.lighting
		var environment := l.holder.environment
		var share := environment.ambient_light_sky_contribution
		var sides := WeatherLighting._luma(environment.ambient_light_color.srgb_to_linear()) * environment.ambient_light_energy * (1.0 - share)
		sides += WeatherLighting._luma(l.ambient_high) * l.exposure * share
		var above := WeatherLighting._luma(l.key.light_color.srgb_to_linear()) * l.key.light_energy * l.exposure * maxf(l.key.basis.z.y, 0.0)
		check(sides + above > 0.85 and sides + above < 1.35, "%s: ground gets %.2f" % [moment[0], sides + above])
		check(sides < 0.45 * (sides + above), "%s: a wall gets %.0f%% of that" % [moment[0], 100.0 * sides / (sides + above)])
