class_name WorldLevels
extends RefCounted
## How far and how densely everything is drawn, derived from the graphics settings in one
## place. All four presets show the same world; only these distances and shares differ.
## Distances in metres.

## Presets of Settings.gfx(&"view_distance") that the tables below belong to.
const VIEW: Array[float] = [0.5, 0.75, 1.0, 1.4]

## Objects drawn on their own at full detail; or as the lighter twins some of them have.
var object_near := 30.0
var light_twins := false
## Merged cells: the finer level ends, and all of them end.
var cell_mid := 64.0
var cell_reach := 150.0
var fence_shadow := 72.0
## Horizon tiles of 256 m lose their small parts, and end; then 1024 m tiles, the same.
var tile_fine := 300.0
var tile_split := 640.0
var wide_fine := 700.0
## The finest ground (2 m) ends here, each further level at twice the distance.
var ground := 56.0
var road := 92.0
var tree_near := 25.0
var tree_mid := 64.0
## Tree pictures: dense sets rebuilt often, everything beyond rarely.
var tree_ring := 330.0
var tree_far := 1280.0
## Where the last stretches of wood sink into the painted valley.
var wood_far := 3000.0
var tree_shadow := 60.0
var hedge_near := 16.0
var hedge_mid := 60.0
var hedge_far := 420.0
var grass := 28.0
var grass_share := 0.6
var plant_near := 14.0
var plant := 44.0
var plant_share := 0.75
var rock_near := 24.0
var rock := 160.0
## Maize: whole plants, simple plants, rows of pictures, outlines.
var crop_near := 9.0
var crop_mid := 26.0
var crop := 60.0
var crop_far := 260.0
var wire := 330.0
## Flocks of birds at the same time.
var flocks := 4


static func current() -> WorldLevels:
	var l := WorldLevels.new()
	var v := float(Settings.gfx(&"view_distance"))
	l.object_near = _at(v, 18.0, 30.0, 42.0, 60.0)
	l.light_twins = v <= VIEW[0]
	l.cell_mid = _at(v, 44.0, 64.0, 100.0, 190.0)
	l.cell_reach = _at(v, 110.0, 150.0, 230.0, 380.0)
	l.fence_shadow = _at(v, 0.0, 72.0, 110.0, 160.0)
	l.tile_fine = _at(v, 180.0, 300.0, 460.0, 900.0)
	l.tile_split = _at(v, 420.0, 640.0, 900.0, 1400.0)
	l.wide_fine = _at(v, 480.0, 700.0, 1300.0, 4000.0)
	l.ground = _at(v, 42.0, 56.0, 84.0, 144.0)
	l.road = _at(v, 70.0, 92.0, 130.0, 200.0)
	l.tree_near = _at(v, 13.0, 25.0, 38.0, 60.0)
	l.tree_mid = _at(v, 40.0, 64.0, 96.0, 150.0)
	l.tree_ring = _at(v, 240.0, 330.0, 420.0, 560.0)
	l.tree_far = _at(v, 900.0, 1280.0, 1500.0, 1900.0)
	l.wood_far = _at(v, 2300.0, 3000.0, 3600.0, 4600.0)
	l.tree_shadow = _at(v, 36.0, 70.0, 130.0, 240.0)
	l.hedge_near = _at(v, 9.0, 16.0, 26.0, 44.0)
	l.hedge_mid = _at(v, 36.0, 60.0, 90.0, 140.0)
	l.hedge_far = _at(v, 300.0, 420.0, 520.0, 700.0)
	l.rock_near = _at(v, 14.0, 24.0, 36.0, 60.0)
	l.rock = _at(v, 110.0, 160.0, 230.0, 340.0)
	l.crop_near = _at(v, 5.0, 9.0, 14.0, 22.0)
	l.crop_mid = _at(v, 16.0, 26.0, 38.0, 60.0)
	l.crop = _at(v, 36.0, 60.0, 90.0, 140.0)
	l.crop_far = _at(v, 180.0, 260.0, 340.0, 460.0)
	l.wire = _at(v, 260.0, 330.0, 420.0, 640.0)
	l.flocks = roundi(_at(v, 3.0, 4.0, 5.0, 7.0))
	var g := float(Settings.gfx(&"vegetation"))
	l.grass = _at(v, 16.0, 28.0, 38.0, 52.0)
	l.grass_share = clampf(0.25 + 0.6 * g, 0.2, 1.0)
	l.plant_near = _at(v, 8.0, 14.0, 20.0, 30.0)
	l.plant = _at(v, 26.0, 44.0, 62.0, 84.0)
	l.plant_share = clampf(0.35 + 0.65 * g, 0.0, 1.0)
	return l


static func _at(v: float, low: float, medium: float, high: float, ultra: float) -> float:
	var steps: Array[float] = [low, medium, high, ultra]
	if v <= VIEW[0]:
		return low
	for i in 3:
		if v <= VIEW[i + 1]:
			return lerpf(steps[i], steps[i + 1], (v - VIEW[i]) / (VIEW[i + 1] - VIEW[i]))
	return ultra
