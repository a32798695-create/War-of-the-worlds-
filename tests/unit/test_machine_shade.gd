extends MachineCase
## The shadow of a machine beyond the shadow maps: there in the sun, gone when no
## light throws shadows, and left to the shadow map close by.

const SUN_RANGE := 190.0


func test_a_far_machine_darkens_the_ground_only_in_the_sun() -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.shadow_enabled = true
	sun.light_energy = 2.3
	sun.directional_shadow_max_distance = SUN_RANGE
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	var machine := director.spawn_machine(Vector3(0.0, 0.0, 60.0)) as Harrow
	var shade := machine.model.shade
	MachineShade.follow(sun, 0.0, 0.0001)
	shade.update(400.0)
	check(shade.visible, "a shadow lies on the ground 400 m away")
	var reach := 55.0 / tan(deg_to_rad(50.0))
	check(shade.custom_aabb.size.x * 0.5 > reach + 35.0, "it is not culled before its far end is out of sight")
	shade.update(10.0)
	check(not shade.visible, "beside the machine the shadow map does the work")
	shade.update(5000.0)
	check(not shade.visible, "nothing is drawn at the edge of the valley")
	# Overcast, storm, and a sun on the horizon whose shadows would never end.
	sun.light_energy = 0.0001
	sun.shadow_enabled = false
	MachineShade.follow(sun, 0.4, 0.0002)
	shade.update(400.0)
	check(not shade.visible, "a storm throws no shadow")
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-4.0, 30.0, 0.0)
	MachineShade.follow(sun, 0.1, 0.0001)
	shade.update(400.0)
	check(not shade.visible, "a sun on the horizon throws none either")
	MachineShade.follow(null, 0.0, 0.0)
	shade.update(400.0)
	check(not shade.visible, "a world without a sun has none")
	sun.free()


func test_the_shadow_is_one_mesh_that_follows_every_bone() -> void:
	var machine := director.spawn_machine(Vector3(0.0, 0.0, 60.0)) as Harrow
	var shade := machine.model.shade
	check_eq(shade.mesh.get_surface_count(), 1, "one draw call")
	check_eq(shade.skin.get_bind_count(), machine.model.skeleton.get_bone_count(), "every bone moves it")
	var skeleton := machine.model.skeleton
	for b in shade.skin.get_bind_count():
		if skeleton.find_bone(shade.skin.get_bind_name(b)) < 0:
			check(false, "bone %s is known" % shade.skin.get_bind_name(b))
	var arrays := shade.mesh.surface_get_arrays(0)
	var highest := 0
	for bone: int in arrays[Mesh.ARRAY_BONES]:
		highest = maxi(highest, bone)
	check(highest < shade.skin.get_bind_count(), "no point hangs on a bone that is not there")
	check(arrays[Mesh.ARRAY_INDEX].size() / 3 < 1500, "as cheap as the simplest level")
