extends HumansCase
## Who is at home in a house that is set up for the player.

const STREET := Vector3(2300, 0, 2360)


## A house with one room, as the provider of the interiors describes it.
class OneRoom:
	extends InteriorProvider
	var building := -1
	var place := Transform3D.IDENTITY
	var passed := PackedVector3Array()

	func get_building_at(position_: Vector3) -> int:
		return building if position_.distance_to(place.origin) < 6.0 else -1

	func is_inside(position_: Vector3) -> bool:
		return get_building_at(position_) >= 0

	func get_openness(position_: Vector3) -> float:
		return 0.2 if is_inside(position_) else 1.0

	func get_spots(house: int) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		if house == building:
			for spot: Array in [[&"sit", Vector3(1.5, 0.4, 0)], [&"stand", Vector3(-1.5, 0.4, 0)], [&"window", Vector3(0, 0.4, -2)], [&"hide", Vector3(0, 0.4, 2)]]:
				out.append({"kind": spot[0], "place": place * Transform3D(Basis.IDENTITY, spot[1])})
		return out

	func pass_door(position_: Vector3) -> void:
		passed.append(position_)


var _rooms: OneRoom
var _before: InteriorProvider


func _start_with_rooms() -> void:
	await _start(false)
	_before = Game.interiors
	_rooms = OneRoom.new()
	add_child(_rooms)
	Game.interiors = _rooms
	await _live(1.0)


func after_each() -> void:
	if _rooms != null:
		Game.interiors = _before
		_rooms.queue_free()
		_rooms = null
	await super.after_each()


func _houses(count: int) -> Array[WorldObject]:
	var out: Array[WorldObject] = []
	for house in Game.world.find_objects([&"clapboard_a", &"clapboard_b", &"estate_a", &"terrace_a", &"semi_a", &"cottage_a"], STREET, 220.0):
		if people.crowd.rooms.find_door(house).x >= 0:
			out.append(house)
		if out.size() >= count:
			break
	return out


func _enter(house: WorldObject) -> PackedInt32Array:
	_rooms.building = house.id
	_rooms.place = house.place
	_rooms.opened.emit(house.id)
	return people.crowd.rooms.get_guests(house.id)


func test_somebody_is_at_home_and_can_be_seen() -> void:
	await _start_with_rooms()
	var houses := _houses(14)
	check(houses.size() >= 8, "houses with a door: %d" % houses.size())
	var crowd := people.crowd
	var inside := crowd.inside_count
	var seen := 0
	var empty := 0
	for house in houses:
		var guests := _enter(house)
		seen += guests.size()
		empty += 1 if guests.is_empty() else 0
		check(guests.size() <= CrowdRooms.MOST, "not a crowd: %d" % guests.size())
		for i in guests:
			check(crowd.mode[i] == CrowdState.Mode.INSIDE and crowd.room[i] == 1, "still somebody inside a house, but visible")
			check(crowd.where(i).distance_to(house.place.origin) < 3.0, "in the room")
			check(crowd.record[i * CrowdState.REC + CrowdState.DIM] > 0.4, "where less light comes in")
		var again := guests.duplicate()
		_rooms.closed.emit(house.id)
		for i in again:
			check(crowd.room[i] == 0 and crowd.record[i * CrowdState.REC + CrowdState.DIM] == 0.0, "the house is closed again")
	check(seen >= 5 and empty >= 1, "%d people in %d houses, %d of them empty" % [seen, houses.size(), empty])
	check(crowd.inside_count == inside, "nobody has been counted twice")


func test_they_live_there() -> void:
	await _start_with_rooms()
	var crowd := people.crowd
	for house in _houses(14):
		var guests := _enter(house)
		if guests.size() >= 2:
			var at := crowd.where(guests[0])
			await _live(14.0)
			check(people.crowd.rooms.get_guests(house.id).size() >= 2, "nobody leaves while the player is in the house")
			check(crowd.where(guests[0]).distance_to(at) < 0.1, "everybody keeps their place")
			crowd.alarm(house.place.origin, 60.0, 1.0)
			crowd.fear[guests[0]] = 1.0
			await _live(12.0)
			check(crowd.where(guests[0]).distance_to(at) < 0.1 and crowd.room[guests[0]] == 1, "a frightened person at home ducks, but stays")
			_rooms.closed.emit(house.id)
			return
	check(false, "no house with two people")


func test_who_flees_into_the_house_is_there() -> void:
	await _start_with_rooms()
	var crowd := people.crowd
	# An empty house whose owner stands about somewhere: that changes from hour to hour.
	for hour in 12:
		for house in _houses(80):
			var door := crowd.rooms.find_door(house)
			var who := -1
			for i in crowd.count:
				if crowd.home[i] == door.x and crowd.mode[i] == CrowdState.Mode.STAND:
					who = i
					break
			if who < 0:
				continue
			if _enter(house).is_empty():
				crowd.fear[who] = 0.8
				crowd._go_inside(who, door.y)
				check(crowd.rooms.get_guests(house.id) == PackedInt32Array([who]), "they are in the room")
				crowd._leave_house(who)
				check(crowd.rooms.get_guests(house.id).is_empty() and crowd.room[who] == 0, "and gone again")
				_rooms.closed.emit(house.id)
				return
			_rooms.closed.emit(house.id)
		await _live(2.0)
	check(false, "no empty house")
