class_name WorldProvider
extends Node3D
## Contract every world implementation fulfils.
##
## All queries are analytic (no physics) so distant simulation works for areas
## that are not streamed in. They must be safe and fast from _physics_process.

enum Surface { GRASS, DIRT, FOREST, ROCK, SAND, GRAVEL, ASPHALT, CONCRETE, FIELD, WATER, WOOD, METAL }
enum Biome { MEADOW, FOREST, FARMLAND, TOWN, INDUSTRIAL, HILLS, MOUNTAIN, WETLAND, RIVERSIDE, PLAINS }

## Returned by get_water_height() where there is no water.
const NO_WATER := -100000.0


## Called once by the session after the node enters the tree. May await. Report
## progress with Events.loading_progress (the session scales it). Others reach
## this node through Game only when it has finished.
func prepare() -> void:
	pass


## Half the side of the square world in metres. The world is centred on 0,0.
func get_half_extent() -> float:
	return 600.0


## Ground height including craters. Bridges are not included.
func get_height(_x: float, _z: float) -> float:
	return 0.0


## Height of whatever a person would stand on: bridge deck, else ground.
func get_floor_height(x: float, z: float) -> float:
	return get_height(x, z)


func get_normal(x: float, z: float) -> Vector3:
	const E := 1.5
	var dx := get_height(x + E, z) - get_height(x - E, z)
	var dz := get_height(x, z + E) - get_height(x, z - E)
	return Vector3(-dx, 2.0 * E, -dz).normalized()


func get_water_height(_x: float, _z: float) -> float:
	return NO_WATER


## Depth of water over the ground, 0 when dry.
func get_water_depth(x: float, z: float) -> float:
	return maxf(0.0, get_water_height(x, z) - get_height(x, z))


func get_surface(_x: float, _z: float) -> Surface:
	return Surface.GRASS


func get_biome(_x: float, _z: float) -> Biome:
	return Biome.MEADOW


func get_settlements() -> Array[SettlementInfo]:
	return []


## Every site of a kind (see SiteInfo.kind). Order is stable; index 0 is primary.
func get_sites(_kind: StringName) -> Array[SiteInfo]:
	return []


func get_walk_graph(_settlement_index: int) -> WalkGraph:
	return null


## Navigation layers for a search from one place to another nearby. A search looks at every polygon
## of its layers, so a few cells round the way are much cheaper than the whole map (layer 1).
func get_walk_layers(_from: Vector3, _to: Vector3) -> int:
	return 1


func get_social_spots(_settlement_index: int) -> Array[SocialSpot]:
	return []


## Ground-level points just outside building entrances.
func get_doors(_settlement_index: int) -> PackedVector3Array:
	return PackedVector3Array()


## Path along the regional road network, suitable for evacuating on foot or by
## vehicle between settlements and sites.
func find_road_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return PackedVector3Array([from, to])


## Building footprints near a point, flattened as
## [x, z, half_width, half_depth, yaw, top_y] * n.
func get_blockers(_center: Vector3, _radius: float) -> PackedFloat32Array:
	return PackedFloat32Array()


## True when nothing solid (terrain, building) blocks the segment.
func has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var steps := clampi(int(from.distance_to(to) / 12.0), 2, 64)
	for i in range(1, steps):
		var p := from.lerp(to, float(i) / steps)
		if p.y < get_height(p.x, p.z):
			return false
	return true


## True under a roof, bridge or dense canopy: a good place to hide.
func is_sheltered(_position: Vector3) -> bool:
	return false


## Open a hole in the rendered terrain so an event can supply its own ground
## mesh there. Returns an id for set_crater() / close_ground(). Max 4 at once.
func open_ground(_center: Vector3, _radius: float) -> int:
	return -1


## Shape of the ground inside an opened hole, reflected by get_height():
## a bowl `depth` metres deep with a rim `rim` metres high.
func set_crater(_id: int, _depth: float, _rim: float) -> void:
	pass


## Stop discarding terrain and leave a permanent crater in its place.
func close_ground(_id: int) -> void:
	pass


## Heavy impact: flatten trees and fences, leave a dent or scorch mark.
## kind is &"foot", &"beam", &"strike" or &"emergence".
func apply_impact(_position: Vector3, _radius: float, _strength: float, _kind: StringName) -> void:
	pass


## The node streaming and level of detail follow (usually the active camera).
func set_focus(_node: Node3D) -> void:
	pass


## True once terrain, collision and objects around a point are loaded.
func is_ready_at(_position: Vector3, _radius := 100.0) -> bool:
	return true


## Top-down map image for the UI, or null.
func get_map_texture() -> Texture2D:
	return null


## Optional: what has to survive when the phone closes the game (plain values
## only), and putting it back. load_state() gets {} when nothing was saved. It runs
## after the session is ready and the events are back at their saved moment.
func save_state() -> Dictionary:
	return {}


func load_state(_state: Dictionary) -> void:
	pass
