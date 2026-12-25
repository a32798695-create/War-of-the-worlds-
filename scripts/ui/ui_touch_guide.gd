class_name UiTouchGuide
extends VBoxContainer
## The controls page of a phone: a picture of where the thumbs go, and what every
## sign does. It follows the settings for size and hand.

const PHONE := Vector2(2200, 1080)
## A sign and what it does, for each UiTouchLayouts.Kind.
const WORDS: Array[Array] = [
	[
		[&"run", "One thumb walks. Push past the ring and you keep running, even when you let go. A tap stops you."],
		[&"drag", "The other thumb looks around, anywhere on its half. It works while you walk and press buttons."],
		[&"jump", "Jump"],
		[&"crouch", "Crouch, or stand up again. Low and still is hard to find."],
		[&"run", "Run while you hold it. A tap keeps you running."],
		[&"car", "Get in, beside a car that still drives."],
		[&"glasses", "Field glasses. Tap to raise them, hold for a quick look, pull two fingers apart to come closer."],
		[&"lamp", "Lamp, when it gets dark. The rim shows its charge."],
		[&"flare", "Throw a flare. It draws the machines to where it lands."],
		[&"shout", "Shout, when there is danger and people can hear you."],
		[&"drink", "Drink, when you are out of breath."],
	],
	[
		[&"steer_right", "Hold an arrow to steer. The longer you hold it, the further the wheels turn."],
		[&"go", "Accelerate. Slide the thumb to the brake without letting go."],
		[&"brake", "Brake"],
		[&"reverse", "Drive back. A car that still rolls brakes first."],
		[&"handbrake", "Handbrake. Holds the back wheels."],
		[&"headlights", "Headlights"],
		[&"klaxon", "Horn"],
		[&"leave", "Get out. A car that still rolls brakes first."],
	],
	[
		[&"stride", "One thumb walks: up goes forward, sideways turns. Push past the ring and it keeps walking. A tap stops it."],
		[&"drag", "The other thumb looks, and the light goes where you look."],
		[&"ray", "Energy weapon. Hold it: the light gathers, falls, and ends when you let go. Then it has to rest."],
		[&"crown", "Horn. The valley and the other machines understand what it says."],
		[&"signal", "Choose what the horn says next: call, gather, warning or one long note."],
		[&"scan", "Scan. Shows for a while where people are."],
		[&"searchlight", "Searchlights"],
		[&"stomp", "Stamp with one foot."],
		[&"stride", "Long strides, as long as its breath lasts."],
		[&"halt", "Stand still."],
	],
]
## The same in every layout.
const EVERYWHERE: Array[Array] = [
	[&"view", "Change the camera: from behind or from inside. Pull two fingers apart to come closer."],
	[&"map", "Map. The world goes on while you read it."],
	[&"pause", "Pause"],
]
## Instead of the first line about driving, for the wheel and for tilting.
const STEERING: Dictionary[int, Array] = {
	UiTouchWheel.Way.WHEEL: [&"wheel", "Turn the wheel with your thumb. It springs back when you let go."],
	UiTouchWheel.Way.TILT: [&"wheel", "Tilt the phone like a wheel. Choose Tilting again under Touch to set what is straight on."],
}

## The layout that is shown.
var kind := UiTouchLayouts.Kind.FOOT:
	set(value):
		if kind != value:
			kind = value
			_refresh()

var _picture := Control.new()
var _rows := VBoxContainer.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 6)


func _ready() -> void:
	_picture.custom_minimum_size = Vector2(1100, 640)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.draw.connect(_draw_phone)
	add_child(_picture)
	_rows.add_theme_constant_override(&"separation", 6)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows)
	_refresh()
	Events.settings_changed.connect(func(section: StringName) -> void:
		if section == &"controls":
			_picture.queue_redraw())


func _refresh() -> void:
	_picture.queue_redraw()
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	var lines: Array = WORDS[kind] + EVERYWHERE
	if kind == UiTouchLayouts.Kind.DRIVE:
		lines[0] = STEERING.get(int(Settings.get_value(&"controls", &"drive_controls")), lines[0])
	for entry: Array in lines:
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
		_rows.add_child(row)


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
	var way := int(Settings.get_value(&"controls", &"drive_controls"))
	var spots := UiTouchLayouts.places(kind, PHONE, Vector4.ZERO, float(Settings.get_value(&"controls", &"touch_size")), left, way == UiTouchWheel.Way.TILT)
	# The border between the two thumbs.
	var border := origin.x + body.x * (1.0 - UiTouchPad.STICK_SIDE if left else UiTouchPad.STICK_SIDE)
	_picture.draw_dashed_line(Vector2(border, origin.y + 20.0), Vector2(border, origin.y + body.y - 20.0), UiStyle.color(&"line"), 3.0, 14.0)
	var paper := UiStyle.color(&"paper")
	for id: StringName in spots:
		var part: UiTouchLayouts.Part = (UiTouchLayouts.PARTS[kind] as Dictionary).get(id, UiTouchLayouts.EDGE.get(id))
		var at := origin + Vector2(spots[id].x, spots[id].y) * scale_
		var half := spots[id].z * scale_
		if part == null:
			_draw_walking_hand(at, half, way)
		elif part.words.is_empty():
			UiSigns.draw(_picture, &"ring", at, half, paper)
			UiSigns.draw(_picture, part.sign_, at, half, paper)
		else:
			var wide := 330.0 * scale_
			var plate := Rect2(at.x if left else at.x - wide, at.y - half * 0.85, wide, half * 1.7)
			var pill := case_.duplicate() as StyleBoxFlat
			pill.set_corner_radius_all(int(plate.size.y * 0.5))
			pill.border_color = UiStyle.color(&"accent")
			_picture.draw_style_box(pill, plate)
			UiStyle.draw_text(_picture, &"small", Vector2(plate.position.x, plate.get_center().y), part.words, UiStyle.color(&"accent"), HORIZONTAL_ALIGNMENT_CENTER, wide)
	var free := origin + Vector2(body.x * (0.36 if left else 0.60), body.y * 0.42)
	UiSigns.draw(_picture, &"drag", free, 62.0, paper)


## The stick, or what steers a car.
func _draw_walking_hand(at: Vector2, half: float, way: int) -> void:
	var accent := UiStyle.color(&"accent")
	if kind != UiTouchLayouts.Kind.DRIVE:
		UiSigns.draw(_picture, &"ring", at, half, accent)
		UiSigns.draw(_picture, &"knob", at + Vector2(0, -half * 0.45), half * 0.4, accent)
	elif way == UiTouchWheel.Way.ARROWS:
		for side: int in [-1, 1]:
			var spot := at + Vector2(side * half * (1.0 - UiTouchWheel.ARROW / UiTouchWheel.RADIUS), 0.0)
			UiSigns.draw(_picture, &"ring", spot, half * UiTouchWheel.ARROW / UiTouchWheel.RADIUS, accent)
			UiSigns.draw(_picture, &"steer_left" if side < 0 else &"steer_right", spot, half * UiTouchWheel.ARROW / UiTouchWheel.RADIUS, accent)
	elif way == UiTouchWheel.Way.WHEEL:
		UiSigns.draw(_picture, &"wheel", at, half * 1.5, accent)
