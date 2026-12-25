class_name CrowdPopulation
extends PopulationProvider
## The people of the valley (contract: PopulationProvider). Builds them in prepare(), runs the clock of the
## simulation, answers questions about them, and keeps the count: active + evacuated + captured = initial.

const CAST := "res://models/humans/people.res"

@export var tuning: CrowdTuning
@export var body_material: ShaderMaterial
@export var head_material: ShaderMaterial
@export var hair_material: ShaderMaterial

var cast: CivCast
var crowd: CrowdLeaving
var looks: CrowdLooks
var drawing: CrowdRenderer
var avatars: CrowdAvatars
var dissolve: CrowdDissolve
var guides: CrowdGuides
var traffic: CrowdTraffic
var wardrobe: CivWardrobe
var initial := 0
var evacuated := 0
var captured := 0
var seed_number := 0

var _ready_to_run := false
var _changed := false
## Whose houses the people know (Game.interiors).
var _houses: InteriorProvider
var _threat_wait := 0.0
var _second := 0.0
var _panic_at := Vector3.INF
var _panic_radius := 0.0
var _panic := 0.0
var _panic_time := -1.0


func prepare() -> void:
	seed_number = int(Game.config.emergence_profile.random_seed) * 7919 + 17 if Game.config != null else 17
	cast = load(CAST)
	crowd = CrowdLeaving.new()
	crowd.rng.seed = seed_number
	var places: Array[CrowdPlace] = []
	for settlement in Game.world.get_settlements():
		places.append(CrowdPlace.make(settlement))
	var home := share_out(places, int(Game.config.initial_population))
	initial = home.size()
	crowd.setup(initial, cast.clip_table)
	crowd.home = home
	crowd.places = places
	crowd.setup_daily(cast, tuning)
	crowd.setup_storm(cast)
	crowd.setup_fear(cast)
	crowd.left_valley.connect(_on_left_valley)
	traffic = CrowdTraffic.new(crowd)
	for i in places.size():
		while not places[i].link(400):
			await get_tree().process_frame
	Events.loading_progress.emit(0.4, "Waking the valley")
	guides = CrowdGuides.new()
	guides.name = "Guides"
	add_child(guides)
	guides.setup(crowd, tuning)
	crowd.guides = guides
	looks = CrowdLooks.new()
	looks.setup(cast, places, home, crowd.rng)
	_give_habits()
	# Where the player will stand; the camera comes later.
	var starts := Game.world.get_sites(&"player_start")
	if Game.resume_state.has("player_at"):
		crowd.eye = Game.resume_state.player_at
	elif not starts.is_empty():
		crowd.eye = starts[0].position
	for i in initial:
		crowd.settle(i)
		if i % 300 == 299:
			Events.loading_progress.emit(0.4 + 0.5 * i / initial, "Waking the valley")
			await get_tree().process_frame
	avatars = CrowdAvatars.new()
	avatars.name = "Avatars"
	add_child(avatars)
	avatars.setup(cast, crowd, looks, tuning, body_material, head_material, hair_material)
	drawing = CrowdRenderer.new()
	drawing.name = "Crowd"
	drawing.avatars = avatars
	add_child(drawing)
	drawing.setup(cast, crowd, looks, tuning)
	dissolve = CrowdDissolve.new()
	dissolve.name = "Dissolve"
	add_child(dissolve)
	dissolve.setup(cast, crowd, drawing.materials[0])
	Events.settings_changed.connect(_on_settings_changed)
	Events.emergence_strike.connect(_on_strike)
	Events.emergence_phase_changed.connect(_on_phase_changed)
	Events.weather_changed.connect(_on_weather_changed)
	Events.ground_impact.connect(_on_impact)
	Events.machine_horn.connect(_on_horn)
	Events.machine_weapon_fired.connect(_on_weapon_fired)
	_ready_to_run = true
	_changed = true


