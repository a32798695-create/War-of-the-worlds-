class_name UiSettings
extends UiScreen
## Graphics, sound, controls and gameplay settings. Every change takes effect at
## once, so the scene behind the page is its own preview. Saved on leaving.

## The last one is a page of its own, wide enough for its columns.
const PAGES: Array[StringName] = [&"graphics", &"audio", &"touch", &"controls", &"camera", &"gameplay", &"report"]
const PAGE_NAMES: Array[String] = ["Graphics", "Sound", "Touch", "Controls", "Camera", "Gameplay", "Test report"]
## Pages whose rows belong to a section with another name.
const SECTIONS: Dictionary[StringName, StringName] = {&"touch": &"controls", &"camera": &"gameplay"}
const LEVELS := [[0, "Low"], [1, "Medium"], [2, "High"], [3, "Ultra"]]

## The page to show when the screen opens.
var start_page: StringName = &"graphics"

var _page: StringName = &""
## Section of the settings that the rows of this page belong to.
var _section: StringName = &""
var _tabs: Array[UiTab] = []
var _list: VBoxContainer
var _scroll := UiScroll.new()
var _hint: Label
## Rows by setting key, to follow presets and resets.
var _rows: Dictionary[StringName, UiRow] = {}
var _listening: UiBinding
var _report: UiReport


## The name of a page at the left.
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
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(400, 146)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var lit := chosen or (is_hovered() and not UiDevice.is_touch())
		if chosen:
			UiStyle.draw_wash(self, Rect2(0, 0, size.x, size.y), UiStyle.color(&"accent", 0.16))
			draw_rect(Rect2(0, 0, 6, size.y), UiStyle.color(&"accent"))
		UiStyle.draw_text(self, &"subheading", Vector2(30, size.y * 0.5), caption,
				UiStyle.color(&"paper") if lit else (UiStyle.color(&"paper", 0.84) if UiDevice.is_touch() else UiStyle.color(&"dim")))


func _ready() -> void:
	add_child(UiStyle.shade(1.0, 0.90, 0.62))
	var frame := UiFrame.make()
	add_child(frame)
	var across := UiStyle.row(&"xl")
	frame.add_child(across)
	var side := UiStyle.column(&"xs")
	side.custom_minimum_size.x = 430.0
	across.add_child(side)
	side.add_child(UiHeader.make("Settings", cancel))
	var names := UiScroll.new()
	side.add_child(names)
	var tabs := UiStyle.column(&"xs")
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(tabs)
	for i in PAGES.size():
		var tab := UiTab.new(PAGE_NAMES[i])
		tab.pressed.connect(show_page.bind(PAGES[i]))
		_tabs.append(tab)
		tabs.add_child(tab)
	var main := UiStyle.column(&"s")
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	across.add_child(main)
	main.add_child(_scroll)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_right", 26)
	_scroll.add_child(inset)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_child(_list)
	_hint = UiStyle.text("", &"UiSmall", true)
	_hint.custom_minimum_size.y = 96.0
	main.add_child(_hint)
	main.add_child(UiHints.make([[&"adjust", "Change"], [&"page", "Page"], [&"ui_cancel", "Back"]]))
	Events.settings_changed.connect(_on_settings_changed)


func _opened() -> void:
	_page = &""
	show_page(start_page)


func _closed() -> void:
	Settings.save_settings()


func _first_focus() -> Control:
	for row in _list.get_children():
		if row is Control and (row as Control).focus_mode == Control.FOCUS_ALL:
			return row
	return null


func cancel() -> void:
	if _listening == null:
		super()


func show_page(id: StringName) -> void:
	if id == _page:
		return
	if id == &"report":
		if _report == null:
			_report = UiReport.new()
		open_above(_report)
		return
	_page = id
	_section = SECTIONS.get(id, id)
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
		&"touch":
			_fill_touch()
		&"controls":
			_fill_controls()
		&"camera":
			_fill_camera()
		&"gameplay":
			_fill_gameplay()
	_list.add_child(UiStyle.gap(18))
	if not _rows.is_empty():
		_list.add_child(UiEntry.make("Restore this page", _restore))
	_scroll.scroll_vertical = 0
	Sfx.play_ui(&"ui_slide")
	if is_open and _first_focus():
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


