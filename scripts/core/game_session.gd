class_name GameSession
extends Node3D
## Builds a playable session from the subsystem scenes and moves it through the
## story phases. Any missing subsystem is replaced by a stand-in, so each one
## can be developed and tested by itself.
##
## Both modes play in the same valley with the same people, machines and weather. Only who the
## player is, what is on the screen and the story differ (see PARTS).

const WORLD := "res://scenes/world/world.tscn"
const ATMOSPHERE := "res://scenes/environment/atmosphere.tscn"
const POPULATION := "res://scenes/humans/population.tscn"
const MACHINES := "res://scenes/tripod/machine_director.tscn"
const INTERIORS := "res://scenes/interiors/interiors.tscn"
const VEHICLES := "res://scenes/vehicles/vehicles.tscn"
## Per Game.Mode: who is played, what is on the screen, what there is to do.
const PARTS: Array[Dictionary] = [
	{&"player": "res://scenes/player/player.tscn", &"hud": "res://scenes/ui/hud.tscn", &"story": "res://scenes/main/story_director.tscn"},
	{&"player": "res://scenes/tripod/machine_player.tscn", &"hud": "res://scenes/ui/machine_hud.tscn", &"story": "res://scenes/tripod/machine_story.tscn"},
]
const STAGE_WORLD := "res://tests/harness/stage_world.tscn"
## Seconds between saves while playing.
const KEEP_EVERY := 20.0
## Where a person is asked for indoors: well above the floor they stand on.
const CHEST := Vector3(0.0, 0.5, 0.0)
## Milliseconds the rooms of a house may take when a saved day goes on in it.
const ROOMS_WAIT := 15000

## Seconds since the session became playable.
var elapsed := 0.0
var is_ready := false

var _invasion_time := 0.0
var _next_remote_at := INF
var _remote_sites: Array[SiteInfo] = []
var _keep_in := KEEP_EVERY
## False while anything is still being put in place or already being taken down.
var _can_keep := false


func _ready() -> void:
	Game.session = self
	Events.emergence_phase_changed.connect(_on_emergence_phase_changed)
	await _build()


func _exit_tree() -> void:
	_can_keep = false
	if Game.session == self:
		Emergence.reset()
		Game.clear_services()


## The phone takes the screen away, or the window closes.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST]:
		keep()


func _physics_process(delta: float) -> void:
	if not is_ready or get_tree().paused:
		return
	elapsed += delta
	_keep_in -= delta
	if _keep_in <= 0.0:
		keep()
	if Game.phase == Game.Phase.PROLOGUE and Game.mode == Game.Mode.HUMAN and Game.chapter != &"free_roam":
		if elapsed >= Game.config.prologue_seconds:
			begin_emergence()
	elif Game.phase == Game.Phase.INVASION:
		_invasion_time += delta
		if _invasion_time >= _next_remote_at:
			_begin_remote_emergence()


## What every player can do, whoever it is.
func _unhandled_input(event: InputEvent) -> void:
	if not is_ready or not Game.is_in_session():
		return
	if event.is_action_pressed(&"camera_mode") and Game.view:
		Game.view.next_mode()
	elif event.is_action_pressed(&"vehicle"):
		Game.vehicles.toggle_ride()


## Start the main event now. Safe to call more than once.
func begin_emergence() -> EmergenceEvent:
	if Emergence.primary:
		return Emergence.primary
	return Emergence.begin_primary(_primary_site(), Game.config.emergence_profile)


## Store this moment, so that the game can go on from it later.
func keep() -> void:
	_keep_in = KEEP_EVERY
	if not Game.keeps_session or not _can_keep or not Game.is_in_session():
		return
	if SavedSession.write(save_state(), Game.mode) != OK:
		push_warning("The session could not be saved.")


