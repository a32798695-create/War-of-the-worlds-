class_name AtmosphereCase
extends TestCase
## Base for tests that need a running session with a player in it.

var session: GameSession
var player: PlayerBody

var _held: Array[StringName] = []


## Build a session in a chapter and wait until it can be played.
func start(chapter: StringName) -> void:
	Game.chapter = chapter
	Game.outcome = &""
	Game.stats = {}
	# Pausing the app saves the settings; not into those of whoever runs this.
	Settings.path = "user://test_settings.cfg"
	# Stairs, ponds and distances in these tests are those of the test ground.
	Game.on_test_ground = true
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	player = Game.player as PlayerBody
	await wait_physics(2)


func stop() -> void:
	for action: StringName in _held:
		Input.action_release(action)
	_held.clear()
	get_tree().paused = false
	if is_instance_valid(session):
		session.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	session = null
	player = null
	Game.on_test_ground = false
	DirAccess.remove_absolute(Settings.path)
	Settings.path = Settings.PATH
	Game.set_phase(Game.Phase.MENU)
	Game.chapter = &"prologue"
	Game.outcome = &""


func hold(action: StringName, on := true) -> void:
	if on:
		Input.action_press(action)
		_held.append(action)
	else:
		Input.action_release(action)
		_held.erase(action)


## A key press as the interface sees it.
func tap(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame


func seconds(amount: float) -> void:
	await wait_physics(ceili(amount * Engine.physics_ticks_per_second))


## The things of the story, as Object calls so a missing one fails the test only.
func story() -> StoryDirector:
	return session.get_node(^"StoryDirector") as StoryDirector


func hud() -> UiHud:
	return session.get_node(^"Hud") as UiHud


## The screen of whoever is played, person or machine.
func screen() -> UiGameHud:
	return session.get_node(^"Hud") as UiGameHud
