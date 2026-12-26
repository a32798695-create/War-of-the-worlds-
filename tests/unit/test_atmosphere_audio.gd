extends AtmosphereCase
## Every sound asked for exists, loops loop, captions follow the setting, and
## the mix answers to walls, horns, the beam and the end of the wait.

const OURS: Array[String] = ["res://scripts"]


## One house whose only room lies round the origin of the test ground, with one window.
class OneHouse:
	extends InteriorProvider

	func is_inside(position_: Vector3) -> bool:
		return absf(position_.x - 60.0) < 4.0 and absf(position_.z - 92.0) < 4.0

	func get_building_at(position_: Vector3) -> int:
		return 7 if is_inside(position_) else -1

	func get_openness(position_: Vector3) -> float:
		return 0.1 if is_inside(position_) else 1.0

	## The half towards the north is the kitchen, the other one the stairs.
	func get_room(position_: Vector3) -> StringName:
		return &"" if not is_inside(position_) else (&"kitchen" if position_.z < 92.0 else &"stairs")

	func get_rooms(_building: int) -> Array[Dictionary]:
		var floor_ := Game.world.get_floor_height(60.0, 92.0)
		return [{"kind": &"kitchen", "place": Vector3(60.0, floor_, 90.0), "size": Vector2(8.0, 4.0)},
			{"kind": &"living", "place": Vector3(60.0, floor_, 94.0), "size": Vector2(8.0, 4.0)}]

	func get_spots(_building: int) -> Array[Dictionary]:
		var floor_ := Game.world.get_floor_height(60.0, 92.0)
		return [{"kind": &"sit", "place": Transform3D(Basis.IDENTITY, Vector3(58.0, floor_, 93.0))},
			{"kind": &"window", "place": Transform3D(Basis.IDENTITY, Vector3(60.0, floor_, 88.6))}]


## Somebody sits in a car and looks out of its windows.
class Cab:
	extends VehicleProvider
	var car := Node3D.new()

	func _ready() -> void:
		add_child(car)

	func get_driven() -> Node3D:
		return car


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


## Never more than two captions, the newest below; what is far away gives way, and words that are spoken stay.
func test_captions_leave_the_picture_free() -> void:
	var messages := UiMessages.new()
	add_child(messages)
	add_child(messages.captions)
	var lines := func() -> Array[String]:
		var out: Array[String] = []
		for plate in messages.captions.get_children():
			if not plate.is_queued_for_deletion():
				out.append((plate.get_child(0) as RichTextLabel).get_parsed_text())
		return out
	Events.caption.emit("[metal groans]", 3.0)
	Events.caption.emit("[something heavy walks in the distance]", 3.0)
	Events.caption.emit("[glass breaks]", 3.0)
	check_eq(lines.call(), ["[metal groans]", "[glass breaks]"], "a near sound takes the place of the far one")
	Events.caption.emit("[metal on metal, behind you, far away]", 3.0)
	check_eq(lines.call().size(), 2, "a far one does not push away near ones")
	Events.caption.emit("Radio: Stay away from the windows.", 3.0)
	check_eq(lines.call().size(), 2, "two at most")
	check(str(lines.call()[1]).contains("windows"), "the newest stands below")
	Events.caption.emit("[a car horn]", 3.0)
	Events.caption.emit("[a tremor]", 3.0)
	check(str(lines.call()[0]).contains("windows"), "sounds do not push away words")
	await seconds(4.0)
	check(lines.call().is_empty(), "and all of them go")
	messages.captions.queue_free()
	messages.queue_free()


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


## Walls keep out what sounds outside, but not what stands in the same house; behind the doors of
## a car everything is a little farther away; outside again nothing of it is left.
## How many voices sound that were made for this name.
func _voices(id: StringName) -> int:
	var entry := Sfx.get_entry(id)
	var sounding := 0
	for node: Node in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		var voice := node as AudioStreamPlayer3D
		if voice.playing and voice.stream and (voice.stream in entry.streams or voice.stream.resource_path == entry.loop_file):
			sounding += 1
	return sounding


func test_a_squeal_that_is_asked_for_once_ends() -> void:
	await start(&"free_roam")
	Sfx.play_3d(&"tyre_skid", player.global_position + Vector3(6, 0, 0))
	await seconds(0.4)
	check(_voices(&"tyre_skid") == 1, "somebody else brakes hard")
	await seconds(Sfx.MOMENT)
	check(_voices(&"tyre_skid") == 0, "and it is over")