## Settlement of every person. The map says how many live where; the game says how many there are in all.
static func share_out(places: Array[CrowdPlace], wanted: int) -> PackedInt32Array:
	var total := 0
	for here in places:
		total += here.info.population
	var home := PackedInt32Array()
	var count := mini(wanted, total)
	var owed := 0.0
	for p in places.size():
		owed += float(count) * places[p].info.population / maxf(total, 1.0)
		while home.size() < roundi(owed):
			home.append(p)
	return home


## Pace and gait by age, a side of the pavement, a temper.
func _give_habits() -> void:
	var walk := cast.clip(&"walk")
	var stroll := cast.clip(&"stroll")
	var old := cast.clip(&"walk_old")
	var brisk := cast.clip(&"walk_brisk")
	for i in initial:
		var rng := crowd.rng
		var years := looks.age[i]
		var pace := rng.randfn(1.32, 0.16) - maxf(years - 45.0, 0.0) * 0.012
		crowd.pace[i] = clampf(pace, 0.7, 1.75)
		crowd.gait[i] = old if years > 68.0 else (brisk if pace > 1.5 else (stroll if pace < 1.24 else walk))
		crowd.stride[i] = 0.5 * (looks.width[i] + looks.height[i])
		crowd.lane[i] = rng.randf_range(-0.15, 0.75)
		var dice := rng.randf()
		crowd.temper[i] = CrowdFear.Temper.STEADY if dice < 0.4 else (CrowdFear.Temper.FROZEN if dice < 0.52 else (CrowdFear.Temper.HELPER if dice < 0.64
			else (CrowdFear.Temper.LEADER if dice < 0.7 else (CrowdFear.Temper.CURIOUS if dice < 0.8 else (CrowdFear.Temper.FAST if years < 45.0 else CrowdFear.Temper.SLOW)))))


func _process(delta: float) -> void:
	if not _ready_to_run:
		return
	_threat_wait -= delta
	if _threat_wait <= 0.0:
		_threat_wait = 0.25
		_look_for_machines()
	if Game.interiors != _houses:
		_meet_houses()
	_second += delta
	if _second >= 1.0:
		crowd.pass_second(_second)
		if crowd.rooms != null:
			crowd.rooms.pass_second()
		_second = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		crowd.eye = camera.global_position
		crowd.gaze = -camera.global_basis.z
	# What comes all at once is spread over a few pictures; whoever waits longer gets more turns.
	var most := mini(tuning.decisions, tuning.usual_decisions + 6 * crowd.ticks_behind())
	crowd.advance(delta, int(most * clampf(delta * 60.0, 1.0, 4.0)))
	drawing.update(delta, camera)
	dissolve.update()
	avatars.update(delta, camera.global_position if camera != null else Vector3.ZERO)
	if _changed:
		_changed = false
		Events.population_changed.emit(get_active_count(), evacuated, captured)


## Houses one can enter come later than the people who live in them; until then Game has a provider
## without any.
func _meet_houses() -> void:
	if crowd.rooms != null:
		crowd.rooms.close_all()
	if is_instance_valid(_houses):
		_houses.opened.disconnect(crowd.rooms.open)
		_houses.closed.disconnect(crowd.rooms.close)
	_houses = Game.interiors
	crowd.rooms = CrowdRooms.new(crowd)
	_houses.opened.connect(crowd.rooms.open)
	_houses.closed.connect(crowd.rooms.close)
	if is_instance_valid(Game.player) and _houses.is_inside(Game.player.global_position + Vector3.UP):
		crowd.rooms.open(_houses.get_building_at(Game.player.global_position + Vector3.UP))


func _look_for_machines() -> void:
	crowd.threats.clear()
	for machine in Game.machines.get_machines():
		if is_instance_valid(machine):
			crowd.threats.append(machine.global_position)


# -- questions ------------------------------------------------------------------------------

func get_active_count() -> int:
	return initial - evacuated - captured


func get_initial_count() -> int:
	return initial


func get_evacuated_count() -> int:
	return evacuated


