class_name UiScreen
extends Control
## A page that takes over input. It fades in, gives the focus to one of its
## controls, and wins it back if it is ever lost, so the keyboard and a gamepad
## always have something to act on. UiStack opens and closes pages.

signal close_requested

## False for the root of a menu, which has nowhere to go back to.
@export var can_cancel := true

var is_open := false
## Covered by another page: still there, but deaf.
var is_covered := false

var _last_focus: Control
var _fade: Tween


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiStyle.THEME
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## Build and refresh here. Called every time the page opens.
func _opened() -> void:
	pass


func _closed() -> void:
	pass


## Which control starts with the focus; the first one that can take it by default.
func _first_focus() -> Control:
	return find_next_valid_focus()


## Pressing back. Pages with something to put away first override this.
func cancel() -> void:
	if can_cancel:
		Sfx.play_ui(&"ui_back")
		close_requested.emit()


## Open another page on top of this one.
func open_above(page: UiScreen) -> void:
	(get_parent() as UiStack).push(page)


func open() -> void:
	is_open = true
	is_covered = false
	_opened()
	_appear()
	_last_focus = null
	_take_focus.call_deferred()


func close() -> void:
	is_open = false
	_closed()
	_vanish()


## Another page opened on top of this one, or went away again.
func cover(hidden: bool) -> void:
	if is_covered == hidden:
		return
	is_covered = hidden
	if hidden:
		_last_focus = _own_focus()
		_vanish()
	else:
		_appear()
		_take_focus.call_deferred()


func _process(_delta: float) -> void:
	if not is_open or is_covered:
		return
	var holder := _own_focus()
	if holder:
		_last_focus = holder
	else:
		_take_focus()


func _own_focus() -> Control:
	var holder := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return holder if holder and is_ancestor_of(holder) else null


func _take_focus() -> void:
	if not is_open or is_covered or not is_inside_tree():
		return
	var target := _last_focus
	if target == null or not is_instance_valid(target) or not target.is_visible_in_tree() or target.focus_mode == Control.FOCUS_NONE:
		target = _first_focus()
	if target and is_ancestor_of(target):
		target.grab_focus()


func _appear() -> void:
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_restart_fade()
	modulate.a = 0.0
	_fade.tween_property(self, "modulate:a", 1.0, UiStyle.seconds(&"page"))


func _vanish() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not is_inside_tree():
		visible = false
		return
	_restart_fade()
	_fade.tween_property(self, "modulate:a", 0.0, UiStyle.seconds(&"fast"))
	_fade.tween_callback(func() -> void: visible = false)


func _restart_fade() -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
