class_name UiLoading
extends CanvasLayer
## Covers the change from menu to valley. It sits on the root window, so it stays
## while scenes are swapped, writes the progress as a pen line, and lifts itself
## when the session is ready.

const TIPS: Array[String] = [
	"The machines search with light. Break the line between you and the lamp and it loses you.",
	"Woods and roofs hide you. An open field hides nobody who is standing.",
	"Shout and people within earshot will move. They tell others.",
	"A flare draws the lamps. Throw it where you are not.",
	"Your own lamp makes you easy to find. So does running.",
	"When your sight turns pale, you have about a second. Get something solid in between.",
	"Water slows you down, but it is quiet.",
	"The red boxes belong to the county. Take what you need.",
	"Horns carry for miles. Count the seconds between the light and the sound.",
	"The road markers point to the way out. The map shows where it is.",
	"A car is fast and loud. The machines hear it before you see them.",
	"Doors and cupboards are worth a look. So is the way out at the back.",
]
## For whoever is the machine.
const ORDERS: Array[String] = [
	"The farther you push the stick, the longer the stride. Halt sets all three feet down.",
	"The ray needs time to gather. Aim first, then hold until the ring is full.",
	"The horn says more than one thing. People run from some calls, the others come to one.",
	"Your lamps lead you at night. Put them out and nobody sees where you look.",
	"A scan shows for a while what hides behind walls.",
	"A foot set down on a house goes through it. A stomp is felt three streets away.",
]

var _tips: Array[String] = TIPS
var _trace: UiTrace
var _name: Label
var _time: Label
var _label: Label
var _tip: Label
var _root: Control
var _progress := 0.02
var _shown := 0.0
var _tip_time := 0.0
var _leaving := false


## Show the overlay, then start the session once it covers the picture.
static func begin(tree: SceneTree, chapter: StringName) -> UiLoading:
	var screen := UiLoading.new()
	tree.root.add_child(screen)
	screen._start(chapter, Game.start_session.bind(chapter))
	return screen


## The same for the day that was interrupted.
static func resume(tree: SceneTree) -> UiLoading:
	var screen := UiLoading.new()
	tree.root.add_child(screen)
	var state := SavedSession.read(Game.mode)
	screen._start(StringName(state.get("chapter", "prologue")), Game.continue_session)
	screen._time.text = UiHome.saved_moment(state).get_slice(", ", 1)
	return screen


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root = Control.new()
	_root.theme = UiStyle.THEME
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var back := ColorRect.new()
	back.color = UiStyle.color(&"ink")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	var frame := UiFrame.make()
	_root.add_child(frame)
	var column := UiStyle.column(&"m")
	frame.add_child(column)
	_name = UiStyle.text("", &"UiHeading")
	column.add_child(_name)
	_time = UiStyle.text("", &"UiLabel")
	column.add_child(_time)
	var push := UiStyle.gap(0)
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(push)
	_tips = ORDERS if Game.mode == Game.Mode.TRIPOD else TIPS
	_tip = UiStyle.text(_tips.pick_random(), &"UiBody", true)
	_tip.custom_minimum_size.x = 1200.0
	_tip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(_tip)
	column.add_child(UiStyle.gap(24))
	_trace = UiTrace.new()
	_trace.custom_minimum_size.y = 96.0
	_trace.unrest = 0.16
	_trace.written = 0.02
	column.add_child(_trace)
	_label = UiStyle.text("", &"UiLabel")
	column.add_child(_label)
	Events.loading_progress.connect(_on_progress)
	Events.session_ready.connect(_leave)
	_root.modulate.a = 0.0


func _start(chapter: StringName, then: Callable) -> void:
	UiSafe.refresh(get_viewport(), true)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	var known := UiChapters.find(chapter)
	_name.text = known.get("name", "")
	_time.text = known.get("time", "")
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 1.0, UiStyle.seconds(&"slow"))
	await fade.finished
	then.call()


func _on_progress(ratio: float, label: String) -> void:
	if ratio > _progress + 0.02:
		_trace.jolt(0.5)
	_progress = maxf(_progress, ratio)
	if not label.is_empty():
		_label.text = label


func _process(delta: float) -> void:
	_shown = lerpf(_shown, _progress, 1.0 - exp(-delta * 3.5))
	_trace.written = clampf(_shown, 0.02, 1.0)
	_tip_time += delta
	if _tip_time > 7.0:
		_tip_time = 0.0
		_tip.text = _tips[(_tips.find(_tip.text) + 1) % _tips.size()]


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	_progress = 1.0
	# A few frames for the first shadows and clouds before the curtain lifts.
	for i in 4:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 0.0, 1.1).set_trans(Tween.TRANS_SINE)
	await fade.finished
	queue_free()
