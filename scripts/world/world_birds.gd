class_name WorldBirds
extends Node3D
## Flocks around the viewer. They peck in the fields, sit in the crowns of tall trees, walk about on
## the squares of the town and lie on the lake, and all of a flock take off together when something
## comes too near: somebody on foot, a car, the foot of a machine, its horn, a stroke of lightning.
## They circle and settle somewhere else, or are gone for good. When the sky turns dark over a place
## they are the first to leave.
##
## One flock is one mesh and one draw call. The shader finds the way of every single bird; here only
## the flock moves.

enum State { GONE, REST, RISE, FLY, LAND }
enum Seat { GROUND, CROWN, WATER }
enum Kind { ROOK, PIGEON, GULL }

const BIRDS := 36
## Per kind: metres from wing tip to wing tip, metres a second, width of the flock in the air.
const SPAN: Array[float] = [0.94, 0.70, 1.02]
const PACE: Array[float] = [9.5, 13.0, 9.0]
const WIDTH: Array[float] = [8.0, 5.5, 9.0]
## Seconds from the first bird to leave the ground to the last one in the air, and down again.
const UP_IN := 2.6
const DOWN_IN := 4.5
## Nearer than this nothing appears before the eyes of the viewer, farther away it ends.
const APPEARS := 170.0
const ENDS := 420.0
## Height over ground, water and trees.
const CLEAR := 13.0
const TALL := 10.0
## Birds are drawn with all their feathers up to here.
const CLOSE := 42.0
const TOWN: Array[int] = [WorldProvider.Surface.CONCRETE, WorldProvider.Surface.GRASS, WorldProvider.Surface.ASPHALT]
const OPEN: Array[int] = [WorldProvider.Surface.FIELD, WorldProvider.Surface.GRASS, WorldProvider.Surface.DIRT]


class Flock:
	var item := RID()
	var state := State.GONE
	var kind := Kind.ROOK
	var seat := Seat.GROUND
	var rest := Vector3.ZERO
	var spread := 8.0
	var share := 1.0
	var at := Vector3.ZERO
	var velocity := Vector3.ZERO
	var bend := Vector3.ZERO
	var aloft := 0.0
	var clock := 0.0
	## In the air it goes round this place.
	var hub := Vector3.ZERO
	var ring := 40.0
	var angle := 0.0
	var turn := 1.0
	var floor_ := 0.0
	## Seconds until it looks for a new place; until a fright makes it move (none when negative).
	var left := 0.0
	var wait := -1.0
	var away := Vector3.ZERO
	var leaves := false
	var close := true
	var calls := 0


var _world: ValleyWorld
var _flocks: Array[Flock] = []
var _fine: ArrayMesh
var _plain: ArrayMesh
var _rng := RandomNumberGenerator.new()
var _eye := Vector3.INF
var _camera: Camera3D
var _tick := 0
## Seconds in which flocks may also appear in full view: after the start and after a jump.
var _fresh := 3.0
var _feet := Vector3.INF
var _pace := 0.0


func build(world: ValleyWorld) -> void:
	_world = world
	_rng.seed = 7741
	_fine = WorldFlockMesh.build(BIRDS, false)
	_plain = WorldFlockMesh.build(BIRDS, true)
	Events.ground_impact.connect(func(at: Vector3, radius: float, strength: float) -> void: startle(at, 45.0 + 70.0 * strength * sqrt(radius / 5.5)))
	Events.machine_horn.connect(func(_machine: Node3D, at: Vector3) -> void: startle(at, 520.0))
	Events.machine_weapon_fired.connect(func(_machine: Node3D, _origin: Vector3, target: Vector3) -> void: startle(target, 260.0))
	Events.lightning_struck.connect(func(at: Vector3, _intensity: float) -> void: startle(at, 420.0))
	Events.building_fell.connect(func(place: Transform3D, _size: Vector3, _burnt: float) -> void: startle(place.origin, 240.0))
	Events.vehicle_crashed.connect(func(_vehicle: Node3D, at: Vector3, strength: float) -> void: startle(at, 40.0 + 80.0 * strength))
	Events.alarm_raised.connect(func(at: Vector3, radius: float, level: float) -> void: if level > 0.4: startle(at, minf(radius, 110.0)))
	Events.emergence_started.connect(_on_emergence_started)


