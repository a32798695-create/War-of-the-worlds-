extends Node
## What fills the graphics memory. Plays to a moment, then follows every node to its materials,
## pictures, meshes and crowds and lists them by size. Use through tools/common/memory.sh.
##
##   --chapter=invasion   Game.chapter to start in (default prologue)
##   --advance=20         seconds to play before looking
##   --quality=0..3       Settings preset (default 0, Low)
##   --at=163,593         stand here instead of where the chapter begins
##   --top=40             how many lines of each kind
##   --drawn              draw every picture while playing, as the game does (slow); without it the
##                        engine collects more upload buffers than it does in the game
##
## What the engine keeps for itself (the picture being drawn, shadow maps, the sky, glow) cannot be
## asked for one by one; it is the difference at the end.

## Bytes for one block of a compressed picture (4 x 4 pixels), or for one pixel.
const BLOCK: Dictionary[int, int] = {
	RenderingDevice.DATA_FORMAT_BC1_RGB_UNORM_BLOCK: 8, RenderingDevice.DATA_FORMAT_BC1_RGB_SRGB_BLOCK: 8,
	RenderingDevice.DATA_FORMAT_BC1_RGBA_UNORM_BLOCK: 8, RenderingDevice.DATA_FORMAT_BC1_RGBA_SRGB_BLOCK: 8,
	RenderingDevice.DATA_FORMAT_BC2_UNORM_BLOCK: 16, RenderingDevice.DATA_FORMAT_BC2_SRGB_BLOCK: 16,
	RenderingDevice.DATA_FORMAT_BC3_UNORM_BLOCK: 16, RenderingDevice.DATA_FORMAT_BC3_SRGB_BLOCK: 16,
	RenderingDevice.DATA_FORMAT_BC4_UNORM_BLOCK: 8, RenderingDevice.DATA_FORMAT_BC5_UNORM_BLOCK: 16,
	RenderingDevice.DATA_FORMAT_BC6H_UFLOAT_BLOCK: 16, RenderingDevice.DATA_FORMAT_BC6H_SFLOAT_BLOCK: 16,
	RenderingDevice.DATA_FORMAT_BC7_UNORM_BLOCK: 16, RenderingDevice.DATA_FORMAT_BC7_SRGB_BLOCK: 16,
}
const PIXEL: Dictionary[int, int] = {
	RenderingDevice.DATA_FORMAT_R8_UNORM: 1, RenderingDevice.DATA_FORMAT_R8G8_UNORM: 2, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM: 4,
	RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB: 4, RenderingDevice.DATA_FORMAT_R16_SFLOAT: 2, RenderingDevice.DATA_FORMAT_R16G16_SFLOAT: 4,
	RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT: 8, RenderingDevice.DATA_FORMAT_R32_SFLOAT: 4, RenderingDevice.DATA_FORMAT_R32G32_SFLOAT: 8,
	RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT: 16, RenderingDevice.DATA_FORMAT_E5B9G9R9_UFLOAT_PACK32: 4,
	RenderingDevice.DATA_FORMAT_B10G11R11_UFLOAT_PACK32: 4, RenderingDevice.DATA_FORMAT_A2B10G10R10_UNORM_PACK32: 4,
	RenderingDevice.DATA_FORMAT_R16_UNORM: 2, RenderingDevice.DATA_FORMAT_R16G16_UNORM: 4,
}

var _options: Dictionary[String, String] = {}
var _seen: Dictionary[int, bool] = {}
var _pictures: Dictionary[String, Vector2] = {}
var _meshes: Dictionary[String, Vector2] = {}
var _crowds: Dictionary[String, Vector2] = {}
var _drawn_on: Dictionary[RID, bool] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument: String in OS.get_cmdline_user_args():
		_options[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	Settings.set_quality(int(_options.get("quality", "0")) as Settings.Quality)
	Settings.set_value(&"graphics", &"auto_resolution", false)
	Game.chapter = StringName(_options.get("chapter", "prologue"))
	ViewPoint.draw(false)
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	_say("after loading")
	if _options.has("at"):
		var at := (_options["at"] as String).split_floats(",")
		(Game.player as PlayerBody).place(Vector3(at[0], Game.world.get_height(at[0], at[1]) + 0.2, at[1]), 0.0)
	if _options.has("drawn"):
		ViewPoint.draw(true)
		for i in int(float(_options.get("advance", "20")) * Engine.physics_ticks_per_second):
			await get_tree().physics_frame
	else:
		await ViewPoint.play(float(_options.get("advance", "20")))
	ViewPoint.draw(true)
	_say("after playing")
	for i in 8:
		await get_tree().process_frame
	get_tree().paused = true
	_visit(get_tree().root)
	_print("picture", _pictures)
	_print("mesh", _meshes)
	_print("crowd", _crowds)
	print("MEMORY found: %.0f MB of pictures, %.0f MB of meshes and crowds" % [_sum(_pictures), _sum(_meshes) + _sum(_crowds)])
	_say("at the end")
	get_tree().quit()


func _say(when: String) -> void:
	var device := RenderingServer.get_rendering_device()
	var part := func(kind: RenderingDevice.MemoryType) -> float: return device.get_memory_usage(kind) / 1048576.0
	var pictures: float = part.call(RenderingDevice.MEMORY_TEXTURES)
	var buffers: float = part.call(RenderingDevice.MEMORY_BUFFERS)
	var all: float = part.call(RenderingDevice.MEMORY_TOTAL)
	print("MEMORY %s: pictures %.0f MB, buffers %.0f MB, upload buffers and gaps %.0f MB, in all %.0f MB" % [when, pictures, buffers, all - pictures - buffers, all])


func _visit(what: Variant) -> void:
	match typeof(what):
		TYPE_ARRAY:
			if not (what as Array).is_typed() or (what as Array).get_typed_builtin() in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
				for each: Variant in what:
					if typeof(each) in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
						_visit(each)
		TYPE_DICTIONARY:
			for each: Variant in (what as Dictionary).values():
				if typeof(each) in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
					_visit(each)
		TYPE_OBJECT:
			if not is_instance_valid(what) or _seen.has((what as Object).get_instance_id()):
				return
			_seen[(what as Object).get_instance_id()] = true
			_weigh(what)
			for property: Dictionary in (what as Object).get_property_list():
				if property["type"] in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY] and property["name"] != "_bundled":
					_visit((what as Object).get(property["name"]))
			if what is Node:
				for child: Node in (what as Node).get_children(true):
					_visit(child)
			if what is Mesh:
				for i in (what as Mesh).get_surface_count():
					_visit((what as Mesh).surface_get_material(i))


