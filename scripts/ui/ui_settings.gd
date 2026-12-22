class_name UiSettings
extends UiScreen
## Graphics, sound, controls and gameplay settings. Every change takes effect at
## once, so the scene behind the page is its own preview. Saved on leaving.

const PAGES: Array[StringName] = [&"graphics", &"audio", &"controls", &"gameplay"]
const PAGE_NAMES: Array[String] = ["Graphics", "Sound", "Controls", "Gameplay"]
const LEVELS := [[0, "Low"], [1, "Medium"], [2, "High"], [3, "Ultra"]]

## The page to show when the screen opens.
var start_page: StringName = &"graphics"

var _page: StringName = &""
var _tabs: Array[UiTab] = []
var _list: VBoxContainer
var _scroll: ScrollContainer
var _hint: Label
var _hints: UiHints
## Rows by setting key, to follow presets and resets.
var _rows: Dictionary[StringName, UiRow] = {}
var _listening: UiBinding


## A page name in the bar at the top.
class UiTab:
	extends Button
	var caption := ""
	var chosen := false:
		set(value):
			chosen = value
			queue_redraw()

	func _init(text_: String) -> void:
		caption = text_
		accessibility_name = text_
		flat = true
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(UiStyle.text_width(&"subheading", text_) + 36.0, 58.0)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var lit := chosen or is_hovered()
		UiStyle.draw_text(self, &"subheading", Vector2(0, 27), caption, UiStyle.color(&"paper") if lit else UiStyle.color(&"faint"))
		if chosen:
			draw_rect(Rect2(0, size.y - 5.0, size.x - 36.0, 4.0), UiStyle.color(&"accent"))
		if has_focus():
			draw_rect(Rect2(-12, 0, size.x - 12.0, size.y - 1.0), UiStyle.color(&"accent", 0.7), false, 1.5)


func _ready() -> void:
	add_child(UiStyle.shade(0.80, 0.90))
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"m")
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.custom_minimum_size.x = 1080.0
	frame.add_child(page)
	page.add_child(UiStyle.text("Settings", &"UiHeading"))
	var bar := UiStyle.row(&"l")
	for i in PAGES.size():
		var tab := UiTab.new(PAGE_NAMES[i])
		tab.pressed.connect(show_page.bind(PAGES[i]))
		tab.gui_input.connect(_on_tab_input)
		_tabs.append(tab)
		bar.add_child(tab)
	page.add_child(bar)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	page.add_child(_scroll)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_right", 26)
	_scroll.add_child(inset)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_child(_list)
	_hint = UiStyle.text("", &"UiSmall", true)
	_hint.custom_minimum_size.y = 64.0
	page.add_child(_hint)
	_hints = UiHints.make([[&"adjust", "Change"], [&"page", "Page"], [&"ui_cancel", "Back"]])
	page.add_child(_hints)
	Events.settings_changed.connect(_on_settings_changed)


func _opened() -> void:
	_page = &""
	show_page(start_page)


func _closed() -> void:
	Settings.save_settings()


func _first_focus() -> Control:
	for row in _list.get_children():
		if row is UiRow:
			return row
	return _tabs[0]


func cancel() -> void:
	if _listening == null:
		super()


func show_page(id: StringName) -> void:
	if id == _page:
		return
	_page = id
	_rows.clear()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for i in PAGES.size():
		_tabs[i].chosen = PAGES[i] == id
	match id:
		&"graphics":
			_fill_graphics()
		&"audio":
			_fill_audio()
		&"controls":
			_fill_controls()
		&"gameplay":
			_fill_gameplay()
	_list.add_child(UiStyle.gap(18))
	_list.add_child(UiEntry.make("Restore this page", _restore))
	_scroll.scroll_vertical = 0
	Sfx.play_ui(&"ui_slide")
	if is_open:
		_first_focus().grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or is_covered or _listening:
		return
	var turn := 0
	if event is InputEventJoypadButton and event.is_pressed():
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				turn = -1
			JOY_BUTTON_RIGHT_SHOULDER:
				turn = 1
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		match (event as InputEventKey).physical_keycode:
			KEY_Q, KEY_PAGEUP:
				turn = -1
			KEY_E, KEY_PAGEDOWN:
				turn = 1
	if turn != 0:
		get_viewport().set_input_as_handled()
		show_page(PAGES[posmod(PAGES.find(_page) + turn, PAGES.size())])


