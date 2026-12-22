class_name WorldCase
extends TestCase
## Base for tests of the real valley. Loading it takes seconds, so all tests share one
## world, which stays until the last of them lets it go.

const SCENE := "res://scenes/world/world.tscn"

static var _shared: ValleyWorld

var world: ValleyWorld
var walker: Node3D


func before_each() -> void:
	if not is_instance_valid(_shared):
		_shared = await load_world()
	world = _shared
	walker = Node3D.new()
	add_child(walker)
	world.set_focus(walker)


func load_world() -> ValleyWorld:
	var fresh := (load(SCENE) as PackedScene).instantiate() as ValleyWorld
	get_tree().root.add_child(fresh)
	await fresh.prepare()
	return fresh


func let_go() -> void:
	if is_instance_valid(_shared):
		_shared.queue_free()
	_shared = null
	world = null
	await get_tree().process_frame
	await get_tree().process_frame


## Moves the focus and waits until the place around it is there. False when it never comes.
func go(x: float, z: float) -> bool:
	walker.global_position = Vector3(x, world.get_floor_height(x, z) + 1.7, z)
	world.set_focus(walker)
	var started := Time.get_ticks_msec()
	await wait_physics(2)
	while Time.get_ticks_msec() - started < 40000:
		await get_tree().process_frame
		if world.is_ready_at(walker.global_position):
			await wait_physics(2)
			return true
	return false


## Height of the collision below a point.
func felt(x: float, z: float, mask := 1) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 700, z), Vector3(x, -100, z), mask)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else -INF
