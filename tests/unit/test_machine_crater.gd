extends TestCase
## The pit the march starts from: the machine came out of the ground before the player takes it over.

var session: GameSession


func after_each() -> void:
	if is_instance_valid(session):
		session.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	session = null
	Emergence.reset()
	Game.mode = Game.Mode.HUMAN
	Game.set_phase(Game.Phase.MENU)
	Game.chapter = &"prologue"


func test_the_march_starts_beside_a_real_crater() -> void:
	Game.mode = Game.Mode.TRIPOD
	Game.chapter = &"march"
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	for n in 60:
		await get_tree().process_frame
	var event := Emergence.primary
	var world := Game.world as ValleyWorld
	var at := event.site.position
	check(world.get_height(at.x, at.z) < at.y - 5.0, "the crater is deep")
	check(world.scars.open_holes().is_empty(), "and closed")
