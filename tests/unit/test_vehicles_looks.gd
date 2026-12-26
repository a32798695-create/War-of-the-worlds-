extends VehiclesTownCase
## What cars cost and show from near and far: the coarser models stay small and fill the same room, the
## player's own car always wears the fine one, and lamps are seen after dark only.


func _triangles(mesh: Mesh) -> int:
	var count := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		count += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return count


func test_coarser_models_are_small_and_fill_the_same_room() -> void:
	for model in MODELS:
		var look := fleet.get_look(model)
		var near := _triangles(look.body)
		var middle := _triangles(look.middle)
		var still := _triangles(look.still)
		var speck := _triangles(look.speck)
		check(near < 25000 and middle < 7000 and still < 4300 and speck < 900, "%s: %d, %d, %d and %d triangles" % [model, near, middle, still, speck])
		check_eq(look.middle.get_surface_count(), 3, "%s: paint, inside and glass" % model)
		check_eq(look.still.get_surface_count(), 1, "%s: one piece from afar" % model)
		var room := look.body.get_aabb()
		for mesh: Mesh in [look.middle, look.still, look.speck]:
			var other := mesh.get_aabb()
			# The coarsest one has no mirrors and no rack on its roof.
			var most := 0.35 if mesh == look.speck else 0.2
			check(room.position.distance_to(other.position) < most and room.end.distance_to(other.end) < most, "%s: %s instead of %s" % [model, other, room])


func test_the_model_follows_the_distance() -> void:
	focus.position = Vector3(0.0, 0.0, 300.0)
	var own := fleet.bring(-2, &"car_a", Transform3D(Basis.IDENTITY, Vector3(5.0, 0.0, 300.0)))
	var mesh := own.model.get_child(0) as MeshInstance3D
	await wait_frames(3)
	check(mesh.mesh == own.look.body, "five metres away it is the fine one")
	var glass := mesh.get_surface_override_material(2)
	focus.position.x = -12.0
	await wait_frames(3)
	check(mesh.mesh == own.look.middle, "seventeen metres away the coarser one")
	check(mesh.get_surface_override_material(2) == glass and glass != null, "in the same paint and glass")
	own.model.is_own = true
	await wait_frames(3)
	check(mesh.mesh == own.look.body, "the player's own is always the fine one")


func test_lamps_shine_after_dark() -> void:
	traffic.set_physics_process(false)
	var glows := fleet.get_node("Glows") as CarGlows
	focus.position = Vector3(2.0, 0.0, 300.0)
	var one := traffic.bring(5, &"van")
	one.stand_left(Transform3D(Basis.IDENTITY, Vector3(2.0, 0.0, 240.0)), 1.0)
	one.lights = true
	await wait_frames(3)
	check(not glows.visible, "by day there is nothing to see")
	air.dark = 1.0
	await wait_frames(3)
	check(glows.visible and glows.multimesh.visible_instance_count == 3, "two red lamps and light on the road before it (%d)" % glows.multimesh.visible_instance_count)
	one.global_basis = Basis(Vector3.RIGHT, PI)
	one.reset_physics_interpolation()
	await wait_frames(3)
	check(glows.multimesh.visible_instance_count == 2, "none on the road when it lies on its roof (%d)" % glows.multimesh.visible_instance_count)
	one.lights = false
	await wait_frames(3)
	check(not glows.visible, "switched off")
