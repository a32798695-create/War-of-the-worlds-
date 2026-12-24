class_name PlayReport
extends Node
## What a tester can copy and send: on which phone the game ran, how smooth each part of
## the story was, and what went wrong. It is plain text and stays on the phone until
## somebody copies it.

const KEEP_EVERY := 10.0
## Longer than this and everybody notices. Seconds.
const HITCH := 0.1
const MOST_MESSAGES := 12
const NAMES: Dictionary[int, String] = {
	Game.Phase.MENU: "Menu", Game.Phase.LOADING: "Loading", Game.Phase.PROLOGUE: "Prologue", Game.Phase.STORM: "Storm",
	Game.Phase.WAIT: "Wait", Game.Phase.EMERGENCE: "Emergence", Game.Phase.INVASION: "Invasion", Game.Phase.ENDED: "End",
}

## Where the numbers are kept between two starts, and the engine's messages. Tests
## point them somewhere else.
var path := "user://report.dat"
var log_folder := "user://logs"

## The last run stopped in the middle of the game, without being closed or put away.
var ended_badly := false
## The graphics preset went one step down for it, and the player has been told.
var eased := false
var told := false

var _run := {}
var _last := {}
var _keep_in := KEEP_EVERY
var _loading_since := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var on_a_device := OS.has_feature("template") and DisplayServer.get_name() != "headless"
	set_process(on_a_device)
	if not on_a_device:
		return
	open()
	if ended_badly and OS.has_feature("mobile"):
		ease_off()
	Events.game_phase_changed.connect(func(phase: int, _previous: int) -> void:
		if phase == Game.Phase.LOADING:
			_loading_since = Time.get_ticks_msec()
		enter(NAMES[phase]))
	Events.session_ready.connect(func() -> void:
		_run["loading"] = (Time.get_ticks_msec() - _loading_since) / 1000.0)


func _process(delta: float) -> void:
	var viewport := get_viewport().get_viewport_rid()
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu()
	observe(NAMES[Game.phase], delta / maxf(Engine.time_scale, 0.01), 1.0 / (Engine.max_fps if Engine.max_fps > 0 else 60),
			RenderingServer.viewport_get_measured_render_time_gpu(viewport), cpu)
	_keep_in -= delta
	if _keep_in <= 0.0:
		_keep_in = KEEP_EVERY
		_note_memory(NAMES[Game.phase])
		keep(false)


## A phone that takes the screen away may end the game later; that is no failure.
func _notification(what: int) -> void:
	if not is_processing():
		return
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_EXIT_TREE]:
		keep(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		keep(false)


## Begin a new run and remember the one before.
func open() -> void:
	_last = SavedSession.fetch(path)
	ended_badly = _last.has("closed") and not _last["closed"]
	_run = {"started": Time.get_datetime_string_from_system(false, true), "closed": false, "part": "Start", "parts": {}}
	keep(false)


## Written down at once: a phone that cannot cope dies while something loads, long before the first numbers.
func enter(part: String) -> void:
	_run["part"] = part
	keep(false)


## A phone that gave up gets an easier picture: too little memory is the likeliest cause, and
## the presets differ most in that.
func ease_off() -> void:
	var level := Settings.level()
	eased = level > 0
	if eased:
		Settings.set_quality((level - 1) as Settings.Quality)
		Settings.save_settings()


func keep(closed: bool) -> void:
	_run["closed"] = closed
	SavedSession.store(path, _run)


## Take one frame into account. Times are in seconds, those of the chips in milliseconds.
func observe(part: String, seconds: float, intended: float, gpu_ms: float, cpu_ms: float) -> void:
	var p := _part(part)
	p["seconds"] += seconds
	p["frames"] += 1
	p["late"] += int(seconds > intended * 1.5)
	p["hitches"] += int(seconds > HITCH)
	p["worst"] = maxf(p["worst"], seconds)
	p["gpu"] += gpu_ms
	p["cpu"] += cpu_ms
	p["share"] = minf(p["share"], Game.governor.share)


func _part(part: String) -> Dictionary:
	var parts: Dictionary = _run["parts"]
	if not parts.has(part):
		parts[part] = {"seconds": 0.0, "frames": 0, "late": 0, "hitches": 0, "worst": 0.0, "gpu": 0.0, "cpu": 0.0, "share": 1.0, "video": 0.0, "free": INF}
	return parts[part]


func _note_memory(part: String) -> void:
	var p := _part(part)
	p["video"] = maxf(p["video"], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0)
	p["free"] = minf(p["free"], float(OS.get_memory_info().get("available", -1)) / 1048576.0)


# --- The text --------------------------------------------------------------------------------

func text() -> String:
	var lines := _device()
	lines.append("")
	lines.append_array(_table("This run", _run, _log(true)))
	if ended_badly or not (_last.get("parts", {}) as Dictionary).is_empty():
		lines.append("")
		lines.append_array(_table("The run before", _last, _log(false)))
		if ended_badly:
			lines.append("It stopped by itself. Part of the game: %s. The last lines:" % _last.get("part", "unknown"))
			lines.append_array(_log(false).slice(-8))
	return "\n".join(lines)


static func _device() -> PackedStringArray:
	var memory := OS.get_memory_info()
	var screen := DisplayServer.screen_get_size()
	return [
		"%s %s" % [ProjectSettings.get_setting("application/config/name"), ProjectSettings.get_setting("application/config/version")],
		"%s, %s %s" % [OS.get_model_name(), OS.get_name(), OS.get_version_alias()],
		"%s (Vulkan %s), %d cores, %.1f GB memory" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(),
			OS.get_processor_count(), float(memory.get("physical", 0)) / 1e9],
		"%d x %d at %.0f Hz, preset %s, %d lines, at most %d pictures a second" % [screen.x, screen.y, DisplayServer.screen_get_refresh_rate(),
			(Settings.Quality.keys()[int(Settings.gfx(&"quality"))] as String).to_lower(), int(Settings.gfx(&"render_lines")), Engine.max_fps],
	]


