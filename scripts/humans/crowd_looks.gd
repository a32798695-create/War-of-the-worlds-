class_name CrowdLooks
extends RefCounted
## Who everybody is: outfit, head, height, and a row of colours each. The same seed gives the same people.

const ZONES := 9
const TOP := 1
const UNDER := 2
const LEGS := 3
const SHOES := 4
const SKIN := 5
const HAIR := 6
const HAT := 7
const ACCENT := 8
## Half of full light once the shader has made it linear: leaves a painted picture as it is.
const NEUTRAL := Color("#bcbcbc")

const TOPS := ["#3f4a35", "#5a4630", "#2f3b4d", "#6b2f28", "#4a4a48", "#7a5a34", "#2d4a44", "#8a7a5a", "#54383f", "#a06a2c", "#33363c", "#5d6b73"]
const UNDERS := ["#b9b2a2", "#7d2f2c", "#40546b", "#c9c6bd", "#5b6b4a", "#a4814a", "#2c2f36", "#8c8f94"]
const TROUSERS := ["#33455e", "#26303f", "#4a4238", "#2b2b2d", "#5c5648", "#3c4a5f", "#6a604c", "#39362f"]
const BOOTS := ["#2a211b", "#1e1c1b", "#46311f", "#5a4630", "#2f2a28"]
const HATS := ["#4b4a3e", "#2c3440", "#6a2f2a", "#5a4a32", "#8a6a34", "#3c3c3c"]
const HAIRS := ["#2a1d15", "#3d2a1c", "#1a1512", "#5a3f26", "#6e5030", "#7d3f22", "#a07d4c"]
const GREY := "#8f8b86"
## Skin tones per group of heads, light to dark.
const SKINS := {
	"caucasian": ["#d09b7b", "#c58d6c", "#d7a486", "#b87f5e"],
	"asian": ["#cfa07a", "#c39270", "#d8ae88"],
	"african": ["#5c3a28", "#6e4731", "#4a2e20", "#7d543a"],
	"mixed": ["#9a6a4a", "#8a5a3e", "#a87a58", "#b58562"],
}

var body := PackedInt32Array()
var head := PackedInt32Array()
var height := PackedFloat32Array()
var width := PackedFloat32Array()
var age := PackedFloat32Array()
var man := PackedByteArray()
var palette: ImageTexture
var traits: ImageTexture

var _colors: Image
var _numbers: Image


## Room for so many people. Dress them, then commit().
func prepare(count: int) -> void:
	body.resize(count)
	head.resize(count)
	height.resize(count)
	width.resize(count)
	age.resize(count)
	man.resize(count)
	_colors = Image.create_empty(ZONES, count, false, Image.FORMAT_RGBA8)
	_numbers = Image.create_empty(1, count, false, Image.FORMAT_RGBAH)
	palette = null
	traits = null


func setup(cast: CivCast, places: Array[CrowdPlace], home: PackedInt32Array, rng: RandomNumberGenerator) -> void:
	var count := home.size()
	prepare(count)
	var bodies := [PackedInt32Array(), cast.fits(1, cast.body_fits), cast.fits(2, cast.body_fits)]
	var heads := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	var hard_hats := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for sex: int in [1, 2]:
		for h in cast.fits(sex, cast.head_fits):
			(hard_hats if cast.head_work[h] == "works" else heads)[sex].append(h)
	for i in count:
		var sex := 1 + (rng.randi() & 1)
		var industrial := places[home[i]].info.kind == SettlementInfo.Kind.INDUSTRIAL
		man[i] = 1 if sex == 2 else 0
		var outfit := _pick_body(cast, bodies[sex], "works" if industrial else "", rng)
		# Hard hats go with work clothes; neighbours in the list never share a face.
		var list: PackedInt32Array = heads[sex]
		if cast.body_work[outfit] == "works" and rng.randf() < 0.75:
			list = hard_hats[sex]
		var face := list[rng.randi() % list.size()]
		if i > 0 and face == head[i - 1] and list.size() > 1:
			face = list[(list.find(face) + 1) % list.size()]
		dress(cast, i, outfit, face, rng)
	commit()


