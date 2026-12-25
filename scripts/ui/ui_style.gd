class_name UiStyle
extends RefCounted
## Typed access to resources/ui/theme.tres, plus the few pieces every screen
## builds. Nothing in the interface picks its own font, colour or timing.

const THEME: Theme = preload("res://resources/ui/theme.tres")
## Width in pixels of the dark edge around text that stands on the picture.
const HALO := 7


static func color(name: StringName, alpha := -1.0) -> Color:
	var c := THEME.get_color(name, &"Palette")
	return Color(c, alpha) if alpha >= 0.0 else c


static func space(name: StringName) -> int:
	return THEME.get_constant(name, &"Space")


static func seconds(name: StringName) -> float:
	return THEME.get_constant(name, &"Motion") / 1000.0


## Distance in pixels that things travel while they fade in.
static func travel() -> float:
	return THEME.get_constant(&"travel", &"Motion")


static func font(name: StringName) -> Font:
	return THEME.get_font(name, &"Type")


static func font_size(name: StringName) -> int:
	return THEME.get_font_size(name, &"Type")


## A label in one of the styles: &"UiHeading", &"UiBody", &"UiSmall" and so on.
static func text(content: String, variation: StringName, wrap := false) -> Label:
	var label := Label.new()
	label.text = content
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Break a text into lines of about the same length instead of leaving a single
## word on the last one. Takes no more lines than `widest` pixels would need.
static func even(label: Label, widest: float, flags := Control.SIZE_SHRINK_BEGIN) -> void:
	var face := THEME.get_font(&"font", label.theme_type_variation)
	var height := THEME.get_font_size(&"font_size", label.theme_type_variation)
	var goal := face.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, widest, height).y
	var narrow := widest * 0.5
	var wide := widest
	for i in 7:
		var middle := (narrow + wide) * 0.5
		if face.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, middle, height).y > goal:
			narrow = middle
		else:
			wide = middle
	label.size_flags_horizontal = flags
	label.custom_minimum_size.x = minf(ceilf(wide) + 2.0, widest)


static func column(gap: StringName) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", space(gap))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


static func row(gap: StringName) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override(&"separation", space(gap))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


static func gap(height: float) -> Control:
	var empty := Control.new()
	empty.custom_minimum_size = Vector2(0, height)
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return empty


## Dark ground behind a page of text: dense at the left, down to `rest` at `width`
## of the screen, so the scene behind stays in view.
static func shade(width: float, strength: float, rest := 0.0) -> TextureRect:
	var ink := color(&"ink")
	var colors := Gradient.new()
	var steps := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.5, 0.06), Vector2(0.64, 0.24), Vector2(0.78, 0.64), Vector2(0.92, 0.95), Vector2(1.0, 1.0)])
	var places := PackedFloat32Array()
	var tints := PackedColorArray()
	for step in steps:
		places.append(step.x)
		tints.append(Color(ink, lerpf(strength, rest, step.y)))
	colors.offsets = places
	colors.colors = tints
	var picture := GradientTexture2D.new()
	picture.gradient = colors
	picture.width = 512
	picture.height = 4
	var rect := TextureRect.new()
	rect.texture = picture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	rect.anchor_right = width
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## The thinnest line that still covers a whole pixel. On a screen smaller than the
## design size a width of 1 would fall between pixels and vanish here and there.
static func hair(on: CanvasItem) -> float:
	return maxf(1.0, 1.0 / maxf(on.get_viewport().get_final_transform().get_scale().y, 0.1))


## Fill for a wash that runs out sideways: strongest at the left edge.
static func draw_wash(on: Control, area: Rect2, tint: Color) -> void:
	var clear := Color(tint, 0.0)
	on.draw_polygon(
			PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]),
			PackedColorArray([tint, clear, clear, tint]))


## Text with its middle on `y`.
static func draw_text(on: Control, style: StringName, at: Vector2, content: String, tint: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, halo_share := 0.0) -> void:
	var face := font(style)
	var height := font_size(style)
	var baseline := Vector2(at.x, at.y + (face.get_ascent(height) - face.get_descent(height)) * 0.5)
	if halo_share > 0.0:
		on.draw_string_outline(face, baseline, content, align, width, height, HALO, color(&"ink", tint.a * halo_share))
	on.draw_string(face, baseline, content, align, width, height, tint)


## Several words at once, each [style, at, content, tint, width]: first the dark edges of all, then all letters.
## Edges and letters are two pictures; changing between them for every word would cost a draw each time.
static func draw_words(on: Control, words: Array[Array], halo_share: float) -> void:
	for edge: bool in [true, false]:
		for word in words:
			var face := font(word[0] as StringName)
			var height := font_size(word[0] as StringName)
			var width: float = word[4]
			var baseline: Vector2 = word[1] + Vector2(-width * 0.5, (face.get_ascent(height) - face.get_descent(height)) * 0.5)
			var tint: Color = word[3]
			if edge:
				on.draw_string_outline(face, baseline, word[2] as String, HORIZONTAL_ALIGNMENT_CENTER, width, height, HALO, color(&"ink", tint.a * halo_share))
			else:
				on.draw_string(face, baseline, word[2] as String, HORIZONTAL_ALIGNMENT_CENTER, width, height, tint)


## Give a label a soft dark edge, so that it reads on a bright sky without a
## panel behind it.
static func halo(label: Label, share := 0.42) -> Label:
	label.add_theme_constant_override(&"outline_size", HALO)
	label.add_theme_color_override(&"font_outline_color", color(&"ink", share))
	return label


## Shade with soft edges for words that stand straight on the world.
static func ground(strength: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.shadow_color = color(&"ink", strength)
	box.shadow_size = 30
	box.set_corner_radius_all(14)
	return box


static func text_width(style: StringName, content: String) -> float:
	return font(style).get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size(style)).x
