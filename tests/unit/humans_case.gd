class_name HumansCase
extends TestCase
## Base for tests that need the people of the test ground.

class FakeMachines extends MachineProvider:
	var machine := Node3D.new()

	func _init() -> void:
		add_child(machine)

	func get_machines() -> Array[Node3D]:
		return [machine]

	func get_nearest(_position: Vector3) -> Node3D:
		return machine


var session: GameSession
var people: CrowdPopulation
## Microseconds the crowd took since these were last set to 0, the longest single step, and the steps.
var spent := 0
var slowest := 0
var steps := 0
var _real: MachineProvider


func _start(on_test_ground := true) -> void:
	Game.chapter = &"free_roam"
	Game.on_test_ground = on_test_ground
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	people = Game.population as CrowdPopulation


func after_each() -> void:
	if _real != null:
		Game.machines.queue_free()
		Game.machines = _real
		_real = null
	if is_instance_valid(session):
		session.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	session = null
	people = null
	Game.on_test_ground = false
	Game.set_phase(Game.Phase.MENU)
	Game.chapter = &"prologue"


## Let the crowd live without waiting for pictures.
func _live(seconds: float) -> void:
	for step in int(seconds * 30.0):
		var before := Time.get_ticks_usec()
		people._process(1.0 / 30.0)
		var took := Time.get_ticks_usec() - before
		spent += took
		slowest = maxi(slowest, took)
		steps += 1
		if step % 300 == 0:
			await get_tree().process_frame


func _check_sum(when: String) -> void:
	check_eq(people.get_active_count() + people.get_evacuated_count() + people.get_captured_count(), people.get_initial_count(), "nobody is lost " + when)
	var here := 0
	for i in people.crowd.count:
		if people.crowd.mode[i] != CrowdState.Mode.GONE:
			here += 1
	check_eq(here, people.get_active_count(), "as many people as are counted " + when)


func _send_machine(at: Vector3) -> FakeMachines:
	_real = Game.machines
	var fake := FakeMachines.new()
	add_child(fake)
	fake.machine.global_position = at
	Game.machines = fake
	return fake
