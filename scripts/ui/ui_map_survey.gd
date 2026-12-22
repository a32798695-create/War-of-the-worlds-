class_name UiMapSurvey
extends RefCounted
## Measures the valley for the map when the world has no picture of itself:
## heights, water, woods and streets, a few rows per frame.

const SIDE := 288
const ROWS_PER_STEP := 5

var texture: ImageTexture
var roads: Array[PackedVector3Array] = []

var _image := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBAH)
var _row := 0


func progress() -> float:
	return float(_row) / SIDE


## Measure the next rows. Returns false once everything is done.
func advance() -> bool:
	if _row >= SIDE:
		return false
	if _row == 0:
		texture = ImageTexture.create_from_image(_image)
		_find_roads()
	var world := Game.world
	var half := world.get_half_extent()
	for i in ROWS_PER_STEP:
		if _row >= SIDE:
			break
		var z := ((_row + 0.5) / SIDE * 2.0 - 1.0) * half
		for column in SIDE:
			var x := ((column + 0.5) / SIDE * 2.0 - 1.0) * half
			var biome := world.get_biome(x, z)
			var streets := biome == WorldProvider.Biome.TOWN or biome == WorldProvider.Biome.INDUSTRIAL
			_image.set_pixel(column, _row, Color(world.get_height(x, z), world.get_water_depth(x, z),
					1.0 if biome == WorldProvider.Biome.FOREST else 0.0, 1.0 if streets else 0.0))
		_row += 1
	texture.update(_image)
	return true


## Roads between neighbouring places, as the world would send people along them.
func _find_roads() -> void:
	var places := Game.world.get_settlements()
	var done: Dictionary[Vector2i, bool] = {}
	for a: SettlementInfo in places:
		var near := places.duplicate()
		near.sort_custom(func(p: SettlementInfo, q: SettlementInfo) -> bool: return p.center.distance_squared_to(a.center) < q.center.distance_squared_to(a.center))
		for b: SettlementInfo in near.slice(1, 4):
			var pair := Vector2i(mini(a.index, b.index), maxi(a.index, b.index))
			if done.has(pair):
				continue
			done[pair] = true
			var path := Game.world.find_road_path(a.center, b.center)
			if path.size() > 1:
				roads.append(path)
