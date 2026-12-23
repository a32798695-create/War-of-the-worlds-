class_name CrowdGuides
extends Node3D
## Leads a few people over open ground: who leaves the pavement close to the player, to a door, in flight, to a
## shelter or to somebody who fell, gets a navigation agent and walks round houses, fences and hedges. Everybody
## else keeps to the network of ways, which needs no search.
##
## A search looks at every polygon of the walking map round the way, so it is made only when something stands in
## the straight way, and for one person per picture; who has to wait for it hesitates for that moment. An agent
## stays with one person until they are there or want something else.

## What stops a person: ground and houses, things, vegetation.
const SOLID := 1 | 2 | 64
## Height above the ground at which the straight way is looked along.
const KNEE := 0.6
## Shorter ways are simply walked.
const SHORT := 1.5
## A corner counts as passed so close to it.
const NEAR := 0.5
## Start and end may lie so far beside the walking map: it keeps half a metre from every wall.
const BESIDE := 1.5
## A way may be so many times longer than the straight line, plus a few metres.
const WINDING := 3.0
const SPARE := 8.0


class Guide:
	var spot := Node3D.new()
	var agent := NavigationAgent3D.new()
	## Who is led, -1: nobody.
	var person := -1
	var goal := Vector3.ZERO
	var speed := 1.0
	var clip := 0
	var longest := INF
	## What the person was doing when they set out, and where the present stretch ends. Once either is
	## different they have changed their mind.
	var mode := 0
	var stretch := Vector3.ZERO
	## Height of the last corner on the walking map, which is coarser than the ground.
	var level := 0.0
	var waits := false
	var map_state := -1
	var until := 0.0


var crowd: CrowdTogether
## The last person asked for has something in their way, and the map knows no way round it.
var is_blocked := false
## Ways looked for so far.
var searches := 0

var _reach := 40.0
var _guides: Array[Guide] = []
var _of: Dictionary[int, Guide] = {}
var _searched_at := -1.0
var _ray := PhysicsRayQueryParameters3D.new()


func setup(p_crowd: CrowdTogether, tuning: CrowdTuning) -> void:
	crowd = p_crowd
	_reach = tuning.guided_until
	_ray.collision_mask = SOLID
	for n in tuning.guides:
		var guide := Guide.new()
		guide.spot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		guide.agent.path_desired_distance = NEAR
		guide.agent.target_desired_distance = NEAR
		guide.agent.path_max_distance = 1000.0
		guide.agent.path_search_max_polygons = 700
		add_child(guide.spot)
		guide.spot.add_child(guide.agent)
		_guides.append(guide)


## Is this close enough to the player for an agent?
func reaches(at: Vector3) -> bool:
	return crowd.eye.distance_squared_to(at) < _reach * _reach


func leads(i: int) -> bool:
	return _of.has(i)


func goal_of(i: int) -> Vector3:
	return _of[i].goal


func count_led() -> int:
	return _of.size()


## Take somebody to `to`. False when they can go straight there, when they are too far from the player, no agent is
## free or the map does not reach here, and when it knows that every way is longer than `longest`: `is_blocked`.
func lead(i: int, from: Vector3, to: Vector3, speed: float, clip: int, longest := INF) -> bool:
	is_blocked = false
	if not reaches(from) or _is_clear(from, to):
		return false
	var guide := _guide_for(i)
	if guide == null:
		return false
	_of[i] = guide
	guide.person = i
	guide.goal = to
	guide.speed = speed
	guide.clip = clip
	guide.longest = longest
	guide.mode = crowd.mode[i]
	guide.waits = true
	guide.until = crowd.now + 1.0
	return go_on(i)


## On to the next corner. False once they are there, when there is no way, or when they want something else by now.
## The agent is free again then.
func go_on(i: int) -> bool:
	var guide := _of[i]
	if _is_over(guide):
		release(i)
		return false
	var map := get_world_3d().navigation_map
	var state := NavigationServer3D.map_get_iteration_id(map)
	if guide.waits or state != guide.map_state:
		if _searched_at == crowd.now:
			crowd.wake_in(i, CrowdState.TICK)
			return true
		_searched_at = crowd.now
		guide.map_state = state
	var at := crowd.where(i)
	if guide.waits:
		guide.waits = false
		if state <= 0 or not _find_way(guide, at):
			release(i)
			return false
	guide.spot.global_position = Vector3(at.x, guide.level, at.z)
	var corner := guide.agent.get_next_path_position()
	if guide.agent.is_navigation_finished():
		release(i)
		return false
	guide.level = corner.y
	crowd.walk_to(i, at, corner, false, guide.speed, guide.clip)
	# Not earlier, as on the pavement: who turns too soon brushes the corner of the house.
	crowd.wake_in(i, maxf(crowd.left_of(i), CrowdState.TICK))
	guide.stretch = crowd.target_of(i)
	if guide.clip == crowd.clip_run_back:
		# One look over the shoulder, then on.
		guide.clip = crowd.clip_run[i % crowd.clip_run.size()]
	return true


func release(i: int) -> void:
	if _of.has(i):
		_of[i].person = -1
		_of.erase(i)


func _is_over(guide: Guide) -> bool:
	return crowd.now > guide.until or crowd.mode[guide.person] != guide.mode or not guide.waits and crowd.target_of(guide.person).distance_squared_to(guide.stretch) > 0.01


## The one this person has, one that is free, or one whose person has forgotten it.
func _guide_for(i: int) -> Guide:
	if _of.has(i):
		return _of[i]
	for guide in _guides:
		if guide.person >= 0 and _is_over(guide):
			release(guide.person)
		if guide.person < 0:
			return guide
	return null


func _find_way(guide: Guide, at: Vector3) -> bool:
	searches += 1
	var way := _search(guide, at, Game.world.get_walk_layers(at, guide.goal))
	if guide.agent.navigation_layers != 1 and (way.size() < 2 or _apart(way[-1], guide.goal) > BESIDE):
		# Perhaps the way leads far round something: once more with the whole map.
		way = _search(guide, at, 1)
	if way.size() < 2 or _apart(way[0], at) > BESIDE:
		# This place is not on the map, so it cannot tell.
		return false
	var length := guide.agent.get_path_length()
	if _apart(way[-1], guide.goal) > BESIDE or length > minf(guide.longest, _apart(at, guide.goal) * WINDING + SPARE):
		is_blocked = true
		return false
	guide.level = way[0].y
	guide.until = crowd.now + length / guide.speed * 1.5 + 4.0
	return true


func _search(guide: Guide, at: Vector3, layers: int) -> PackedVector3Array:
	guide.spot.global_position = at
	guide.agent.navigation_layers = layers
	guide.agent.target_position = guide.goal
	guide.agent.get_next_path_position()
	return guide.agent.get_current_navigation_path()


## Nothing solid and no water between two places, seen from the height of a knee.
func _is_clear(from: Vector3, to: Vector3) -> bool:
	var far := _apart(from, to)
	if far < SHORT:
		return true
	var steps := ceili(far / 4.0)
	for n in range(1, steps):
		var p := from.lerp(to, float(n) / steps)
		if Game.world.get_water_depth(p.x, p.z) > 0.4:
			return false
	_ray.from = from + Vector3.UP * KNEE
	_ray.to = Vector3(to.x, Game.world.get_floor_height(to.x, to.z) + KNEE, to.z)
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


static func _apart(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()
