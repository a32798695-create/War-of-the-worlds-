class_name UiTouch
extends UiTouchPad
## The touch controls of the game. They press the same actions as keys and
## gamepad, so nothing else has to know about them. Tools show up only while
## there is a use for them.

## A shorter press on the glasses keeps them up; a longer one holds them.
const TAP_SECONDS := 0.32
## Seconds without a touch after which the controls step back.
const QUIET_AFTER := 5.0
## Free glass between the side of the picture and the first line or button.
const SIDE := 52.0

var _player: PlayerBody
var _pressed: Dictionary[StringName, bool] = {}
var _jump := UiTouchButton.make(&"jump", 88.0)
var _crouch := UiTouchButton.make(&"crouch")
var _use := UiTouchButton.make(&"use")
var _glasses := UiTouchButton.make(&"glasses")
var _lamp := UiTouchButton.make(&"lamp")
var _flare := UiTouchButton.make(&"flare")
var _shout := UiTouchButton.make(&"shout")
var _drink := UiTouchButton.make(&"drink")
var _map := UiTouchButton.make(&"map", 70.0)
var _pause := UiTouchButton.make(&"pause", 70.0)
var _by_name: Dictionary[StringName, UiTouchButton] = {}
var _raised := false
var _was_raised := false
var _since := 0.0
var _look_again := 0.0
var _safe := -1
var _arranged := Vector3.ZERO


func _ready() -> void:
	_use.words = "Use"
	_by_name = {
		&"jump": _jump, &"crouch": _crouch, &"use": _use, &"glasses": _glasses, &"lamp": _lamp,
		&"flare": _flare, &"shout": _shout, &"drink": _drink, &"map": _map, &"pause": _pause,
	}
	for id: StringName in _by_name:
		add_button(_by_name[id])
	_while_held(_jump, &"jump")
	_while_held(_crouch, &"crouch")
	_while_held(_use, &"interact")
	for pair: Array in [[_lamp, &"flashlight"], [_flare, &"flare"], [_shout, &"shout"], [_drink, &"drink"], [_map, &"map"], [_pause, &"pause"]]:
		_on_tap(pair[0], pair[1])
	_glasses.pushed.connect(_on_glasses.bind(true))
	_glasses.let_go.connect(func(_meant: bool) -> void: _on_glasses(false))
	looked.connect(func(by: Vector2) -> void:
		if _player:
			if Game.view:
				Game.view.drag(by))
	pinched.connect(func(by: float) -> void:
		if _player:
			if Game.view:
				Game.view.magnify(by * 0.5))
	resized.connect(arrange)
	Events.settings_changed.connect(func(section: StringName) -> void:
		if section == &"controls" and _wishes() != _arranged:
			arrange())
	arrange()


func watch(player: PlayerBody) -> void:
	_player = player


func let_go() -> void:
	super()
	_raise(false)
	for action: StringName in _pressed.keys():
		_press(action, 0.0)


## Middle and half width of every control for a picture of this size, also for the
## drawing on the settings page. `covered` are the strips that cannot be used.
static func places(area: Vector2, covered: Vector4, grown: float, left_hand: bool) -> Dictionary[StringName, Vector3]:
	var right := area.x - covered.z
	var bottom := area.y - covered.w
	var top := covered.y
	# The upper tools must stay clear of the buttons at the top edge.
	var g := minf(grown, (bottom - top - 195.0) / 728.0)
	var out: Dictionary[StringName, Vector3] = {
		&"jump": Vector3(right - 155.0 * g, bottom - 165.0 * g, 88.0 * g),
		&"crouch": Vector3(right - 372.0 * g, bottom - 128.0 * g, 75.0 * g),
		&"use": Vector3(right - 225.0 * g, bottom - 326.0 * g, 75.0 * g),
		&"glasses": Vector3(right - 100.0 * g, bottom - 378.0 * g, 75.0 * g),
		&"lamp": Vector3(right - 100.0 * g, bottom - 548.0 * g, 75.0 * g),
		&"flare": Vector3(right - 270.0 * g, bottom - 482.0 * g, 75.0 * g),
		&"shout": Vector3(right - 270.0 * g, bottom - 652.0 * g, 75.0 * g),
		&"drink": Vector3(right - 440.0 * g, bottom - 565.0 * g, 75.0 * g),
		&"stick": Vector3(covered.x + 262.0 * g, bottom - 262.0 * g, UiTouchStick.RING * g),
	}
	out[&"pause"] = Vector3(right - SIDE - 70.0, top + 100.0, 70.0)
	out[&"map"] = Vector3(right - SIDE - 242.0, top + 100.0, 70.0)
	if left_hand:
		for id: StringName in out:
			out[id].x = covered.x + right - out[id].x
	return out


