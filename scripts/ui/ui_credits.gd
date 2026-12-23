class_name UiCredits
extends UiScreen
## Who and what the game is made from.

const TEXT := """[b]Hollow Ground[/b]
An original game. The valley, the Harrow, the story and the music were made for it.

[b]Made with[/b]
Godot Engine 4.8, MIT licence. © 2014-present Godot Engine contributors, © 2007-2014 Juan Linietsky, Ariel Manzur.
Jolt Physics, MIT licence. © Jorrit Rouwe.
Blender, for modelling and baking.

[b]People[/b]
Faces, hands, hair, shoes and the cut of many garments start from MakeHuman, released by Data Collection AB, Joel Palmius and Jonas Hauquier, with suits, a skirt and a hairstyle by Margaret Toigo. All given to the public domain under CC0 1.0.
Motion capture: The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

[b]Type[/b]
Barlow and Barlow Condensed. © 2017 The Barlow Project Authors. SIL Open Font License 1.1.
B612 Mono. © 2012 The B612 Project Authors. SIL Open Font License 1.1.

[b]Sound[/b]
Wind, thunder, birds, water, voices, bells and machines are synthesised for this game. The score is an original composition.
Some small handling sounds are layered with recordings from the SFX Kit by Wyzowl, given to the public domain under CC0 1.0.

[b]Notes[/b]
Every place and person in the Corrow Valley is invented. The voices on the radio speak no language.
Full sources and licences are listed with the game's files."""

var _scroll := UiScroll.new()


func _ready() -> void:
	add_child(UiStyle.shade(0.80, 0.90))
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.custom_minimum_size.x = 1480.0
	frame.add_child(page)
	page.add_child(UiHeader.make("Credits", cancel))
	_scroll.focus_mode = Control.FOCUS_ALL
	page.add_child(_scroll)
	var words := RichTextLabel.new()
	words.bbcode_enabled = true
	words.text = TEXT
	words.fit_content = true
	words.scroll_active = false
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_PASS
	words.focus_mode = Control.FOCUS_NONE
	_scroll.add_child(words)
	page.add_child(UiHints.make([[&"ui_cancel", "Back"]]))


func _first_focus() -> Control:
	return _scroll


func _opened() -> void:
	_scroll.scroll_vertical = 0


## Keys and stick read on without a bar to grab.
func _process(delta: float) -> void:
	super(delta)
	if is_open and not is_covered:
		_scroll.scroll_vertical += roundi(Input.get_axis(&"ui_up", &"ui_down") * delta * 900.0)
