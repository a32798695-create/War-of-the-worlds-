class_name FrameGovernor
extends Node
## Keeps the game smooth by changing how many pixels the 3D picture has.
##
## A phone slows itself down when it gets warm, so no fixed resolution is right
## for a whole session. When frames come late because of drawing, the picture gets
## a little smaller; after a calm while it grows again. Interface and text are
## never scaled. If even the smallest picture is late at 60 frames a second, the
## game settles for a steady 30.

enum Verdict { SMALLER = -1, KEEP = 0, LARGER = 1 }

## Smallest part of the chosen picture height.
const FLOOR := 0.6
const STEP := 0.08
## Frames looked at before each decision.
const WINDOW := 60
## Seconds after a change in which nothing is changed again.
const REST := 1.5
const FIRST_PATIENCE := 10.0
const LONGEST_PATIENCE := 160.0
## Decisions at the smallest size before giving up on 60 frames a second.
const TRIES_AT_FLOOR := 3

## Part of the chosen picture height in use, FLOOR to 1.
var share := 1.0
## Frames a second the game settled for, or 0 while the setting is kept.
var settled_fps := 0

var _frames := 0
var _late := 0
var _gpu := 0.0
var _cpu := 0.0
var _rest := 0.0
var _calm := 0.0
var _patience := FIRST_PATIENCE
var _since_growth := INF
var _tries := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(DisplayServer.get_name() != "headless")
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), is_processing())
	Events.settings_changed.connect(_on_settings_changed)


func _process(delta: float) -> void:
	# Behind the map there is no 3D picture, so its times say nothing.
	if not Settings.gfx(&"auto_resolution") or Game.phase == Game.Phase.LOADING or get_viewport().disable_3d:
		return
	var viewport := get_viewport().get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu()
	cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var fps := settled_fps if settled_fps > 0 else int(Settings.gfx(&"fps_limit"))
	if observe(delta / maxf(Engine.time_scale, 0.01), gpu, cpu, 1000.0 / (fps if fps > 0 else 60)):
		_apply()


## Take one frame into account. Times are in seconds and milliseconds. Returns true
## when `share` or `settled_fps` changed.
func observe(seconds: float, gpu_ms: float, cpu_ms: float, target_ms: float) -> bool:
	# A pause, a loading hitch or the return from another app says nothing.
	if seconds > 0.4:
		_forget()
		return false
	_rest -= seconds
	_since_growth += seconds
	_calm += seconds
	_frames += 1
	_gpu += gpu_ms
	_cpu += cpu_ms
	if seconds * 1000.0 > target_ms * 1.2:
		_late += 1
	if _frames < WINDOW:
		return false
	var verdict := judge(float(_late) / _frames, _gpu / _frames, _cpu / _frames, target_ms)
	_forget()
	if verdict != Verdict.LARGER:
		_calm = 0.0
	if _rest > 0.0:
		return false
	match verdict:
		Verdict.SMALLER:
			return _shrink(target_ms)
		Verdict.LARGER:
			return _grow()
	return false


## What a stretch of frames calls for. late is the part of frames that missed the
## target. A GPU time of 0 means that this phone does not report it.
static func judge(late: float, gpu_ms: float, cpu_ms: float, target_ms: float) -> Verdict:
	if late > 0.25:
		# Fewer pixels do not help when the processor is what is late.
		var drawing := gpu_ms > target_ms * 0.75 if gpu_ms > 0.0 else cpu_ms < target_ms * 0.9
		return Verdict.SMALLER if drawing else Verdict.KEEP
	if late < 0.03 and gpu_ms < target_ms * 0.62:
		return Verdict.LARGER
	return Verdict.KEEP


func _shrink(target_ms: float) -> bool:
	# Growing was a mistake: wait longer before the next attempt.
	if _since_growth < 8.0:
		_patience = minf(_patience * 2.0, LONGEST_PATIENCE)
	_rest = REST
	if share > FLOOR:
		share = maxf(share - STEP, FLOOR)
		_tries = 0
		return true
	_tries += 1
	if _tries >= TRIES_AT_FLOOR and target_ms < 30.0:
		settled_fps = 30
		_tries = 0
		return true
	return false


func _grow() -> bool:
	if share >= 1.0 or _calm < _patience:
		return false
	share = minf(share + STEP, 1.0)
	_rest = REST
	_calm = 0.0
	_since_growth = 0.0
	return true


func _forget() -> void:
	_frames = 0
	_late = 0
	_gpu = 0.0
	_cpu = 0.0


func _apply() -> void:
	Settings.picture_share = share
	if settled_fps > 0:
		Engine.max_fps = settled_fps


## The player chose something else: start again from there.
func _on_settings_changed(section: StringName) -> void:
	if section != &"graphics":
		return
	share = 1.0
	settled_fps = 0
	_patience = FIRST_PATIENCE
	_calm = 0.0
	_rest = REST
	_tries = 0
	_forget()
	_apply()
