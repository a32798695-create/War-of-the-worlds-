class_name ShaderGate
extends RefCounted
## Compiles the particle and screen shaders of a scene on the main thread, before
## another thread loads that scene.
##
## Godot 4.8 puts a lock only around the compiler for spatial shaders. All particle
## shaders share one parser, all canvas shaders another, both without a lock. When the
## loading thread and the main thread use the same one at the same moment, one of them
## reads the other's text ("Expected expression, found: ''") and that effect stays
## missing for the rest of the run.


## Keep the result until the scene is loaded; after that its materials hold them.
static func compile(scene: String) -> Array[Shader]:
	var ready: Array[Shader] = []
	for entry in ResourceLoader.get_dependencies(scene):
		var path := entry.get_slice("::", entry.get_slice_count("::") - 1)
		if not path.ends_with(".gdshader"):
			continue
		var shader := load(path) as Shader
		if shader and shader.get_mode() in [Shader.MODE_PARTICLES, Shader.MODE_CANVAS_ITEM]:
			shader.get_rid()
			ready.append(shader)
	return ready
