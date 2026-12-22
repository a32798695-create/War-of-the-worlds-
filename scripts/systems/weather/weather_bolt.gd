class_name WeatherBolt
extends RefCounted
## Builds the shape of one lightning bolt as ribbon mesh arrays. Pure data, no
## nodes, so it can run on a worker thread. The same seed gives the same bolt.
##
## Per vertex: VERTEX centre line, NORMAL direction of the channel,
## UV (side -1..1, metres along), CUSTOM0 (half width m, brightness, time the
## leader reaches it 0..1, 1 on the main channel).

## Kinks are fractal: each halving of a segment moves its middle by this share.
const ROUGHNESS := 0.17
const FINEST := 5.5
## The channel comes down over the spot it hits from about this height, so that
## the foot shows above roofs and hedges instead of creeping in from the side.
const PLUMB := 130.0
## Nothing but the foot comes closer to the ground than this.
const CLEARANCE := 3.0

var arrays: Array = []
## Main channel from cloud to ground, for lights, sound and the afterimage.
var channel := PackedVector3Array()
var top := Vector3.ZERO
var target := Vector3.ZERO
var power := 1.0

var _relief: WeatherRelief
var _rng := RandomNumberGenerator.new()
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _uvs := PackedVector2Array()
var _custom := PackedFloat32Array()
var _indices := PackedInt32Array()


## `relief` keeps the bolt above sloping land; without it the land is level.
static func build(seed_value: int, from: Vector3, to: Vector3, strength: float, relief: WeatherRelief = null) -> WeatherBolt:
	var bolt := WeatherBolt.new()
	bolt._rng.seed = seed_value
	bolt._relief = relief
	bolt.top = from
	bolt.target = to
	bolt.power = strength
	bolt._make()
	return bolt


func _make() -> void:
	var gate := target + Vector3(_rng.randf_range(-0.2, 0.2), 1.0, _rng.randf_range(-0.2, 0.2)) * PLUMB
	channel = _path(top, gate, ROUGHNESS)
	var foot := _path(gate, target, ROUGHNESS * 0.8)
	foot.remove_at(0)
	channel.append_array(foot)
	_keep_above_ground(channel)
	var length := top.distance_to(target)
	_ribbon(channel, 1.15 * power, 0.85, 1.0, 0.0, 1.0, true)
	# Branches leave the channel on the way down and die out in the air.
	var count := int(lerpf(9.0, 20.0, clampf(power - 0.6, 0.0, 1.0)) * _rng.randf_range(0.8, 1.2))
	for i in count:
		var at := pow(_rng.randf(), 0.8) * 0.88
		_branch(channel, at, length * _rng.randf_range(0.10, 0.42) * (1.0 - at * 0.55), 0.62 * power, 0.42, 0, 0.0, 1.0)
	# The strongest ones fray at the foot. It still is one hit in one place.
	if power > 1.15:
		for i in _rng.randi_range(1, 3):
			var start := _rng.randf_range(0.84, 0.95)
			var aside := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(3.0, 11.0)
			var toe := Vector3(target.x + aside.x, 0.0, target.z + aside.y)
			toe.y = _ground(toe)
			var path := _path(_at(channel, start), toe, ROUGHNESS)
			_keep_above_ground(path)
			_ribbon(path, 0.6 * power, 0.5, 0.8, start, 1.0, false)
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_CUSTOM0] = _custom
	arrays[Mesh.ARRAY_INDEX] = _indices


## The leader reaches the ends of `parent` at `from_time` and `to_time`; a branch
## grows on from the moment it passes, so nothing ever hangs in the air alone.
func _branch(parent: PackedVector3Array, at: float, length: float, width: float, brightness: float, depth: int, from_time: float, to_time: float) -> void:
	var start := _at(parent, at)
	var ahead := (_at(parent, minf(at + 0.05, 1.0)) - start).normalized()
	if ahead.length_squared() < 0.5 or length < 12.0:
		return
	var axis := ahead.cross(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-1, 1))).normalized()
	var direction := ahead.rotated(axis, _rng.randf_range(0.35, 1.05))
	direction.y = minf(direction.y, _rng.randf_range(-0.35, 0.12))
	var end := start + direction.normalized() * length
	end.y = maxf(end.y, _ground(end) + 14.0)
	var path := _path(start, end, ROUGHNESS * 1.15)
	_keep_above_ground(path)
	var passed := lerpf(from_time, to_time, at)
	var done := minf(passed + length / top.distance_to(target), 1.0)
	_ribbon(path, width, 0.12, brightness, passed, done, false)
	if depth < 2:
		for i in _rng.randi_range(0, 3 - depth):
			_branch(path, _rng.randf_range(0.15, 0.8), length * _rng.randf_range(0.2, 0.5), width * 0.6, brightness * 0.6, depth + 1, passed, done)


func _ground(at: Vector3) -> float:
	return _relief.height(at.x, at.z) if _relief else target.y


## Kinks near the end would otherwise dip into a slope and leave a gap.
func _keep_above_ground(path: PackedVector3Array) -> void:
	for i in path.size() - 1:
		var at := path[i]
		at.y = maxf(at.y, _ground(at) + CLEARANCE)
		path[i] = at


func _path(from: Vector3, to: Vector3, roughness: float) -> PackedVector3Array:
	var points := PackedVector3Array([from, to])
	# Long stretches keep their heading; the small kinks do most of the work.
	var calm := 0.55
	while points[0].distance_to(points[1]) > FINEST and points.size() < 512:
		var finer := PackedVector3Array()
		finer.append(points[0])
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			var along := b - a
			var reach := along.length() * roughness * calm
			var side := along.cross(Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
			var other := along.cross(side).normalized()
			finer.append((a + b) * 0.5 + side * _rng.randfn(0.0, reach) + other * _rng.randfn(0.0, reach))
			finer.append(b)
		points = finer
		calm = minf(calm + 0.13, 1.0)
	return points


func _at(path: PackedVector3Array, t: float) -> Vector3:
	var f := clampf(t, 0.0, 1.0) * (path.size() - 1)
	var i := mini(int(f), path.size() - 2)
	return path[i].lerp(path[i + 1], f - i)


## Strip with two vertices per point; the shader pushes them apart on screen.
func _ribbon(path: PackedVector3Array, width: float, taper: float, brightness: float, from_time: float, to_time: float, is_main: bool) -> void:
	var first := _vertices.size()
	var last := path.size() - 1
	var along := 0.0
	for i in path.size():
		var tangent := (path[mini(i + 1, last)] - path[maxi(i - 1, 0)]).normalized()
		var t := float(i) / last
		if i > 0:
			along += path[i].distance_to(path[i - 1])
		var w := width * lerpf(1.0, taper, t)
		var b := brightness * lerpf(1.0, 1.0 if is_main else 0.25, t)
		for side: float in [-1.0, 1.0]:
			_vertices.append(path[i])
			_normals.append(tangent)
			_uvs.append(Vector2(side, along))
			_custom.append_array([w, b, lerpf(from_time, to_time, t), 1.0 if is_main else 0.0])
		if i > 0:
			var v := first + i * 2
			_indices.append_array([v - 2, v - 1, v, v - 1, v + 1, v])
