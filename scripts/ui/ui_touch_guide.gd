class_name UiTouchGuide
extends VBoxContainer
## The controls page of a phone: a picture of where the thumbs go, and what every
## sign does. It follows the settings for size and hand.

const PHONE := Vector2(2200, 1080)
const WORDS: Array[Array] = [
	[&"run", "One thumb walks. Push past the ring and you keep running, even when you let go. A tap stops you."],
	[&"drag", "The other thumb looks around, anywhere on its half. It works while you walk and press buttons."],
	[&"jump", "Jump"],
	[&"crouch", "Crouch, or stand up again. Low and still is hard to find."],
	[&"glasses", "Field glasses. Tap to raise them, hold for a quick look, pull two fingers apart to come closer."],
	[&"lamp", "Lamp, when it gets dark. The rim shows its charge."],
	[&"flare", "Throw a flare. It draws the machines to where it lands."],
	[&"shout", "Shout, when there is danger and people can hear you."],
	[&"drink", "Drink, when you are out of breath."],
	[&"map", "Map. The world goes on while you read it."],
	[&"pause", "Pause"],
]

var _picture := Control.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 6)


func _ready() -> void:
	_picture.custom_minimum_size = Vector2(1100, 640)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.draw.connect(_draw_phone)
	add_child(_picture)
	for entry in WORDS:
		var row := UiStyle.row(&"l")
		var sign_ := Control.new()
		sign_.custom_minimum_size = Vector2(120, 116)
		sign_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sign_.draw.connect(func() -> void:
			for part: StringName in [&"ring", entry[0]]:
				UiSigns.draw(sign_, part, Vector2(60, 58), 50.0, UiStyle.color(&"paper")))
		row.add_child(sign_)
		var words := UiStyle.text(entry[1], &"UiSmall", true)
		words.add_theme_color_override(&"font_color", UiStyle.color(&"paper", 0.9))
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(words)
		add_child(row)
	Events.settings_changed.connect(func(section: StringName) -> void:
		if section == &"controls":
			_picture.queue_redraw())


func _draw_phone() -> void:
	var scale_ := minf(_picture.size.x / (PHONE.x + 90.0), _picture.size.y / (PHONE.y + 90.0))
	var body := PHONE * scale_
	var origin := Vector2((_picture.size.x - body.x) * 0.5, (_picture.size.y - body.y) * 0.5)
	var case_ := StyleBoxFlat.new()
	case_.bg_color = UiStyle.color(&"ink", 0.55)
	case_.border_color = UiStyle.color(&"faint")
	case_.set_border_width_all(3)
	case_.set_corner_radius_all(46)
	_picture.draw_style_box(case_, Rect2(origin, body).grow(18.0))
	var left := bool(Settings.get_value(&"controls", &"left_handed"))
	var spots := UiTouchLayouts.places(UiTouchLayouts.Kind.FOOT, PHONE, Vector4.ZERO, float(Settings.get_value(&"controls", &"touch_size")), left)
	# The border between the two thumbs.
	var border := origin.x + body.x * (1.0 - UiTouchPad.STICK_SIDE if left else UiTouchPad.STICK_SIDE)
	_picture.draw_dashed_line(Vector2(border, origin.y + 20.0), Vector2(border, origin.y + body.y - 20.0), UiStyle.color(&"line"), 3.0, 14.0)
	var paper := UiStyle.color(&"paper")
	for id: StringName in spots:
		var at := origin + Vector2(spots[id].x, spots[id].y) * scale_
		var half := spots[id].z * scale_
		match id:
			&"stick":
				UiSigns.draw(_picture, &"ring", at, half, UiStyle.color(&"accent"))
				UiSigns.draw(_picture, &"knob", at + Vector2(0, -half * 0.45), half * 0.4, UiStyle.color(&"accent"))
			&"use":
				var wide := 330.0 * scale_
				var plate := Rect2(at.x if left else at.x - wide, at.y - half * 0.85, wide, half * 1.7)
				var pill := case_.duplicate() as StyleBoxFlat
				pill.set_corner_radius_all(int(plate.size.y * 0.5))
				pill.border_color = UiStyle.color(&"accent")
				_picture.draw_style_box(pill, plate)
				UiStyle.draw_text(_picture, &"small", Vector2(plate.position.x, plate.get_center().y), "Use", UiStyle.color(&"accent"), HORIZONTAL_ALIGNMENT_CENTER, wide)
			_:
				UiSigns.draw(_picture, &"ring", at, half, paper)
				UiSigns.draw(_picture, id, at, half, paper)
	var free := origin + Vector2(body.x * (0.36 if left else 0.60), body.y * 0.42)
	UiSigns.draw(_picture, &"drag", free, 62.0, paper)