func apply_settings(levels: WorldLevels) -> void:
	while _flocks.size() > levels.flocks:
		RenderingServer.free_rid((_flocks.pop_back() as Flock).item)
	while _flocks.size() < levels.flocks:
		var flock := Flock.new()
		flock.item = RenderingServer.instance_create2(_plain.get_rid(), _world.get_world_3d().scenario)
		RenderingServer.instance_geometry_set_material_override(flock.item, _world.materials.bird.get_rid())
		RenderingServer.instance_geometry_set_cast_shadows_setting(flock.item, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		RenderingServer.instance_set_visible(flock.item, false)
		flock.close = false
		_flocks.append(flock)
	_fresh = maxf(_fresh, 1.0)


func _exit_tree() -> void:
	for flock in _flocks:
		RenderingServer.free_rid(flock.item)
	_flocks.clear()


## Every frame, main thread.
func follow(camera: Camera3D, eye: Vector3, delta: float) -> void:
	if _eye.distance_squared_to(eye) > 200.0 * 200.0:
		_fresh = 2.0
	_eye = eye
	_camera = camera
	_tick += 1
	_fresh -= delta
	_watch_player(delta)
	for i in _flocks.size():
		var flock := _flocks[i]
		if flock.state == State.GONE:
			if (_tick + i * 5) % (2 if _fresh > 0.0 else 11) == 0:
				_appear(flock)
			continue
		flock.clock += delta
		if flock.state == State.REST:
			_rest(flock, delta)
		else:
			_fly(flock, delta, (_tick + i) % 5 == 0)
		if flock.state != State.GONE:
			_show(flock)


## Something terrifying happened: whoever sits within reach of it takes off.
func startle(at: Vector3, reach: float) -> void:
	for flock in _flocks:
		if flock.state == State.GONE:
			continue
		var far := flock.at.distance_to(at) if flock.aloft > 0.5 else flock.rest.distance_to(at)
		if far > reach:
			continue
		var away := (flock.at if flock.aloft > 0.5 else flock.rest) - at
		away.y = 0.0
		if away.length_squared() < 1.0:
			away = Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
		flock.away = away.normalized().rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5))
		if flock.state == State.REST:
			if flock.wait < 0.0:
				flock.wait = _rng.randf_range(0.05, 0.25) + far * 0.0016
		elif flock.state == State.LAND:
			flock.state = State.RISE
			_circle(flock)
		else:
			flock.hub += flock.away * minf(reach * 0.4, 60.0)
			flock.left = maxf(flock.left, 9.0)


## What is there, for tests and tools: state, kind, seat, place and share in the air.
func get_flocks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for flock in _flocks:
		if flock.state != State.GONE:
			out.append({"state": flock.state, "kind": flock.kind, "seat": flock.seat, "rest": flock.rest, "at": flock.at, "aloft": flock.aloft, "spread": flock.spread})
	return out


# --- Staying -----------------------------------------------------------------------------------------

func _watch_player(delta: float) -> void:
	var player := Game.player
	if player == null or not player.is_inside_tree():
		_feet = Vector3.INF
		_pace = 0.0
		return
	var at := player.global_position
	var pace := at.distance_to(_feet) / maxf(delta, 0.001) if _feet != Vector3.INF else 0.0
	_pace = lerpf(_pace, minf(pace, 40.0), minf(delta * 6.0, 1.0))
	_feet = at


