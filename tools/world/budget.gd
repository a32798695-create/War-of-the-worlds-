extends Node
## What each kind of scenery costs in a list of views (same file format as shot.sh): every
## group is hidden in turn and the difference counted. Small pictures, because only the
## numbers matter. Use through tools/world/budget.sh.

var _options: Dictionary[String, String] = {}
var _camera := Camera3D.new()
var _world: ValleyWorld


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--"):
			_options[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	Settings.set_quality(int(_options.get("quality", "1")) as Settings.Quality)
	Settings.set_value(&"graphics", &"auto_resolution", false)
	Game.chapter = &"free_roam"
	RenderingServer.render_loop_enabled = false
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	_world = Game.world as ValleyWorld
	_camera.far = 9000.0
	_camera.near = 0.08
	get_tree().root.add_child(_camera)
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	for view: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(_options["views"])):
		await _measure(view)
	print("BUDGET memory: textures %.0f MB, buffers %.0f MB, all %.0f MB; ordinary memory %.0f MB" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		OS.get_static_memory_usage() / 1048576.0])
	get_tree().quit()


func _measure(view: Dictionary) -> void:
	var from := Vector3(view["cam"][0], view["cam"][1], view["cam"][2])
	var to := Vector3(view["look"][0], view["look"][1], view["look"][2])
	if view.get("ground", false):
		from.y += _world.get_height(from.x, from.z)
		to.y += _world.get_height(to.x, to.z)
	_camera.global_position = from
	_camera.look_at(to)
	_camera.fov = view.get("fov", 75.0)
	_camera.make_current()
	for service: Node in [_world, Game.population, Game.machines, Game.weather]:
		service.call(&"set_focus", _camera)
	var guard := Time.get_ticks_msec() + 45000
	while not _world.is_ready_at(from) and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	while _world.streamer.pending() > 0 and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	for i in 30:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await get_tree().process_frame
	var whole := await _count()
	var line := "BUDGET %s  all %d draws %d k (shadows %d, %d k)\n" % [view["name"], whole.x, whole.y / 1000, whole.z, whole.w / 1000]
	var groups := _groups()
	for name: String in groups:
		for rid: RID in groups[name]:
			RenderingServer.instance_set_layer_mask(rid, 0)
	var rest := await _count()
	if _options.has("out"):
		get_viewport().get_texture().get_image().save_png("%s/%s_rest.png" % [_options["out"], view["name"]])
	for name: String in groups:
		for rid: RID in groups[name]:
			RenderingServer.instance_set_layer_mask(rid, 3)
	line += "    %-14s %4d draws %6.1f k   (shadows %d, %.1f k)\n" % ["not the world", rest.x, rest.y / 1000.0, rest.z, rest.w / 1000.0]
	for name: String in groups:
		var rids: Array = groups[name]
		for rid: RID in rids:
			RenderingServer.instance_set_layer_mask(rid, 0)
		var now := await _count()
		for rid: RID in rids:
			RenderingServer.instance_set_layer_mask(rid, 3)
		var cost := whole - now
		if cost.x > 0:
			line += "    %-14s %4d draws %6.1f k   (shadows %d, %.1f k)\n" % [name, cost.x, cost.y / 1000.0, cost.z, cost.w / 1000.0]
	print(line)
	RenderingServer.render_loop_enabled = false


## Draw calls and triangles of the frame, then those of the shadows alone.
func _count() -> Vector4i:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	return Vector4i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))


func _groups() -> Dictionary:
	var out := {}
	var w := _world
	out["terrain"] = _items([w.terrain._near, w.terrain._holed] + w.terrain._ring.lists)
	out["roads"] = w.ground_meshes._road_tiles.values()
	out["water"] = w.ground_meshes._water_tiles.values()
	var solid := []
	var lace := []
	var strips := []
	for c: StructureLayer.Cell in w.structures.cells.values():
		for i in c.keep.size():
			var fine := c.rids[i] == c.solid
			(solid if fine else lace).append(c.rids[i])
	out["cells"] = solid
	out["fences, strips"] = lace
	out["single objects"] = w.structures._singles.values().map(func(s: StructureLayer.Single) -> RID: return s.rid)
	var tiles := []
	var wides := []
	var shades := []
	for wide: WorldFarTown.Wide in w.far_town._wides:
		tiles.append_array(wide.tiles.map(func(t: WorldFarTown.Tile) -> RID: return t.rid))
		shades.append_array(wide.shades)
		if wide.tile != null:
			wides.append(wide.tile.rid)
	out["tiles"] = tiles
	out["wide tiles"] = wides
	out["tile shadows"] = shades
	out["spans, wires"] = w.spans._rids
	out["trees"] = _items(w.trees._lists)
	out["tree pictures"] = _items([w.trees._cards] + w.trees._ring.lists)
	out["tree shadows"] = _items([w.trees._shadows])
	out["far trees"] = _items(w.far_trees._lone.lists)
	out["far woods"] = _items(w.far_trees._woods.lists)
	out["hedges"] = _items(w.hedges._lists)
	out["far hedges"] = _items([w.hedges._bodies] + w.hedges._ring.lists)
	out["undergrowth"] = _items(w.undergrowth._lists)
	out["rocks"] = _items(w.rocks._lists)
	out["maize"] = _items(w.crops._lists)
	out["grass"] = _items(w.grass._lists)
	return out


func _items(lists: Array) -> Array:
	var out := []
	for list: WorldDrawList in lists:
		if list != null:
			out.append(list.item)
	return out
