class_name WorldData
extends RefCounted
## The valley as plain arrays: height field, water level, land classes, tables.
## Filled once by load_all() (safe to run in a worker thread) and read-only afterwards.

const DIR := "res://resources/world/"
const SIZE := 4096
const CELL := 2.0
const HALF := 4096.0
const LOW := 20.0
const SPAN := 500.0
const DETAIL_TILE := 64

## Land classes painted by tools/world/s4_land.py.
enum Land { MEADOW, STUBBLE, PLOUGH, WHEAT, MAIZE, HAY, ROUGH, BROADLEAF, CONIFER, MIXED, MARSH, PLAIN, MOOR, ROCK, SCREE, GARDEN, YARD, QUARRY, SAND, GREEN }

## Height of a sample as 16 bits of LOW..LOW + SPAN, low byte first, row by row (south is down).
var heights := PackedByteArray()
var land := PackedByteArray()
var biome := PackedByteArray()
## Pictures for the graphics chip only; released once they are there.
var height_image: Image
var far_height_image: Image
var ids_image: Image
var aux_image: Image
## Everything that is not a raster (see tools/world/s8_tables.py).
var tables: Dictionary = {}

## Water: level per 8 m cell, and one bit per 2 m cell.
var _level := PackedByteArray()
var _wet := PackedByteArray()
## Every second row and column of the plant map: grass height, dryness, crop rows, paving.
var _aux := PackedByteArray()


func load_all() -> void:
	height_image = _image("height", Image.FORMAT_RG8)
	heights = height_image.get_data()
	far_height_image = _image("far_height", Image.FORMAT_RG8)
	_level = _image("water", Image.FORMAT_RG8).get_data()
	_wet = _image("wet", Image.FORMAT_L8).get_data()
	ids_image = _image("ground_ids", Image.FORMAT_R8)
	aux_image = _image("aux_map", Image.FORMAT_RGBA8)
	var small := aux_image.duplicate() as Image
	small.resize(1024, 1024, Image.INTERPOLATE_NEAREST)
	_aux = small.get_data()
	land = _image("land", Image.FORMAT_L8).get_data()
	biome = _image("biome", Image.FORMAT_L8).get_data()
	var table := ResourceLoader.load(DIR + "valley_tables.res", "", ResourceLoader.CACHE_MODE_IGNORE) as WorldTables
	if table != null:
		tables = table.data


func release_images() -> void:
	height_image = null
	far_height_image = null
	ids_image = null
	aux_image = null


## Not through the cache: what a worker thread loads that way is kept alive by the loader
## itself, 32 MB of pictures in the case of these.
func _image(file: String, format := Image.FORMAT_MAX) -> Image:
	var image := ResourceLoader.load(DIR + file + ".webp", "", ResourceLoader.CACHE_MODE_IGNORE) as Image
	if format != Image.FORMAT_MAX and image.get_format() != format:
		image.convert(format)
	return image


## Ground height on the exact triangle the mesh and the collision use.
func ground(x: float, z: float) -> float:
	var gx := clampf((x + HALF) / CELL, 0.0, SIZE - 1.0001)
	var gz := clampf((z + HALF) / CELL, 0.0, SIZE - 1.0001)
	var c := int(gx)
	var r := int(gz)
	var fx := gx - c
	var fz := gz - r
	var i := (r * SIZE + c) * 2
	var a := heights.decode_u16(i)
	var d := heights.decode_u16(i + SIZE * 2 + 2)
	var h: float
	if fx > fz:
		var e := heights.decode_u16(i + 2)
		h = a + (e - a) * fx + (d - e) * fz
	else:
		var e := heights.decode_u16(i + SIZE * 2)
		h = a + (e - a) * fz + (d - e) * fx
	return LOW + (SPAN / 65535.0) * h


## Water surface height, or WorldProvider.NO_WATER. Wet cells win at the shore.
func water_level(x: float, z: float) -> float:
	var c := clampi(int((x + HALF) / CELL), 0, SIZE - 2)
	var r := clampi(int((z + HALF) / CELL), 0, SIZE - 2)
	if not (_is_wet(c, r) or _is_wet(c + 1, r) or _is_wet(c, r + 1) or _is_wet(c + 1, r + 1)):
		return WorldProvider.NO_WATER
	# Between the centres of the 8 m cells, leaving out those without water.
	var gx := clampf((x + HALF - 3.0) / 8.0, 0.0, 1022.999)
	var gz := clampf((z + HALF - 3.0) / 8.0, 0.0, 1022.999)
	var cx := int(gx)
	var cz := int(gz)
	var sum := 0.0
	var share := 0.0
	for k in 4:
		var v := _level.decode_u16(((cz + (k >> 1)) * 1024 + cx + (k & 1)) * 2)
		if v > 0:
			var w := (gx - cx if k & 1 else 1.0 - gx + cx) * (gz - cz if k & 2 else 1.0 - gz + cz) + 1e-4
			sum += v * w
			share += w
	return WorldProvider.NO_WATER if share <= 0.0 else LOW + (SPAN / 65535.0) * sum / share


func _is_wet(c: int, r: int) -> bool:
	return _wet[r * 512 + (c >> 3)] >> (c & 7) & 1 == 1


func land_at(x: float, z: float) -> int:
	return land[_cell4(z) * 2048 + _cell4(x)]


func biome_at(x: float, z: float) -> int:
	return biome[clampi(int((z + HALF) / 8.0), 0, 1023) * 1024 + clampi(int((x + HALF) / 8.0), 0, 1023)]


## Grass height in metres; 1.2 marks standing maize.
func grass_at(x: float, z: float) -> float:
	return _aux[(_cell8(z) * 1024 + _cell8(x)) * 4] * (1.2 / 255.0)


## Direction of crop rows in radians.
func row_angle_at(x: float, z: float) -> float:
	return _aux[(_cell8(z) * 1024 + _cell8(x)) * 4 + 2] * (PI / 255.0)


func _cell4(v: float) -> int:
	return clampi(int((v + HALF) / 4.0 + 0.5), 0, 2047)


func _cell8(v: float) -> int:
	return clampi(int((v + HALF) / 8.0 + 0.5), 0, 1023)