func test_a_house_speaks_by_itself() -> void:
	await start(&"free_roam")
	var homes := Game.interiors
	var house := OneHouse.new()
	add_child(house)
	Game.interiors = house
	var floor_ := Game.world.get_floor_height(60, 92)
	player.place(Vector3(60, floor_ + 0.05, 90), 0.0)
	await seconds(1.0)
	check(_voices(&"fridge_hum") == 1 and _voices(&"clock_tick") == 1, "the refrigerator hums and the clock ticks")
	var panes := _voices(&"window_rattle")
	Events.machine_footfall.emit(null, Vector3(60, floor_, -10), 1.0)
	await seconds(0.15)
	check(_voices(&"window_rattle") == panes, "a step a hundred metres away has not arrived yet")
	await seconds(0.3)
	check(_voices(&"window_rattle") > panes, "then the panes rattle")
	var creaks := 0
	for i in 40:
		# Up and down the stairs.
		player.place(Vector3(58.0 + (i % 10) * 0.4, floor_ + 0.05, 94.0), 0.0)
		await seconds(0.06)
		creaks = maxi(creaks, _voices(&"stair_creak"))
	check(creaks > 0, "now and then a stair gives")
	player.place(Vector3(80, Game.world.get_floor_height(80, 92) + 0.05, 92), 0.0)
	await seconds(0.6)
	check(_voices(&"fridge_hum") == 0 and _voices(&"clock_tick") == 0, "outside nobody hears them")
	Game.interiors = homes
	house.queue_free()


## A world in which something burns.
class Burning:
	extends WorldProvider
	var fires: Array[Vector4] = []

	func get_fires(_center: Vector3, _radius: float) -> Array[Vector4]:
		return fires


## Five seconds of the voices of the fires, without any picture between: one has to fall silent before another begins
## and grows. Returns how far away those are that sound now, nearest first.
func _hear_fires(world: WorldProvider) -> PackedInt32Array:
	var house: AudioHouse = Sfx.director.house
	var real := Game.world
	Game.world = world
	for i in 10:
		house.update(0.5, Sfx.director.scene)
	Game.world = real
	var away := PackedInt32Array()
	for place in Sfx.get_attached(&"house_burning"):
		away.append(roundi(place.distance_to(Sfx.director.scene.ears)))
	away.sort()
	return away


## Every fire is heard once, and the loudest ones are.
func test_a_fire_has_one_voice() -> void:
	await start(&"free_roam")
	await seconds(0.3)
	var world := Burning.new()
	add_child(world)
	var ears := Sfx.director.scene.ears
	var at := func(metres: float, fierce: float) -> Vector4: return Vector4(ears.x + metres, ears.y, ears.z, fierce)
	check_eq(_hear_fires(world), PackedInt32Array(), "nothing burns, nothing is heard")
	world.fires = [at.call(90.0, 1.0), at.call(150.0, 1.0)]
	check_eq(_hear_fires(world), PackedInt32Array([90, 150]), "two fires, two voices")
	world.fires = [at.call(40.0, 1.0), at.call(90.0, 1.0), at.call(150.0, 1.0)]
	check_eq(_hear_fires(world), PackedInt32Array([40, 90]), "a nearer one takes the voice of the farthest")
	# The house at 40 metres is the one somebody is in: its rooms burn with a voice of their own, 7 m below the roof.
	var rooms := Node3D.new()
	add_child(rooms)
	rooms.global_position = ears + Vector3(41.0, -7.0, 0.0)
	var inside := Sfx.attach(&"house_burning", rooms)
	var heard := _hear_fires(world)
	check_eq(heard.size(), 3, "its own voice and those of two others (%s)" % heard)
	check(not heard.has(40) and heard.has(90) and heard.has(150), "the same fire is not heard twice (%s)" % heard)
	inside.volume_db -= 30.0
	check(_hear_fires(world).has(40), "where only embers are left in the rooms the roof is heard")
	inside.volume_db += 30.0
	check(not _hear_fires(world).has(40), "and no longer when the rooms burn again")
	rooms.free()
	check_eq(_hear_fires(world), PackedInt32Array([40, 90]), "when the rooms are gone the roof is heard again")
	world.fires = [at.call(40.0, 0.05), at.call(90.0, 1.0), at.call(150.0, 1.0)]
	check_eq(_hear_fires(world), PackedInt32Array([90, 150]), "embers give way to flames")
	world.fires = []
	check_eq(_hear_fires(world), PackedInt32Array(), "all is burnt out")
	world.queue_free()


