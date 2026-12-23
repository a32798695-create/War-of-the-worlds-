extends TestCase
## Shaders that two threads could compile at the same moment, see ShaderGate.

const FOLDERS: Array[String] = ["res://scenes", "res://effects"]


func test_shaders_of_the_atmosphere_are_ready_before_it_loads() -> void:
	var names: Array[String] = []
	for shader in ShaderGate.compile("res://scenes/environment/atmosphere.tscn"):
		names.append(shader.resource_path.get_file())
	for wanted: String in ["rain_fall.gdshader", "drift.gdshader", "dust_wall.gdshader", "thrown.gdshader"]:
		check(names.has(wanted), "%s is compiled early" % wanted)
	check_eq(names.size(), 4, "surfaces, sky and screen are left to the loading thread")


## Godot writes and compiles a program for each of its own particle materials while a
## scene loads, out of reach of ShaderGate.
func test_no_scene_brings_generated_particle_programs() -> void:
	var seen := 0
	var folders := FOLDERS.duplicate()
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for inner in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(inner))
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() in ["tscn", "tres"]:
				seen += 1
				check(not FileAccess.get_file_as_string(folder.path_join(file)).contains("ParticleProcessMaterial"), "%s has its own particle shader" % file)
	check(seen > 10, "%d scenes and resources looked at" % seen)