func get_captured_count() -> int:
	return captured


func find_nearest(at: Vector3, radius: float) -> Vector3:
	if not _ready_to_run:
		return Vector3.INF
	var best := Vector3.INF
	var nearest := radius * radius
	# Small circles first: most of the time somebody is near.
	var ring := minf(32.0, radius)
	while true:
		for i in crowd.people_in(at, ring):
			if crowd.mode[i] <= CrowdState.Mode.INSIDE:
				continue
			var p := crowd.where(i)
			var d := p.distance_squared_to(at)
			if d < nearest:
				nearest = d
				best = p
		if best != Vector3.INF or ring >= radius:
			return best
		ring = minf(ring * 2.5, radius)
	return best


func count_in_radius(at: Vector3, radius: float) -> int:
	return crowd.people_in(at, radius).size() if _ready_to_run else 0


func get_hotspots(max_results := 6) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _ready_to_run:
		return out
	var keys := PackedInt64Array()
	var counts := crowd.coarse_count
	for c in counts.size():
		if counts[c] > 0:
			keys.append(counts[c] * 100000 + c)
	keys.sort()
	for n in range(keys.size() - 1, maxi(keys.size() - 1 - max_results, -1), -1):
		var c := int(keys[n] % 100000)
		out.append({"position": _middle_of(c), "count": int(keys[n] / 100000)})
	return out


## Average place of up to a few dozen people in a coarse cell.
func _middle_of(c: int) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	@warning_ignore("integer_division")
	var cx := c / CrowdState.COARSE_SIDE * CrowdState.COARSE
	var cz := c % CrowdState.COARSE_SIDE * CrowdState.COARSE
	for dx in CrowdState.COARSE:
		for dz in CrowdState.COARSE:
			var i := crowd.cell_head[(cx + dx) * CrowdState.SIDE + cz + dz]
			var taken := 0
			while i >= 0 and taken < 8:
				sum += crowd.where(i)
				count += 1
				taken += 1
				i = crowd.cell_next[i]
	return sum / maxf(count, 1.0)


func get_panic_at(at: Vector3, radius := 120.0) -> float:
	if not _ready_to_run:
		return 0.0
	# The sound asks ten times a second; the answer changes slowly.
	if crowd.now - _panic_time < 0.25 and at.distance_squared_to(_panic_at) < 100.0 and radius == _panic_radius:
		return _panic
	_panic_time = crowd.now
	_panic_at = at
	_panic_radius = radius
	var sum := 0.0
	var count := 0
	if radius < 60.0:
		for i in crowd.people_in(at, radius):
			sum += crowd.fear[i]
			count += 1
	else:
		# Of a wide circle a few from every cell will do: neighbours are about equally afraid.
		var fear := crowd.fear
		var next := crowd.cell_next
		for cell in CrowdState.cells_in(at.x, at.z, radius - CrowdState.CELL * 0.5):
			var i := crowd.cell_head[cell]
			var asked := 0
			while i >= 0 and asked < 3:
				sum += fear[i]
				asked += 1
				i = next[i]
			count += asked
	_panic = clampf(sum / maxf(count, 1.0), 0.0, 1.0)
	return _panic


# -- events of the world --------------------------------------------------------------------

func capture_along(from: Vector3, to: Vector3, radius: float) -> int:
	if not _ready_to_run:
		return 0
	var middle := (from + to) * 0.5
	var taken := 0
	var line := to - from
	var length := maxf(line.length_squared(), 0.0001)
	for i in crowd.people_in(middle, sqrt(length) * 0.5 + radius):
		if crowd.mode[i] == CrowdState.Mode.INSIDE:
			continue
		var at := crowd.where(i) + Vector3(0.0, 0.9, 0.0)
		var f := clampf((at - from).dot(line) / length, 0.0, 1.0)
		var near := from + line * f
		if Vector2(at.x - near.x, at.z - near.z).length() <= radius and absf(at.y - near.y) < radius + 2.0:
			dissolve.take(i, looks.height[i])
			if taken < 3:
				Sfx.play_3d(&"civilian_dissolve", at)
			take_out(i)
			taken += 1
	if taken > 0:
		captured += taken
		_changed = true
		Events.civilians_captured.emit(taken, to)
	return taken


