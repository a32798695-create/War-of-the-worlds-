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

## Height 0..1 of LOW..LOW + SPAN, row by row (south is down).
var heights := PackedFloat32Array()
var water := PackedByteArray()
var land := PackedByteArray()
var biome := PackedByteArray()
var aux := PackedByteArray()
var height_image: Image
var control_image: Image
var aux_image: Image
## Everything that is not a raster (see tools/world/s8_tables.py).
var tables: Dictionary = {}


func load_all() -> void:
	var packed := _image("height", Image.FORMAT_RG8)
	height_image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R16, packed.get_data())
	var wide := height_image.duplicate() as Image
	wide.convert(Image.FORMAT_RF)
	heights = wide.get_data().to_float32_array()
	height_image.generate_mipmaps()
	water = _image("water", Image.FORMAT_RG8).get_data()
	control_image = _image("control", Image.FORMAT_RGBA8)
	aux_image = _image("aux_map", Image.FORMAT_RGBA8)
	aux = aux_image.get_data()
	land = _image("land", Image.FORMAT_L8).get_data()
	biome = _image("biome", Image.FORMAT_L8).get_data()
	var table := load(DIR + "valley_tables.res") as WorldTables
	if table != null:
		tables = table.data


func _image(file: String, format := Image.FORMAT_MAX) -> Image:
	var image := load(DIR + file + ".webp") as Image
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
	var i := r * SIZE + c
	var a := heights[i]
	var d := heights[i + SIZE + 1]
	var h: float
	if fx > fz:
		var e := heights[i + 1]
		h = a + (e - a) * fx + (d - e) * fz
	else:
		var e := heights[i + SIZE]
		h = a + (e - a) * fz + (d - e) * fx
	return LOW + SPAN * h


## Water surface height, or WorldProvider.NO_WATER. Wet cells win at the shore.
func water_level(x: float, z: float) -> float:
	var c := clampi(int((x + HALF) / CELL), 0, SIZE - 2)
	var r := clampi(int((z + HALF) / CELL), 0, SIZE - 2)
	var i := (r * SIZE + c) * 2
	var best := 0
	for k: int in [0, 2, SIZE * 2, SIZE * 2 + 2]:
		best = maxi(best, water.decode_u16(i + k))
	return WorldProvider.NO_WATER if best == 0 else LOW + SPAN * best / 65535.0


func land_at(x: float, z: float) -> int:
	var c := clampi(int((x + HALF) / CELL + 0.5), 0, SIZE - 1)
	var r := clampi(int((z + HALF) / CELL + 0.5), 0, SIZE - 1)
	return land[r * SIZE + c]


func biome_at(x: float, z: float) -> int:
	return biome[clampi(int((z + HALF) / 8.0), 0, 1023) * 1024 + clampi(int((x + HALF) / 8.0), 0, 1023)]


## Grass height in metres; 1.2 marks standing maize.
func grass_at(x: float, z: float) -> float:
	var c := clampi(int((x + HALF) / 4.0 + 0.5), 0, 2047)
	var r := clampi(int((z + HALF) / 4.0 + 0.5), 0, 2047)
	return aux[(r * 2048 + c) * 4] * (1.2 / 255.0)


## Direction of crop rows in radians.
func row_angle_at(x: float, z: float) -> float:
	var c := clampi(int((x + HALF) / 4.0 + 0.5), 0, 2047)
	var r := clampi(int((z + HALF) / 4.0 + 0.5), 0, 2047)
	return aux[(r * 2048 + c) * 4 + 2] * (PI / 255.0)


## Tree canopy height over the ground in metres (0 in the open).
func canopy_at(x: float, z: float) -> float:
	var c := clampi(int((x + HALF) / 4.0 + 0.5), 0, 2047)
	var r := clampi(int((z + HALF) / 4.0 + 0.5), 0, 2047)
	return aux[(r * 2048 + c) * 4 + 3] * (28.0 / 255.0)