func _process(delta: float) -> void:
	super(delta)
	var row := get_viewport().gui_get_focus_owner() as UiRow
	var words := row.hint if row and is_ancestor_of(row) else ""
	if _hint.text != words:
		_hint.text = words


func _on_tab_input(event: InputEvent) -> void:
	for direction: int in [-1, 1]:
		if event.is_action_pressed(&"ui_left" if direction < 0 else &"ui_right"):
			get_viewport().set_input_as_handled()
			var next := posmod(PAGES.find(_page) + direction, PAGES.size())
			show_page(PAGES[next])
			_tabs[next].grab_focus.call_deferred()


func _restore() -> void:
	Settings.reset_section(_page)
	if _page == &"controls":
		Settings.reset_section(&"bindings")
	Sfx.play_ui(&"ui_open")


## Presets and resets change values behind the rows' backs.
func _on_settings_changed(section: StringName) -> void:
	if not is_open:
		return
	if section == &"bindings":
		UiDevice.refresh()
		for row in _list.get_children():
			if row is UiBinding:
				(row as UiBinding).queue_redraw()
	if section != _page:
		return
	for key: StringName in _rows:
		var row := _rows[key]
		if row is UiSlider:
			(row as UiSlider).set_value_quietly(float(Settings.get_value(section, key)))
		elif row is UiChoice:
			(row as UiChoice).set_value_quietly(Settings.get_value(section, key))


# --- Building rows ------------------------------------------------------------

func _group(title: String) -> void:
	_list.add_child(UiStyle.gap(18))
	var label := UiStyle.text(title.to_upper(), &"UiLabel")
	label.custom_minimum_size.y = 40.0
	_list.add_child(label)


func _add(key: StringName, row: UiRow) -> void:
	_rows[key] = row
	_list.add_child(row)


func _choice(key: StringName, caption: String, hint: String, pairs: Array) -> void:
	_add(key, UiChoice.make(caption, hint, pairs, Settings.get_value(_page, key), _change.bind(key)))


func _toggle(key: StringName, caption: String, hint: String) -> void:
	_choice(key, caption, hint, [[false, "Off"], [true, "On"]])


func _slide(key: StringName, caption: String, hint: String, step: float, words := Callable()) -> void:
	var limit: Vector2 = Vector2(0, 1) if _page == &"audio" else Settings.LIMITS[key]
	_add(key, UiSlider.make(caption, hint, limit.x, limit.y, step, float(Settings.get_value(_page, key)), _change.bind(key), words))


func _change(value: Variant, key: StringName) -> void:
	Settings.set_value(_page, key, value)


