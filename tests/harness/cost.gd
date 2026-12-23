extends Node
## What each part of the picture costs. Draws the same moment again and again, every time without
## one part. Use through tools/common/cost.sh.
##
##   --chapter=storm    Game.chapter to start in
##   --advance=60       seconds to play before the picture is held
##   --stand=95         stand that far from the event with a free view (default: where the chapter starts)
##   --begin            let the event begin first (for the prologue)
##   --quality=0..3     Settings preset (default 1, Medium)
##   --out=/abs/dir     keep the picture and how often each pixel was drawn over
##
## The clock is the processor time of this process, so what else runs on the computer does not
## matter. A software renderer weighs things differently from a phone: read the numbers as
## "this part is a large share", not as milliseconds on a phone.

const FRAMES := 4

var _options: Dictionary[String, String] = {}
var _ticks_per_second := 100.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument: String in OS.get_cmdline_user_args():
		_options[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	Settings.set_quality(int(_options.get("quality", "1")) as Settings.Quality)
	Settings.set_value(&"graphics", &"auto_resolution", false)
	Game.chapter = StringName(_options.get("chapter", "prologue"))
	RenderingServer.render_loop_enabled = false
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	if _options.has("begin"):
		session.begin_emergence()
	if _options.has("stand"):
		ViewPoint.stand(float(_options["stand"]))
	var played := 0.0
	while played < float(_options.get("advance", "5")):
		await get_tree().physics_frame
		played += get_physics_process_delta_time()
	if _options.has("stand"):
		ViewPoint.face()
	for i in 3:
		await get_tree().process_frame
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	await _measure_all()
	get_tree().quit()


func _measure_all() -> void:
	var view := get_viewport()
	var camera := view.get_camera_3d()
	var environment := camera.get_world_3d().environment
	var whole := await _cost()
	_keep("picture")
	print("COST %-26s %6.0f ms of processor time per picture (%d x %d, %d draws)" % ["everything", whole, view.get_visible_rect().size.x, view.get_visible_rect().size.y,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	var background := environment.background_mode
	await _without("sky", whole, func(off: bool) -> void: environment.background_mode = Environment.BG_COLOR if off else background)
	await _without("glow", whole, _switch(environment, &"glow_enabled", false))
	await _without("fog", whole, _switch(environment, &"fog_enabled", false))
	await _without("screen layers (HUD, lens)", whole, _hide("CanvasLayer"))
	await _without("particles", whole, _hide("GPUParticles3D"))
	await _without("lamps", whole, _hide("OmniLight3D", "SpotLight3D"))
	await _without("sun and its shadow", whole, _hide("DirectionalLight3D"))
	for part: String in ["world", "population", "machines", "weather"]:
		await _without("nodes of the " + part, whole, _switch(Game.get(part), &"visible", false))
	await _without("things (sky only)", whole, _switch(camera, &"cull_mask", 0))
	await _without("light on surfaces", whole, _switch(view, &"debug_draw", Viewport.DEBUG_DRAW_UNSHADED))
	await _without("three quarters of the pixels", whole, _switch(view, &"scaling_3d_scale", 0.5 * view.scaling_3d_scale))
	view.debug_draw = Viewport.DEBUG_DRAW_OVERDRAW
	await _cost()
	_keep("overdraw")
	view.debug_draw = Viewport.DEBUG_DRAW_DISABLED


func _without(part: String, whole: float, change: Callable) -> void:
	change.call(true)
	var rest := await _cost()
	change.call(false)
	print("COST %-26s %5.1f %%   (%.0f ms without)" % [part, 100.0 * (whole - rest) / whole, rest])


func _switch(what: Object, property: StringName, off: Variant) -> Callable:
	var before: Variant = what.get(property) if what else null
	return func(is_off: bool) -> void:
		if what and before != null:
			what.set(property, off if is_off else before)


## Hides every visible node of these kinds.
func _hide(kind: String, other := "") -> Callable:
	var found: Array[Node] = get_tree().root.find_children("*", kind, true, false)
	if not other.is_empty():
		found.append_array(get_tree().root.find_children("*", other, true, false))
	found = found.filter(func(node: Node) -> bool: return node.get(&"visible"))
	return func(is_off: bool) -> void:
		for node: Node in found:
			node.set(&"visible", not is_off)


## Processor time of one picture in milliseconds.
func _cost() -> float:
	for i in 3:
		await RenderingServer.frame_post_draw
	var from := _used()
	for i in FRAMES:
		await RenderingServer.frame_post_draw
	return (_used() - from) * 1000.0 / FRAMES


## Seconds of processor time this process has used, over all its threads.
func _used() -> float:
	var words := FileAccess.get_file_as_string("/proc/self/stat").get_slice(") ", 1).split(" ")
	return (words[11].to_float() + words[12].to_float()) / _ticks_per_second


func _keep(title: String) -> void:
	if _options.has("out"):
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_options["out"], title])
