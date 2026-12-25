class_name MachineDirector
extends MachineProvider
## Owns every machine: brings them into the world, spreads their update cost, keeps
## them apart, carries noises and calls between them, and answers how dangerous a
## point is.

const HARROW := preload("res://scenes/tripod/harrow.tscn")
const EMERGENCE := preload("res://scenes/tripod/emergence.tscn")

## Distances from the viewer where machines drop to the cheaper tiers.
@export var middle_distance := 150.0
@export var far_distance := 800.0
## Lamps of this many machines are true light sources: a phone lights one mesh
## with eight spot lights at most.
@export var lit_machines := 2
@export var lit_distance := 420.0
## A call of one machine is answered by the others within this distance.
@export var call_distance := 1900.0

@onready var fx := $MachineFx as MachineFx

var _machines: Array[Node3D] = []
## Emergences by the id of their event. They stay as the crater they leave.
var _emergences: Dictionary[int, MachineEmergence] = {}
var _nav := MachineNav.new()
var _focus: Node3D
var _sun: DirectionalLight3D
var _next_seed := 7
var _share_due := 0.0


func _ready() -> void:
	Events.emergence_started.connect(_on_emergence_started)
	Events.emergence_phase_changed.connect(_on_emergence_phase_changed)
	Events.alarm_raised.connect(func(at: Vector3, radius: float, level: float) -> void: _spread_noise(at, 0.35 * level + radius / 900.0))
	Events.player_flare_landed.connect(func(at: Vector3, _duration: float) -> void: _spread_noise(at, 1.3))
	Events.player_rallied.connect(func(at: Vector3, _radius: float) -> void: _spread_noise(at, 0.7))
	Events.player_captured.connect(func(_by: Node3D) -> void: _on_player_captured())
	Events.building_fell.connect(fx.collapse)


func _exit_tree() -> void:
	_nav.close()


func prepare() -> void:
	# The map is drawn while the rest of the game loads. It reads the terrain, so it
	# has to be finished before anything breaks the ground: see finish_map().
	_nav.build(Game.world)


## To be called before the terrain changes for the first time. Waits only when a
## session begins with machines already standing.
func finish_map() -> void:
	_nav.finish_build()


## The map the machines walk by.
func get_nav() -> MachineNav:
	return _nav


func get_machines() -> Array[Node3D]:
	return _machines


func get_nearest(at: Vector3) -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for machine: Node3D in _machines:
		var d := machine.global_position.distance_squared_to(at)
		if d < best_distance:
			best_distance = d
			best = machine
	return best


func spawn_machine(at: Vector3, yaw := 0.0) -> Node3D:
	finish_map()
	var machine := _create()
	machine.start_at(at, yaw)
	_add(machine)
	return machine


func _on_emergence_started(event: EmergenceEvent) -> void:
	var emergence := EMERGENCE.instantiate() as MachineEmergence
	emergence.name = "Emergence%d" % event.id
	emergence.event = event
	emergence.fx = fx
	emergence.machine = _create()
	emergence.machine.visible = false
	emergence.stood_up.connect(_on_stood_up)
	_emergences[event.id] = emergence
	add_child(emergence)


func _on_emergence_phase_changed(event: EmergenceEvent, phase: EmergenceEvent.Phase, _previous: EmergenceEvent.Phase) -> void:
	var emergence: MachineEmergence = _emergences.get(event.id)
	if emergence == null:
		return
	if phase >= EmergenceEvent.Phase.LIGHTNING:
		finish_map()
	if phase == EmergenceEvent.Phase.COMPLETE:
		emergence.finish()
	elif phase == EmergenceEvent.Phase.CANCELLED:
		_emergences.erase(event.id)
		emergence.machine.queue_free()
		emergence.queue_free()


## What stands for an event here, or null.
func get_emergence(event: EmergenceEvent) -> MachineEmergence:
	return _emergences.get(event.id)


func _on_stood_up(machine: Harrow, lived: bool) -> void:
	_add(machine)
	machine.brain.awaken(lived)


func _add(machine: Harrow) -> void:
	_machines.append(machine)
	machine.brain.called.connect(func(at: Vector3) -> void: _pass_on_call(machine, at))
	Events.machine_spawned.emit(machine)


## Everyone in earshot comes to look, except those already busy.
func _pass_on_call(caller: Harrow, at: Vector3) -> void:
	for machine: Harrow in _machines:
		if machine != caller and machine.global_position.distance_to(at) < call_distance:
			machine.brain.answer(at)


