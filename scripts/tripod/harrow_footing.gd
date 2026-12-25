class_name HarrowFooting
extends RefCounted
## Chooses solid ground for a foot and works out how high it must step.
##
## Scores a spiral of candidates around the wanted spot by slope, water,
## buildings, other feet and reach, and stops at the first good one, so open
## country costs a handful of queries. Results are left in the members.

## Rings of candidates tried after the centre, in units of the search step.
const RINGS := 3
const SPOKES := 8
## A foot this close to the wall of a house takes the house with it.
const ON_ROOF := 2.4

var spot := Vector3.ZERO
var normal := Vector3.UP
var cost := 0.0
## Tallest obstacle on the last checked path, metres over the straight line.
var climb := 0.0
## While true a house that gives way counts as ground.
var treads := false

var _config: HarrowConfig
var _rig: HarrowRig
## [x, z, half_width, half_depth, yaw, top] * n around the machine.
var _blockers := PackedFloat32Array()
var _blockers_at := Vector3.INF
## Which of them fall under a foot, by their place in the list. Filled when somebody asks.
var _soft: Dictionary[int, bool] = {}
var _near := PackedInt32Array()
var _phase := 0.0


func _init(config: HarrowConfig, rig: HarrowRig, seed_value: int) -> void:
	_config = config
	_rig = rig
	_phase = fposmod(seed_value * 0.618, TAU)


## Keep the list of buildings around the machine current. Cheap when nothing moved.
func refresh(center: Vector3) -> void:
	if _blockers_at.distance_squared_to(center) > 625.0:
		_blockers_at = center
		_blockers = Game.world.get_blockers(center, 105.0)
		_soft.clear()


## Something near has fallen: look again.
func forget() -> void:
	_blockers_at = Vector3.INF


## Top of the house a foot would tread down at a point, or -INF.
func roof_under(at: Vector3) -> float:
	var house := house_under(at)
	return -INF if house.is_empty() else house[5]


## The house a foot would tread down at a point: x, z, half width, half depth, yaw, top. Empty if
## there is none.
func house_under(at: Vector3) -> PackedFloat32Array:
	for i in range(0, _blockers.size(), 6):
		if absf(_blockers[i] - at.x) < 24.0 and absf(_blockers[i + 1] - at.z) < 24.0 and distance_to_box(at.x, at.z, _blockers, i) < ON_ROOF and _gives_way(i):
			return _blockers.slice(i, i + 6)
	return PackedFloat32Array()


## Whether a building falls under a foot. The world is asked once for each of them.
func _gives_way(i: int) -> bool:
	if not _soft.has(i):
		_soft[i] = Game.world.can_be_trodden(Vector3(_blockers[i], _blockers[i + 5], _blockers[i + 1]))
	return _soft[i]


## Buildings within about 100 m of the machine, as get_blockers() of the world.
func get_blockers() -> PackedFloat32Array:
	return _blockers


## Distance from a point to a building outline, negative inside.
static func distance_to_box(x: float, z: float, b: PackedFloat32Array, i: int) -> float:
	var dx := x - b[i]
	var dz := z - b[i + 1]
	var c := cos(b[i + 4])
	var s := sin(b[i + 4])
	var u := absf(dx * c - dz * s) - b[i + 2]
	var v := absf(dx * s + dz * c) - b[i + 3]
	return minf(maxf(u, v), 0.0) + Vector2(maxf(u, 0.0), maxf(v, 0.0)).length()


## Best foothold near `wanted`. center is where the yoke will be, with the height
## it wants to stand at; other_a and other_b are the feet to keep away from.
func choose(wanted: Vector3, center: Vector3, other_a: Vector3, other_b: Vector3) -> void:
	var step := _config.search_step
	_collect(wanted, step * RINGS + 16.0)
	cost = INF
	_try(wanted, wanted, center, other_a, other_b)
	if cost < 0.7:
		return
	for ring in range(1, RINGS + 1):
		for k in SPOKES:
			var a := _phase + TAU * (k + 0.5 * (ring % 2)) / SPOKES
			_try(wanted + Vector3(cos(a), 0.0, sin(a)) * step * ring, wanted, center, other_a, other_b)
		if cost < 0.6 + ring * 0.55:
			return


## Nearest free and solid ground to a point, without a machine around it.
func clear_spot(wanted: Vector3) -> Vector3:
	choose(wanted, Vector3.INF, Vector3.INF, Vector3.INF)
	return spot if cost < INF else Vector3(wanted.x, Game.world.get_height(wanted.x, wanted.z), wanted.z)


