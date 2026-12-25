class_name WorldMaterials
extends RefCounted
## Every shared world material in one place, so craters, impacts and settings reach all
## of them with a single call.

const TEX := "res://textures/world/"
const SHADERS := "res://shaders/world/"
## Widths in which one level of detail dissolves into the next. Metres.
const TREE_FADE := 5.0
const RING_FADE := 40.0
const HEDGE_FADE := 4.0
const CROP_FADE := 4.0
const PLANT_FADE := 3.0
const ROCK_FADE := 6.0

var terrain: ShaderMaterial
var terrain_holed: ShaderMaterial
var paving: ShaderMaterial
var paving_holed: ShaderMaterial
var decks: ShaderMaterial
var water: ShaderMaterial
var structure: ShaderMaterial
## The same for an object that is drawn on its own.
var structure_single: ShaderMaterial
## Everything built, from afar, and the plain shapes that throw its shadows.
var horizon: ShaderMaterial
var caster: ShaderMaterial
var fence: ShaderMaterial
var strip: ShaderMaterial
var wire: ShaderMaterial
## Trees: the fine and the coarse model, one that is falling, then pictures near, far, of
## whole stretches of wood, and turned to the sun for the shadows.
var tree: ShaderMaterial
var tree_mid: ShaderMaterial
var tree_alone: ShaderMaterial
var impostor: ShaderMaterial
var impostor_far: ShaderMaterial
var impostor_wood: ShaderMaterial
var impostor_shadow: ShaderMaterial
var plant: ShaderMaterial
var plant_mid: ShaderMaterial
var hedge: ShaderMaterial
var hedge_mid: ShaderMaterial
var hedge_far: ShaderMaterial
var maize: Array[ShaderMaterial] = []
var boulder: ShaderMaterial
var boulder_mid: ShaderMaterial
var bird: ShaderMaterial
var all: Array[ShaderMaterial] = []

var _textures: Dictionary[StringName, Texture] = {}


## Loads shaders and textures; safe to call from a worker thread.
func load_all(data: WorldData) -> void:
	load_heights(data)
	load_structure()
	_textures.merge({
		&"ground_albedo": load(TEX + "ground_albedo.webp"), &"ground_normal": load(TEX + "ground_normal.webp"),
		&"far_map": load(TEX + "valley_far.webp"), &"relief_map": load(TEX + "valley_relief.webp"), &"ripple_map": load(TEX + "ripples.png"),
		&"foliage_albedo": load(TEX + "foliage_albedo.webp"), &"foliage_normal": load(TEX + "foliage_normal.webp"),
		&"bark_albedo": load(TEX + "bark_albedo.webp"), &"bark_normal": load(TEX + "bark_normal.webp"),
		&"tree_far_albedo": load(TEX + "tree_far_albedo.webp"), &"tree_far_normal": load(TEX + "tree_far_normal.webp"),
		&"ground_ids": ImageTexture.create_from_image(data.ids_image), &"aux_map": ImageTexture.create_from_image(data.aux_image),
	})
	terrain = create("terrain")
	terrain_holed = create("terrain_holed")
	paving = create("paving")
	paving_holed = create("paving_holed")
	decks = create("paving")
	decks.set_shader_parameter(&"follow", 0.0)
	water = create("water")
	wire = create("wire")
	tree = create("tree")
	tree_mid = create("tree")
	tree_alone = create("tree")
	tree_alone.set_shader_parameter(&"band", Vector4(-2.0, -1.0, 900.0, 901.0))
	impostor = create("impostor")
	impostor_far = create("impostor")
	impostor_far.set_shader_parameter(&"ragged", 1.0)
	impostor_wood = create("impostor_wood")
	impostor_shadow = create("impostor_shadow")
	plant = create("plant")
	plant_mid = create("plant")
	hedge = create("hedge")
	hedge_mid = create("hedge")
	hedge_far = create("hedge_far")
	maize = [create("maize"), create("maize"), create("maize_far"), create("maize_far")]
	boulder = create("boulder")
	boulder_mid = create("boulder")
	bird = create("bird")


