extends TestCase
## Draw lists reach the renderer from the main thread only (see WorldDrawList).


func test_rows_of_a_worker_wait_for_the_main_thread() -> void:
	var list := WorldDrawList.new(get_viewport().find_world_3d().scenario, BoxMesh.new(), StandardMaterial3D.new())
	var rows := PackedFloat32Array()
	rows.resize(WorldDrawList.WIDTH * 3)
	var box := AABB(Vector3.ZERO, Vector3.ONE)
	WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func() -> void: list.put(rows, box)))
	check_eq(list.count, 3, "rows are taken")
	check(not list.item.is_valid(), "the worker sends nothing to the renderer")
	WorldDrawList.hand_over()
	check(list.item.is_valid(), "the main thread does")
	var first := list.item
	list.put(PackedFloat32Array(), box)
	check_eq(list.count, 0, "an empty list draws nothing")
	list.put(rows, box)
	check_eq(list.item, first, "and comes back as the same object")
	list.free_all()
	check(not list.item.is_valid(), "nothing is left")


func test_a_list_can_go_while_it_waits() -> void:
	var list := WorldDrawList.new(get_viewport().find_world_3d().scenario, BoxMesh.new(), StandardMaterial3D.new())
	var rows := PackedFloat32Array()
	rows.resize(WorldDrawList.WIDTH)
	WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func() -> void: list.put(rows, AABB())))
	list.free_all()
	WorldDrawList.hand_over()
	check(not list.item.is_valid(), "a freed list is not made again")
