extends WorldProvider
## Lays out every model of a library on a flat floor for inspection:
##   shot.sh --scene=res://tools/world/kit/gallery.tscn --kit=homes

var _look := 0


func _ready() -> void:
	var kit := "homes"
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kit="):
			kit = arg.trim_prefix("--kit=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	RenderingServer.global_shader_parameter_set(&"terrain_params", Vector4(4096, 0, 0.0, 2))
	RenderingServer.global_shader_parameter_set(&"night_factor", 1.0 if "--night" in OS.get_cmdline_user_args() else 0.0)
	var materials := WorldMaterials.new()
	materials.load_structure()
	var library := load("res://models/world/kit/%s.res" % kit) as WorldMeshLibrary
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -0.14
	add_child(floor_mesh)
	var x := 0.0
	var z := 0.0
	var row := 0.0
	for key: StringName in library.meshes:
		if not only.is_empty() and not only.split(",").has(str(key)):
			continue
		var mesh := library.mesh(key)
		var box := mesh.get_aabb()
		var gap := maxf(1.5, minf(box.size.x * 0.3, 6.0))
		if x > 0.0 and x + box.size.x > float(_option("--wrap=", "90")):
			x = 0.0
			z += row + maxf(3.0, row * 0.6)
			row = 0.0
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = materials.structure
		# Fronts face -Z; turned about so that the light falls on them.
		node.rotation.y = PI
		node.position = Vector3(x + box.end.x, 0, z + box.end.z)
		add_child(node)
		_look += 1
		node.set_instance_shader_parameter(&"look", Vector4([0, 3, 5, 1, 6, 10, 4, 2, 7, 11, 9][_look % 11], [0, 1, 0, 3, 2][_look % 5], [0, 1, 0, 2, 4, 0][_look % 6], _look % 12))
		node.set_instance_shader_parameter(&"state", Vector4(fmod(_look * 0.381, 1.0), 0, 0, 0))
		print("MODEL ", key, " at ", node.position)
		x += box.size.x + gap
		row = maxf(row, box.size.z)


func _option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key):
			return arg.trim_prefix(key)
	return fallback
