class_name PictureDiet
extends RefCounted
## On the lowest preset, the one for small phones and for those with 3 GB of memory, the largest
## pictures go without their finest level. With 540 lines that level only shows within two steps of
## a wall, and it takes three quarters of a picture's memory.
##
## The renderer swaps what is behind a picture, so no material and no scene notices.

## Not here: leaves, hair and grass, whose shape is cut from the picture itself.
const LARGE: Array[String] = [
	"res://textures/world/structure_albedo.webp", "res://textures/world/structure_normal.webp",
	"res://textures/world/ground_albedo.webp", "res://textures/world/ground_normal.webp",
	"res://textures/world/valley_far.webp", "res://textures/world/valley_relief.webp",
	"res://textures/tripod/harrow_bake.png", "res://textures/tripod/harrow_layers_color.webp",
	"res://textures/humans/outfits_albedo.webp", "res://textures/humans/heads_albedo.webp",
]


static var _low := false
static var _busy := false


## Bring every large picture that is in use to the size this preset wants, one per frame.
static func apply(low: bool, tree: SceneTree) -> void:
	_low = low
	if _busy:
		return
	_busy = true
	var i := 0
	while i < LARGE.size():
		var wanted := _low
		if _change(LARGE[i], wanted):
			await tree.process_frame
		# Somebody may have chosen another preset in between.
		i = i + 1 if wanted == _low else 0
	_busy = false


static func _change(path: String, low: bool) -> bool:
	if not ResourceLoader.has_cached(path):
		return false
	var picture := load(path) as Texture
	if picture == null or bool(picture.get_meta(&"small", false)) == low:
		return false
	if not low:
		# Both kinds of compressed picture can read their file again.
		picture.call(&"load", picture.get(&"load_path"))
	elif not _shrink(picture):
		return false
	picture.set_meta(&"small", low)
	return true


static func _shrink(picture: Texture) -> bool:
	var inside := picture.get_rid()
	if picture is TextureLayered:
		var layers: Array[Image] = []
		for i in (picture as TextureLayered).get_layers():
			var layer := without_finest(RenderingServer.texture_2d_layer_get(inside, i))
			if layer == null:
				return false
			layers.append(layer)
		RenderingServer.texture_replace(inside, RenderingServer.texture_2d_layered_create(layers, RenderingServer.TEXTURE_LAYERED_2D_ARRAY))
	else:
		var image := without_finest(RenderingServer.texture_2d_get(inside))
		if image == null:
			return false
		RenderingServer.texture_replace(inside, RenderingServer.texture_2d_create(image))
	return true


## The same picture from its second level on. Works for compressed pictures as they are.
static func without_finest(image: Image) -> Image:
	if image == null or not image.has_mipmaps() or mini(image.get_width(), image.get_height()) < 64:
		return null
	return Image.create_from_data(image.get_width() / 2, image.get_height() / 2, true, image.get_format(),
		image.get_data().slice(image.get_mipmap_offset(1)))
