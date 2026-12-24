extends AtmosphereCase
## Every sound asked for exists, loops loop, captions follow the setting, and
## the mix answers to walls, horns, the beam and the end of the wait.

const OURS: Array[String] = ["res://scripts/systems", "res://scripts/player", "res://scripts/ui"]


func after_each() -> void:
	await stop()


func _scripts(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			out.append(folder + "/" + file)
	for inner in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder + "/" + inner))
	return out


func test_every_sound_that_is_asked_for_exists() -> void:
	var call_ := RegEx.create_from_string("(play_3d|play_ui|attach)\\(&\"([a-z_0-9]+)\"")
	var asked := 0
	for folder in OURS:
		for path in _scripts(folder):
			for found in call_.search_all(FileAccess.get_file_as_string(path)):
				asked += 1
				# The machines bring their own bank.
				if not found.get_string(2).begins_with("machine_"):
					check(Sfx.has_sound(StringName(found.get_string(2))), "%s in %s" % [found.get_string(2), path.get_file()])
	check(asked > 30, "the search finds the calls (%d)" % asked)


func test_every_ground_has_footsteps() -> void:
	await start(&"free_roam")
	for surface: String in WorldProvider.Surface.keys():
		player.surface = WorldProvider.Surface[surface]
		for verb: String in ["footstep", "run"]:
			var id := StringName("%s_%s" % [verb, player.feet.surface_name()])
			check(Sfx.has_sound(id), "%s on %s (%s)" % [verb, surface, id])
			check(Sfx.has_sound(id) and Sfx.get_entry(id).streams.size() >= 6, "%s has six or more variations" % id)


func test_banks_are_sound() -> void:
	for path in Sfx.BANKS:
		if not ResourceLoader.exists(path) or path.contains("tripod"):
			continue
		var bank := load(path) as SoundBank
		check(bank != null and not bank.entries.is_empty(), "%s has entries" % path.get_file())
		for id: StringName in bank.entries:
			var entry := bank.entries[id]
			check(not entry.is_silent(), "%s has files" % id)
			for stream: AudioStream in (entry.streams if entry.loop_file.is_empty() else [entry.pick()] as Array[AudioStream]):
				check(stream != null and stream.get_length() > 0.015, "%s can be played" % id)
			check(AudioServer.get_bus_index(entry.bus) >= 0, "%s has a bus (%s)" % [id, entry.bus])
			check(entry.max_distance >= entry.unit_size, "%s carries further than its full level" % id)


func test_beds_loop() -> void:
	for id: StringName in [&"wind_calm", &"wind_gust", &"wind_gale", &"wind_trees", &"wind_wires", &"rain_light", &"rain_heavy", &"rain_roof",
			&"birds_day", &"insects_night", &"river", &"stream", &"traffic", &"crowd_murmur", &"crowd_uneasy", &"crowd_panic", &"flare_loop", &"ironworks", &"fair_organ"]:
		var stream := Sfx.get_entry(id).pick()
		check(stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop, "%s loops" % id)
		check(stream.get_length() > 1.5, "%s is long enough not to be noticed (%.1f s)" % [id, stream.get_length()])


func test_captions_follow_the_setting() -> void:
	await start(&"free_roam")
	var lines := PackedStringArray()
	var note := func(text: String, _seconds: float) -> void: lines.append(text)
	Events.caption.connect(note)
	var near := player.global_position + Vector3(10, 0, 0)
	Settings.set_value(&"gameplay", &"captions", false)
	Sfx.play_3d(&"flare_ignite", near)
	check_eq(lines.size(), 0, "off means off")
	Settings.set_value(&"gameplay", &"captions", true)
	Sfx.play_3d(&"flare_ignite", near)
	Sfx.play_3d(&"flare_ignite", near)
	Events.caption.disconnect(note)
	check_eq(lines, PackedStringArray(["[a flare catches]"]), "one line, not repeated at once")


func test_hearing() -> void:
	await start(&"free_roam")
	var director := Sfx.director
	await seconds(1.0)
	var open: float = _cutoff_of(director, &"World")
	check(open > 18000.0, "clear hearing (%.0f Hz)" % open)
	for i in 14:
		player.expose(0.2, null)
		await seconds(0.1)
	check(_cutoff_of(director, &"World") < open * 0.5, "the beam dulls it (%.0f Hz)" % _cutoff_of(director, &"World"))
	director.duck(1.0, 0.5)
	await wait_physics(2)
	check(_gain_of(director, &"Ambience") < -5.0, "a horn pushes the wind down")
	await seconds(4.0)
	check(_gain_of(director, &"Ambience") > -1.0, "and lets it up again")


func test_near_silence_before_the_ground_opens() -> void:
	await start(&"wait")
	await seconds(2.0)
	var early := _gain_of(Sfx.director, &"Ambience")
	Emergence.primary.advance(170.0)
	await seconds(2.0)
	check(_gain_of(Sfx.director, &"Ambience") < early - 5.0, "quieter at the end of the wait (%.1f, %.1f dB)" % [early, _gain_of(Sfx.director, &"Ambience")])