func _rest(flock: Flock, delta: float) -> void:
	if flock.wait >= 0.0:
		flock.wait -= delta
		if flock.wait < 0.0:
			_rise(flock)
		return
	var near := flock.rest.distance_to(_eye)
	if near > ENDS + 40.0:
		_end(flock)
		return
	if _feet == Vector3.INF:
		return
	# A slow walker is let closer than a runner or a car; high in a tree nobody minds them.
	var far := Vector2(flock.rest.x - _feet.x, flock.rest.z - _feet.z).length() - flock.spread
	var minds := 3.5 + 1.7 * _pace
	if flock.seat == Seat.CROWN:
		minds = 1.6 * maxf(_pace - 5.0, 0.0)
	if far < minds:
		startle(_feet, far + flock.spread * 2.0 + 1.0)
		flock.wait = minf(flock.wait, 0.1) if flock.wait >= 0.0 else 0.05


func _rise(flock: Flock) -> void:
	flock.state = State.RISE
	flock.at = flock.rest + Vector3.UP * (5.0 if flock.seat == Seat.CROWN else 3.0)
	flock.velocity = flock.away * 2.5 + Vector3.UP * 3.0
	flock.floor_ = flock.rest.y
	flock.wait = -1.0
	flock.calls = _rng.randi_range(2, 4) if flock.kind == Kind.ROOK else 0
	_circle(flock)
	Sfx.play_3d(&"flock_rise", flock.at)


func _circle(flock: Flock) -> void:
	flock.ring = _rng.randf_range(26.0, 55.0)
	flock.hub = flock.at + flock.away * _rng.randf_range(50.0, 95.0)
	flock.angle = atan2(-flock.away.z, -flock.away.x)
	flock.turn = 1.0 if _rng.randf() < 0.5 else -1.0
	flock.left = _rng.randf_range(11.0, 24.0)
	flock.leaves = _unsettled() or _rng.randf() < 0.2


## Neither in heavy rain nor when the storm gathers does anything settle again.
func _unsettled() -> bool:
	var primary := Emergence.primary
	return (primary != null and primary.is_running()) or (Game.weather != null and Game.weather.get_rain() > 0.8)


## The sky turns dark over a place: the birds go first.
func _on_emergence_started(event: EmergenceEvent) -> void:
	for flock in _flocks:
		if flock.state == State.GONE:
			continue
		startle(event.global_position, 4000.0)
	for flock in _flocks:
		flock.wait = _rng.randf_range(0.0, 9.0) if flock.wait >= 0.0 else flock.wait
		flock.leaves = true


# --- In the air --------------------------------------------------------------------------------------

func _fly(flock: Flock, delta: float, looks: bool) -> void:
	var pace := PACE[flock.kind]
	var goal: Vector3
	if flock.state == State.LAND:
		goal = flock.rest + Vector3.UP * 4.0
		var far := Vector2(goal.x - flock.at.x, goal.z - flock.at.z).length()
		if far < 16.0 or flock.aloft < 1.0:
			flock.aloft -= delta / DOWN_IN
		pace = minf(pace, 2.0 + far * 0.5)
		if flock.aloft <= 0.0:
			flock.aloft = 0.0
			flock.state = State.REST
			flock.wait = -1.0
			return
	else:
		flock.aloft = minf(flock.aloft + delta / UP_IN, 1.0)
		if flock.aloft >= 1.0:
			flock.state = State.FLY
		flock.left -= delta
		if flock.leaves and flock.left < 6.0:
			goal = flock.at + (flock.away * 60.0 + Vector3.UP * 6.0)
		else:
			flock.angle += flock.turn * pace / flock.ring * delta
			goal = flock.hub + Vector3(cos(flock.angle), 0.0, sin(flock.angle)) * flock.ring
			goal.y = flock.floor_ + CLEAR + 5.0 * sin(flock.clock * 0.35)
		if looks:
			_look_ahead(flock)
	goal.y = maxf(goal.y, flock.floor_ + (4.0 if flock.state == State.LAND else CLEAR))
	flock.bend = (((goal - flock.at).limit_length(pace * 2.0) * 0.5).normalized() * pace - flock.velocity) * 1.3
	flock.bend = flock.bend.limit_length(6.5)
	flock.velocity += flock.bend * delta
	flock.at += flock.velocity * delta
	if flock.calls > 0 and _rng.randf() < delta * 1.6:
		flock.calls -= 1
		Sfx.play_3d(&"crow_call", flock.at, -5.0)


