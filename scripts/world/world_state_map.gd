class_name WorldStateMap
extends RefCounted
## What the shaders must know about single objects and map cells, in two small textures:
## the finish of every object, whether it burns, whether it is drawn on its own right now,
## which 64 m cells StructureLayer has in place (the horizon tiles hide those), and how much
## of a house the horizon tiles still show once it has come down.

const SIDE := 128
const WHOLE := 1e6

var _objects := PackedByteArray()
var _cells := PackedByteArray()
var _object_texture: ImageTexture
var _cell_texture: ImageTexture
## Height above the sea at which the walls of an object end; WHOLE while it stands.
var _tops := PackedFloat32Array()
var _top_texture: ImageTexture
var _objects_dirty := false
var _cells_dirty := false


## Worker thread.
func load_all(data: WorldData) -> void:
	var look: PackedByteArray = data.tables["object_look"]
	_objects.resize(SIDE * SIDE * 4)
	_cells.resize(SIDE * SIDE)
	_tops.resize(SIDE * SIDE)
	_tops.fill(WHOLE)
	for i in look.size() / 5:
		var o := i * 5
		_objects[i * 4] = (look[o] & 15) | mini(look[o + 1], 7) << 4
		_objects[i * 4 + 1] = (look[o + 2] & 7) | (look[o + 3] % 12) << 3
		_objects[i * 4 + 2] = look[o + 4]


func publish(materials: WorldMaterials) -> void:
	_object_texture = ImageTexture.create_from_image(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, _objects))
	_cell_texture = ImageTexture.create_from_image(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, _cells))
	_top_texture = ImageTexture.create_from_image(_top_image())
	materials.broadcast(&"object_top", _top_texture)
	materials.broadcast(&"object_state", _object_texture)
	materials.broadcast(&"cell_state", _cell_texture)


## The merged copy of an object disappears while a single one stands in for it.
func set_alone(row: int, alone: bool) -> void:
	_objects[row * 4 + 3] = (_objects[row * 4 + 3] & 254) | int(alone)
	_objects_dirty = true


func set_burnt(row: int, amount: float) -> void:
	_objects[row * 4 + 3] = (_objects[row * 4 + 3] & 1) | int(clampf(amount, 0.0, 1.0) * 127.0) << 1
	_objects_dirty = true


## It no longer stands where the ready-made tiles have it, or (false) it does again.
func set_moved(row: int, moved := true) -> void:
	_objects[row * 4 + 1] = _objects[row * 4 + 1] | 128 if moved else _objects[row * 4 + 1] & 127
	_objects_dirty = true


## Seen from afar, nothing of it is higher than this any more.
func set_top(row: int, height: float) -> void:
	_tops[row] = height
	_top_texture.update(_top_image())


func _top_image() -> Image:
	return Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, _tops.to_byte_array())


func set_cell(key: int, in_place: bool) -> void:
	_cells[key] = 255 if in_place else 0
	_cells_dirty = true


## Once per frame: at most two small uploads.
func flush() -> void:
	if _objects_dirty:
		_object_texture.update(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, _objects))
		_objects_dirty = false
	if _cells_dirty:
		_cell_texture.update(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, _cells))
		_cells_dirty = false
