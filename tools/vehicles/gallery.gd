extends WorldProvider
## Cars on a plain floor, for looking at them closely without the valley:
##   shot.sh --scene=res://tools/vehicles/gallery.tscn --library=res://models/world/kit/vehicles.res --only=car_a,van
## `--turn=30` turns them, `--night` darkens the surfaces that know about it, `--gap=2.5` sets the space between them.

func _ready() -> void:
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(4096, 0, 0.0, 2))
	RenderingServer.global_shader_parameter_set(&"night_factor", 1.0 if "--night" in OS.get_cmdline_user_args() else 0.0)
	var materials := WorldMaterials.new()
	materials.load_structure()
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	floor_mesh.mesh = plane
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.17, 0.17, 0.17)
	grey.roughness = 0.9
	floor_mesh.material_override = grey
	add_child(floor_mesh)
	var library := load(option("library", "res://models/world/kit/vehicles.res")) as WorldMeshLibrary
	var only := option("only", "")
	var x := 0.0
	for key: StringName in library.meshes:
		if not only.is_empty() and not only.split(",").has(str(key)):
			continue
		var mesh := library.mesh(key)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = materials.structure_single
		node.rotation.y = deg_to_rad(float(option("turn", "0")))
		node.position = Vector3(x, 0, 0)
		add_child(node)
		print("MODEL %s at x %.2f, %d triangles" % [key, x, (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
		x += float(option("gap", "3"))


static func option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % key):
			return arg.trim_prefix("--%s=" % key)
	return fallback
