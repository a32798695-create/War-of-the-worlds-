class_name UiModeCard
extends Button
## One side of the mode page: a living picture, its name, one line, and once it is chosen what one
## can do there. The page gives it its place and size; it arranges what stands on it.

## Somebody wants this side.
signal picked
## On with the interrupted day, or the first chapter if there is none.
signal went_on
signal chapters_asked

const PAD := 44.0
## Room for the line below the name. Its width never changes, or the words would jump between lines
## while the card grows.
const LINE := Vector2(470.0, 104.0)
## Height of the letters of the name, from the top of the line below.
const NAME := 142.0
const SMALLER := 0.80
const ACTIONS := 150.0
## Wide enough for the actions beside the words instead of below them.
const WIDE := 1130.0

## 0 at rest .. 1 chosen.
var share := 0.0:
	set(value):
		share = value
		_arrange()
## The whole picture is as large as this; a smaller card shows a part of it.
var full := Vector2(1200, 850):
	set(value):
		full = value
		_arrange()
## How far the picture has appeared, 0..1.
var shown := 0.0:
	set(value):
		shown = value
		(_picture.material as ShaderMaterial).set_shader_parameter(&"shown", shown)

var go: UiEntry
var chapters: UiEntry

var _picture := TextureRect.new()
var _name: Label
var _line: Label
var _trace := UiTrace.new()
var _actions := UiStyle.row(&"m")
var _hover := 0.0
var _next_jolt := 0.0
## Strength of the jolts of its pen line, and seconds between them.
var _beat := Vector2(0.2, 1.0)


static func make(title: String, words: String, beat: Vector2) -> UiModeCard:
	var card := UiModeCard.new()
	card._name.text = title
	card._line.text = words
	card._beat = beat
	card.accessibility_name = title
	return card


func _init() -> void:
	flat = true
	clip_contents = false
	focus_mode = Control.FOCUS_ALL
	_name = UiStyle.text("", &"UiTitle")
	_line = UiStyle.text("", &"UiBody", true)
	_line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_line.custom_minimum_size = LINE
	_line.size = LINE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.show_behind_parent = true
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material_ := ShaderMaterial.new()
	material_.shader = preload("res://scenes/ui/materials/card.gdshader")
	material_.set_shader_parameter(&"ink", UiStyle.color(&"ink"))
	material_.set_shader_parameter(&"shown", 0.0)
	_picture.material = material_
	_trace.unrest = 0.05
	_trace.span = 4.0
	go = UiEntry.make("Begin", went_on.emit)
	go.framed = true
	chapters = UiEntry.make("Chapters", chapters_asked.emit)
	chapters.framed = true
	chapters.quiet = true
	chapters.style = &"subheading"
	for entry: UiEntry in [go, chapters]:
		entry.custom_minimum_size.y = ACTIONS
		_actions.add_child(entry)
	go.size_flags_stretch_ratio = 1.55
	for part: Control in [_picture, _trace, _name, _line, _actions]:
		add_child(part)
	pressed.connect(_on_pressed)
	focus_entered.connect(func() -> void: picked.emit())


## The picture of this side, and what there is to go on with ("" for nothing).
func setup(picture: Texture2D, unfinished: String) -> void:
	_picture.texture = picture
	go.caption = "Begin" if unfinished.is_empty() else "Continue"
	go.note = unfinished


func is_wide() -> bool:
	return full.x >= WIDE


## Share of the height, from below, that lies under words when it is chosen.
func get_covered() -> float:
	return (PAD + LINE.y + NAME * 0.86 + (0.0 if is_wide() else ACTIONS + 14.0)) / maxf(full.y, 1.0)


func _on_pressed() -> void:
	if share > 0.5:
		went_on.emit()
	else:
		picked.emit()


## Whether it can be stepped onto, or its entries can.
func set_chosen(on: bool) -> void:
	focus_mode = Control.FOCUS_NONE if on else Control.FOCUS_ALL
	for entry: UiEntry in [go, chapters]:
		entry.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
		entry.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_arrange()


func _arrange() -> void:
	_picture.size = size
	var material_ := _picture.material as ShaderMaterial
	material_.set_shader_parameter(&"part", (size / full).clampf(0.05, 1.0))
	material_.set_shader_parameter(&"lit", share)
	material_.set_shader_parameter(&"ground", 1.0 - (get_covered() * full.y + 40.0) / maxf(size.y, 1.0))
	var foot := size.y - PAD
	var lift := 0.0 if is_wide() else (ACTIONS + 14.0) * share
	_line.position = Vector2(PAD, foot - LINE.y - lift)
	_line.modulate.a = lerpf(0.72, 1.0, share)
	_name.scale = Vector2.ONE * lerpf(SMALLER, 1.0, share)
	var letters := _name.get_combined_minimum_size()
	_name.position = Vector2(PAD - 4.0, _line.position.y - 4.0 - letters.y * 0.86 * _name.scale.y)
	_name.modulate.a = lerpf(0.78, 1.0, share)
	var beside := PAD + letters.x * _name.scale.x + 36.0
	_trace.position = Vector2(beside, _name.position.y + letters.y * _name.scale.y * 0.5 - 34.0)
	_trace.size = Vector2(maxf(size.x - beside - PAD, 10.0), 68.0)
	_trace.modulate.a = 0.85 * share
	_trace.visible = share > 0.02
	var wide := size.x - PAD * 3.0 - LINE.x if is_wide() else size.x - PAD * 2.0
	_actions.size = Vector2(wide, ACTIONS)
	_actions.position = Vector2(size.x - PAD - wide, foot - ACTIONS)
	_actions.modulate.a = smoothstep(0.45, 1.0, share)
	_actions.visible = share > 0.45
	queue_redraw()


func _process(delta: float) -> void:
	var on := is_pressed() or (share < 0.5 and not UiDevice.is_touch() and (is_hovered() or has_focus()))
	var hover := move_toward(_hover, 1.0 if on else 0.0, delta / UiStyle.seconds(&"fast"))
	if hover != _hover:
		_hover = hover
		queue_redraw()
	_next_jolt -= delta
	if _next_jolt <= 0.0:
		_next_jolt = _beat.y * randf_range(0.94, 1.06)
		_trace.jolt(_beat.x * randf_range(0.8, 1.15))


func _draw() -> void:
	var accent := UiStyle.color(&"accent")
	var box := Rect2(Vector2.ZERO, size)
	var edge := UiStyle.color(&"paper", 0.20 + 0.45 * _hover).lerp(accent, share)
	draw_rect(box.grow(-1.5), edge, false, 3.0)
