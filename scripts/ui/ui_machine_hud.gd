class_name UiMachineHud
extends UiGameHud
## Everything drawn over the game while a machine is played: where the ray will go and whether it is
## ready, what the machine can do, which signal the horn will sound, whom the scan found, and the way
## to the goal. It has no health: nothing in the valley can harm it.

## Seconds for which the name of a horn signal stays after it was chosen.
const SAYS := 2.2

var _reticle := UiReticle.new()
var _powers := UiPowers.new()
var _marks := UiScanMarks.new()
var _signal := Control.new()
var _player: MachinePlayer
var _said := ""
var _says := 0.0


func _furnish() -> void:
	_face.add_child(_marks)
	_face.add_child(_reticle)
	super()
	_signal.custom_minimum_size = Vector2(520, 70)
	_signal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signal.modulate.a = 0.0
	_signal.draw.connect(_draw_signal)
	_hang(_signal)
	_face.add_child(_powers)


func _fit() -> void:
	super()
	_powers.fit(get_free_area())


func _meet(player: Node3D) -> void:
	_player = player as MachinePlayer
	if _player == null:
		return
	_reticle.player = _player
	_powers.player = _player
	_map.setup(null, objective)
	_touch.watch(_player)
	_lessons.watch(_player, _touch)
	_buzz.player = _player
	_player.ability_changed.connect(func(id: StringName) -> void:
		if id == &"signal":
			_said = str(_player.get_horn_signal().title)
			_says = SAYS
			_signal.queue_redraw())


func _can_act() -> bool:
	return _player != null


func _on_depth_changed(depth: int) -> void:
	super(depth)
	# While a page stopped the world nobody was told that the trigger was let go.
	if depth == 0:
		_touch.send(&"machine_fire", false)


func _process(delta: float) -> void:
	if get_tree().paused or _player == null:
		return
	_keep_fitted()
	_touch.open = _may_touch()
	var leads := _player.is_in_control()
	_reticle.shown = 1.0 if leads and Game.view.get_mode() != &"cinema" else 0.0
	_reticle.update(delta)
	_powers.update(delta)
	_marks.update(delta)
	_says -= delta
	_signal.modulate.a = move_toward(_signal.modulate.a, 1.0 if _says > 0.0 else 0.0, delta * 4.0)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.1
		_mark_compass()
	_compass.heading = fposmod(-rad_to_deg(Game.view.yaw), 360.0)
	_compass.queue_redraw()


func _mark_compass() -> void:
	var from := _player.global_position
	_compass.marks.clear()
	for machine in Game.machines.get_machines():
		if machine == _player.get_machine():
			continue
		var mark := UiCompass.Mark.new()
		mark.bearing = UiCompass.bearing_of(from, machine.global_position)
		mark.tint = &"cold"
		mark.danger = true
		mark.strength = 0.7
		_compass.marks.append(mark)
	_mark_goals(from)


func _draw_signal() -> void:
	var wide := UiStyle.text_width(&"touch", _said)
	var middle := _signal.size * 0.5
	UiStyle.draw_wash(_signal, Rect2(Vector2.ZERO, _signal.size), UiStyle.color(&"ink", 0.36))
	UiSigns.draw(_signal, &"crown", middle - Vector2(wide * 0.5 + 8.0, 0.0), 44.0, UiStyle.color(&"accent"))
	UiStyle.draw_text(_signal, &"touch", middle + Vector2(-wide * 0.5 + 40.0, 0.0), _said, UiStyle.color(&"paper"))