func _cutoff_of(director: AudioDirector, bus: StringName) -> float:
	return (director.call(&"_effect", bus, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter).cutoff_hz


func _gain_of(director: AudioDirector, bus: StringName) -> float:
	return (director.call(&"_effect", bus, "AudioEffectAmplify") as AudioEffectAmplify).volume_db


## A phone mixes a limited number of voices, and none of them asks the physics.
func test_voices_stay_within_the_quality() -> void:
	var before := int(Settings.gfx(&"quality"))
	var here := Game.get_focus_position()
	for level: int in [Settings.Quality.LOW, Settings.Quality.MEDIUM]:
		Settings.set_quality(level)
		for round_ in 4:
			for id: StringName in [&"footstep_grass", &"run_gravel", &"civilian_shout", &"debris_fall", &"tree_break", &"glass_break", &"crow_call", &"bird_call"]:
				for i in 3:
					Sfx.play_3d(id, here + Vector3(i * 2.0, 0.0, round_))
		var sounding := 0
		var asking := 0
		for voice: Node in Sfx.get_children():
			if voice is AudioStreamPlayer3D:
				sounding += int((voice as AudioStreamPlayer3D).playing)
				asking += (voice as AudioStreamPlayer3D).area_mask
		check(sounding > 8 and sounding <= Sfx.VOICES[level], "quality %d: %d voices" % [level, sounding])
		check(asking == 0, "voices leave the physics alone")
		var bus := AudioServer.get_bus_index(&"Machines")
		check(AudioServer.is_bus_effect_enabled(bus, 0) == (level > 0), "echo of the hills from MEDIUM on")
	Settings.set_quality(before)


class Townsfolk:
	extends PopulationProvider
	var at := Vector3.ZERO
	var fear := 0.0

	func get_initial_count() -> int:
		return 30

	func find_nearest(position: Vector3, radius: float) -> Vector3:
		return at if at.distance_to(position) < radius + 3.0 else Vector3.INF

	func count_in_radius(position: Vector3, radius: float) -> int:
		return 24 if at.distance_to(position) < radius else 0

	func get_panic_at(_position: Vector3, _radius := 120.0) -> float:
		return fear


## People talk, worry, scream and answer the lightning, and their voices end with them.
func test_people_are_heard() -> void:
	await start(&"free_roam")
	var folk := Townsfolk.new()
	folk.at = player.global_position + Vector3(12, 0, 0)
	Game.population = folk
	var people := Sfx.director.people
	var heard := func() -> PackedStringArray:
		var out := PackedStringArray()
		for group in people._groups:
			if group.voice:
				out.append(group.kind)
		return out
	await seconds(3.0)
	check("crowd_murmur" in heard.call(), "a calm group talks (%s)" % ", ".join(heard.call()))
	folk.fear = 0.35
	await seconds(4.0)
	check("crowd_uneasy" in heard.call() and not "crowd_murmur" in heard.call(), "then it worries (%s)" % ", ".join(heard.call()))
	folk.fear = 0.9
	await seconds(4.0)
	check("crowd_panic" in heard.call(), "then it screams (%s)" % ", ".join(heard.call()))
	folk.fear = 0.0
	people._answers.clear()
	Events.lightning_struck.emit(player.global_position + Vector3(0, 0, -120), 1.0)
	check_eq(people._answers.size(), 3, "a near strike makes some gasp")
	Events.lightning_struck.emit(player.global_position + Vector3(0, 0, -4000), 1.0)
	check_eq(people._answers.size(), 3, "a far one does not")
	folk.at = player.global_position + Vector3(900, 0, 0)
	await seconds(4.0)
	check((heard.call() as PackedStringArray).is_empty(), "nobody near, no voices")


func test_long_loops_leave_the_memory() -> void:
	var entry := Sfx.get_entry(&"siren_town")
	check(entry.streams.is_empty() and not entry.loop_file.is_empty(), "a long loop is only named in the bank")
	while not entry.fetch():
		await get_tree().process_frame
	var stream := entry.pick()
	check(stream != null and ResourceLoader.has_cached(entry.loop_file), "it is read when it is wanted")
	stream = null
	check(not ResourceLoader.has_cached(entry.loop_file), "and gone with its last voice")


## Every one of 26 strikes on the same spot is heard, however long the last thunder rolls.
func test_a_new_strike_is_heard_over_old_thunder() -> void:
	await start(&"free_roam")
	var spot := Game.get_focus_position() + Vector3(180.0, 120.0, 0.0)
	var most := (Sfx.get(&"_entries")[&"thunder_close"] as SoundEntry).max_voices
	for i in most + 3:
		check(Sfx.call(&"_start", &"thunder_close", spot, 0.0, 1.0) != null, "strike %d is heard" % (i + 1))
		await seconds(0.6)


## The engine counts each decibel over the threshold twice (see AudioDirector). Louder in must be louder out.
func test_loud_sounds_stay_loud() -> void:
	for bus in AudioServer.bus_count:
		for i in AudioServer.get_bus_effect_count(bus):
			var press := AudioServer.get_bus_effect(bus, i) as AudioEffectCompressor
			if press:
				check(1.0 - 2.0814 * (press.ratio - 1.0) / press.ratio > 0.45, "%s: %.2f to 1 leaves loud sounds loud" % [AudioServer.get_bus_name(bus), press.ratio])
	check(AudioServer.get_bus_send(AudioServer.get_bus_index(&"Thunder")) == &"World", "wind and rain make room for thunder, not thunder for itself")
	for id: StringName in [&"lightning_crack", &"thunder_close", &"thunder_mid", &"thunder_far"]:
		check((Sfx.get(&"_entries")[id] as SoundEntry).bus == &"Thunder", "%s has the thunder's own bus" % id)