## Anything that touches the ground reads its coarse levels.
func load_heights(data: WorldData) -> void:
	_textures[&"far_height"] = ImageTexture.create_from_image(data.far_height_image)


## The part that buildings and props need; also used alone by the model gallery.
func load_structure() -> void:
	_textures.merge({
		&"structure_albedo": load(TEX + "structure_albedo.webp"), &"structure_normal": load(TEX + "structure_normal.webp"),
		&"macro_noise": load(TEX + "macro_noise.png"), &"sign_map": load(TEX + "signs.webp"),
	})
	structure = create("structure")
	structure_single = create("structure_single")
	horizon = create("horizon")
	caster = create("caster")
	fence = create("fence")
	strip = create("strip")


## A material on one of our shaders with the shared textures it asks for.
func create(shader_name: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + shader_name + ".gdshader")
	for uniform: Dictionary in material.shader.get_shader_uniform_list():
		var key := StringName(str(uniform["name"]))
		if _textures.has(key):
			material.set_shader_parameter(key, _textures[key])
	all.append(material)
	return material


func texture(key: StringName) -> Texture:
	return _textures.get(key)


## Sets a parameter on every material that knows it.
func broadcast(key: StringName, value: Variant) -> void:
	for material in all:
		material.set_shader_parameter(key, value)


## Tells every material where its level of detail begins and ends.
func apply_levels(l: WorldLevels) -> void:
	broadcast(&"ground_base", l.ground)
	broadcast(&"road_end", l.road)
	broadcast(&"wire_end", l.wire)
	_band(tree, 0.0, 0.0, l.tree_near, TREE_FADE)
	_band(tree_mid, l.tree_near, TREE_FADE, l.tree_mid, TREE_FADE)
	_band(impostor, l.tree_mid, TREE_FADE, l.tree_ring, RING_FADE)
	_band(impostor_far, l.tree_ring, RING_FADE, l.tree_far, l.tree_far * 0.18)
	_band(impostor_wood, l.tree_ring, RING_FADE, l.wood_far, l.wood_far * 0.30)
	_band(impostor_shadow, 0.0, 0.0, l.tree_shadow, 1.0)
	_band(hedge, 0.0, 0.0, l.hedge_near, HEDGE_FADE)
	_band(hedge_mid, l.hedge_near, HEDGE_FADE, l.hedge_mid, HEDGE_FADE)
	_band(hedge_far, l.hedge_mid, HEDGE_FADE, l.hedge_far, RING_FADE)
	_band(plant, 0.0, 0.0, l.plant_near, PLANT_FADE)
	_band(plant_mid, l.plant_near, PLANT_FADE, l.plant * 1.2, 1.0)
	plant.set_shader_parameter(&"plant_end", l.plant)
	plant_mid.set_shader_parameter(&"plant_end", l.plant)
	_band(maize[0], 0.0, 0.0, l.crop_near, CROP_FADE)
	_band(maize[1], l.crop_near, CROP_FADE, l.crop_mid, CROP_FADE)
	_band(maize[2], l.crop_mid, CROP_FADE, l.crop, CROP_FADE)
	# The wide patches of the outlines start early: a gap would show, an overlap does not.
	_band(maize[3], l.crop - CROP_FADE * 2.0, CROP_FADE, l.crop_far, RING_FADE)
	_band(boulder, 0.0, 0.0, l.rock_near, ROCK_FADE)
	_band(boulder_mid, l.rock_near, ROCK_FADE, l.rock, ROCK_FADE * 2.0)


## Fades in over the last `soft` metres before `from`, out over the last `ease` before `to`.
func _band(material: ShaderMaterial, from: float, soft: float, to: float, ease_: float) -> void:
	material.set_shader_parameter(&"band", Vector4(from - soft if from > 0.0 else -2.0, from if from > 0.0 else -1.0, to - ease_, to))