func _spread_noise(at: Vector3, loudness: float) -> void:
	for machine: Harrow in _machines:
		machine.brain.senses.hear(at, loudness, machine.global_position)


func _on_player_captured() -> void:
	for machine: Harrow in _machines:
		machine.brain.forget_player()


## Danger at a point: how close a machine is, and how much it cares.
func get_threat_at(at: Vector3) -> float:
	var worst := 0.0
	for machine: Harrow in _machines:
		var d := Vector2(machine.global_position.x - at.x, machine.global_position.z - at.z).length()
		if d > 420.0:
			continue
		var near := 1.0 - d / 420.0
		var threat := near * near * lerpf(0.62, 1.0, machine.brain.get_agitation())
		if machine.brain.weapon.is_busy():
			var impact := machine.brain.weapon.impact if machine.brain.weapon.phase == HarrowWeapon.Phase.FIRE else machine.brain.weapon.target
			threat = maxf(threat, 0.95 * smoothstep(90.0, 12.0, impact.distance_to(at)))
		worst = maxf(worst, threat)
	for emergence: MachineEmergence in _emergences.values():
		# The ground itself is dangerous while it opens.
		var shown := emergence.get_shown_seconds()
		if shown > -20.0 and shown < HarrowRise.SECONDS:
			var d := Vector2(emergence.global_position.x - at.x, emergence.global_position.z - at.z).length()
			worst = maxf(worst, smoothstep(230.0, 25.0, d) * smoothstep(-20.0, 20.0, shown) * 0.85)
	return worst


func set_focus(node: Node3D) -> void:
	_focus = node


func _create() -> Harrow:
	var machine := HARROW.instantiate() as Harrow
	machine.fx = fx
	machine.nav = _nav
	machine.seed_value = _next_seed
	machine.name = "Harrow%d" % _next_seed
	_next_seed += 13
	add_child(machine)
	return machine


func _physics_process(delta: float) -> void:
	_nav.poll()
	_share_due -= delta
	if _share_due > 0.0:
		return
	_share_due = 0.5
	# Tell every machine where the others are and where they want to go.
	for machine: Harrow in _machines:
		var at := PackedVector2Array()
		var claims := PackedVector2Array()
		for other: Harrow in _machines:
			if other != machine:
				at.append(other.walk.body)
				if other.brain.pilot.goal != Vector2.INF:
					claims.append(other.brain.pilot.goal)
		machine.brain.pilot.others = at
		machine.brain.haunts.claims = claims


## What every machine is doing, in the order they came.
func save_state() -> Dictionary:
	var list: Array[Dictionary] = []
	for machine: Harrow in _machines:
		var data := machine.brain.save()
		data["at"] = machine.global_position
		data["yaw"] = machine.walk.yaw
		data["face"] = machine.walk.face_yaw
		list.append(data)
	return {"machines": list}


## The machines of finished events already stand at their sites, in this order.
func load_state(state: Dictionary) -> void:
	var list: Array = state.get("machines", [])
	for i in list.size():
		var data: Dictionary = list[i]
		var at: Vector3 = data["at"]
		var machine: Harrow = _machines[i] if i < _machines.size() else null
		if machine == null:
			machine = spawn_machine(at, data["yaw"])
		else:
			machine.start_at(at, data["yaw"])
		machine.walk.face_yaw = data.get("face", data["yaw"])
		machine.brain.restore(data)


## The sky belongs to another scene; its light is found once and asked every frame.
func _follow_sun() -> void:
	if not is_instance_valid(_sun) and Game.weather and Engine.get_process_frames() % 30 == 0:
		var lights := Game.weather.find_children("*", "DirectionalLight3D", true, false)
		_sun = lights[0] if not lights.is_empty() else null
	if is_instance_valid(_sun):
		var air := get_viewport().find_world_3d().environment
		MachineShade.follow(_sun, Game.weather.get_darkness(), air.fog_density if air else 0.0)


func _process(_delta: float) -> void:
	var eye := Game.get_focus_position()
	var lit := 0
	_follow_sun()
	for machine: Harrow in _machines:
		var d := eye.distance_to(machine.global_position + Vector3.UP * 25.0)
		# The player's own machine is always the one that matters, wherever the camera is.
		var own := machine.driver is MachineDriver
		machine.real_lamps = own or d < lit_distance and lit < lit_machines
		if machine.real_lamps:
			lit += 1
		machine.tier = Harrow.Tier.NEAR if own or d < middle_distance else (Harrow.Tier.MIDDLE if d < far_distance else Harrow.Tier.FAR)
		machine.model.update_lod(eye)
		machine.model.shade.update(d)
