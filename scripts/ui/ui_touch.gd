class_name UiTouch
extends UiTouchPad
## The touch controls of the game: one pad with three layouts (UiTouchLayouts) that change by
## themselves when the player gets into a car, out of it, or leads a machine. They press the same
## actions as keys and gamepad, so nothing else has to know about them. Tools show up only while
## there is a use for them.

## Another layout lies under the thumbs.
signal changed_kind(kind: UiTouchLayouts.Kind)

## Seconds without a touch after which the controls step back.
const QUIET_AFTER := 5.0
## How often it is asked which buttons have a use, in seconds.
const ASKS := 0.12

var kind := UiTouchLayouts.Kind.FOOT
## While a first lesson points at them the controls do not step back.
var teaches := false
## Who is played: a PlayerBody or a MachinePlayer.
var subject: Node3D

var _by_name: Dictionary[StringName, UiTouchButton] = {}
var _hands: Array[UiTouchHand] = []
var _walk := stick
var _wheel := UiTouchWheel.new()
var _pressed: Dictionary[StringName, bool] = {}
var _look_again := 0.0
var _safe := -1
var _arranged := PackedFloat32Array()


func _ready() -> void:
	for parts: Dictionary in UiTouchLayouts.PARTS + [UiTouchLayouts.EDGE]:
		for id: StringName in parts:
			_add(id, parts[id])
	_wheel.visible = false
	add_child(_wheel)
	move_child(_wheel, 0)
	_hands = [UiTouchFoot.new(self), UiTouchDrive.new(self), UiTouchMachine.new(self)]
	looked.connect(func(by: Vector2) -> void:
		if subject and Game.view:
			Game.view.drag(by))
	pinched.connect(func(by: float) -> void:
		if subject and Game.view:
			Game.view.magnify(by * 0.5))
	resized.connect(arrange)
	Events.settings_changed.connect(func(section: StringName) -> void:
		if section == &"controls" and _wishes() != _arranged:
			arrange())
	arrange()


func _add(id: StringName, part: UiTouchLayouts.Part) -> void:
	var button := UiTouchButton.make(part.sign_, part.half)
	button.words = part.words
	button.family = part.family
	button.wanted = false
	_by_name[id] = button
	add_button(button)
	match part.how:
		UiTouchLayouts.How.HOLD:
			button.pushed.connect(func() -> void: press(part.action, 1.0))
			button.let_go.connect(func(_meant: bool) -> void: press(part.action, 0.0))
		UiTouchLayouts.How.SEND:
			button.pushed.connect(func() -> void: send(part.action, true))
			button.let_go.connect(func(_meant: bool) -> void: send(part.action, false))
		UiTouchLayouts.How.TAP:
			button.let_go.connect(func(meant: bool) -> void:
				if meant:
					send(part.action, true)
					send(part.action, false))


func watch(who: Node3D) -> void:
	subject = who


func get_button(id: StringName) -> UiTouchButton:
	return _by_name[id]


## The field glasses are up.
func is_raised() -> bool:
	return (_hands[UiTouchLayouts.Kind.FOOT] as UiTouchFoot).raised


func let_go() -> void:
	super()
	for hand in _hands:
		hand.let_go()
	for action: StringName in _pressed.keys():
		press(action, 0.0)


## Keep an action down with this strength, or release it at 0. For what is asked every step.
func press(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
		_pressed[action] = true
	elif _pressed.has(action):
		_pressed.erase(action)
		Input.action_release(action)


## Send an action as an event, for whoever waits for one.
func send(action: StringName, down: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	event.strength = 1.0 if down else 0.0
	Input.parse_input_event(event)


## Look speed, size, hand and way of steering from the settings.
static func _wishes() -> PackedFloat32Array:
	return PackedFloat32Array([Settings.get_value(&"controls", &"touch_look"), Settings.get_value(&"controls", &"touch_size"),
			float(Settings.get_value(&"controls", &"left_handed")), Settings.get_value(&"controls", &"drive_controls")])


func arrange() -> void:
	if size.x <= 0.0 or _by_name.is_empty():
		return
	let_go()
	_arranged = _wishes()
	look_speed = _arranged[0]
	left_handed = _arranged[2] > 0.5
	_wheel.way = int(_arranged[3]) as UiTouchWheel.Way
	var tilted := _wheel.way == UiTouchWheel.Way.TILT
	take_stick(_wheel if kind == UiTouchLayouts.Kind.DRIVE else _walk)
	has_stick = kind != UiTouchLayouts.Kind.DRIVE or not tilted
	var spots := UiTouchLayouts.places(kind, size, UiSafe.margins, _arranged[1], left_handed, tilted)
	for id: StringName in _by_name:
		var button := _by_name[id]
		if not spots.has(id):
			# It belongs to another layout.
			button.wanted = false
			continue
		button.wanted = kind == UiTouchLayouts.Kind.DRIVE or UiTouchLayouts.EDGE.has(id)
		button.spot = Vector2(spots[id].x, spots[id].y)
		button.radius = spots[id].z
		button.grows = 1.0 if left_handed else -1.0
	stick.grown = spots[&"stick"].z / (UiTouchWheel.RADIUS if stick == _wheel else UiTouchStick.RING)
	stick.home = Vector2(spots[&"stick"].x, spots[&"stick"].y)
	stick.lasting = &"lock" if kind == UiTouchLayouts.Kind.MACHINE else &"run"
	_look_again = 0.0


func _process(delta: float) -> void:
	var now := UiTouchLayouts.wanted()
	if now != kind:
		kind = now
		arrange()
		changed_kind.emit(kind)
	if _safe != UiSafe.revision:
		_safe = UiSafe.revision
		arrange()
	var on := is_active() and subject != null
	_look_again -= delta
	if on and _look_again <= 0.0:
		_look_again = ASKS
		_hands[kind].choose()
	super(delta)
	if on:
		_hands[kind].steer(delta)
	elif not _pressed.is_empty():
		let_go()
	var strength := float(Settings.get_value(&"controls", &"touch_opacity")) if on else 0.0
	if idle > QUIET_AFTER and count_fingers() == 0 and not teaches:
		strength *= 0.55
	modulate.a = move_toward(modulate.a, strength, delta * (4.0 if idle < 0.2 else 1.6))
	visible = modulate.a > 0.0
