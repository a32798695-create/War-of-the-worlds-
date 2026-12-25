class_name CrowdRooms
extends RefCounted
## Who is at home. When a house is set up for the player (InteriorProvider.opened), the people who are
## inside just now sit in its rooms, stand about or look out of a window; when it gets loud outside
## they duck. If nobody is in, somebody from a house farther away lives here now, or the place is
## empty: the same house is always as full. For the rest of the game these people stay what they
## were, somebody inside a house (Mode.INSIDE), only that `room` says they can be seen there.

## So many at most when a house is opened, and with those who come in later.
const MOST := 3
const FULL := 5
## A door belongs to the house whose outline it is this near to.
const BESIDE := 2.6
## The player is greeted from so close; seconds until it happens again.
const GREETS := 4.0
const AGAIN := 45.0
## Whoever is moved here from another house must have been farther from the camera than this.
const ELSEWHERE := 70.0
## So much darker or brighter can somebody become within a second.
const DARKENS := 0.08
## Hips behind the feet of somebody who sits.
const LAP := 0.42
const AT_EASE: Array[StringName] = [&"sit", &"sit", &"stand", &"window"]
const IN_FEAR: Array[StringName] = [&"hide", &"stand", &"sit"]


class Guest:
	var building := -1
	var spot := -1
	var kind: StringName = &""
	var yaw := 0.0
	var greeted := -INF


var _crowd: CrowdFear
var _guests: Dictionary[int, Guest] = {}
## Door (settlement * 4096 + number) of every house that is set up, and the way back.
var _doors: Dictionary[int, int] = {}
var _door_of: Dictionary[int, Vector2i] = {}


func _init(crowd: CrowdFear) -> void:
	_crowd = crowd