## Some times a second: how high the land is ahead, and whether it is time to come down or to end.
func _look_ahead(flock: Flock) -> void:
	var ahead := flock.at + flock.velocity * 1.6
	var ground := maxf(_world.get_height(ahead.x, ahead.z), _world.get_water_height(ahead.x, ahead.z))
	flock.floor_ = lerpf(flock.floor_, ground, 0.35) if ground < flock.floor_ else ground
	if flock.at.distance_to(_eye) > ENDS:
		_end(flock)
	elif flock.left < 0.0 and flock.state == State.FLY and not flock.leaves:
		if flock.left < -14.0 or _unsettled():
			flock.leaves = true
		elif _find_place(flock, flock.at, 30.0, 130.0):
			flock.state = State.LAND


func _end(flock: Flock) -> void:
	flock.state = State.GONE
	flock.aloft = 0.0
	flock.wait = -1.0
	RenderingServer.instance_set_visible(flock.item, false)


func _show(flock: Flock) -> void:
	var item := flock.item
	RenderingServer.instance_geometry_set_shader_parameter(item, &"fly_at", Vector4(flock.at.x, flock.at.y, flock.at.z, WIDTH[flock.kind]))
	RenderingServer.instance_geometry_set_shader_parameter(item, &"going", Vector4(flock.velocity.x, flock.velocity.y, flock.velocity.z, flock.aloft))
	RenderingServer.instance_geometry_set_shader_parameter(item, &"bends", Vector4(flock.bend.x, flock.bend.y, flock.bend.z, flock.clock))
	var around := WIDTH[flock.kind] * 1.5 + 11.0
	var box := AABB(flock.at - Vector3.ONE * around, Vector3.ONE * around * 2.0)
	if flock.aloft < 1.0:
		var sits := flock.spread + 3.0
		var low := AABB(flock.rest - Vector3(sits, 4.0, sits), Vector3(sits, 4.0, sits) * 2.0 + Vector3.UP * flock.spread)
		box = low if flock.aloft <= 0.0 else box.merge(low)
	RenderingServer.instance_set_custom_aabb(item, box)
	var close := box.grow(CLOSE - 10.0).has_point(_eye)
	if close != flock.close:
		flock.close = close
		RenderingServer.instance_set_base(item, (_fine if close else _plain).get_rid())


# --- Finding a place ---------------------------------------------------------------------------------

func _appear(flock: Flock) -> void:
	if _unsettled():
		return
	flock.kind = Kind.ROOK
	if not _find_place(flock, _eye, 35.0 if _fresh > 0.0 else 70.0, 260.0):
		return
	if _fresh <= 0.0 and flock.rest.distance_to(_eye) < APPEARS and _camera != null and _camera.is_position_in_frustum(flock.rest):
		return
	flock.state = State.REST
	flock.aloft = 0.0
	flock.wait = -1.0
	flock.leaves = false
	flock.at = flock.rest
	flock.velocity = Vector3.ZERO
	flock.bend = Vector3.ZERO
	flock.clock = _rng.randf() * 60.0
	_show(flock)
	RenderingServer.instance_set_visible(flock.item, true)


## One try: a random place in a ring, when it suits birds. In the air a flock stays what it is.
func _find_place(flock: Flock, around: Vector3, nearest: float, farthest: float) -> bool:
	var way := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf_range(nearest * nearest, farthest * farthest))
	var x := around.x + way.x
	var z := around.z + way.y
	if maxf(absf(x), absf(z)) > WorldData.HALF - 80.0:
		return false
	var at := Vector3(x, _world.get_height(x, z), z)
	if _feet != Vector3.INF and Vector2(x - _feet.x, z - _feet.z).length() < 38.0:
		return false
	for other in _flocks:
		if other != flock and other.state != State.GONE and other.rest.distance_squared_to(at) < 55.0 * 55.0:
			return false
	var flying := flock.state != State.GONE
	var dark := Game.weather != null and Game.weather.get_darkness() > 0.75
	if _world.get_water_depth(x, z) > 0.5:
		return not dark and _on_water(flock, at, flying)
	if dark or _rng.randf() < 0.4:
		return _in_crown(flock, at, flying)
	return _on_ground(flock, at, flying)


