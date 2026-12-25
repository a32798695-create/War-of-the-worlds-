class_name UiTouchFoot
extends UiTouchHand
## The thumbs of somebody on foot.

## The field glasses are up.
var raised := false

var _was_raised := false
var _runs := false
var _ran := false
var _since := 0.0


func _init(of: UiTouch) -> void:
	super(of)
	_switch(&"glasses", _on_glasses)
	_switch(&"run", _on_run)


func _switch(id: StringName, tell: Callable) -> void:
	var button := pad.get_button(id)
	button.pushed.connect(func() -> void: tell.call(true))
	button.let_go.connect(func(_meant: bool) -> void: tell.call(false))


func let_go() -> void:
	_raise(false)
	_runs = false


func choose() -> void:
	var player := pad.subject as PlayerBody
	var tools := player.tools
	var dark := Game.weather.get_darkness()
	var threat := Game.machines.get_threat_at(player.global_position)
	var prompt := player.reach.prompt
	var dry := not player.swimming
	var use := pad.get_button(&"use")
	if not prompt.is_empty():
		use.words = prompt
	use.wanted = not prompt.is_empty()
	pad.get_button(&"ride").wanted = Game.vehicles.get_offer() != null
	var crouch := pad.get_button(&"crouch")
	crouch.sign_ = &"stand" if player.crouched else &"crouch"
	crouch.wanted = dry
	pad.get_button(&"jump").wanted = not raised and dry
	var run := pad.get_button(&"run")
	run.wanted = not raised and dry
	run.lit = _runs or pad.stick.running
	run.ready_ = not player.winded
	var glasses := pad.get_button(&"glasses")
	glasses.wanted = dry
	glasses.lit = raised
	pad.can_pinch = raised or Game.view.get_mode() == &"behind"
	var lamp := pad.get_button(&"lamp")
	lamp.wanted = tools.light_on or ((tools.charge > 0.0 or tools.cells > 0) and dark > 0.3)
	lamp.lit = tools.light_on
	lamp.share = tools.charge if tools.light_on else 0.0
	lamp.count = tools.cells if tools.light_on or tools.charge < 0.2 else -1
	var flare := pad.get_button(&"flare")
	flare.wanted = tools.flares > 0 and (threat > 0.1 or dark > 0.45)
	flare.count = tools.flares
	# On a quiet day there is nothing to warn anybody of.
	pad.get_button(&"shout").wanted = Game.phase >= Game.Phase.STORM and Game.population.count_in_radius(player.global_position, tools.shout_radius) > 0
	var drink := pad.get_button(&"drink")
	drink.wanted = tools.water > 0 and player.stamina < 0.5
	drink.count = tools.water


func steer(delta: float) -> void:
	_since += delta
	pad.get_button(&"use").share = (pad.subject as PlayerBody).reach.progress
	var way := pad.stick.value()
	push(way, &"move_left", &"move_right", &"move_forward", &"move_back")
	pad.press(&"sprint", 1.0 if pad.stick.running or (_runs and way != Vector2.ZERO) else 0.0)
	# The run that the button began ends with the walk.
	if _runs and _ran and way == Vector2.ZERO and not pad.get_button(&"run").held:
		_runs = false
	_ran = way != Vector2.ZERO


## Held: a run for as long as it is held. Tapped: until the walking thumb lets go, or until the next tap.
func _on_run(down: bool) -> void:
	if down:
		_since = 0.0
		_was_raised = _runs or pad.stick.running
		_runs = true
	elif _was_raised or _since > TAP_SECONDS:
		_runs = false
		pad.stick.running = false


## A tap raises the glasses and the next one lowers them. Holding the button raises them for as long
## as it is held.
func _on_glasses(down: bool) -> void:
	if down:
		_was_raised = raised
		_since = 0.0
		_raise(true)
	elif _was_raised or _since > TAP_SECONDS:
		_raise(false)


func _raise(up: bool) -> void:
	if up != raised:
		raised = up
		pad.press(&"binoculars", 1.0 if up else 0.0)
