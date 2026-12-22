extends SceneTree
## Builds resources/ui/theme.tres: the one place that holds the type, spacing,
## colour and motion of the interface. UiStyle reads it.
##   godot --headless --path . --script res://tools/atmosphere/build_theme.gd

const FONTS := "res://resources/ui/fonts/"
const PAPER := Color("ece6d9")

const PALETTE: Dictionary[StringName, Color] = {
	&"ink": Color("090c0e"),
	&"panel": Color("10161a"),
	&"paper": PAPER,
	&"dim": Color(PAPER, 0.68),
	&"faint": Color(PAPER, 0.38),
	&"line": Color(PAPER, 0.17),
	# Lamp ochre: focus, objectives, the way out.
	&"accent": Color("e6a93f"),
	&"on_accent": Color("1a1206"),
	# The machines' cold blue: danger and exposure.
	&"cold": Color("a9cdff"),
	&"alert": Color("ea7a55"),
}
const SPACE: Dictionary[StringName, int] = {
	&"xs": 4, &"s": 8, &"m": 16, &"l": 28, &"xl": 56, &"xxl": 84, &"edge": 64,
	# The least height of anything that is pressed: 9 mm on a phone.
	&"row": 150, &"entry": 150,
}
## Milliseconds.
const MOTION: Dictionary[StringName, int] = {
	&"fast": 120, &"normal": 210, &"slow": 460, &"page": 280, &"travel": 18,
}


func _init() -> void:
	var theme := Theme.new()
	for name: StringName in PALETTE:
		theme.set_color(name, &"Palette", PALETTE[name])
	for name: StringName in SPACE:
		theme.set_constant(name, &"Space", SPACE[name])
	for name: StringName in MOTION:
		theme.set_constant(name, &"Motion", MOTION[name])

	var title := _spaced("barlow-condensed-latin-600-normal.woff2", 9)
	var heading := _spaced("barlow-condensed-latin-600-normal.woff2", 1)
	var label := _spaced("barlow-condensed-latin-500-normal.woff2", 2)
	var body: Font = load(FONTS + "barlow-latin-400-normal.woff2")
	var strong: Font = load(FONTS + "barlow-latin-600-normal.woff2")
	var reading: Font = load(FONTS + "b612-mono-latin-400-normal.woff2")
	# In pixels of a picture 1080 high, made to be read on a phone at arm's length:
	# nothing smaller than 36.
	var type: Dictionary[StringName, Array] = {
		&"title": [title, 164], &"heading": [heading, 84], &"subheading": [heading, 48], &"entry": [heading, 56],
		&"label": [label, 36], &"body": [body, 40], &"strong": [strong, 40], &"small": [body, 36],
		&"reading": [reading, 36], &"reading_big": [reading, 60], &"touch": [strong, 40],
	}
	for name: StringName in type:
		theme.set_font(name, &"Type", type[name][0])
		theme.set_font_size(name, &"Type", type[name][1])

	theme.default_font = body
	theme.default_font_size = 40
	theme.set_color(&"font_color", &"Label", PAPER)
	theme.set_constant(&"line_spacing", &"Label", 4)
	# Every kind of label the screens use is a variation, never an override.
	for name: StringName in type:
		var variation := StringName("Ui" + String(name).to_pascal_case())
		theme.set_type_variation(variation, &"Label")
		theme.set_font(&"font", variation, type[name][0])
		theme.set_font_size(&"font_size", variation, type[name][1])
		theme.set_color(&"font_color", variation, PALETTE[&"dim"] if name in [&"label", &"small"] else PAPER)

	theme.set_stylebox(&"panel", &"PanelContainer", _panel(0.86))
	theme.set_stylebox(&"panel", &"Panel", _panel(0.86))
	theme.set_type_variation(&"UiPlate", &"PanelContainer")
	theme.set_stylebox(&"panel", &"UiPlate", _panel(0.62, 20, 10))

	theme.set_stylebox(&"panel", &"ScrollContainer", StyleBoxEmpty.new())
	theme.set_stylebox(&"focus", &"ScrollContainer", StyleBoxEmpty.new())
	theme.set_stylebox(&"scroll", &"VScrollBar", _bar(Color(PAPER, 0.08)))
	theme.set_stylebox(&"scroll_focus", &"VScrollBar", _bar(Color(PAPER, 0.08)))
	theme.set_stylebox(&"grabber", &"VScrollBar", _bar(Color(PAPER, 0.32)))
	theme.set_stylebox(&"grabber_highlight", &"VScrollBar", _bar(Color(PAPER, 0.55)))
	theme.set_stylebox(&"grabber_pressed", &"VScrollBar", _bar(PALETTE[&"accent"]))

	theme.set_font(&"normal_font", &"RichTextLabel", body)
	theme.set_font(&"bold_font", &"RichTextLabel", strong)
	theme.set_font(&"mono_font", &"RichTextLabel", reading)
	for key: StringName in [&"normal_font_size", &"bold_font_size"]:
		theme.set_font_size(key, &"RichTextLabel", 38)
	theme.set_font_size(&"mono_font_size", &"RichTextLabel", 36)
	theme.set_color(&"default_color", &"RichTextLabel", PAPER)

	# Plain buttons are drawn by UiEntry; the boxes are emptied so nothing of the
	# engine's own look can show through.
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus", &"hover_pressed"]:
		theme.set_stylebox(state, &"Button", StyleBoxEmpty.new())

	var error := ResourceSaver.save(theme, "res://resources/ui/theme.tres")
	if error != OK:
		push_error("Could not save the theme: %s" % error_string(error))
	quit(0 if error == OK else 1)


func _spaced(file: String, tracking: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = load(FONTS + file)
	font.spacing_glyph = tracking
	return font


func _panel(alpha: float, side := 28, end := 22) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(PALETTE[&"ink"], alpha)
	box.content_margin_left = side
	box.content_margin_right = side
	box.content_margin_top = end
	box.content_margin_bottom = end
	return box


func _bar(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.content_margin_left = 3
	box.content_margin_right = 3
	return box