func _restore() -> void:
	if _page == &"graphics":
		Settings.reset_section(&"graphics")
	else:
		for key: StringName in _rows:
			Settings.set_value(_section, key, Settings.DEFAULTS[_section][key])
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
	if section != _section:
		return
	for key: StringName in _rows:
		var row := _rows[key]
		if row is UiSlider:
			(row as UiSlider).set_value_quietly(float(Settings.get_value(section, key)))
		elif row is UiChoice:
			(row as UiChoice).set_value_quietly(Settings.get_value(section, key))


# --- Building rows ------------------------------------------------------------

static func _percent(value: float) -> String:
	return "%d %%" % roundi(value * 100.0)


func _group(title: String) -> void:
	_list.add_child(UiStyle.gap(18))
	var label := UiStyle.text(title.to_upper(), &"UiLabel")
	label.custom_minimum_size.y = 60.0
	_list.add_child(label)


func _add(key: StringName, row: UiRow) -> void:
	_rows[key] = row
	_list.add_child(row)


func _choice(key: StringName, caption: String, hint: String, pairs: Array) -> void:
	_add(key, UiChoice.make(caption, hint, pairs, Settings.get_value(_section, key), _change.bind(key)))


func _toggle(key: StringName, caption: String, hint: String) -> void:
	_choice(key, caption, hint, [[false, "Off"], [true, "On"]])


func _slide(key: StringName, caption: String, hint: String, step: float, words := Callable()) -> void:
	var limit: Vector2 = Vector2(0, 1) if _section == &"audio" else Settings.LIMITS[key]
	_add(key, UiSlider.make(caption, hint, limit.x, limit.y, step, float(Settings.get_value(_section, key)), _change.bind(key), words))


func _change(value: Variant, key: StringName) -> void:
	if key == &"drive_controls" and int(value) == UiTouchWheel.Way.TILT:
		# The way the phone is held now means straight on.
		Settings.set_value(_section, &"tilt_zero", UiTouchWheel.read_tilt())
	Settings.set_value(_section, key, value)


func _fill_graphics() -> void:
	var quality := UiChoice.make("Quality", "Sets everything under Detail in one step.",
			[[0, "Low"], [1, "Medium"], [2, "High"], [3, "Ultra"], [4, "Custom"]], Settings.gfx(&"quality"),
			func(value: int) -> void:
				Settings.set_quality((posmod(value, 4) if value == Settings.Quality.CUSTOM else value) as Settings.Quality))
	_add(&"quality", quality)
	_group("Display")
	if not OS.has_feature("mobile"):
		_choice(&"window_mode", "Window", "Borderless switches to other programs fastest. Fullscreen can give smoother frames.", [[0, "Window"], [1, "Borderless"], [2, "Fullscreen"]])
		_toggle(&"vsync", "Vertical sync", "Stops the picture from tearing, at the cost of a little delay.")
	_choice(&"render_lines", "Picture size", "Lines the world is drawn with. Fewer are faster and keep the phone cooler. Text always stays sharp.",
			[[540, "540"], [720, "720"], [900, "900"], [1080, "1080"], [1440, "1440"]])
	_toggle(&"auto_resolution", "Keep it smooth", "Draws a smaller picture for a while when the phone gets warm or slow.")
	_choice(&"fps_limit", "Frames per second", "30 is steady and saves the battery. 60 feels smoother.", [[30, "30"], [60, "60"], [90, "90"], [120, "120"]])
	_choice(&"aa", "Edge smoothing", "Calms wires, fences and grass.", [[0, "Off"], [1, "Soft"], [2, "2x"], [3, "4x"]])
	_slide(&"fov", "Field of view", "How wide you see. Wider can feel calmer when running.", 1.0, func(v: float) -> String: return "%d°" % roundi(v))
	_slide(&"brightness", "Brightness", "Set it so that you can just make out the ground under the storm.", 0.05)
	_group("Detail")
	_choice(&"shadows", "Shadows", "Sharpness and reach of shadows.", LEVELS)
	_choice(&"clouds", "Clouds", "Fineness of the sky. The storm is drawn with the same clouds.", LEVELS)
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


