class_name StorySites
extends RefCounted
## Finds open, dry, level ground for the story's own things: gauges, supply
## boxes, road barriers.

const TRIES := 40
## Free ground wanted on every side, enough to walk around the thing.
const ELBOW_ROOM := 2.4
## No supply box within so many metres of another.
const BOX_GAP := 130.0
## World, props and vegetation.
const SOLID := 1 | 2 | 64


## A usable spot within `spread` metres of a place, or INF when there is none.
static func open_spot(around: Vector3, spread: float, dice: RandomNumberGenerator, keep_from: PackedVector3Array = [], gap := 0.0) -> Vector3:
	for i in TRIES:
		var out := Vector2.from_angle(dice.randf() * TAU) * spread * sqrt((i + 0.4) / TRIES)
		var at := Vector3(around.x + out.x, 0.0, around.z + out.y)
		if not is_open(at.x, at.z):
			continue
		var crowded := false
		for other in keep_from:
			crowded = crowded or Vector2(other.x - at.x, other.z - at.z).length() < gap
		if crowded:
			continue
		at.y = Game.world.get_height(at.x, at.z)
		return at
	return Vector3.INF


## Dry, level, natural ground with nothing built on it or close by.
static func is_open(x: float, z: float) -> bool:
	var world := Game.world
	var limit := world.get_half_extent() - 60.0
	if absf(x) > limit or absf(z) > limit or world.get_normal(x, z).y < 0.90:
		return false
	if world.get_surface(x, z) in [WorldProvider.Surface.ASPHALT, WorldProvider.Surface.CONCRETE, WorldProvider.Surface.WATER]:
		return false
	if not _is_free(x, z):
		return false
	for i in 6:
		var side := Vector2.from_angle(i * TAU / 6.0) * ELBOW_ROOM
		if not _is_free(x + side.x, z + side.y):
			return false
	return true


static func _is_free(x: float, z: float) -> bool:
	var world := Game.world
	var ground := world.get_height(x, z)
	if world.get_water_depth(x, z) > 0.0 or absf(world.get_floor_height(x, z) - ground) > 0.3 or world.is_sheltered(Vector3(x, ground + 1.2, z)):
		return false
	# What the world does not tell, its colliders do: nothing may stand here.
	if not world.is_inside_tree():
		return true
	var down := PhysicsRayQueryParameters3D.create(Vector3(x, ground + 45.0, z), Vector3(x, ground + 0.5, z), SOLID)
	return world.get_world_3d().direct_space_state.intersect_ray(down).is_empty()


## Places for the tremor gauges: the first in sight of the player, the others
## spread around the centre, so that the lines through them cross there.
static func gauges(start: Vector3, centre: Vector3, count: int) -> PackedVector3Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1626
	var out := PackedVector3Array()
	var from := Vector2(start.x - centre.x, start.z - centre.z)
	var bearing := from.angle() if from.length() > 1.0 else 0.0
	var first := start + (centre - start).limit_length(26.0)
	var turns: Array[float] = [0.0, 0.95, -1.05, 2.35, -2.3, PI]
	for i in count:
		var wanted := first
		if i > 0:
			wanted = centre + Vector3(cos(bearing + turns[i % turns.size()]), 0.0, sin(bearing + turns[i % turns.size()])) * (118.0 + 14.0 * i)
		var spot := open_spot(wanted, 16.0 if i == 0 else 48.0, dice, out, 45.0)
		if spot != Vector3.INF:
			out.append(spot)
	return out


## The ways out. A world without any gets one at the end of the map.
static func exits() -> Array[SiteInfo]:
	var found := Game.world.get_sites(&"evacuation")
	if not found.is_empty():
		return found
	var z := Game.world.get_half_extent() - 90.0
	return [SiteInfo.make(&"evacuation", "South Road", Vector3(0.0, Game.world.get_height(0.0, z), z), 20.0)]


static func supplies() -> PackedVector3Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = 907
	var out := PackedVector3Array()
	for site: SiteInfo in Game.world.get_sites(&"supply"):
		# Every shop could have one; a box is worth something as long as it is rare.
		var crowded := false
		for other in out:
			crowded = crowded or Vector2(other.x - site.position.x, other.z - site.position.z).length() < BOX_GAP
		if not crowded:
			out.append(site.position)
	if not out.is_empty():
		return out
	# None named: one near the middle of every settlement and at every way out.
	for place: SettlementInfo in Game.world.get_settlements():
		var spot := open_spot(place.plaza if place.plaza != Vector3.ZERO else place.center, minf(place.radius * 0.6, 70.0), dice, out, 60.0)
		if spot != Vector3.INF:
			out.append(spot)
	for site in exits():
		var spot := open_spot(site.position, 24.0, dice, out, 6.0)
		if spot != Vector3.INF:
			out.append(spot)
	return out