func get_guests(building: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in _guests:
		if _guests[i].building == building:
			out.append(i)
	return out


# --- Houses ------------------------------------------------------------------------------------------

func open(building: int) -> void:
	if _door_of.has(building):
		return
	var house := Game.world.get_object(building)
	if house == null:
		return
	var door := find_door(house)
	if door.x < 0:
		return
	_door_of[building] = door
	_doors[_key(door)] = building
	var wanted := wanted_in(building)
	if wanted == 0:
		return
	var at := _crowd.places[door.x].doors[door.y]
	var here := PackedInt32Array()
	for i in _crowd.people_in(at, 1.5):
		if _crowd.mode[i] == CrowdState.Mode.INSIDE and _crowd.room[i] == 0 and _crowd.home[i] == door.x and _crowd.goal[i] == door.y:
			here.append(i)
	if here.size() < wanted:
		here.append_array(_bring(building, door, wanted - here.size()))
	for n in mini(here.size(), MOST):
		_enter(here[n], building)


func close(building: int) -> void:
	if not _door_of.has(building):
		return
	for i in get_guests(building):
		_let_go(i)
		_crowd.wake_in(i, _crowd.rng.randf_range(4.0, 30.0))
	_doors.erase(_key(_door_of[building]))
	_door_of.erase(building)


func close_all() -> void:
	for building: int in _door_of.keys():
		close(building)


## How many are at home when nothing else is known. In three houses out of ten nobody shows.
static func wanted_in(building: int) -> int:
	var dice := fposmod(building * 0.6180339, 1.0)
	return 0 if dice < 0.30 else (1 if dice < 0.66 else (2 if dice < 0.93 else 3))


## Settlement and number of the door of a house, or -1, -1.
func find_door(house: WorldObject) -> Vector2i:
	var best := Vector2i(-1, -1)
	var nearest := BESIDE
	var to_house := house.place.affine_inverse()
	for p in _crowd.places.size():
		var info := _crowd.places[p].info
		if Vector2(info.center.x - house.place.origin.x, info.center.z - house.place.origin.z).length() > info.radius + 150.0:
			continue
		var doors := _crowd.places[p].doors
		for d in doors.size():
			if doors[d].distance_squared_to(house.place.origin) > 900.0:
				continue
			var at := to_house * doors[d]
			var out := Vector2(maxf(absf(at.x) - house.size.x * 0.5, 0.0), maxf(absf(at.z) - house.size.z * 0.5, 0.0)).length()
			if out < nearest:
				nearest = out
				best = Vector2i(p, d)
	return best


static func _key(door: Vector2i) -> int:
	return door.x * 4096 + door.y


## People from other houses of the same settlement; nobody sees them move.
func _bring(building: int, door: Vector2i, wanted: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var many := _crowd.count
	var at := _crowd.places[door.x].doors[door.y]
	for n in many:
		var i := (building * 37 + n) % many
		if _crowd.home[i] != door.x or _crowd.mode[i] != CrowdState.Mode.INSIDE or _crowd.room[i] == 1:
			continue
		if _crowd.eye != Vector3.INF and _crowd.where(i).distance_squared_to(_crowd.eye) < ELSEWHERE * ELSEWHERE:
			continue
		_crowd.goal[i] = door.y
		_crowd.place(i, at, 0.0)
		out.append(i)
		if out.size() >= wanted:
			break
	return out


# --- People ------------------------------------------------------------------------------------------

## Somebody has just gone through a door from outside. If the house is set up and the player does
## not look at the place where they will be, they are there.
func came_in(i: int) -> void:
	var building: int = _doors.get(_key(Vector2i(_crowd.home[i], _crowd.goal[i])), -1)
	if building >= 0 and _guests.size() < FULL:
		_enter(i, building, true)


## Whoever leaves the house, for whatever reason, is no longer in its rooms.
func forget(i: int) -> void:
	if _guests.has(i):
		_let_go(i)


func _enter(i: int, building: int, unseen := false) -> void:
	var spots := Game.interiors.get_spots(building)
	var used: Array[int] = []
	for other: int in _guests:
		if _guests[other].building == building:
			used.append(_guests[other].spot)
	var afraid := _crowd.fear[i] > 0.4
	var likes := IN_FEAR if afraid else AT_EASE
	var first := i % likes.size() if not afraid else 0
	for n in likes.size():
		var kind := likes[(first + n) % likes.size()]
		for s in spots.size():
			var spot := (s + i) % spots.size()
			if spots[spot]["kind"] != kind or used.has(spot):
				continue
			var place: Transform3D = spots[spot]["place"]
			if unseen and _crowd.is_seen(place.origin, 25.0):
				continue
			_settle(i, building, spot, kind, place)
			return


func _settle(i: int, building: int, spot: int, kind: StringName, place: Transform3D) -> void:
	var guest := Guest.new()
	guest.building = building
	guest.spot = spot
	guest.kind = kind
	guest.yaw = place.basis.get_euler().y
	_guests[i] = guest
	_crowd.room[i] = 1
	var at := place.origin
	if kind == &"sit":
		at += place.basis.z.normalized() * LAP
	_crowd.place(i, at, guest.yaw)
	var clip := _crowd.clip_sit if kind == &"sit" else (_crowd.clip_cower if kind == &"hide" else _crowd.clip_idle[i % _crowd.clip_idle.size()])
	_crowd.play(i, clip, 1.0 / _crowd.clip_seconds[clip])
	_crowd.record[i * CrowdState.REC + CrowdState.BLEND] = _crowd.now - 1.0
	# The light of the sky reaches them only through the windows.
	_crowd.record[i * CrowdState.REC + CrowdState.DIM] = Game.interiors.get_dimness(at + Vector3.UP)
	_crowd.wake_in(i, _crowd.rng.randf_range(2.0, 7.0))


func _let_go(i: int) -> void:
	var guest := _guests[i]
	_guests.erase(i)
	_crowd.room[i] = 0
	_crowd.record[i * CrowdState.REC + CrowdState.DIM] = 0.0
	var door: Vector2i = _door_of.get(guest.building, Vector2i(-1, -1))
	if door.x >= 0:
		_crowd.place(i, _crowd.places[door.x].doors[door.y], 0.0)


## What somebody at home does next.
func decide(i: int, threat: Vector3) -> void:
	var guest := _guests[i]
	var rng := _crowd.rng
	_crowd.wake_in(i, rng.randf_range(4.0, 11.0))
	var afraid := _crowd.fear[i] > 0.4
	if guest.kind == &"sit":
		_crowd.stay(i, guest.yaw, _crowd.clip_sit, rng.randf_range(0.85, 1.1))
		return
	if afraid or guest.kind == &"hide":
		var ducks := guest.kind == &"hide" or rng.randf() < 0.6
		_crowd.stay(i, guest.yaw if threat == Vector3.INF or ducks else _yaw_to(i, threat), _crowd.clip_cower if ducks else _crowd.clip_shield)
		return
	var player := _near_player(i, guest)
	if player != Vector3.INF:
		_crowd.stay(i, _yaw_to(i, player), _crowd.clip_listen[rng.randi() % _crowd.clip_listen.size()])
		return
	var clips := _crowd.clip_idle
	_crowd.stay(i, guest.yaw + rng.randf_range(-0.35, 0.35), clips[rng.randi() % clips.size()], rng.randf_range(0.9, 1.1))


## Once a second: the light on them follows that of the room, and whoever sees the player come in
## turns round and says something.
func pass_second() -> void:
	for i: int in _guests:
		var guest := _guests[i]
		var dim := i * CrowdState.REC + CrowdState.DIM
		_crowd.record[dim] = move_toward(_crowd.record[dim], Game.interiors.get_dimness(_crowd.where(i) + Vector3.UP), DARKENS)
		if guest.kind == &"sit" or guest.kind == &"hide" or _crowd.fear[i] > 0.4 or _crowd.now - guest.greeted < AGAIN:
			continue
		var player := _near_player(i, guest)
		if player == Vector3.INF:
			continue
		guest.greeted = _crowd.now
		_crowd.stay(i, _yaw_to(i, player), _crowd.clip_talk[i % _crowd.clip_talk.size()])
		_crowd.wake_in(i, _crowd.rng.randf_range(3.0, 5.0))


## Where the player stands, if in the same house, on the same floor and close by.
func _near_player(i: int, guest: Guest) -> Vector3:
	var player := Game.player
	if not is_instance_valid(player) or Game.mode != Game.Mode.HUMAN:
		return Vector3.INF
	var at := player.global_position
	var to := at - _crowd.where(i)
	if absf(to.y) > 1.2 or to.length_squared() > GREETS * GREETS or Game.interiors.get_building_at(at + Vector3.UP * 0.5) != guest.building:
		return Vector3.INF
	return at


func _yaw_to(i: int, target: Vector3) -> float:
	var at := _crowd.where(i)
	return atan2(at.x - target.x, at.z - target.z)
