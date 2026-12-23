class_name ShaderGate
extends RefCounted
## Compiles the particle shaders of a scene on the main thread, before another thread
## loads that scene.
##
## All particle shaders share one compiler, and in Godot 4.8 it has no lock; those for
## surfaces and for the screen have one. When the loading thread and the main thread
## use it at the same moment, one of them reads the other's text ("Expected expression,
## found: ''") and an effect is missing for the rest of the run, or the engine stops.


## Keep the result until the scene is loaded; after that its materials hold them.
static func compile(scene: String) -> Array[Shader]:
	var compiled: Array[Shader] = []
	for entry in ResourceLoader.get_dependencies(scene):
		for part in entry.split("::"):
			if not part.begins_with("res://") or part.get_extension() != "gdshader":
				continue
			var shader := load(part) as Shader
			if shader and shader.get_mode() == Shader.MODE_PARTICLES:
				shader.get_rid()
				compiled.append(shader)
	return compiled
