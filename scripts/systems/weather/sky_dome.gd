class_name SkyDome
extends Node
## Draws the clouds into sky-dome textures a few tiles per frame.
##
## Three pictures rotate: the sky shader blends the two newest finished ones
## while the third is being drawn. A picture is drawn from frozen parameters, so
## its tiles always match. When something jumps (chapter skip, teleport, clock
## change) a whole picture is drawn at once instead of fading in late.

const CLOUDS: Shader = preload("res://shaders/weather/cloud_dome.gdshader")
const SHAPE: Texture3D = preload("res://textures/sky/cloud_shape.png")
const DETAIL: Texture3D = preload("res://textures/sky/cloud_detail.png")
const MAP: Texture2D = preload("res://textures/sky/cloud_map.png")
const RAYLEIGH: Texture3D = preload("res://textures/sky/sky_rayleigh.exr")
const MIE: Texture3D = preload("res://textures/sky/sky_mie.exr")

## Per quality level 0..3.
const SIZES: Array[int] = [512, 768, 1024, 1536]
const MARCH_STEPS: Array[int] = [56, 80, 112, 150]
const LIGHT_STEPS: Array[int] = [3, 4, 5, 6]
const STEP_GROWTH: Array[float] = [0.050, 0.036, 0.027, 0.020]
## Tiles per picture. More tiles cost less per frame and update less often: two to
## three seconds a picture on a phone, about one on faster devices.
const GRIDS: Array[Vector2i] = [Vector2i(8, 4), Vector2i(8, 6), Vector2i(8, 8), Vector2i(12, 8)]
## Frames per tile. The engine loads and stores the whole picture for each tile,
## which is a good part of the cost where memory is slow.
const FRAMES: Array[int] = [2, 2, 1, 1]

## One finished picture and the state of the world it was drawn for.
class Picture:
	var color := DrawableTexture2D.new()
	## Roots of how flashes light each place, from inside and from anywhere, and of
	## the distance.
	var aux := DrawableTexture2D.new()
	var eye := Vector3.ZERO
	var drift := Vector2.ZERO
	var spin := 0.0

	func setup(size: int) -> void:
		color.setup(size, size, DrawableTexture2D.DRAWABLE_FORMAT_RGBAH, Color(0, 0, 0, 1), false)
		aux.setup(size, size, DrawableTexture2D.DRAWABLE_FORMAT_RGBA8, Color(0, 0, 0, 0), false)

## A complete picture was drawn at once. Reflections should catch up at once too.
signal redrawn
## Progress of the blend from `older` to `newer`, 0..1.
var blend := 1.0
var older := Picture.new()
var newer := Picture.new()

var _drawing := Picture.new()
var _material := ShaderMaterial.new()
var _source := PlaceholderTexture2D.new()
var _size := 0
var _grid := Vector2i(8, 4)
var _frames := 1
var _frame := 0
var _full := true
## After a full redraw the older picture is stale: show only the newer one.
var _hold := false
## Compared between frames to notice jumps.
var _signature := PackedFloat32Array()
var _skipped := 0.0


func _init() -> void:
	_material.shader = CLOUDS
	_material.set_shader_parameter(&"shape_noise", SHAPE)
	_material.set_shader_parameter(&"detail_noise", DETAIL)
	_material.set_shader_parameter(&"cloud_map", MAP)
	_material.set_shader_parameter(&"sky_rayleigh", RAYLEIGH)
	_material.set_shader_parameter(&"sky_mie", MIE)
	_source.size = Vector2(4, 4)


func set_quality(level: int) -> void:
	level = clampi(level, 0, SIZES.size() - 1)
	_material.set_shader_parameter(&"march_steps", MARCH_STEPS[level])
	_material.set_shader_parameter(&"light_steps", LIGHT_STEPS[level])
	_material.set_shader_parameter(&"step_growth", STEP_GROWTH[level])
	_material.set_shader_parameter(&"dome_size", float(SIZES[level]))
	_grid = GRIDS[level]
	_frames = FRAMES[level]
	if _size != SIZES[level]:
		_size = SIZES[level]
		for picture: Picture in [older, newer, _drawing]:
			picture.setup(_size)
	refresh()


## Draw a complete picture on the next rendered frame.
func refresh() -> void:
	_full = true


## Call once per frame. `parameters` are shader values for a picture started now;
## `signature` holds the few numbers whose sudden change forces a full redraw.
func advance(parameters: Dictionary[StringName, Variant], signature: PackedFloat32Array, eye: Vector3, drift: Vector2, spin: float, delta: float) -> void:
	if not RenderingServer.render_loop_enabled or get_viewport().disable_3d or _size == 0:
		_skipped += delta
		return
	if _skipped > 1.0 or _jumped(signature) or eye.distance_squared_to(newer.eye) > 90000.0:
		_full = true
	_skipped = 0.0
	_signature = signature
	if _full:
		_full = false
		_begin(parameters, eye, drift, spin)
		_draw(Rect2i(0, 0, _size, _size))
		_finish()
		_hold = true
		blend = 1.0
		redrawn.emit()
		return
	if _frame == 0:
		_begin(parameters, eye, drift, spin)
	if _frame % _frames == 0:
		var tile := _frame / _frames
		var cell := Vector2i(_size / _grid.x, _size / _grid.y)
		_draw(Rect2i(Vector2i(tile % _grid.x, tile / _grid.x) * cell, cell))
	_frame += 1
	var total := _grid.x * _grid.y * _frames
	blend = 1.0 if _hold else float(_frame) / total
	if _frame >= total:
		_finish()
		_hold = false
		blend = 0.0


func _jumped(signature: PackedFloat32Array) -> bool:
	if _signature.size() != signature.size():
		return true
	for i in signature.size():
		if absf(signature[i] - _signature[i]) > 0.06:
			return true
	return false


func _begin(parameters: Dictionary[StringName, Variant], eye: Vector3, drift: Vector2, spin: float) -> void:
	_frame = 0
	_drawing.eye = eye
	_drawing.drift = drift
	_drawing.spin = spin
	for key: StringName in parameters:
		_material.set_shader_parameter(key, parameters[key])
	_material.set_shader_parameter(&"eye", eye)
	_material.set_shader_parameter(&"drift", drift)
	_material.set_shader_parameter(&"storm_spin", spin)


func _draw(rect: Rect2i) -> void:
	var scale := 1.0 / _size
	_material.set_shader_parameter(&"region", Vector4(rect.position.x * scale, rect.position.y * scale, rect.size.x * scale, rect.size.y * scale))
	_drawing.color.blit_rect_multi(rect, [_source], [_drawing.aux], Color.WHITE, 0, _material)


func _finish() -> void:
	var recycled := older
	older = newer
	newer = _drawing
	_drawing = recycled
	_frame = 0
