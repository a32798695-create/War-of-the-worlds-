class_name UiMessages
extends Control
## Places notices and captions. Ambient notes gather at the lower left, urgent
## ones stand under the compass, speech and sound captions run along the bottom.

const SIZES: Array[int] = [22, 27, 34]
## Longest caption line in pixels.
const WIDEST := 1000.0

var _notes := UiLines.new()
var _urgent := UiLines.new()
var _captions := UiLines.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_place(_notes, Vector2(0.0, 1.0), Rect2(0, -330, 620, 210), BoxContainer.ALIGNMENT_END)
	_place(_urgent, Vector2(0.5, 0.0), Rect2(-460, 118, 920, 160), BoxContainer.ALIGNMENT_BEGIN)
	_place(_captions, Vector2(0.5, 1.0), Rect2(-560, -330, 1120, 200), BoxContainer.ALIGNMENT_END)
	_urgent.most = 2
	_captions.most = 3
	Events.notice.connect(_on_notice)
	Events.caption.connect(_on_caption)


func _place(lines: UiLines, anchor: Vector2, area: Rect2, align: BoxContainer.AlignmentMode) -> void:
	lines.alignment = align
	add_child(lines)
	lines.anchor_left = anchor.x
	lines.anchor_right = anchor.x
	lines.anchor_top = anchor.y
	lines.anchor_bottom = anchor.y
	lines.offset_left = area.position.x
	lines.offset_top = area.position.y
	lines.offset_right = area.end.x
	lines.offset_bottom = area.end.y


func _on_notice(text: String, priority: int) -> void:
	if text.is_empty():
		return
	if priority >= 2:
		var label := UiStyle.text(text, &"UiSubheading", true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override(&"font_color", UiStyle.color(&"alert"))
		UiStyle.even(label, 900.0, Control.SIZE_SHRINK_CENTER)
		_urgent.push(text, UiStyle.halo(label, 0.6), 5.5)
		Sfx.play_ui(&"ui_urgent")
		return
	var row := UiStyle.row(&"s")
	var tick := ColorRect.new()
	tick.color = UiStyle.color(&"accent" if priority == 1 else &"faint")
	tick.custom_minimum_size = Vector2(3, 0)
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tick)
	var note := UiStyle.text(text, &"UiBody" if priority == 1 else &"UiSmall", true)
	UiStyle.even(note, 600.0)
	note.add_theme_color_override(&"font_color", UiStyle.color(&"paper", 0.92))
	row.add_child(UiStyle.halo(note))
	_notes.push(text, row, 5.0 if priority == 0 else 7.0)
	if priority == 1:
		Sfx.play_ui(&"ui_notice")


## "[...]" describes a sound; "Name: words" is speech.
func _on_caption(text: String, seconds: float) -> void:
	if text.is_empty():
		return
	var size_ := SIZES[clampi(int(Settings.get_value(&"gameplay", &"caption_size")), 0, 2)]
	var plate := PanelContainer.new()
	plate.theme_type_variation = &"UiPlate"
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := RichTextLabel.new()
	words.bbcode_enabled = true
	words.fit_content = true
	words.scroll_active = false
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_font_size_override(&"normal_font_size", size_)
	words.add_theme_font_size_override(&"bold_font_size", size_)
	var plain := text
	var cut := text.find(": ")
	if text.begins_with("["):
		words.text = "[color=#%s]%s[/color]" % [UiStyle.color(&"paper", 0.72).to_html(), text.replace("[", "[lb]")]
	elif cut > 0 and cut < 28:
		words.text = "[b][color=#%s]%s[/color][/b]  %s" % [UiStyle.color(&"accent").to_html(false), text.left(cut), text.substr(cut + 2)]
		plain = text.left(cut) + "  " + text.substr(cut + 2)
	else:
		words.text = text
	var wide := UiStyle.font(&"body").get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x * 1.04 + 12.0
	# Two or three even lines rather than one long and a leftover word.
	var rows := ceilf(wide / WIDEST)
	words.custom_minimum_size.x = wide if rows <= 1.0 else minf(wide / rows * 1.12, WIDEST)
	plate.add_child(words)
	_captions.push(text, plate, seconds)
