class_name UiCredits
extends UiScreen
## Who and what the game is made from.

const TEXT := """[b]Hollow Ground[/b]
An original game. The valley, its people, the Harrow, every line, sound and note were made for it.

[b]Made with[/b]
Godot Engine 4.8, MIT licence. © 2014-present Godot Engine contributors, © 2007-2014 Juan Linietsky, Ariel Manzur.
Jolt Physics, MIT licence. © Jorrit Rouwe.
Blender, for modelling and baking.

[b]Type[/b]
Barlow and Barlow Condensed. © 2017 The Barlow Project Authors. SIL Open Font License 1.1.
B612 Mono. © 2012 The B612 Project Authors. SIL Open Font License 1.1.

[b]Sound[/b]
Wind, thunder, birds, water, voices, bells and machines are synthesised for this game. The score is an original composition.
Some small handling sounds are layered with recordings from the SFX Kit by Wyzowl, given to the public domain under CC0 1.0.

[b]Notes[/b]
Every place and person in the Corrow Valley is invented. The voices on the radio speak no language.
Full sources and licences are listed with the game's files."""


func _ready() -> void:
	add_child(UiStyle.shade(0.80, 0.90))
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"m")
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.custom_minimum_size.x = 1040.0
	frame.add_child(page)
	page.add_child(UiStyle.text("Credits", &"UiHeading"))
	var words := RichTextLabel.new()
	words.bbcode_enabled = true
	words.text = TEXT
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_PASS
	words.focus_mode = Control.FOCUS_NONE
	page.add_child(words)
	var back := UiEntry.make("Back", cancel)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.add_child(back)
	page.add_child(UiHints.make([[&"ui_cancel", "Back"]]))
