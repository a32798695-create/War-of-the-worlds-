class_name AudioPlaces
extends Node3D
## Sounds that belong to a spot: running water, the ironworks, church bell,
## siren, single birds. They move or start as the listener walks about.

const WATER_RINGS: Array[float] = [6.0, 18.0, 40.0, 80.0]
const WATER_DIRECTIONS := 10
## The town siren starts with this strike and dies with the power at the last.
const SIREN_FROM := 7
## Only a place with so many workers can be heard for a kilometre.
const WORKS := 100
## The organ of the fair is heard so far, metres, and its bellows are empty as soon as the rides stand.
const ORGAN_REACH := 420.0
const ORGAN_RUNS_DOWN := 6.5

var _water: AudioStreamPlayer3D
var _water_kind: StringName = &""
var _water_at := Vector3.INF
var _works: AudioStreamPlayer3D
var _organ: AudioStreamPlayer3D
## Wind in its bellows, 0..1; below 0: not asked yet.
var _bellows := -1.0
var _siren: AudioStreamPlayer3D
var _siren_until := 0.0
var _scan := 0.0
var _next_bird := 4.0
var _next_rumble := 6.0
var _next_toll := INF
var _tolls := 0
var _quarters := false
var _last_quarter := -1
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Events.ground_impact.connect(_on_impact)


func update(delta: float, scene: AudioScene) -> void:
	_clock += delta
	if not scene.in_session:
		_silence()
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.7
		_find_water(scene)
		_follow_works(scene)
	_flow(delta)
	_play_organ(delta, scene)
	_birds(delta, scene)
	_rumble(delta, scene)
	_bell(scene)
	_wail(scene)


## Look for the nearest water in rings round the listener and put its sound there.
func _find_water(scene: AudioScene) -> void:
	var best := INF
	var at := Vector3.INF
	for ring: float in WATER_RINGS:
		for i in WATER_DIRECTIONS:
			var way := Vector2.from_angle(TAU * i / WATER_DIRECTIONS + ring)
			var x := scene.eye.x + way.x * ring
			var z := scene.eye.z + way.y * ring
			if Game.world.get_water_depth(x, z) > 0.08 and ring < best:
				best = ring
				at = Vector3(x, Game.world.get_water_height(x, z), z)
		if best < INF:
			break
	_water_at = at
	if at == Vector3.INF:
		return
	var biome := Game.world.get_biome(at.x, at.z)
	var kind := &"lake"
	if biome == WorldProvider.Biome.RIVERSIDE:
		kind = &"river" if Game.world.get_water_depth(at.x, at.z) > 0.6 else &"stream"
	if (kind != _water_kind or _water == null) and Sfx.get_entry(kind).fetch():
		_water_kind = kind
		if _water:
			_water.queue_free()
		_water = Sfx.attach(kind, self)
		if _water:
			_water.volume_db = -60.0
			_water.global_position = at


func _flow(delta: float) -> void:
	if _water == null:
		return
	if _water_at != Vector3.INF:
		_water.global_position = _water.global_position.lerp(_water_at, 1.0 - exp(-delta * 1.5))
	var goal := Sfx.get_entry(_water_kind).volume_db if _water_at != Vector3.INF else -60.0
	_water.volume_db = move_toward(_water.volume_db, goal, delta * 24.0)


func _follow_works(scene: AudioScene) -> void:
	var place: SettlementInfo = null
	for settlement: SettlementInfo in Game.world.get_settlements():
		if settlement.kind == SettlementInfo.Kind.INDUSTRIAL and settlement.population >= WORKS and settlement.center.distance_to(scene.eye) < 1200.0:
			place = settlement
	# The power fails with the last strike, and the works fall silent.
	var running := place != null and scene.event_phase < EmergenceEvent.Phase.WAIT
	if running and _works == null and Sfx.get_entry(&"ironworks").fetch():
		_works = Sfx.attach(&"ironworks", self)
	if _works:
		if place:
			_works.global_position = place.center + Vector3.UP * 14.0
		_works.volume_db = move_toward(_works.volume_db, 0.0 if running else -70.0, 6.0)
		if _works.volume_db < -65.0:
			_works.queue_free()
			_works = null


## The waltz of the carousel. When the power fails it slows down with the rides and dies.
func _play_organ(delta: float, scene: AudioScene) -> void:
	var on := Game.weather.get_power() > 0.5
	_bellows = move_toward(_bellows, 1.0 if on else 0.0, delta / ORGAN_RUNS_DOWN) if _bellows >= 0.0 else (1.0 if on else 0.0)
	if _organ == null:
		var there := Game.world.get_sites(&"carousel")
		if _bellows > 0.05 and not there.is_empty() and there[0].position.distance_to(scene.eye) < ORGAN_REACH and Sfx.get_entry(&"fair_organ").fetch():
			_organ = Sfx.attach(&"fair_organ", self)
			if _organ:
				_organ.global_position = there[0].position + Vector3.UP * 2.6
	elif _bellows <= 0.05 or _organ.global_position.distance_to(scene.eye) > ORGAN_REACH * 1.1:
		_organ.queue_free()
		_organ = null
	else:
		_organ.pitch_scale = lerpf(0.42, 1.0, _bellows)
		_organ.volume_db = Sfx.get_entry(&"fair_organ").volume_db + linear_to_db(smoothstep(0.0, 0.4, _bellows))