## Give a person an outfit and a head; size, age and colours are drawn anew.
func dress(cast: CivCast, i: int, outfit: int, face: int, rng: RandomNumberGenerator) -> void:
	body[i] = outfit
	head[i] = face
	age[i] = clampf(cast.head_ages[face] + rng.randf_range(-6.0, 6.0), 20.0, 75.0)
	height[i] = clampf((1.035 if cast.head_fits[face] == 2 else 0.965) * rng.randfn(1.0, 0.032), 0.88, 1.13)
	width[i] = clampf(height[i] * rng.randfn(1.0, 0.045), 0.88, 1.16)
	_paint(cast, i, _colors, rng)
	_numbers.set_pixel(0, i, Color(outfit, cast.body_names.size() + face, height[i], width[i]))


## Colours by choice instead of by chance: zone -> colour.
func paint(i: int, zones: Dictionary) -> void:
	for zone: int in zones:
		_colors.set_pixel(zone, i, zones[zone] as Color)


## Show what dress() and paint() changed.
func commit() -> void:
	if palette == null:
		palette = ImageTexture.create_from_image(_colors)
		traits = ImageTexture.create_from_image(_numbers)
		return
	palette.update(_colors)
	traits.update(_numbers)


func _pick_body(cast: CivCast, list: PackedInt32Array, work: String, rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for b in list:
		total += _wish(cast, b, work)
	var dice := rng.randf() * total
	for b in list:
		dice -= _wish(cast, b, work)
		if dice <= 0.0:
			return b
	return list[0]


func _wish(cast: CivCast, b: int, work: String) -> float:
	var own := cast.body_work[b]
	if own == "":
		return cast.body_share[b] * (0.35 if work != "" else 1.0)
	return cast.body_share[b] * (6.0 if own == work else 0.25)


func _paint(cast: CivCast, i: int, colors: Image, rng: RandomNumberGenerator) -> void:
	var own: Dictionary = cast.body_colors[body[i]]
	var face: Dictionary = cast.head_colors[head[i]]
	var skin := _from(face.get("skin", SKINS[cast.head_races[head[i]]]), rng, 0.05)
	colors.set_pixel(0, i, NEUTRAL)
	colors.set_pixel(SKIN, i, skin)
	colors.set_pixel(ACCENT, i, _cloth(own.get("accent", HATS), skin, rng, 0.08))
	colors.set_pixel(TOP, i, _cloth(own.get("top", TOPS), skin, rng, 0.12))
	colors.set_pixel(UNDER, i, _cloth(own.get("under", UNDERS), skin, rng, 0.12))
	colors.set_pixel(LEGS, i, _cloth(own.get("legs", TROUSERS), skin, rng, 0.12))
	colors.set_pixel(SHOES, i, _cloth(own.get("shoes", BOOTS), skin, rng, 0.1))
	var hair := _from(face.get("hair", HAIRS if cast.head_races[head[i]] == "caucasian" else HAIRS.slice(0, 3)), rng, 0.12)
	hair = hair.lerp(Color(GREY), clampf((age[i] - 44.0 + rng.randf_range(-8.0, 8.0)) / 24.0, 0.0, 0.95))
	colors.set_pixel(HAIR, i, hair)
	colors.set_pixel(HAT, i, _from(face.get("hat", HATS), rng, 0.12))


## Nobody wears the colour of their own skin: from a few metres away that would look like nothing at all. Of a list
## that has no other colour the least alike is worn, darkened.
static func _cloth(list: Variant, skin: Color, rng: RandomNumberGenerator, spread: float) -> Color:
	var first := _from(list, rng, spread)
	if not is_like_skin(first, skin):
		return first
	var best := first
	for pick: Variant in list:
		var color: Color = pick if pick is Color else Color(pick as String)
		if not is_like_skin(color, skin):
			return color
		if absf(color.v - skin.v) > absf(best.v - skin.v):
			best = color
	return best.darkened(0.55)


static func is_like_skin(cloth: Color, skin: Color, strict := 1.0) -> bool:
	var hue := absf(cloth.h - skin.h)
	return minf(hue, 1.0 - hue) < 0.065 * strict and absf(cloth.s - skin.s) < 0.24 * strict and absf(cloth.v - skin.v) < 0.3 * strict


static func _from(list: Variant, rng: RandomNumberGenerator, spread: float) -> Color:
	var pick: Variant = list[rng.randi() % list.size()]
	var color: Color = pick if pick is Color else Color(pick as String)
	return Color.from_hsv(fposmod(color.h + rng.randf_range(-0.015, 0.015), 1.0), clampf(color.s * rng.randf_range(1.0 - spread, 1.0 + spread), 0.0, 1.0),
		clampf(color.v * rng.randf_range(1.0 - spread, 1.0 + spread * 1.3), 0.0, 1.0))
