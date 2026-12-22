class_name UiPause
extends UiScreen
## The pause menu, with the state of the day beside it.

signal chosen(id: StringName)

var settings := UiSettings.new()

var _list: GridContainer
var _facts: Label
var _goal: Label
var _goal_detail: Label


func _ready() -> void:
	add_child(UiStyle.shade(1.0, 0.86))
	var frame := UiFrame.make()
	add_child(frame)
	var page := UiStyle.column(&"s")
	frame.add_child(page)
	var top := UiStyle.row(&"xl")
	page.add_child(top)
	top.add_child(UiHeader.make("Paused", cancel))
	_facts = UiStyle.text("", &"UiStrong")
	top.add_child(_facts)
	_list = GridContainer.new()
	_list.columns = 2
	_list.add_theme_constant_override(&"h_separation", UiStyle.space(&"xl"))
	_list.add_theme_constant_override(&"v_separation", UiStyle.space(&"xs"))
	_list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.add_child(_list)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(push)
	var goal := UiStyle.column(&"xs")
	goal.custom_minimum_size.x = 1300.0
	goal.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_goal = UiStyle.text("", &"UiSubheading", true)
	_goal_detail = UiStyle.text("", &"UiSmall", true)
	goal.add_child(_goal)
	goal.add_child(_goal_detail)
	page.add_child(goal)
	page.add_child(UiStyle.gap(8))
	page.add_child(UiHints.make([[&"ui_accept", "Choose"], [&"ui_cancel", "Resume"]]))


static func clock(hours: float) -> String:
	var minutes := roundi(fposmod(hours, 24.0) * 60.0) % 1440
	return "%02d:%02d" % [minutes / 60, minutes % 60]


static func duration(seconds: float) -> String:
	var whole := int(seconds)
	return "%d:%02d" % [whole / 60, whole % 60] if whole < 3600 else "%d:%02d:%02d" % [whole / 3600, whole / 60 % 60, whole % 60]


## The nearest settlement, in words.
static func whereabouts(at: Vector3) -> String:
	var best: SettlementInfo = null
	var near := INF
	for place: SettlementInfo in Game.world.get_settlements():
		var away := Vector2(place.center.x - at.x, place.center.z - at.z).length()
		if away - place.radius < near:
			near = away - place.radius
			best = place
	if best == null:
		return "Corrow Valley"
	return best.name if near <= 20.0 else "%s from %s" % [UiCompass.far(near), best.name]


func _opened() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	# Two columns: what happens now, and what changes the day.
	_add("Resume", &"resume")
	_add("Restart this chapter", &"restart")
	_add("Map", &"map")
	_add("Leave for the main menu", &"leave")
	_add("Settings", &"settings")
	var event := Emergence.primary
	if event == null:
		_add("Let it begin" if Game.chapter == &"free_roam" else "Skip to the storm", &"begin")
	elif event.is_running():
		_add("Skip to the next stage", &"skip")
	else:
		_list.add_child(UiStyle.gap(0))
	_add("Photo mode", &"photo")
	_facts.text = "%s   %s" % [clock(Game.weather.get_time_of_day()), whereabouts(Game.get_focus_position())]
	var story := get_tree().get_first_node_in_group(&"story")
	_goal.text = str(story.get(&"title")) if story else ""
	_goal_detail.text = str(story.get(&"detail")) if story else ""


func _add(caption: String, id: StringName) -> void:
	var entry := UiEntry.make(caption, func() -> void: chosen.emit(id))
	entry.custom_minimum_size.x = 640.0
	_list.add_child(entry)


func _unhandled_input(event: InputEvent) -> void:
	if is_open and not is_covered and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		chosen.emit(&"resume")
