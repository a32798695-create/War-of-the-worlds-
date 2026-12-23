class_name PhoneBudget
extends RefCounted
## What one frame may cost on each class of phone, everything together with
## shadows. The table is explained in docs/ARCHITECTURE.md, section 5.

const FRAME: Dictionary[int, Dictionary] = {
	0: {"draws": 320, "triangles": 0.30, "memory": 350.0},
	1: {"draws": 500, "triangles": 0.55, "memory": 450.0},
	2: {"draws": 900, "triangles": 1.10, "memory": 700.0},
	3: {"draws": 2000, "triangles": 3.00, "memory": 1200.0},
}


## "within budget", or what is over it and by how much. Triangles in millions,
## memory in megabytes.
static func verdict(quality: int, draws: int, triangles: float, memory: float) -> String:
	var limit: Dictionary = FRAME.get(quality, FRAME[1])
	var over: PackedStringArray = []
	if draws > int(limit.draws):
		over.append("draws %.1fx" % (float(draws) / float(limit.draws)))
	if triangles > float(limit.triangles):
		over.append("triangles %.1fx" % (triangles / float(limit.triangles)))
	if memory > float(limit.memory):
		over.append("memory %.1fx" % (memory / float(limit.memory)))
	return "within budget" if over.is_empty() else "OVER: " + ", ".join(over)


## Programs the graphics driver had to build so far, because of: the interface, a mesh, a thing in
## the scene, a first draw, the special version of one that is in use.
static func programs() -> Array[int]:
	var built: Array[int] = []
	for why: RenderingServer.RenderingInfo in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		built.append(RenderingServer.get_rendering_info(why))
	return built
