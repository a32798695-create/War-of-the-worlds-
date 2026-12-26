class_name MachineEmbers
extends RefCounted
## What the storm and the torn mains have left behind in a town: here and there a house burns, and
## its smoke stands over the roofs. By night, when no window is lit any more, these fires are what
## one knows a town by. They are not the machine's doing and do not count as such.

## Houses that burn already when the day begins, and metres from the machine to them.
const FIRST := 3
const NEAR := Vector2(110.0, 300.0)
## Later ones, and seconds between them.
const LATER := Vector2(150.0, 430.0)
const EVERY := Vector2(34.0, 58.0)
## In one place, so that no town burns down by itself.
const MOST := 8
## Houses, not sheds and not towers: metres from the ground to the ridge.
const TALL := Vector2(5.0, 15.0)
## Of a house burnt at once: about a minute of flames; and seconds its smoke stands over the town.
const HARD := 3.2
const SMOKES := 170.0
## Columns of smoke at the same time.
const COLUMNS := 3

## Houses that have burnt, by the place's index.
var lit: Dictionary[int, int] = {}

var _due := 0.6
var _rng := RandomNumberGenerator.new()


func advance(dt: float, machine: Harrow, record: MachineRecord, columns: MachineColumns, host: Node3D) -> void:
	_due -= dt
	if _due > 0.0:
		return
	var here := machine.global_position
	var place := _place_at(here)
	if place == null:
		_due = 4.0
		return
	var here_lit: int = lit.get(place.index, 0)
	var early := here_lit < FIRST
	_due = _rng.randf_range(0.5, 2.5) if early else _rng.randf_range(EVERY.x, EVERY.y)
	if here_lit >= MOST:
		return
	var house := _find_house(place, here, NEAR if early else LATER)
	if house.is_empty():
		_due = maxf(_due, 3.0)
		return
	lit[place.index] = here_lit + 1
	MachineCare.empty_house(house, machine.walk.body, _rng)
	record.deaf = true
	# Under the roof, so that the lawn around stays green.
	Game.world.apply_impact(Vector3(house[0], Game.world.get_height(house[0], house[1]) + 4.0, house[1]), 3.0, HARD, &"beam")
	record.deaf = false
	var smoking := columns.all.filter(func(one: MachineColumns.Column) -> bool: return one.kind == MachineColumns.Kind.SMOKE)
	if smoking.size() < COLUMNS:
		columns.add(host, Vector3(house[0], house[5] - 1.5, house[1]), MachineColumns.Kind.SMOKE, _rng.randf_range(0.8, 1.2) * SMOKES)


func _place_at(here: Vector3) -> SettlementInfo:
	for place in Game.world.get_settlements():
		if place.radius >= MachineBeacons.SMALLEST and Vector2(place.center.x - here.x, place.center.z - here.z).length() < place.radius + 120.0:
			return place
	return null


## A house at a fitting distance, best one that the player can see, as in get_blockers(); or empty.
func _find_house(place: SettlementInfo, here: Vector3, far: Vector2) -> PackedFloat32Array:
	var best := PackedFloat32Array()
	var most := -INF
	for k in 10:
		var way := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(far.x, far.y)
		var at := Vector3(here.x + way.x, 0.0, here.z + way.y)
		if Vector2(at.x - place.center.x, at.z - place.center.z).length() > place.radius:
			continue
		var houses := Game.world.get_blockers(at, 16.0)
		for i in range(0, houses.size(), 6):
			var spot := Vector3(houses[i], Game.world.get_height(houses[i], houses[i + 1]), houses[i + 1])
			var tall := houses[i + 5] - spot.y
			if tall < TALL.x or tall > TALL.y or maxf(houses[i + 2], houses[i + 3]) > 12.0 or spot.distance_to(here) < far.x * 0.7:
				continue
			var score := _rng.randf() * 0.8 - MachineBeacons.out_of_sight(spot + Vector3.UP * 25.0)
			if score > most:
				most = score
				best = houses.slice(i, i + 6)
	return best


func save_state() -> Dictionary:
	return lit.duplicate()


func load_state(state: Dictionary) -> void:
	for index: int in state:
		lit[index] = state[index]
