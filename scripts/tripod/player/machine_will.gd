class_name MachineWill
extends MachinePlayer
## The will of a machine, given to the player: takes one of the valley's own machines over and
## steers it with stick and buttons.
##
## The machine is the same as all others (Harrow). Its brain is told to be silent, and a
## MachineDriver sits in its place. This node goes along on the ground beneath it, so everything
## that follows the player follows the machine.

## Seconds from standing up to the player's first order.
const WAKES := 4.2
## Before that, when a march begins: seconds one sees the town, and what stands over it.
const OPENS := 3.6
## Metres from the machine to the farthest ground that its lamps light well, and seconds after the
## last touch for which they go on looking where the player looked.
const SHINES := 120.0
const LOOKS := 5.0
## The gaze is followed to the ground at every third step: twenty times a second.
const AIMS_EVERY := 3

@export var view: MachineView
## The rings that run over the ground: the light of the scan, the shock of a stomp.
@export var light: MachineWave
@export var shock: MachineWave

var driver: MachineDriver
var trigger: MachineTrigger
var horn: MachineHorn
var powers: MachinePowers
var care: MachineCare
var aim := MachineAim.new()

var _machine: Harrow
var _awake := false
var _waking := 0.0
## What the lamps are led to, or INF.
var _shown := Vector3.INF
var _tick := 0
var _over := false
var _said: Dictionary[StringName, bool] = {}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Events.session_ready.connect(_begin)
	Events.machine_spawned.connect(_on_machine_spawned)
	Events.building_fell.connect(func(_place: Transform3D, _size: Vector3, _burnt: float) -> void:
		if _machine:
			_machine.walk.footing.forget())


## In the quiet valley nothing comes out of the ground: the machine stands there.
func _begin() -> void:
	if Game.resume_state.is_empty() and Game.chapter == &"quiet":
		Game.machines.spawn_machine(global_position, global_rotation.y)


## The first machine is the player's. When they have seen it rise, it wakes before their eyes. A
## march begins in the street, among those who run.
func _on_machine_spawned(machine: Node3D) -> void:
	if _machine != null or not machine is Harrow:
		return
	take(machine as Harrow)
	if view.film == MachineView.Film.RISE:
		_wake(0.0)
	elif Game.chapter == &"march" and Game.resume_state.is_empty():
		_machine.lamps.lit = false
		_machine.lamps.power.fill(0.0)
		_wake(-OPENS)
	else:
		_hand_over()


func _wake(from: float) -> void:
	_awake = false
	_waking = from
	if not get_window().window_input.is_connected(_on_any_input):
		get_window().window_input.connect(_on_any_input)
	if from < 0.0:
		view.film = MachineView.Film.OPEN
	else:
		view.film = MachineView.Film.WAKE
		_machine.lamps.lit = true
		Sfx.play_3d(&"machine_wake", _machine.shown.yoke.origin, 3.0)


## While it rises: the machine that is still half under the ground, or null.
func get_rising() -> Harrow:
	var director := Game.machines as MachineDirector
	var rising := director.get_emergence(Emergence.primary) if director and Emergence.primary else null
	return rising.machine if rising else null


## The first moment of a machine that has just stood up: its lamps come on, it takes breath, and
## then it is the player's.
func _wake_up(delta: float) -> void:
	var opened := _waking < 0.0
	_waking += delta
	if opened and _waking >= 0.0:
		_wake(0.0)
	_machine.breath.agitation = maxf(_machine.breath.agitation, smoothstep(0.5, 2.0, _waking) * 0.8)
	_machine.walk.pose.caps = maxf(_machine.walk.pose.caps, smoothstep(1.0, 1.6, _waking) * (1.0 - smoothstep(2.8, 3.8, _waking)))
	if _waking >= WAKES:
		_hand_over()


## Whoever cannot wait presses anything: a key, a button, or a finger on the glass. The finger that
## has lain there since the menu does not count, as it does not come down anew.
func _on_any_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and not event is InputEventJoypadMotion and not get_tree().paused:
		skip_film()