func _fill_graphics() -> void:
	var quality := UiChoice.make("Quality", "Sets everything under Detail in one step.",
			[[0, "Low"], [1, "Medium"], [2, "High"], [3, "Ultra"], [4, "Custom"]], Settings.gfx(&"quality"),
			func(value: int) -> void:
				Settings.set_quality((posmod(value, 4) if value == Settings.Quality.CUSTOM else value) as Settings.Quality))
	_add(&"quality", quality)
	_group("Display")
	_choice(&"window_mode", "Window", "Borderless switches to other programs fastest. Fullscreen can give smoother frames.", [[0, "Window"], [1, "Borderless"], [2, "Fullscreen"]])
	_slide(&"render_scale", "Resolution scale", "Size at which the world is drawn before it is fitted to the screen. Text always stays sharp.", 0.05)
	_choice(&"upscaler", "Upscaling", "How a smaller picture is enlarged. FSR 2 also smooths edges over time.", [[0, "Plain"], [1, "FSR 1"], [2, "FSR 2"]])
	_choice(&"aa", "Edge smoothing", "TAA is the calmest in grass and wires. FXAA is the cheapest.", [[0, "Off"], [1, "FXAA"], [2, "SMAA"], [3, "TAA"]])
	_toggle(&"vsync", "Vertical sync", "Stops the picture from tearing, at the cost of a little delay.")
	_choice(&"fps_limit", "Frame limit", "Keeps a laptop cool and quiet.", [[0, "Off"], [30, "30"], [60, "60"], [90, "90"], [120, "120"], [144, "144"], [165, "165"], [240, "240"]])
	_slide(&"fov", "Field of view", "How wide you see. Wider can feel calmer when running.", 1.0, func(v: float) -> String: return "%d°" % roundi(v))
	_slide(&"brightness", "Brightness", "Set it so that you can just make out the ground under the storm.", 0.05)
	_group("Detail")
	_choice(&"shadows", "Shadows", "Sharpness and reach of shadows.", LEVELS)
	_choice(&"clouds", "Clouds", "Fineness of the sky. The storm is drawn with the same clouds.", LEVELS)
	_choice(&"volumetrics", "Light in the air", "Beams and glow in fog and dust.", [[0, "Off"], [1, "Medium"], [2, "High"], [3, "Ultra"]])
	_toggle(&"ssao", "Contact shadows", "Darkens corners and the ground under things.")
	_toggle(&"ssil", "Bounced light, near", "Light passed on between surfaces close to each other.")
	_toggle(&"gi", "Bounced light, wide", "Light passed on across whole streets. Heavy.")
	_toggle(&"ssr", "Reflections", "Mirror images in water and on wet roads.")
	_toggle(&"glow", "Glow", "A soft halo around very bright things.")
	_slide(&"view_distance", "View distance", "How far away trees and houses keep their detail.", 0.05)
	_slide(&"vegetation", "Vegetation", "Amount of grass and undergrowth.", 0.05)
	_slide(&"crowd", "People", "How many people are shown in full detail.", 0.05)
	_slide(&"particles", "Particles", "Rain, leaves, dust and sparks.", 0.05)


func _fill_audio() -> void:
	_slide(&"master", "Overall", "Everything together.", 0.05)
	_group("Levels")
	_slide(&"music", "Music", "The score. It is quiet for long stretches on purpose.", 0.05)
	_slide(&"ambience", "Wind and weather", "Wind, rain, thunder, birds, water and distant places.", 0.05)
	_slide(&"machines", "Machines", "The Harrows: steps, horn, drive and beam.", 0.05)
	_slide(&"crowd", "People", "Voices of the towns.", 0.05)
	_slide(&"effects", "Effects", "Your own steps and breath, tools and the radio.", 0.05)
	_slide(&"interface", "Interface", "Menus and messages.", 0.05)


func _fill_controls() -> void:
	_slide(&"mouse_sensitivity", "Mouse speed", "How far the view turns when the mouse moves.", 0.01, func(v: float) -> String: return "%.2f" % v)
	_slide(&"stick_sensitivity", "Stick speed", "How fast the view turns with the right stick.", 0.1, func(v: float) -> String: return "%.1f" % v)
	_toggle(&"invert_y", "Invert up and down", "Pushing forward looks down.")
	_choice(&"toggle_crouch", "Crouch", "Press once to stay down, or keep the key held.", [[true, "Press"], [false, "Hold"]])
	_choice(&"toggle_sprint", "Run", "Press once to keep running, or keep the key held.", [[true, "Press"], [false, "Hold"]])
	for entry in PlayerControls.LIST:
		if entry[0] == &"":
			_group(entry[1])
			continue
		var row := UiBinding.make(entry[0], entry[1], func(action: StringName, event: InputEvent) -> void: Settings.rebind(action, event))
		row.listening_changed.connect(func(on: bool) -> void: _listening = row if on else null)
		_list.add_child(row)


func _fill_gameplay() -> void:
	_toggle(&"captions", "Captions", "Describes radio messages and important sounds in writing.")
	_choice(&"caption_size", "Caption size", "Size of captions and radio text.", [[0, "Small"], [1, "Normal"], [2, "Large"]])
	_toggle(&"reduce_flashes", "Calmer flashes", "Lightning swells softly instead of flickering, and leaves no afterimage.")
	_slide(&"camera_shake", "Camera shake", "How much footfalls and thunder move the view.", 0.05)
	_slide(&"head_bob", "Head movement", "How much walking and running move the view.", 0.05)
	_toggle(&"crosshair", "Centre dot", "A small dot that helps some people against motion sickness.")
