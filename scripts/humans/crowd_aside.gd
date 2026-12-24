class_name CrowdAside
extends RefCounted
## Keeps the people round the camera out of each other. Everybody's way is a straight stretch that knows nothing of
## anybody else's; those who would meet within a second go a little beside it until they are past, and so they do
## round the player. This is only for the eye: for the rest of the game everybody is where the record says.

## Two people pass at least this far apart, metres from middle to middle, and the player gets more room.
const ROOM := 0.68
const ROOM_PLAYER := 0.95
## Seconds that somebody sees ahead.
const AHEAD := 1.2
## How far beside the way anybody goes, and metres per second to the side.
const MOST := 0.6
const PACE := 1.3
## So many of the nearest look out for each other.
const PEOPLE := 28

## Where each person is to be beside the way, and where they are now.
var _wish: Dictionary[int, Vector2] = {}
var _now: Dictionary[int, Vector2] = {}
var _crowd: CrowdFear


func _init(crowd: CrowdFear) -> void:
	_crowd = crowd


func wish_of(i: int) -> Vector2:
	return _wish.get(i, Vector2.ZERO)


func of(i: int) -> Vector2:
	return _now.get(i, Vector2.ZERO)


## keys: people by distance as in CrowdAvatars.choose(). Call ten times a second; seconds: since the last call.
func update(keys: PackedInt64Array, reach: float, seconds: float) -> void:
	var record := _crowd.record
	var now := _crowd.now
	var who := PackedInt32Array()
	var at := PackedVector2Array()
	var go := PackedVector2Array()
	# 0 for those who stay where they are: others go round them.
	var yields := PackedFloat32Array()
	for n in mini(keys.size(), PEOPLE):
		if (keys[n] >> 13) * 0.001 > reach:
			break
		var i := int(keys[n] & 8191)
		var k := i * CrowdState.REC
		var span := record[k + CrowdState.SPAN]
		var left := record[k + CrowdState.T0] + span - now
		var way := Vector2(record[k + 4] - record[k], record[k + 6] - record[k + 2])
		var part := clampf(1.0 - left / span, 0.0, 1.0)
		who.append(i)
		at.append(Vector2(record[k], record[k + 2]) + way * part)
		var speed := way / span if left > 0.0 else Vector2.ZERO
		go.append(speed)
		# Who is about to arrive goes to the very spot: a seat, a door, a place among friends.
		yields.append(clampf(way.length() * (1.0 - part) / 1.2, 0.0, 1.0) if speed.length_squared() > 0.1 else 0.0)
	var people := who.size()
	var push := PackedVector2Array()
	push.resize(people)
	var player := Game.player
	# Nobody steps aside for a machine: they run.
	if is_instance_valid(player) and Game.mode == Game.Mode.HUMAN:
		at.append(Vector2(player.global_position.x, player.global_position.z))
		go.append(Vector2.ZERO)
		yields.append(0.0)
	for a in people:
		var here := at[a]
		var speed := go[a]
		for b in range(a + 1, at.size()):
			var to := at[b] - here
			if absf(to.x) > 9.0 or absf(to.y) > 9.0:
				continue
			var yield_a := yields[a]
			var yield_b := yields[b]
			if yield_a + yield_b <= 0.0:
				continue
			# Where they will be to each other when they are nearest.
			var closing := go[b] - speed
			var square := closing.length_squared()
			var when := clampf(-to.dot(closing) / square, 0.0, AHEAD) if square > 0.01 else 0.0
			var miss := to + closing * when
			var room := ROOM if b < people else ROOM_PLAYER
			var apart := miss.length()
			if apart >= room:
				continue
			# Straight at each other: both keep to their right.
			var side := miss / apart if apart > 0.04 else (closing.orthogonal() / sqrt(square) if square > 0.01 else Vector2.RIGHT)
			var need := side * (room - apart) * smoothstep(AHEAD, AHEAD * 0.4, when) / (yield_a + yield_b)
			push[a] -= need * yield_a
			if b < people:
				push[b] += need * yield_b
	_wish.clear()
	for a in people:
		if push[a] == Vector2.ZERO:
			continue
		var wish := push[a].limit_length(MOST)
		if CrowdFear.is_free(Vector3(at[a].x + wish.x, 0.0, at[a].y + wish.y)):
			_wish[who[a]] = wish
	for i: int in _wish:
		if not _now.has(i):
			_now[i] = Vector2.ZERO
	for i: int in _now.keys():
		var next := _now[i].move_toward(wish_of(i), PACE * seconds)
		if next == Vector2.ZERO:
			_now.erase(i)
		else:
			_now[i] = next