static func _table(title: String, run: Dictionary, messages: PackedStringArray) -> PackedStringArray:
	var lines: PackedStringArray = ["%s, %s" % [title, run.get("started", "")]]
	if run.has("loading"):
		lines[0] += ", loaded in %.1f s" % run["loading"]
	var parts: Dictionary = run.get("parts", {})
	if not parts.is_empty():
		lines.append("part       min   fps  late hitch worst  size   gpu   cpu video  free")
	for part: String in parts:
		var p: Dictionary = parts[part]
		var frames := maxf(p["frames"], 1.0)
		lines.append("%-9s %4.1f %5.1f %4.0f%% %5d %5.0f %4.0f%% %5.1f %5.1f %5.0f %5.0f" % [part, p["seconds"] / 60.0, frames / maxf(p["seconds"], 0.001),
			100.0 * p["late"] / frames, p["hitches"], p["worst"] * 1000.0, p["share"] * 100.0, p["gpu"] / frames, p["cpu"] / frames,
			p["video"], p["free"] if is_finite(p["free"]) else 0.0])
	var found := errors_in(messages)
	lines.append("No errors." if found.is_empty() else "Errors:")
	lines.append_array(found)
	return lines


## Every different error with how often it came, the first ones first.
static func errors_in(messages: PackedStringArray) -> PackedStringArray:
	var counts: Dictionary[String, int] = {}
	for i in messages.size():
		if not messages[i].contains("ERROR:"):
			continue
		var line := messages[i].strip_edges()
		if i + 1 < messages.size() and messages[i + 1].strip_edges().begins_with("at: "):
			line += " " + messages[i + 1].strip_edges()
		counts[line] = counts.get(line, 0) + 1
	var out := PackedStringArray()
	for line: String in counts:
		if out.size() == MOST_MESSAGES:
			out.append("and %d more" % (counts.size() - MOST_MESSAGES))
			break
		out.append("%d x %s" % [counts[line], line])
	return out


## The engine writes to godot.log and renames it at the next start.
func _log(of_this_run: bool) -> PackedStringArray:
	var file := "godot.log"
	if not of_this_run:
		var older := Array(DirAccess.get_files_at(log_folder)).filter(func(f: String) -> bool: return f != "godot.log" and f.ends_with(".log"))
		if older.is_empty():
			return []
		older.sort()
		file = older[-1]
	return FileAccess.get_file_as_string(log_folder.path_join(file)).strip_edges().split("\n", false)