func save_state() -> Dictionary:
	var open_sites := PackedVector3Array()
	for site in _remote_sites:
		open_sites.append(site.position)
	var state := {
		"mode": Game.mode, "chapter": String(Game.chapter), "elapsed": elapsed, "stats": Game.stats.duplicate(true),
		"invasion_time": _invasion_time, "next_remote_at": _next_remote_at, "remote_sites": open_sites,
		"events": Emergence.save_state(), "world": Game.world.save_state(), "weather": Game.weather.save_state(),
		"population": Game.population.save_state(), "machines": Game.machines.save_state(),
		"interiors": Game.interiors.save_state(), "vehicles": Game.vehicles.save_state(),
	}
	if Game.player:
		state["player_at"] = Game.player.global_position
		state["indoors"] = Game.interiors.get_building_at(Game.player.global_position + CHEST)
	for part: Array in _optional_parts():
		state[part[0]] = (part[1] as Node).call(&"save_state")
	return state


## Go on from a saved moment. The order matters: ground before what stands on it,
## events before the machines they brought, the house and the car before whoever sits in them.
func _continue(state: Dictionary) -> void:
	elapsed = state.get("elapsed", 0.0)
	Game.stats = state.get("stats", {})
	Game.world.load_state(state.get("world", {}))
	Game.weather.load_state(state.get("weather", {}))
	var open_sites: PackedVector3Array = state.get("remote_sites", PackedVector3Array())
	_remote_sites = _remote_sites.filter(func(site: SiteInfo) -> bool: return open_sites.has(site.position))
	Emergence.continue_from(state.get("events", []), _site_at, Game.config.emergence_profile)
	_invasion_time = state.get("invasion_time", 0.0)
	_next_remote_at = state.get("next_remote_at", INF)
	Game.population.load_state(state.get("population", {}))
	Game.machines.load_state(state.get("machines", {}))
	Game.interiors.load_state(state.get("interiors", {}))
	Game.vehicles.load_state(state.get("vehicles", {}))
	for part: Array in _optional_parts():
		(part[1] as Node).call(&"load_state", state.get(part[0], {}))
	_come_in(state.get("indoors", -1))


## The player and the story, if they can be saved: [name, node].
func _optional_parts() -> Array[Array]:
	var parts: Array[Array] = []
	var story := get_tree().get_first_node_in_group(&"story")
	for part: Array in [["player", Game.player], ["story", story]]:
		if part[1] and (part[1] as Node).has_method(&"save_state") and (part[1] as Node).has_method(&"load_state"):
			parts.append(part)
	return parts


func _site_at(position: Vector3) -> SiteInfo:
	for site in Game.world.get_sites(&"emergence"):
		if site.position.distance_to(position) < 5.0:
			return site
	return SiteInfo.make(&"emergence", "", position, 30.0)


func _build() -> void:
	Game.set_phase(Game.Phase.LOADING)
	Events.loading_progress.emit(0.02, "Surveying the valley")
	await _add_subsystem(STAGE_WORLD if Game.on_test_ground else WORLD, STAGE_WORLD)
	Events.loading_progress.emit(0.55, "Reading the sky")
	await _add_subsystem(ATMOSPHERE)
	Events.loading_progress.emit(0.65, "Waking the towns")
	await _add_subsystem(POPULATION)
	Events.loading_progress.emit(0.78, "Listening underground")
	await _add_subsystem(MACHINES)
	Events.loading_progress.emit(0.84, "Unlocking the doors")
	await _add_subsystem(INTERIORS)
	Events.loading_progress.emit(0.88, "Looking for the keys")
	await _add_subsystem(VEHICLES)
	Events.loading_progress.emit(0.91, "Finding your feet" if Game.mode == Game.Mode.HUMAN else "Waking the machine")
	_add_player()
	for part: StringName in [&"hud", &"story"]:
		if ResourceLoader.exists(PARTS[Game.mode][part]):
			add_child((load(PARTS[Game.mode][part]) as PackedScene).instantiate())
	await _wait_for_ground()
	_remote_sites = Game.world.get_sites(&"emergence").duplicate()
	if not _remote_sites.is_empty():
		_remote_sites.remove_at(0)
	Game.weather.set_time_of_day(Game.config.start_hour)
	await PictureDiet.apply(Settings.level() == Settings.Quality.LOW, get_tree())
	Events.settings_changed.connect(_on_settings_changed)
	is_ready = true
	Events.loading_progress.emit(1.0, "")
	Game.set_phase(Game.Phase.PROLOGUE)
	Events.session_ready.emit()
	if Game.resume_state.is_empty():
		_apply_chapter()
	else:
		_continue(Game.resume_state)
		Game.resume_state = {}
	_can_keep = true
	keep()


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		PictureDiet.apply(Settings.level() == Settings.Quality.LOW, get_tree())


