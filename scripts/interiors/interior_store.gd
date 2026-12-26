class_name InteriorStore
extends RefCounted
## Arrays the way tools/interiors/pack.py leaves them in a file: squeezed until somebody asks for one. A house needs
## them once, beside the game, so nothing large stays in memory.


static func bytes(table: Dictionary, name: String) -> PackedByteArray:
	var box: Array = table["zipped"][name]
	var size := int(box[0])
	return (box[1] as PackedByteArray).decompress(size, FileAccess.COMPRESSION_ZSTD) if size > 0 else PackedByteArray()


static func floats(table: Dictionary, name: String) -> PackedFloat32Array:
	return bytes(table, name).to_float32_array()


static func vectors(table: Dictionary, name: String) -> PackedVector3Array:
	return bytes(table, name).to_vector3_array()


static func pairs(table: Dictionary, name: String) -> PackedVector2Array:
	return bytes(table, name).to_vector2_array()


static func ints(table: Dictionary, name: String) -> PackedInt32Array:
	return bytes(table, name).to_int32_array()


## Corners of triangles are kept as steps from one to the next: they take a third less room that way.
static func corners(table: Dictionary, name: String) -> PackedInt32Array:
	return add_up(ints(table, name), 0)


static func add_up(steps: PackedInt32Array, from: int) -> PackedInt32Array:
	var at := from
	for i in steps.size():
		at += steps[i]
		steps[i] = at
	return steps
