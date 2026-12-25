class_name UiMessages
extends Node
## Turns notices and captions into lines. The HUD places the three lists: quiet
## notes under the goal, urgent ones under the compass, speech and sound captions
## along the bottom.

const SIZES: Array[int] = [40, 46, 56]
## Captions at once. More would hide what they are about.
const CAPTIONS := 2

var notes := UiLines.new()
var urgent := UiLines.new()
var captions := UiLines.new()
## Longest lines in pixels; the HUD fits them to the shape of the screen.
var note_width := 600.0
var urgent_width := 900.0
var caption_width := 1000.0


func _init() -> void:
	notes.most = 3
	urgent.most = 2
	captions.most = CAPTIONS
	captions.alignment = BoxContainer.ALIGNMENT_END


func _ready() -> void:
	Events.notice.connect(_on_notice)
	Events.caption.connect(_on_caption)


func _on_notice(text: String, priority: int) -> void:
	if text.is_empty():
		return
	if priority >= 2:
		var label := UiStyle.text(text, &"UiSubheading", true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override(&"font_color", UiStyle.color(&"alert"))
		UiStyle.even(label, urgent_width, Control.SIZE_SHRINK_CENTER)
		urgent.push(text, UiStyle.halo(label, 0.6), 5.5)
		Sfx.play_ui(&"ui_urgent")
		return
	var row := UiStyle.row(&"m")
	var tick := ColorRect.new()
	tick.color = UiStyle.color(&"accent" if priority == 1 else &"faint")
	tick.custom_minimum_size = Vector2(5, 0)
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tick)
	var note := UiStyle.text(text, &"UiBody" if priority == 1 else &"UiSmall", true)
	UiStyle.even(note, note_width)
	note.add_theme_color_override(&"font_color", UiStyle.color(&"paper", 0.94))
	row.add_child(UiStyle.halo(note, 0.6))
	notes.push(text, row, 5.0 if priority == 0 else 7.0)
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
		words.text = "[color=#%s]%s[/color]" % [UiStyle.color(&"paper", 0.8).to_html(), text.replace("[", "[lb]")]
	elif cut > 0 and cut < 28:
		words.text = "[b][color=#%s]%s[/color][/b]  %s" % [UiStyle.color(&"accent").to_html(false), text.left(cut), text.substr(cut + 2)]
		plain = text.left(cut) + "  " + text.substr(cut + 2)
	else:
		words.text = text
	var wide := UiStyle.font(&"body").get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x * 1.04 + 12.0
	# Two or three even lines rather than one long and a leftover word.
	var rows := ceilf(wide / caption_width)
	words.custom_minimum_size.x = wide if rows <= 1.0 else minf(wide / rows * 1.12, caption_width)
	plate.add_child(words)
	captions.push(text, plate, seconds, weight_of(text))


## Words that are spoken matter most; a sound that is far away gives way to one that is near.
static func weight_of(text: String) -> int:
	if not text.begins_with("["):
		return 2
	return 0 if text.contains("far away") or text.contains("distan") else 1
