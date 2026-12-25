class_name UiPrompt
extends HBoxContainer
## What can be used right now, with its key. Fades instead of popping.

var _key := UiKey.make(&"interact")
var _text: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override(&"separation", UiStyle.space(&"s"))
	modulate.a = 0.0


func _ready() -> void:
	_text = UiStyle.text("", &"UiBody")
	add_child(_key)
	add_child(UiStyle.halo(_text))


func update(delta: float, prompt: String, progress: float, action := &"interact") -> void:
	if _key.action != action:
		_key.action = action
	if not prompt.is_empty():
		_text.text = prompt
	_key.progress = progress
	modulate.a = move_toward(modulate.a, 0.0 if prompt.is_empty() else 1.0, delta / UiStyle.seconds(&"fast"))
