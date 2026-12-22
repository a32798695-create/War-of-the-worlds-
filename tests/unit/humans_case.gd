class_name HumansCase
extends TestCase
## Base for tests that need the people of the test ground.

var session: GameSession
var people: CrowdPopulation


func _start(on_test_ground := true) -> void:
	Game.chapter = &"free_roam"
	Game.on_test_ground = on_test_ground
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	people = Game.population as CrowdPopulation


func after_each() -> void:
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
		people._process(1.0 / 30.0)
		if step % 300 == 0:
			await get_tree().process_frame


func _check_sum(when: String) -> void:
	check_eq(people.get_active_count() + people.get_evacuated_count() + people.get_captured_count(), people.get_initial_count(), "nobody is lost " + when)
	var here := 0
	for i in people.crowd.count:
		if people.crowd.mode[i] != CrowdState.Mode.GONE:
			here += 1
	check_eq(here, people.get_active_count(), "as many people as are counted " + when)