## One bird now and then from a real direction gives the chorus depth.
func _birds(delta: float, scene: AudioScene) -> void:
	_next_bird -= delta
	if _next_bird > 0.0:
		return
	_next_bird = _rng.randf_range(5.0, 15.0)
	if scene.wind > 0.7 or scene.rain > 0.3 or scene.hush > 0.1:
		return
	var way := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(18.0, 70.0)
	var at := scene.eye + Vector3(way.x, _rng.randf_range(4.0, 12.0), way.y)
	if scene.gloom > 0.12:
		# The crows know first.
		if scene.event_phase == EmergenceEvent.Phase.DARK_CLOUDS:
			Sfx.play_3d(&"crow_call", at + Vector3.UP * 25.0)
			_next_bird = _rng.randf_range(1.5, 4.0)
	elif scene.night > 0.6:
		if _rng.randf() < 0.35 * scene.trees + 0.1:
			Sfx.play_3d(&"owl_call", at)
	elif _rng.randf() < 0.35 + 0.6 * scene.trees:
		Sfx.play_3d([&"bird_call", &"bird_call", &"dove_call", &"crow_call"][_rng.randi() % 4], at)


## The storm mutters to itself before the first strike and after the last.
func _rumble(delta: float, scene: AudioScene) -> void:
	_next_rumble -= delta
	if _next_rumble > 0.0:
		return
	_next_rumble = _rng.randf_range(9.0, 19.0)
	if scene.gloom < 0.35 or scene.hush > 0.35 or scene.event_phase == EmergenceEvent.Phase.LIGHTNING:
		return
	var way := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(4200.0, 7500.0)
	Sfx.play_3d(&"thunder_far", scene.eye + Vector3(way.x, 900.0, way.y), _rng.randf_range(-9.0, -3.0))


func _town() -> SettlementInfo:
	var best: SettlementInfo = null
	for settlement: SettlementInfo in Game.world.get_settlements():
		if best == null or settlement.population > best.population:
			best = settlement
	return best


## The church clock: one, two and three strokes at the quarters and the hour in
## full while there is peace. Later it rings on and on.
func _bell(scene: AudioScene) -> void:
	var quarter := floori(Game.weather.get_time_of_day() * 4.0)
	if _last_quarter < 0:
		_last_quarter = quarter
	if quarter != _last_quarter:
		_last_quarter = quarter
		if scene.gloom < 0.1:
			@warning_ignore("integer_division")
			var hour := quarter / 4
			_tolls = quarter % 4 if quarter % 4 > 0 else (hour + 11) % 12 + 1
			_quarters = quarter % 4 > 0
			_next_toll = _clock + 0.5
	if scene.event_phase == EmergenceEvent.Phase.EMERGENCE and scene.event_progress > 0.08 and _next_toll == INF:
		_tolls = 40
		_quarters = false
		_next_toll = _clock + 2.0
	if _clock < _next_toll:
		return
	_tolls -= 1
	_next_toll = _clock + (_rng.randf_range(1.5, 2.3) if scene.gloom > 0.5 else 2.9) if _tolls > 0 else INF
	var town := _town()
	if town:
		# The quarters are struck on the smaller bell.
		Sfx.play_3d(&"bell_church", town.plaza + Vector3(30.0, 18.0, -20.0), -4.0 if _quarters or scene.gloom > 0.5 else 0.0, 1.34 if _quarters else 1.0)


## A hand siren over the main town: through the strikes until the power dies,
## and again from the first walk of the machine.
func _wail(scene: AudioScene) -> void:
	var on := scene.event_phase == EmergenceEvent.Phase.LIGHTNING and scene.strikes >= SIREN_FROM
	if scene.event_phase == EmergenceEvent.Phase.EMERGENCE and scene.event_progress > 0.35:
		on = true
	if scene.event_phase == EmergenceEvent.Phase.COMPLETE:
		if _siren_until == 0.0:
			_siren_until = _clock + 95.0
		on = _clock < _siren_until
	if on and _siren == null and Sfx.get_entry(&"siren_town").fetch():
		var town := _town()
		if town:
			_siren = Sfx.attach(&"siren_town", self, false)
			if _siren:
				_siren.global_position = town.plaza + Vector3(-40.0, 14.0, 25.0)
				_siren.play(0.0)
				Events.caption.emit("[a siren winds up over the town]", 3.5)
	elif not on and _siren:
		# Losing power, the rotor runs down.
		_siren.pitch_scale = maxf(_siren.pitch_scale - 0.004, 0.35)
		_siren.volume_db -= 0.12
		if _siren.volume_db < -40.0:
			_siren.queue_free()
			_siren = null


## Under a heavy tread windows burst in the streets and trunks snap in the woods.
func _on_impact(position: Vector3, radius: float, strength: float) -> void:
	if strength < 0.5 or _rng.randf() > 0.4 or not Game.is_in_session():
		return
	var aside := Vector2.from_angle(_rng.randf() * TAU) * radius * 2.0
	var at := position + Vector3(aside.x, 2.5, aside.y)
	match Game.world.get_biome(position.x, position.z):
		WorldProvider.Biome.TOWN, WorldProvider.Biome.INDUSTRIAL:
			Sfx.play_3d(&"glass_break", at, linear_to_db(clampf(strength, 0.5, 1.0)))
		WorldProvider.Biome.FOREST:
			Sfx.play_3d(&"tree_break", at, linear_to_db(clampf(strength, 0.5, 1.0)))


func _silence() -> void:
	for voice: AudioStreamPlayer3D in [_water, _works, _organ, _siren]:
		if voice:
			voice.queue_free()
	_water = null
	_works = null
	_organ = null
	_bellows = -1.0
	_siren = null
	_siren_until = 0.0
	_next_toll = INF
	_last_quarter = -1
	_water_at = Vector3.INF
	_water_kind = &""