## From the opening or the waking straight to the player's own hand.
func skip_film() -> void:
	if view.film in [MachineView.Film.OPEN, MachineView.Film.WAKE]:
		_machine.lamps.lit = true
		_waking = WAKES


## The march is over: the machine stands, and somebody films it with the others.
func let_go() -> void:
	_awake = false
	_over = true
	trigger.release()
	driver.halt()
	view.film = MachineView.Film.END


func _hand_over() -> void:
	if get_window().window_input.is_connected(_on_any_input):
		get_window().window_input.disconnect(_on_any_input)
	view.film = MachineView.Film.NONE
	view.face(driver.heading)
	_awake = true
	took_control.emit(_machine)


## Take this machine, as it stands. It is the player's after _hand_over().
func take(machine: Harrow) -> void:
	_machine = machine
	if Game.chapter == &"march" and Game.resume_state.is_empty():
		# Nobody has seen how it came here: let it stand ready to walk, one leg ahead.
		machine.start_at(machine.global_position, machine.walk.face_yaw)
	machine.thinking = false
	machine.brain.pilot.stop()
	machine.walk.hold = false
	driver = MachineDriver.new(machine)
	machine.driver = driver
	trigger = MachineTrigger.new(machine)
	trigger.changed.connect(func(state: Weapon) -> void: weapon_changed.emit(state))
	horn = MachineHorn.new(machine)
	horn.sounded.connect(func(_id: StringName) -> void: ability_changed.emit(&"horn"))
	powers = MachinePowers.new(machine, driver, light, shock)
	powers.changed.connect(func(id: StringName) -> void: ability_changed.emit(id))
	care = MachineCare.new(machine)
	global_position = machine.global_position


func _physics_process(delta: float) -> void:
	if _machine == null:
		view.film = MachineView.Film.RISE if Emergence.primary else MachineView.Film.NONE
		return
	global_position = _machine.global_position
	if not _awake and not _over:
		_wake_up(delta)
	var steers := is_in_control()
	var stick := Input.get_vector(&"machine_left", &"machine_right", &"machine_back", &"machine_forward") if steers else Vector2.ZERO
	driver.steer(stick.y, stick.x)
	_tick += 1
	if _tick % AIMS_EVERY == 0:
		var sight := view.get_sight()
		aim.look(sight[0], sight[1], _machine, delta * AIMS_EVERY)
		_shown = _place_to_light()
	driver.armed = trigger.is_open()
	driver.focus = aim.point if driver.armed else _shown
	trigger.advance(delta, aim.point)
	horn.advance(delta)
	powers.advance(delta)
	care.advance(delta)
	if _tick % 6 == 0:
		_tell_ready()


func _process(_delta: float) -> void:
	if powers:
		powers.show()


## Bell and lamps go after the gaze as long as the player looks somewhere, and from the crown all the
## time. Who looks into the distance has the ground lit as far as the lamps shine.
func _place_to_light() -> Vector3:
	if view.is_filmed() or view.untouched > LOOKS and view.get_mode() != &"eyes":
		return Vector3.INF
	var own := Vector3(_machine.walk.body.x, 0.0, _machine.walk.body.y)
	var off := (aim.point - own) * Vector3(1.0, 0.0, 1.0)
	if off.length() <= SHINES:
		return aim.point
	var to := own + off.limit_length(SHINES)
	to.y = Game.world.get_height(to.x, to.z)
	return to


func _unhandled_input(event: InputEvent) -> void:
	if _machine == null or not is_in_control():
		return
	# The engine makes a mouse out of every finger. The finger that changes from a gamepad to the glass
	# must not fire.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event.is_action_pressed(&"machine_fire"):
		trigger.press(aim.point)
	elif event.is_action_released(&"machine_fire"):
		trigger.release()
	elif event.is_action_pressed(&"machine_halt"):
		driver.halt()
	elif event.is_action_pressed(&"machine_horn"):
		_try(horn.sound())
	elif event.is_action_pressed(&"machine_signal"):
		horn.choose_next()
		ability_changed.emit(&"signal")
	elif event.is_action_pressed(&"machine_lamps"):
		switch_lamps()
	elif event.is_action_pressed(&"machine_scan"):
		_try(powers.start_scan())
	elif event.is_action_pressed(&"machine_stomp"):
		_try(powers.start_stomp(aim.point if not aim.in_the_sky else Vector3.INF))
	elif event.is_action_pressed(&"machine_stride"):
		_try(powers.toggle_strides())


