class_name VegRules
extends RefCounted
## What grows where: rules for ScatterLayer. Densities are plants per square metre.

const PLANTS: Array[String] = ["fern_0", "fern_1", "bramble_0", "shrub_wild_0", "gorse_0", "stump_0", "dead_fallen_0", "reed_0", "cattail_0", "rush_0", "tussock_0",
	"flower_white_0", "flower_yellow_0", "flower_violet_0", "heather_0", "dock_0"]
const SIZES: Array[Vector2] = [Vector2(0.7, 1.25), Vector2(0.7, 1.2), Vector2(0.6, 1.15), Vector2(0.55, 1.1), Vector2(0.6, 1.15), Vector2(0.7, 1.1), Vector2(0.55, 1.0), Vector2(0.7, 1.1), Vector2(0.75, 1.1), Vector2(0.7, 1.2),
	Vector2(0.7, 1.3), Vector2(0.75, 1.15), Vector2(0.75, 1.15), Vector2(0.75, 1.15), Vector2(0.75, 1.3), Vector2(0.7, 1.15)]
enum { FERN, FERN_B, BRAMBLE, WILD, GORSE, STUMP, LOG, REED, CATTAIL, RUSH, TUSSOCK, WHITE, YELLOW, VIOLET, HEATHER, DOCK }

const ROCKS: Array[String] = ["boulder_a", "boulder_b", "boulder_c"]
const ROCK_SIZES: Array[Vector2] = [Vector2(0.35, 1.6), Vector2(0.4, 1.9), Vector2(0.3, 1.2)]

var world: ValleyWorld
var _patches := FastNoiseLite.new()


func _init(p_world: ValleyWorld) -> void:
	world = p_world
	_patches.seed = 77
	_patches.frequency = 0.035
	_patches.fractal_octaves = 2


## Undergrowth on a 1.6 m grid: one point stands for 2.56 square metres.
func plant(x: float, z: float, a: float, b: float) -> int:
	var data := world.data
	var land := data.land_at(x, z)
	var n := _patches.get_noise_2d(x, z)
	var m := _patches.get_noise_2d(x + 900.0, z - 400.0)
	var area := 2.56
	var level := data.water_level(x, z)
	if level > -1000.0:
		var deep := level - data.ground(x, z)
		if deep > 0.55:
			return -1
		if deep > -0.55:
			# Reed belts along slow water, in broken stretches.
			if n > -0.05 and a < 0.85:
				return REED if b < 0.62 else CATTAIL
			return RUSH if a < 0.30 else -1
	match land:
		WorldData.Land.BROADLEAF, WorldData.Land.MIXED, WorldData.Land.CONIFER:
			var fir := land == WorldData.Land.CONIFER
			var ferns := (0.05 if fir else 0.10) + 0.30 * smoothstep(0.05, 0.45, n)
			if a < ferns * area * (0.5 if fir else 0.9):
				return FERN if b < 0.5 else FERN_B
			a = 1.0 - a
			if a < 0.004 * area:
				return STUMP if b < 0.6 else LOG
			if a < (0.004 + 0.020 + 0.03 * smoothstep(0.1, 0.5, m)) * area and not fir:
				return BRAMBLE if b < 0.6 else WILD
		WorldData.Land.ROUGH:
			if a < 0.030 * area + 0.18 * smoothstep(0.15, 0.5, m) * area:
				return [BRAMBLE, WILD, TUSSOCK, TUSSOCK, GORSE][int(b * 4.99)]
			return _herbs(1.0 - a, b, 0.17, n)
		WorldData.Land.MEADOW:
			return _herbs(a, b, 0.03 + 0.12 * smoothstep(0.0, 0.4, n), m)
		WorldData.Land.HAY:
			return _herbs(a, b, 0.015, m)
		WorldData.Land.PLAIN:
			if a < 0.10 * area:
				return TUSSOCK
			return DOCK if a > 1.0 - 0.012 * area else -1
		WorldData.Land.MOOR:
			if a < (0.08 + 0.36 * smoothstep(-0.1, 0.35, n)) * area:
				return HEATHER
			if a > 1.0 - 0.055 * area:
				return TUSSOCK if b < 0.85 else GORSE
		WorldData.Land.MARSH:
			if a < 0.34 * smoothstep(-0.15, 0.3, m) * area:
				return REED if b < 0.75 else CATTAIL
			if a > 1.0 - 0.26 * area:
				return RUSH if b < 0.6 else TUSSOCK
		WorldData.Land.SCREE, WorldData.Land.QUARRY:
			return TUSSOCK if a < 0.012 * area else -1
		WorldData.Land.STUBBLE, WorldData.Land.WHEAT, WorldData.Land.PLOUGH, WorldData.Land.MAIZE:
			return -1
	return -1


func _herbs(a: float, b: float, share: float, patch: float) -> int:
	if a > share * 2.56:
		return -1
	if patch > 0.12:
		return YELLOW if b < 0.55 else TUSSOCK if b < 0.8 else DOCK
	if patch < -0.15:
		return WHITE if b < 0.6 else VIOLET
	return VIOLET if b < 0.3 else TUSSOCK if b < 0.62 else DOCK if b < 0.8 else WHITE


## Boulders on a 6 m grid.
func rock(x: float, z: float, a: float, b: float) -> int:
	var data := world.data
	var share := 0.0
	match data.land_at(x, z):
		WorldData.Land.ROCK:
			share = 0.10
		WorldData.Land.SCREE:
			share = 0.34
		WorldData.Land.QUARRY:
			share = 0.05
		WorldData.Land.MOOR:
			share = 0.045 + 0.14 * smoothstep(0.1, 0.5, _patches.get_noise_2d(x, z))
		WorldData.Land.SAND:
			share = 0.05
		WorldData.Land.ROUGH:
			share = 0.008
		WorldData.Land.MIXED, WorldData.Land.CONIFER, WorldData.Land.BROADLEAF:
			share = 0.05 if data.ground(x, z) > 160.0 else 0.006
	if a >= share:
		return -1
	# Nothing comes to rest on a wall.
	var fall := Vector2(data.ground(x + 1.5, z) - data.ground(x - 1.5, z), data.ground(x, z + 1.5) - data.ground(x, z - 1.5)) / 3.0
	return int(b * 2.99) if fall.length() < 0.75 else -1