func _weigh(what: Object) -> void:
	if what is Texture:
		var device := RenderingServer.get_rendering_device()
		var inside := RenderingServer.texture_get_rd_texture((what as Texture).get_rid())
		if inside.is_valid() and not _drawn_on.has(inside):
			_drawn_on[inside] = true
			var form := device.texture_get_format(inside)
			_note(_pictures, "%s  %d x %d x %d  levels %d  %s" % [_name(what), form.width, form.height, form.depth * form.array_layers, form.mipmaps, _format(form.format)], _size(form))
	elif what is MultiMesh:
		var crowd := what as MultiMesh
		var stride := (12 if crowd.transform_format == MultiMesh.TRANSFORM_3D else 8) + (4 if crowd.use_colors else 0) + (4 if crowd.use_custom_data else 0)
		_note(_crowds, _name(crowd.mesh) if crowd.mesh else "without mesh", crowd.instance_count * stride * 4.0)
	elif what is ArrayMesh:
		var bytes := 0.0
		for i in (what as ArrayMesh).get_surface_count():
			var part := RenderingServer.mesh_get_surface((what as Mesh).get_rid(), i)
			for key: String in ["vertex_data", "attribute_data", "skin_data", "index_data", "blend_shape_data"]:
				bytes += (part.get(key, PackedByteArray()) as PackedByteArray).size()
			for lod: Dictionary in part.get("lods", []):
				bytes += (lod.get("index_data", PackedByteArray()) as PackedByteArray).size()
		_note(_meshes, _name(what), bytes)


func _size(form: RDTextureFormat) -> float:
	var bytes := 0.0
	for level in form.mipmaps:
		var wide := maxi(form.width >> level, 1)
		var high := maxi(form.height >> level, 1)
		var deep := maxi(form.depth >> level, 1)
		if BLOCK.has(form.format):
			bytes += ceilf(wide / 4.0) * ceilf(high / 4.0) * deep * BLOCK[form.format]
		else:
			bytes += float(wide) * high * deep * PIXEL.get(form.format, 4)
	return bytes * form.array_layers * [1, 2, 4, 8, 16, 32, 64][form.samples]


func _format(form: int) -> String:
	for key: String in ClassDB.class_get_enum_constants("RenderingDevice", "DataFormat"):
		if ClassDB.class_get_integer_constant("RenderingDevice", key) == form:
			return key.trim_prefix("DATA_FORMAT_").to_lower()
	return str(form)


func _name(what: Resource) -> String:
	if not what.resource_path.is_empty():
		return what.resource_path.trim_prefix("res://")
	return what.resource_name if not what.resource_name.is_empty() else "(made by the game: %s)" % what.get_class()


func _note(list: Dictionary[String, Vector2], key: String, bytes: float) -> void:
	list[key] = list.get(key, Vector2.ZERO) + Vector2(bytes / 1048576.0, 1.0)


func _sum(list: Dictionary[String, Vector2]) -> float:
	var sum := 0.0
	for each: Vector2 in list.values():
		sum += each.x
	return sum


func _print(kind: String, list: Dictionary[String, Vector2]) -> void:
	var names := list.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return list[a].x > list[b].x)
	for i in mini(names.size(), int(_options.get("top", "40"))):
		print("MEMORY %-8s %6.2f MB  %3d x  %s" % [kind, list[names[i]].x, int(list[names[i]].y), names[i]])