## A dull knock for an order that cannot be carried out now.
func _try(done: bool) -> void:
	if not done:
		Sfx.play_ui(&"weapon_refused")


func switch_lamps() -> void:
	_machine.lamps.lit = not _machine.lamps.lit
	Sfx.play_3d(&"lamp_switch", _machine.shown.yoke.origin)
	ability_changed.emit(&"lamps")


## Say once when something is ready again.
func _tell_ready() -> void:
	for one in get_abilities():
		var id: StringName = one.id
		var ready: bool = one.ready
		if _said.get(id, true) != ready:
			_said[id] = ready
			ability_changed.emit(id)


# --- What everybody may ask (MachinePlayer) ------------------------------------------------------

func get_machine() -> Node3D:
	return _machine


func is_in_control() -> bool:
	return _machine != null and _awake and Game.is_in_session()


func get_speed() -> float:
	return driver.get_speed() if driver else 0.0


func get_eye_position() -> Vector3:
	return _machine.get_crown() if _machine else global_position + Vector3.UP * 2.0


func get_weapon_state() -> Weapon:
	return trigger.get_state() if trigger else Weapon.READY


func get_weapon_share() -> float:
	return trigger.get_share() if trigger else 1.0


func get_weapon_wait() -> float:
	return trigger.get_wait() if trigger else 0.0


## The point looked at. Where the ray ends instead, when something stands in its way or it is out.
func get_aim() -> Vector3:
	return aim.ends if aim.hindered or (trigger and trigger.is_open()) else aim.point


func is_aim_in_reach() -> bool:
	return _machine != null and aim.in_reach


func get_abilities() -> Array[Dictionary]:
	if _machine == null:
		return []
	var all: Array[Dictionary] = [
		{"id": &"horn", "action": &"machine_horn", "title": "Horn", "ready": horn.is_ready(), "active": horn.is_sounding(), "share": horn.get_share()},
		{"id": &"signal", "action": &"machine_signal", "title": horn.get_signal().title, "ready": true, "active": false, "share": 1.0},
		{"id": &"lamps", "action": &"machine_lamps", "title": "Lamps", "ready": true, "active": _machine.lamps.lit, "share": 1.0},
	]
	all.append_array(powers.get_entries())
	return all


func get_horn_signal() -> Dictionary:
	var one := horn.get_signal() if horn else MachineHorn.SIGNALS[0]
	return {"id": one.id, "title": one.title}


# --- Saved games ----------------------------------------------------------------------------------

func save_state() -> Dictionary:
	if _machine == null:
		return {}
	return {
		"machine": Game.machines.get_machines().find(_machine), "heading": driver.heading, "yaw": view.yaw, "pitch": view.pitch,
		"signal": horn.chosen, "lamps": _machine.lamps.lit, "taken": trigger.taken, "warned": horn.warned, "trodden": care.trodden,
		"powers": powers.save_state(),
	}


## The machines stand again already, in the order they had. One that is still on its way out of the
## ground arrives by itself later.
func load_state(state: Dictionary) -> void:
	var index: int = state.get("machine", -1)
	var machines := Game.machines.get_machines()
	if index < 0 or index >= machines.size():
		return
	if _machine != machines[index]:
		take(machines[index] as Harrow)
		_hand_over()
	_machine.thinking = false
	_machine.brain.pilot.stop()
	driver.take(state.get("heading", _machine.walk.face_yaw))
	view.yaw = state.get("yaw", driver.heading)
	view.pitch = state.get("pitch", view.calm_pitch)
	view.settle()
	horn.chosen = state.get("signal", 0)
	horn.warned = state.get("warned", 0)
	trigger.taken = state.get("taken", 0)
	care.trodden = state.get("trodden", 0)
	powers.load_state(state.get("powers", {}))
	_machine.lamps.lit = state.get("lamps", true)