func _on_water(flock: Flock, at: Vector3, flying: bool) -> bool:
	if flying and flock.kind != Kind.GULL:
		return false
	for side: Vector2 in [Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12)]:
		if _world.get_water_depth(at.x + side.x, at.z + side.y) < 0.3:
			return false
	_take_place(flock, Kind.GULL, Seat.WATER, Vector3(at.x, _world.get_water_height(at.x, at.z), at.z), _rng.randf_range(6.0, 9.0), _rng.randf_range(0.45, 1.0))
	return true


func _on_ground(flock: Flock, at: Vector3, flying: bool) -> bool:
	var town := _world.get_biome(at.x, at.z) == WorldProvider.Biome.TOWN
	var surface := _world.get_surface(at.x, at.z)
	if not (TOWN if town else OPEN).has(surface) or _world.get_normal(at.x, at.z).y < 0.95:
		return false
	var kind := flock.kind
	if not flying:
		kind = Kind.PIGEON if town or _rng.randf() < 0.2 else (Kind.GULL if _rng.randf() < 0.12 else Kind.ROOK)
	var spread := _rng.randf_range(2.5, 4.0) if town else _rng.randf_range(5.5, 10.0)
	# Not in a house, on a car or among trees.
	if not _world.get_blockers(at, spread + 2.0).is_empty():
		return false
	for side: Vector2 in [Vector2(spread, 0), Vector2(-spread, 0), Vector2(0, spread), Vector2(0, -spread)]:
		var there := _world.get_surface(at.x + side.x, at.z + side.y)
		if not (TOWN if town else OPEN).has(there):
			return false
	_take_place(flock, kind, Seat.GROUND, at, spread, _rng.randf_range(0.3, 0.55) if town else _rng.randf_range(0.6, 1.0))
	return true


func _in_crown(flock: Flock, at: Vector3, flying: bool) -> bool:
	if flying and flock.kind == Kind.GULL:
		return false
	var forest := _world.forest
	var key := forest.cell_of(at.x, at.z)
	var first := forest.start[key]
	var many := forest.start[key + 1] - first
	if many <= 0:
		return false
	var tree := first + _rng.randi() % many
	var model := forest.model_of(tree)
	if model < 0:
		return false
	var stands := forest.stand(tree)
	var foot := stands.origin
	if (_world.damage.cell(WorldImpacts.key_at(foot.x, foot.z)).trees as Dictionary).has(tree):
		return false
	var size := (forest.models[model][0] as ArrayMesh).get_aabb().size * forest.size_of(tree)
	if size.y < TALL:
		return false
	var wide := minf(maxf(size.x, size.z) * 0.36, size.y * 0.30)
	var kind := flock.kind if flying else (Kind.PIGEON if _rng.randf() < 0.25 else Kind.ROOK)
	_take_place(flock, kind, Seat.CROWN, foot + Vector3.UP * (size.y - wide * 0.98), wide, _rng.randf_range(0.35, 0.7))
	return true


func _take_place(flock: Flock, kind: Kind, seat: Seat, at: Vector3, spread: float, share: float) -> void:
	flock.kind = kind
	flock.seat = seat
	flock.rest = at
	flock.spread = spread
	if flock.state == State.GONE:
		flock.share = share
	RenderingServer.instance_geometry_set_shader_parameter(flock.item, &"rest_at", Vector4(at.x, at.y, at.z, spread))
	RenderingServer.instance_geometry_set_shader_parameter(flock.item, &"flock", Vector4(SPAN[kind], kind, flock.share, seat))
