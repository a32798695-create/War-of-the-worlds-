class_name HarrowHaunts
extends RefCounted
## Where one machine goes next. It remembers which places it has searched, prefers
## many people nearby, leaves places to the machine that is already heading there,
## and has a certain luck in turning up where the player is.

## Seconds until a searched place is interesting again.
const MEMORY := 500.0
## Share of the search points that happen to be near the player.
const LUCK := 0.4

## Seconds of this machine's life, kept current by the brain.
var clock := 0.0
## The settlement it is on its way to or searching, -1 for none.
var place := -1
## When each settlement was last searched, by index.
var searched: Dictionary[int, float] = {}
## Goals of the other machines.
var claims := PackedVector2Array()

var _nav: MachineNav
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int, nav: MachineNav) -> void:
	_nav = nav
	_rng.seed = seed_value * 71 + 3


## Done here, or no way to get there.
func leave() -> void:
	searched[place] = clock


## Pick the most promising place and return its ground position. Crowds that have
## moved count more than houses.
func choose(own: Vector2) -> Vector2:
	var best := 0.0
	var at := own
	place = -1
	for info: SettlementInfo in Game.world.get_settlements():
		var center := Vector2(info.center.x, info.center.z)
		var fresh := 1.0 - 0.97 * exp(-(clock - searched.get(info.index, -10000.0)) / MEMORY)
		var score := _worth(center, sqrt(info.population + 6.0) * fresh, own)
		if score > best:
			best = score
			place = info.index
			at = center
	if Game.population:
		for spot: Dictionary in Game.population.get_hotspots(6):
			var where: Vector3 = spot["position"]
			var center := Vector2(where.x, where.z)
			var score := _worth(center, sqrt(float(spot["count"])) * 2.2, own)
			if score > best and center.distance_to(own) > 120.0:
				best = score
				place = _settlement_near(center)
				at = center
	if best <= 0.0:
		# An empty world: wander.
		at = own + Vector2.from_angle(_rng.randf() * TAU) * 300.0
	return _nav.nearest_open(at) if _nav else at


func _worth(center: Vector2, people: float, own: Vector2) -> float:
	var score := people / (1.0 + center.distance_to(own) / 700.0) * _rng.randf_range(0.8, 1.25)
	if Game.player and _ground(Game.player.global_position).distance_to(center) < 700.0:
		score *= 1.6
	for claim: Vector2 in claims:
		if claim.distance_to(center) < 400.0:
			score *= 0.3
	return score


func _settlement_near(at: Vector2) -> int:
	for info: SettlementInfo in Game.world.get_settlements():
		if _ground(info.center).distance_to(at) < info.radius + 80.0:
			return info.index
	return -1


func is_there(own: Vector2) -> bool:
	if place < 0:
		return false
	var info := Game.world.get_settlements()[place]
	return _ground(info.center).distance_to(own) < info.radius + 60.0


## Somewhere among the houses, now and then where the player happens to be.
func search_point(own: Vector2) -> Vector2:
	var middle := own
	var reach := 130.0
	if place >= 0:
		var info := Game.world.get_settlements()[place]
		middle = _ground(info.center)
		reach = clampf(info.radius * 0.8, 70.0, 330.0)
	if Game.player and _rng.randf() < LUCK:
		var player := _ground(Game.player.global_position)
		if player.distance_to(middle) < reach + 260.0:
			middle = player
			reach = 120.0
	var at := middle
	for k in 6:
		at = middle + Vector2.from_angle(_rng.randf() * TAU) * reach * sqrt(_rng.randf_range(0.08, 1.0))
		if at.distance_to(own) > 45.0 and (_nav == null or _nav.cost_at(at) != MachineNav.SOLID):
			break
	return at


static func _ground(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
