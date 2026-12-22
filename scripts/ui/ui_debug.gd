class_name UiDebug
extends Control
## Numbers for testing, on F3.

var _text: Label
var _wait := 0.0
var _worst := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiStyle.THEME
	visible = false


func _ready() -> void:
	var plate := PanelContainer.new()
	plate.theme_type_variation = &"UiPlate"
	plate.position = Vector2(24, 190)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	_text = UiStyle.text("", &"UiReading")
	_text.add_theme_font_size_override(&"font_size", 18)
	plate.add_child(_text)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_overlay"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_worst = maxf(_worst, delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	_text.text = "\n".join(lines(_worst))
	_worst = 0.0


static func lines(worst: float) -> PackedStringArray:
	var info := RenderingServer.get_rendering_info
	var at := Game.get_focus_position()
	var out := PackedStringArray([
		"fps %d   worst frame %.1f ms   process %.1f ms   physics %.1f ms" % [Engine.get_frames_per_second(), worst * 1000.0,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0],
		"draw calls %d   triangles %.2f M   video memory %d MB" % [info.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				info.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0, info.call(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0],
		"at %.0f %.0f %.0f   %s   threat %.2f" % [at.x, at.y, at.z, WorldProvider.Biome.keys()[Game.world.get_biome(at.x, at.z)], Game.machines.get_threat_at(at)],
		"clock %s   weather %s   wind %.2f   rain %.2f   dark %.2f" % [UiPause.clock(Game.weather.get_time_of_day()), Game.weather.get_weather(),
				Game.weather.get_wind_strength(), Game.weather.get_rain(), Game.weather.get_darkness()],
		"people %d of %d   safe %d   taken %d" % [Game.population.get_active_count(), Game.population.get_initial_count(),
				Game.population.get_evacuated_count(), Game.population.get_captured_count()],
		"machines %d   phase %s" % [Game.machines.get_machines().size(), Game.Phase.keys()[Game.phase]],
	])
	for event: EmergenceEvent in Emergence.active:
		out.append("event %s   %s   %.1f / %.0f s   strikes %d" % ["main" if event.is_primary else "remote",
				EmergenceEvent.PHASE_NAMES[event.phase], event.phase_time, event.get_phase_duration(), event.strikes_done])
	if OS.is_debug_build():
		out.append("F6 next stage")
	return out
