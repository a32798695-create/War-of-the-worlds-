class_name WorldMaterials
extends RefCounted
## Every shared world material in one place, so craters, impacts and settings reach all
## of them with a single call.

const TEX := "res://textures/world/"
const SHADERS := "res://shaders/world/"

var terrain: ShaderMaterial
var paving: ShaderMaterial
var decks: ShaderMaterial
var water: ShaderMaterial
var structure: ShaderMaterial
var prop: ShaderMaterial
var run: ShaderMaterial
var wire: ShaderMaterial
var all: Array[ShaderMaterial] = []

var _textures: Dictionary[StringName, Texture] = {}


## Loads shaders and textures; safe to call from a worker thread.
func load_all(data: WorldData) -> void:
	load_structure()
	_textures.merge({
		&"ground_albedo": load(TEX + "ground_albedo.webp"), &"ground_normal": load(TEX + "ground_normal.webp"),
		&"far_map": load(TEX + "valley_far.webp"), &"ripple_map": load(TEX + "ripples.png"),
		&"control_map": ImageTexture.create_from_image(data.control_image), &"aux_map": ImageTexture.create_from_image(data.aux_image),
	})
	terrain = create("terrain")
	paving = create("paving")
	decks = create("paving")
	decks.set_shader_parameter(&"follow", 0.0)
	water = create("water")
	run = create("run")
	wire = create("wire")


## The part that buildings and props need; also used alone by the model gallery.
func load_structure() -> void:
	_textures.merge({
		&"structure_albedo": load(TEX + "structure_albedo.webp"), &"structure_normal": load(TEX + "structure_normal.webp"),
		&"macro_noise": load(TEX + "macro_noise.png"), &"sign_map": load(TEX + "signs.webp"),
	})
	structure = create("structure")
	prop = create("prop")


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