## Load a subsystem and give it its slot in Game. When there is none, the inert
## default stays in place.
func _add_subsystem(path: String, stand_in := "") -> void:
	var chosen := path if ResourceLoader.exists(path) else stand_in
	if chosen.is_empty() or not ResourceLoader.exists(chosen):
		return
	var shaders := ShaderGate.compile(chosen)
	ResourceLoader.load_threaded_request(chosen)
	while ResourceLoader.load_threaded_get_status(chosen) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var node := (ResourceLoader.load_threaded_get(chosen) as PackedScene).instantiate()
	shaders.clear()
	add_child(node)
	if node.has_method(&"prepare"):
		@warning_ignore("redundant_await")
		await node.call(&"prepare")
	# Only now: sound, weather and player already ask every frame, and nobody
	# should have to answer before it has loaded.
	if node is WorldProvider:
		Game.world = node
	elif node is WeatherProvider:
		Game.weather = node
	elif node is PopulationProvider:
		Game.population = node
	elif node is MachineProvider:
		Game.machines = node
	elif node is InteriorProvider:
		Game.interiors = node
	elif node is VehicleProvider:
		Game.vehicles = node


## The player enters the tree where the session begins: a person at the first gauge, a machine
## where the ground opens, or in a quiet valley where it can stand.
func _add_player() -> void:
	if not ResourceLoader.exists(PARTS[Game.mode][&"player"]):
		# Another team's worktree: play as a person there.
		Game.mode = Game.Mode.HUMAN
	if not ResourceLoader.exists(PARTS[Game.mode][&"player"]):
		return
	var starts := Game.world.get_sites(&"player_start")
	var start := starts[0] if not starts.is_empty() else SiteInfo.make(&"player_start", "", Vector3(0, 0, 60))
	if Game.mode == Game.Mode.TRIPOD:
		start = _primary_site()
	var player := (load(PARTS[Game.mode][&"player"]) as PackedScene).instantiate() as Node3D
	player.position = start.position + Vector3.UP * 0.1
	player.position.y = Game.world.get_floor_height(start.position.x, start.position.z) + 0.1
	player.rotation.y = start.yaw
	if Game.resume_state.has("player_at"):
		player.position = Game.resume_state.player_at
	add_child(player)
	# Whoever was in a house stands still until its rooms are there again.
	player.set_physics_process(Game.resume_state.get("indoors", -1) < 0)
	Game.player = player
	Game.world.set_focus(player)
	Game.population.set_focus(player)
	Game.machines.set_focus(player)
	Game.weather.set_focus(player)
	if Game.mode == Game.Mode.HUMAN:
		# A machine that walks through a town looks into no room.
		Game.interiors.set_focus(player)
	Game.vehicles.set_focus(player)
	Events.player_spawned.emit(player)


func _wait_for_ground() -> void:
	var at := Game.player.global_position if Game.player else Vector3.ZERO
	# The world itself decides when it waits no longer (WorldStreamer.patience).
	var deadline := Time.get_ticks_msec() + 150000
	while not Game.world.is_ready_at(at) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	var house: int = Game.resume_state.get("indoors", -1)
	deadline = Time.get_ticks_msec() + ROOMS_WAIT
	while house >= 0 and Game.interiors.get_building_at(at + CHEST) != house and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