## Look speed, size and hand from the settings.
static func _wishes() -> Vector3:
	return Vector3(Settings.get_value(&"controls", &"touch_look"), Settings.get_value(&"controls", &"touch_size"),
			float(Settings.get_value(&"controls", &"left_handed")))


func arrange() -> void:
	if size.x <= 0.0 or _by_name.is_empty():
		return
	let_go()
	_arranged = _wishes()
	look_speed = _arranged.x
	left_handed = _arranged.z > 0.5
	var spots := places(size, UiSafe.margins, _arranged.y, left_handed)
	for id: StringName in _by_name:
		_by_name[id].spot = Vector2(spots[id].x, spots[id].y)
		_by_name[id].radius = spots[id].z
		_by_name[id].grows = 1.0 if left_handed else -1.0
	stick.grown = spots[&"stick"].z / UiTouchStick.RING
	stick.home = Vector2(spots[&"stick"].x, spots[&"stick"].y)


func _process(delta: float) -> void:
	if _safe != UiSafe.revision:
		_safe = UiSafe.revision
		arrange()
	var on := is_active() and _player != null
	_since += delta
	_look_again -= delta
	if on and _look_again <= 0.0:
		_look_again = 0.12
		_choose()
	super(delta)
	if on:
		_use.share = _player.reach.progress
		_walk()
	elif not _pressed.is_empty():
		let_go()
	var strength := float(Settings.get_value(&"controls", &"touch_opacity")) if on else 0.0
	if idle > QUIET_AFTER and count_fingers() == 0:
		strength *= 0.55
	modulate.a = move_toward(modulate.a, strength, delta * (4.0 if idle < 0.2 else 1.6))
	visible = modulate.a > 0.0


## Which tools have a use right now.
func _choose() -> void:
	var tools := _player.tools
	var dark := Game.weather.get_darkness()
	var threat := Game.machines.get_threat_at(_player.global_position)
	var prompt := _player.reach.prompt
	if not prompt.is_empty():
		_use.words = prompt
	_use.wanted = not prompt.is_empty()
	_crouch.sign_ = &"stand" if _player.crouched else &"crouch"
	_crouch.wanted = not _player.swimming
	_jump.wanted = not _raised and not _player.swimming
	_glasses.wanted = not _player.swimming
	_glasses.lit = _raised
	can_pinch = _raised
	_lamp.wanted = tools.light_on or ((tools.charge > 0.0 or tools.cells > 0) and dark > 0.3)
	_lamp.lit = tools.light_on
	_lamp.share = tools.charge if tools.light_on else 0.0
	_lamp.count = tools.cells if tools.light_on or tools.charge < 0.2 else -1
	_flare.wanted = tools.flares > 0 and (threat > 0.1 or dark > 0.45)
	_flare.count = tools.flares
	# On a quiet day there is nothing to warn anybody of.
	_shout.wanted = Game.phase >= Game.Phase.STORM and Game.population.count_in_radius(_player.global_position, tools.shout_radius) > 0
	_drink.wanted = tools.water > 0 and _player.stamina < 0.5
	_drink.count = tools.water


func _walk() -> void:
	var push := stick.value()
	if push != Vector2.ZERO:
		# Skip the dead zone that these actions keep for gamepad sticks.
		push = push.normalized() * lerpf(InputMap.action_get_deadzone(&"move_forward"), 1.0, push.length())
	_press(&"move_left", -push.x)
	_press(&"move_right", push.x)
	_press(&"move_forward", -push.y)
	_press(&"move_back", push.y)
	_press(&"sprint", 1.0 if stick.running else 0.0)


## Keep an action down with this strength, or release it at 0.
func _press(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
		_pressed[action] = true
	elif _pressed.has(action):
		_pressed.erase(action)
		Input.action_release(action)


func _while_held(button: UiTouchButton, action: StringName) -> void:
	button.pushed.connect(func() -> void: _press(action, 1.0))
	button.let_go.connect(func(_meant: bool) -> void: _press(action, 0.0))


func _on_tap(button: UiTouchButton, action: StringName) -> void:
	button.let_go.connect(func(meant: bool) -> void:
		if not meant:
			return
		for down: bool in [true, false]:
			var event := InputEventAction.new()
			event.action = action
			event.pressed = down
			event.strength = 1.0 if down else 0.0
			Input.parse_input_event(event))


## A tap raises the glasses and the next one lowers them. Holding the button
## raises them for as long as it is held.
func _on_glasses(down: bool) -> void:
	if down:
		_was_raised = _raised
		_since = 0.0
		_raise(true)
	elif _was_raised or _since > TAP_SECONDS:
		_raise(false)


func _raise(up: bool) -> void:
	if up != _raised:
		_raised = up
		can_pinch = up
		_press(&"binoculars", 1.0 if up else 0.0)