func raise_alarm(at: Vector3, radius: float, level: float) -> void:
	if _ready_to_run:
		crowd.alarm(at, radius, level)
		Events.alarm_raised.emit(at, radius, level)


func rally(at: Vector3, radius: float) -> int:
	if not _ready_to_run:
		return 0
	var heard := 0
	for i in crowd.people_in(at, radius):
		if crowd.mode[i] > CrowdState.Mode.INSIDE and crowd.mode[i] != CrowdState.Mode.LEAVE:
			crowd.call_out(i)
			heard += 1
	return heard


func step_out(at: Vector3, yaw: float, fright := 0.0) -> bool:
	return _ready_to_run and traffic.step_out(at, yaw, fright) >= 0


## One dressed person outside the crowd (see CivWardrobe).
func make_figure(who := -1) -> PersonFigure:
	if cast == null:
		return null
	if wardrobe == null:
		wardrobe = CivWardrobe.new(cast, body_material, head_material, hair_material)
	return wardrobe.make(who)


func scatter_light(at: Vector3, height: float) -> void:
	if _ready_to_run:
		dissolve.glitter(at, height)


func catch_up(from: Vector3, share := 1.0) -> void:
	if _ready_to_run:
		CrowdCatchUp.new(crowd, from, share)


func make_way(from: Vector3, to: Vector3, width: float, seconds: float) -> int:
	return traffic.make_way(from, to, width, seconds) if _ready_to_run else 0


func set_focus(_node: Node3D) -> void:
	pass


func _on_left_valley(i: int, site: SiteInfo) -> void:
	take_out(i)
	evacuated += 1
	_changed = true
	Events.civilians_evacuated.emit(1, site)


## Somebody is no longer in the valley.
func take_out(i: int) -> void:
	crowd.mode[i] = CrowdState.Mode.GONE
	crowd.sleep(i)
	crowd.leave_map(i)
	guides.release(i)
	avatars.drop(i)


func save_state() -> Dictionary:
	return CrowdMemory.write(self) if _ready_to_run else {}


func load_state(state: Dictionary) -> void:
	if _ready_to_run and not state.is_empty():
		CrowdMemory.read(self, state)
		_changed = true


# -- what the world does to them ------------------------------------------------------------

func _on_strike(_event: EmergenceEvent, _index: int, _total: int, at: Vector3) -> void:
	crowd.strike(at)


func _on_phase_changed(event: EmergenceEvent, phase: int, _previous: int) -> void:
	# The newest event is the one people look at.
	if phase != EmergenceEvent.Phase.COMPLETE and phase != EmergenceEvent.Phase.CANCELLED:
		crowd.storm = event
		if phase == EmergenceEvent.Phase.EMERGENCE:
			crowd.rouse(event.position(), 260.0)


## Bad weather empties the streets. The states are those of the atmosphere.
func _on_weather_changed(state: StringName) -> void:
	var bad := {&"rain": 0.8, &"storm": 0.82, &"unnatural": 0.7, &"fog": 0.62}
	crowd.set_weather(bad.get(state, tuning.indoors), state == &"rain" or state == &"storm")


func _on_impact(at: Vector3, radius: float, strength: float) -> void:
	crowd.alarm(at, maxf(radius * 2.5, 40.0), clampf(0.35 + strength * 0.5, 0.0, 1.0))


func _on_horn(_machine: Node3D, at: Vector3) -> void:
	crowd.alarm(at, 650.0, 0.6)


func _on_weapon_fired(_machine: Node3D, _origin: Vector3, target: Vector3) -> void:
	crowd.alarm(target, 150.0, 1.0)


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		avatars.apply_settings()
		drawing.apply_settings()