func _fill_touch() -> void:
	_slide(&"touch_look", "Look speed", "How far the view turns under your thumb. A quick swipe always turns further than a slow one.", 0.05, _percent)
	_toggle(&"invert_y", "Invert up and down", "Pulling down looks up.")
	_slide(&"touch_size", "Size of the controls", "Larger buttons for larger thumbs.", 0.05, _percent)
	_slide(&"touch_opacity", "Strength of the controls", "How clearly the buttons stand on the picture. They step back by themselves when nobody touches them.", 0.05, _percent)
	_choice(&"left_handed", "Hands", "Which thumb walks. The other one looks around.", [[false, "Walk left"], [true, "Walk right"]])
	_toggle(&"vibration", "Vibration", "Short pulses for footfalls, strikes and the beam.")
	_group("In a car")
	_choice(&"drive_controls", "Steering", "Two arrows, a wheel under the thumb, or the phone itself. For tilting, hold it as you like it best while you choose.",
			[[0, "Arrows"], [1, "Wheel"], [2, "Tilting"]])
	_slide(&"steer_speed", "Steering speed", "How soon the front wheels follow you.", 0.05, _percent)


## Under the fingers a picture of where everything is, for each kind of player; else the keys.
func _fill_controls() -> void:
	if UiDevice.is_touch():
		var guide := UiTouchGuide.new()
		var shown := UiTouchLayouts.wanted()
		_list.add_child(UiChoice.make("Show", "", [[UiTouchLayouts.Kind.FOOT, "On foot"], [UiTouchLayouts.Kind.DRIVE, "In a car"], [UiTouchLayouts.Kind.MACHINE, "As a machine"]],
				shown, func(kind: UiTouchLayouts.Kind) -> void: guide.kind = kind))
		guide.kind = shown
		_list.add_child(guide)
		return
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


## The views change in the game as well, by a button and by two fingers or the wheel.
func _fill_camera() -> void:
	_group("Where it stands")
	_choice(&"human_view", "On foot", "Over the shoulder, or through your own eyes.", [[0, "Behind"], [1, "Eyes"]])
	_choice(&"drive_view", "In a car", "Behind the car, or in the driver's seat.", [[0, "Behind"], [1, "Seat"]])
	_choice(&"machine_view", "As a machine", "Behind it, on its crown, or somewhere in the valley, as in a film.", [[0, "Behind"], [1, "Crown"], [2, "Film"]])
	_group("How far behind")
	_slide(&"human_distance", "On foot", "Two fingers on the picture do the same.", 0.05, _percent)
	_slide(&"drive_distance", "In a car", "Two fingers on the picture do the same.", 0.05, _percent)
	_slide(&"machine_distance", "As a machine", "Two fingers on the picture do the same.", 0.05, _percent)
	_group("How it moves")
	_toggle(&"swing_behind", "Turn with me", "On foot the view swings slowly behind you when you walk to the side.")
	_slide(&"camera_shake", "Camera shake", "How much footfalls and thunder move the view.", 0.05)
	_slide(&"head_bob", "Head movement", "How much walking and running move the view.", 0.05)


func _fill_gameplay() -> void:
	_toggle(&"captions", "Captions", "Describes radio messages and important sounds in writing.")
	_choice(&"caption_size", "Caption size", "Size of captions and radio text.", [[0, "Small"], [1, "Normal"], [2, "Large"]])
	_toggle(&"reduce_flashes", "Calmer flashes", "Lightning swells softly instead of flickering, and leaves no afterimage.")
	_toggle(&"crosshair", "Centre dot", "A small dot that helps some people against motion sickness.")