func test_walls_and_car_doors_keep_the_world_out() -> void:
	await start(&"free_roam")
	var homes := Game.interiors
	var cars := Game.vehicles
	var house := OneHouse.new()
	var cab := Cab.new()
	add_child(house)
	add_child(cab)
	player.place(Vector3(60, Game.world.get_floor_height(60, 92) + 0.05, 92), 0.0)
	var near := Node3D.new()
	var far := Node3D.new()
	add_child(near)
	add_child(far)
	near.global_position = player.global_position + Vector3(2, 1, 0)
	far.global_position = player.global_position + Vector3(14, 1, 0)
	var clock := Sfx.attach(&"clock_tick", near)
	var fire := Sfx.attach(&"house_burning", far)
	var open := fire.unit_size
	await seconds(0.3)
	var wind := AudioBeds.levels_for(Sfx.director.scene)[&"wind_calm"]
	Game.interiors = house
	await seconds(2.0)
	var scene := Sfx.director.scene
	check_near(scene.walled, 0.9, 0.02, "walls all round")
	check_eq(scene.house, 7, "of this house")
	check(fire.unit_size < open * 0.5 and fire.attenuation_filter_cutoff_hz < 1500.0, "what burns outside is dull and small (%.1f of %.1f, %d Hz)" % [fire.unit_size, open, fire.attenuation_filter_cutoff_hz])
	check_near(clock.unit_size, Sfx.get_entry(&"clock_tick").unit_size, 0.01, "the clock in the room is not")
	check(AudioBeds.levels_for(scene)[&"wind_calm"] < wind * 0.4, "the wind stays outside")
	Game.interiors = homes
	Game.vehicles = cab
	Settings.set_value(&"gameplay", &"human_view", 1)
	await seconds(2.0)
	check_near(scene.walled, 0.0, 0.01, "outside again")
	check_near(scene.cabin, 1.0, 0.01, "behind the doors of a car")
	check(fire.unit_size > open * 0.4 and fire.unit_size < open * 0.8, "a car's doors are thinner than a wall (%.1f of %.1f)" % [fire.unit_size, open])
	Game.vehicles = cars
	Settings.set_value(&"gameplay", &"human_view", 0)
	await seconds(2.0)
	check_near(fire.unit_size, open, 0.01, "and out of it everything sounds as before")
	for node: Node in [house, cab, near, far]:
		node.queue_free()


## A loop that its owner holds down, or that is far away, is not mixed; it goes on when it can be heard.
func test_silent_loops_rest() -> void:
	await start(&"free_roam")
	var place := Node3D.new()
	add_child(place)
	place.global_position = player.global_position + Vector3(3, 1, 0)
	var engine := Sfx.attach(&"engine_car_loop", place)
	await seconds(0.5)
	check(engine.playing, "a loop beside the listener sounds")
	engine.volume_db = -60.0
	await seconds(0.5)
	check(not engine.playing and engine.stream_paused, "held down it rests")
	engine.volume_db = 0.0
	await seconds(0.5)
	check(engine.playing, "and goes on")
	place.global_position += Vector3(engine.max_distance * 2.0, 0, 0)
	await seconds(0.5)
	check(not engine.playing, "far away it rests, too")
	place.queue_free()


## For a machine its own steps are no danger: no chase, no heart in the ears.
func test_a_machine_does_not_run_from_itself() -> void:
	Game.mode = Game.Mode.TRIPOD
	Game.chapter = &"quiet"
	Game.on_test_ground = true
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	await seconds(4.0)
	var scene := Sfx.director.scene
	# On a busy computer its body is read from the disk for a while longer.
	for i in 40:
		if scene.height > 15.0:
			break
		await seconds(0.5)
	check(scene.leads, "the ears know who leads")
	check(scene.threat < AudioScore.CHASE_ON, "nothing hunts it; fear at its feet makes the music uneasy (%.2f)" % scene.threat)
	check(not Sfx.director.score.chasing, "so no music runs after it")
	check(scene.height > 15.0, "it hears from up there (%.0f m)" % scene.height)
	Game.choose_mode(Game.Mode.HUMAN)