func _collect(at: Vector3, radius: float) -> void:
	_near.clear()
	for i in range(0, _blockers.size(), 6):
		var reach := radius + maxf(_blockers[i + 2], _blockers[i + 3])
		if absf(_blockers[i] - at.x) < reach and absf(_blockers[i + 1] - at.z) < reach:
			_near.append(i)


func _try(at: Vector3, wanted: Vector3, center: Vector3, other_a: Vector3, other_b: Vector3) -> void:
	var step := _config.search_step
	var score := _flat_squared(at, wanted) / (step * step * 3.0)
	if score >= cost:
		return
	for i: int in _near:
		var d := distance_to_box(at.x, at.z, _blockers, i)
		if treads and _gives_way(i):
			# Right on it or clear of it, but not half against its wall.
			if d > ON_ROOF and d < _config.wall_margin:
				score += 0.35
			continue
		if d < 1.2:
			return
		if d < _config.wall_margin:
			score += pow((_config.wall_margin - d) / 1.7, 2.0)
	var with_machine := center != Vector3.INF
	var radius := sqrt(_flat_squared(at, center)) if with_machine else 30.0
	if radius < 15.0 or radius > 44.0:
		score += 6.0
	score += _crowding(at, other_a) + _crowding(at, other_b)
	if score >= cost:
		return
	var world := Game.world
	var y := world.get_height(at.x, at.z)
	var n := world.get_normal(at.x, at.z)
	if n.y < 0.90:
		score += pow((0.90 - n.y) * 9.0, 2.0)
		if n.y < _config.steepest:
			score += 40.0
	var depth := world.get_water_depth(at.x, at.z)
	if depth > 0.0:
		score += 0.9 + depth * 0.7
		if depth > _config.deepest_water:
			score += 60.0
	# The yoke should reach its height over this foot with the knee still high
	# (feet far downhill) and the leg not folded up (feet uphill).
	var ankle := y + _rig.ankle_height
	var off := 0.0 if not with_machine else maxf(center.y - ankle - _rig.highest_yoke(radius, _config.lowest_femur), ankle + _rig.lowest_yoke(radius) + 2.0 - center.y)
	if off > 0.0:
		score += off * off * 0.12
	if score < cost:
		cost = score
		spot = Vector3(at.x, y, at.z)
		normal = n


static func _flat_squared(a: Vector3, b: Vector3) -> float:
	return (a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)


## Penalty for landing on top of another foot.
static func _crowding(at: Vector3, other: Vector3) -> float:
	if other == Vector3.INF:
		return 0.0
	var gap := 12.0 - sqrt(_flat_squared(at, other))
	return gap * gap / 9.0 if gap > 0.0 else 0.0


## Height over the straight line between two ankles needed to clear ground and
## roofs. ankle is its height over the sole, hang how far a folded foot reaches
## below it, high the squareness of the swing (HarrowStep.square).
func measure_climb(a: Vector3, b: Vector3, ankle: float, hang: float, high := 0.0) -> float:
	climb = 0.0
	var world := Game.world
	_collect((a + b) * 0.5, sqrt(_flat_squared(a, b)) * 0.5 + 4.0)
	for k in range(2, 10):
		var t := k / 11.0
		var share := HarrowStep.travel(t, high)
		var p := a.lerp(b, share)
		var folded := 1.0 - HarrowStep.blade_spread(t)
		var least := world.get_height(p.x, p.z) + lerpf(ankle, hang, folded * 0.8) + 0.3
		# Going straight up or down beside a wall needs no height.
		if share > 0.012 and share < 0.988:
			for i: int in _near:
				if distance_to_box(p.x, p.z, _blockers, i) < 2.3:
					least = maxf(least, _blockers[i + 5] + hang + 0.8)
		climb = maxf(climb, (least - p.y) / HarrowStep.arc(t, high))
	return climb


## Highest thing (ground or roof) within `radius` of a point.
func highest_near(at: Vector3, radius: float) -> float:
	var top := Game.world.get_height(at.x, at.z)
	for i in range(0, _blockers.size(), 6):
		if absf(_blockers[i] - at.x) < radius + 14.0 and absf(_blockers[i + 1] - at.z) < radius + 14.0:
			if distance_to_box(at.x, at.z, _blockers, i) < radius:
				top = maxf(top, _blockers[i + 5])
	return top
