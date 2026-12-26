class_name UiModeViews
extends Node
## The two living pictures of the mode page. It loads the evening behind them while the page before
## is still open, draws it through one viewport for each card, and rests while nobody looks.
## A phone at Low draws the two cards by turns.

const STAGE := "res://scenes/ui/mode_stage.tscn"
## Seconds the first page of the menu has for itself before the loading begins.
const WAIT := 0.5
## Pictures the sky needs after waking up before it may be shown.
const SETTLE := 4
## Never fewer picture lines than this for 1080 of the page: the cards are small, but looked at closely.
const COARSEST := 0.62
## While nobody looks the pictures are this small and hold no memory; not before the page has faded, seconds.
const ASLEEP := Vector2i(64, 40)
const FADES := 1.2
## Nothing smaller is ever drawn: the glow of the lamps needs room for its steps.
const SMALLEST := Vector2i(512, 320)

## Share of the height of the cards, from below, that words lie on.
var covered := 0.3
## Share of a picture's width that is always in view.
var middle := 1.0
## -1..1, which way the player leans.
var lean := Vector2.ZERO

var _views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _stage: UiModeStage
var _awake := false
var _loading := false
var _wait := WAIT
var _drawn := 0
var _to_warm := 0
var _turn := 0
var _wanted := ASLEEP
var _until_small := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var view := SubViewport.new()
		view.gui_disable_input = true
		view.handle_input_locally = false
		view.own_world_3d = i == 0
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.size = ASLEEP
		add_child(view)
		var camera := Camera3D.new()
		camera.near = 0.08
		camera.far = 9000.0
		view.add_child(camera)
		_views.append(view)
		_cameras.append(camera)
	# Both look into the same evening.
	_views[1].world_3d = _views[0].find_world_3d()
	Events.settings_changed.connect(func(section: StringName) -> void:
		if section == &"graphics":
			_take_quality())
	_take_quality()


func get_picture(which: int) -> Texture2D:
	return _views[which].get_texture()


## Pictures as large as this on the page, in its own units.
func fit(card: Vector2) -> void:
	var window := get_window()
	var lines := minf(window.size.x, window.size.y) * window.scaling_3d_scale
	_wanted = Vector2i((card * clampf(lines / 1080.0, COARSEST, 1.6)).round()).max(Vector2i(64, 64))
	if _awake:
		_take_size(_get_room())


## The pictures as they are drawn: as large as wanted, in the same shape never too small to be drawn.
func _get_room() -> Vector2i:
	var least := Vector2(SMALLEST) / Vector2(_wanted)
	return Vector2i((Vector2(_wanted) * maxf(maxf(least.x, least.y), 1.0)).round())


func _take_size(pixels: Vector2i) -> void:
	for view in _views:
		if view.size != pixels:
			view.size = pixels


## Is there something to see?
func is_showing() -> bool:
	return _awake and _drawn >= SETTLE


func wake() -> void:
	_awake = true
	_wait = 0.0
	_drawn = 0
	_take_size(_get_room())
	if _stage and _stage.is_built:
		_stage.wake()


func rest() -> void:
	_awake = false
	_until_small = FADES
	if _stage:
		_stage.rest()
	for view in _views:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not _awake and _until_small > 0.0:
		_until_small -= delta
		if _until_small <= 0.0:
			_take_size(ASLEEP)
	if _stage == null:
		_load(delta)
	elif not _stage.is_built:
		return
	elif _awake:
		_draw_cards()
	elif _to_warm > 0:
		# Drawn once each before anybody looks: the programs for it are made now, not when the page opens.
		_to_warm -= 1
		_take_size(_get_room())
		_until_small = FADES
		_film(_to_warm)
		_views[_to_warm].render_target_update_mode = SubViewport.UPDATE_ONCE


func _load(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	if not _loading:
		_loading = ResourceLoader.load_threaded_request(STAGE) == OK
		return
	if ResourceLoader.load_threaded_get_status(STAGE) != ResourceLoader.THREAD_LOAD_LOADED:
		return
	_stage = (ResourceLoader.load_threaded_get(STAGE) as PackedScene).instantiate() as UiModeStage
	_stage.by_itself = false
	_stage.built.connect(_on_built)
	_views[0].add_child(_stage)
	_cameras[0].make_current()
	_stage.build()


func _on_built() -> void:
	_to_warm = 2
	if _awake:
		_stage.wake()


func _draw_cards() -> void:
	_drawn += 1
	var by_turns := Settings.level() == 0 and _drawn > SETTLE
	_turn = 1 - _turn
	for i in 2:
		_film(i)
		_views[i].render_target_update_mode = SubViewport.UPDATE_ONCE if not by_turns or i == _turn else SubViewport.UPDATE_DISABLED


func _film(which: int) -> void:
	_stage.film(which, _cameras[which], Vector2(_views[which].size).aspect(), covered, middle, lean)


## The same edges and distances as the rest of the game.
func _take_quality() -> void:
	var root := get_tree().root
	for view in _views:
		view.msaa_3d = root.msaa_3d
		view.screen_space_aa = root.screen_space_aa
		view.mesh_lod_threshold = root.mesh_lod_threshold
		view.positional_shadow_atlas_size = 0