## Whoever was in a house goes on there, or in front of its door if it cannot be entered any more.
func _come_in(house: int) -> void:
	Game.player.set_physics_process(true)
	if house < 0 or Game.interiors.get_building_at(Game.player.global_position + CHEST) == house:
		return
	var object := Game.world.get_object(house)
	if object == null:
		return
	var out := object.place * Vector3(0.0, 0.0, -object.size.z * 0.5 - 2.0)
	out.y = Game.world.get_floor_height(out.x, out.z) + 0.1
	Game.player.call(&"place", out)


func _primary_site() -> SiteInfo:
	var sites := Game.world.get_sites(&"emergence")
	return sites[0] if not sites.is_empty() else SiteInfo.make(&"emergence", "", Vector3.ZERO, 30.0)


func _apply_chapter() -> void:
	if Game.mode == Game.Mode.TRIPOD:
		_apply_machine_chapter()
		return
	match Game.chapter:
		&"storm":
			begin_emergence()
		&"lightning":
			begin_emergence().skip_to(EmergenceEvent.Phase.LIGHTNING)
		&"wait":
			begin_emergence().skip_to(EmergenceEvent.Phase.WAIT)
		&"emergence":
			begin_emergence().skip_to(EmergenceEvent.Phase.EMERGENCE)
		&"invasion":
			_skip_into(EmergenceEvent.Phase.COMPLETE, 1.0)


## The machine that comes out of the ground is the player's (MachinePlayer waits for it). In the
## quiet valley there is no event: MachinePlayer asks Game.machines for one that already stands.
func _apply_machine_chapter() -> void:
	match Game.chapter:
		&"march":
			_skip_into(EmergenceEvent.Phase.COMPLETE, 1.0)
		&"quiet":
			# No storm; but nobody strolls about between legs like these.
			Game.population.catch_up(Game.player.global_position, 0.6)
		_:
			_skip_into(EmergenceEvent.Phase.EMERGENCE, Game.config.rising_from)


## Where the ground has already opened nobody goes for a stroll any more.
func _skip_into(phase: EmergenceEvent.Phase, share: float) -> void:
	var event := begin_emergence()
	event.skip_to(phase, share if phase == EmergenceEvent.Phase.EMERGENCE else 0.0)
	Game.population.catch_up(event.position(), share)


func _on_emergence_phase_changed(event: EmergenceEvent, phase: int, _previous: int) -> void:
	if not event.is_primary or Game.phase == Game.Phase.ENDED:
		return
	match phase:
		EmergenceEvent.Phase.DARK_CLOUDS, EmergenceEvent.Phase.YELLOW_CLOUDS, EmergenceEvent.Phase.LIGHTNING:
			Game.set_phase(Game.Phase.STORM)
		EmergenceEvent.Phase.WAIT:
			Game.set_phase(Game.Phase.WAIT)
		EmergenceEvent.Phase.EMERGENCE:
			Game.set_phase(Game.Phase.EMERGENCE)
		EmergenceEvent.Phase.COMPLETE:
			Game.set_phase(Game.Phase.INVASION)
			_invasion_time = 0.0
			_next_remote_at = Game.config.first_remote_delay
	keep()


func _begin_remote_emergence() -> void:
	var operating := Game.machines.get_machines().size() + Emergence.active.size()
	if _remote_sites.is_empty() or operating >= Game.config.max_machines:
		_next_remote_at = _invasion_time + 30.0
		return
	# Prefer a site far from every working machine, so pressure spreads.
	var best := 0
	var best_score := -INF
	for i in _remote_sites.size():
		var nearest := Game.machines.get_nearest(_remote_sites[i].position)
		var score := nearest.global_position.distance_to(_remote_sites[i].position) if nearest else 0.0
		if score > best_score:
			best_score = score
			best = i
	var site: SiteInfo = _remote_sites.pop_at(best)
	Emergence.begin_remote(site)
	_next_remote_at = _invasion_time + Game.config.remote_interval
