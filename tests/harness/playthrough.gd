extends Node
## Plays the story from the first gauge to the road out, the way a person does:
## it presses the actions, looks where it walks, goes round what stands in the
## way and does what the current goal asks. Reports every place where it got
## stuck. Use through tools/common/playthrough.sh.
##
## Options: --speed=10 (game speed), --chapter=prologue, --limit=40 (minutes);
## with a screen also --pictures=/abs/folder --every=20 (seconds of play), see
## tools/common/storyboard.sh. --watch=130 stays so many metres from the green
## with a free view of it until the machine stands, instead of keeping away;
## --linger=40 stands still for so many seconds after that, so that it gets caught.
## --view=eyes looks through the eyes instead of from behind.

const TURN_RATE := 5.0
## Directions tried around the wanted one, in radians.
const FAN: Array[float] = [0.0, 0.3, -0.3, 0.6, -0.6, 1.0, -1.0, 1.5, -1.5, 2.1, -2.1, 2.7, -2.7]
const LOOK_AHEAD := 3.2
## World, props, vegetation and posts: all that stops the player.
const SOLID := 1 | 2 | 64 | 512
const SAFE_DISTANCE := 320.0
## Seconds after the light has taken the player until he presses the button on the page.
const ANSWER_AFTER := 6.0

var _player: PlayerBody
var _story: StoryDirector
var _clock := 0.0
var _limit := 40.0 * 60.0
var _goal: StringName = &"-"
var _side := 1.0
var _heading := 0.0
var _probe := 0.0
var _stuck: PackedVector3Array = []
## So many points at the start of the route lead between fences and need care.
var _narrow := 0
var _gave_up := 0
var _taken := 0
## When to answer the page that follows, and whether the player was put elsewhere since the
## route was made.
var _answer_at := INF
var _moved := false
var _feeler := PhysicsShapeQueryParameters3D.new()
## Folder for pictures of what the player sees, "" for none.
var _pictures := ""
var _every := 20.0
var _next_picture := 3.0
var _next_empty := 0.0
## Metres from the event at which to stand and watch it, 0 to keep away as the story asks.
var _watch := 0.0
var _watching := false
## Seconds to stand still once the machine has risen.
var _linger := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var ball := SphereShape3D.new()
	ball.radius = 0.42
	_feeler.shape = ball
	_feeler.collision_mask = SOLID
	_run.call_deferred()


func _run() -> void:
	var speed := 10.0
	# What a tool sets is nobody's own choice.
	Settings.path = "user://tool_settings.cfg"
	Game.mode = Game.Mode.HUMAN
	Game.chapter = &"prologue"
	Settings.set_value(&"gameplay", &"human_view", 0)
	for argument: String in OS.get_cmdline_user_args():
		var value := argument.get_slice("=", 1)
		if argument.begins_with("--speed="):
			speed = float(value)
		elif argument.begins_with("--chapter="):
			Game.chapter = StringName(value)
		elif argument.begins_with("--limit="):
			_limit = float(value) * 60.0
		elif argument == "--view=eyes":
			Settings.set_value(&"gameplay", &"human_view", 1)
		elif argument.begins_with("--every="):
			_every = float(value)
		elif argument.begins_with("--watch="):
			_watch = float(value)
		elif argument.begins_with("--linger="):
			_linger = float(value)
		elif argument.begins_with("--pictures=") and DisplayServer.get_name() != "headless":
			_pictures = value
	if not _pictures.is_empty():
		DirAccess.make_dir_recursive_absolute(_pictures)
		Settings.set_quality(Settings.Quality.MEDIUM)
		Settings.set_value(&"graphics", &"auto_resolution", false)
		await ViewPoint.first_frame(self)
		ViewPoint.draw(false)
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	Engine.time_scale = speed
	Engine.max_physics_steps_per_frame = 64
	await get_tree().physics_frame
	_player = Game.player as PlayerBody
	_story = get_tree().get_first_node_in_group(&"story") as StoryDirector
	_heading = _player.view.yaw
	Events.player_captured.connect(func(_by: Node3D) -> void:
		_taken += 1
		_answer_at = _clock + ANSWER_AFTER
		_say("taken at %s" % _player.global_position.snapped(Vector3.ONE)))
	while Game.is_in_session() and _clock < _limit:
		if _story.goal != _goal:
			_goal = _story.goal
			_say("goal %s" % (_goal if _goal else &"(none)"))
		await _pursue(_goal)
	_let_go()
	_verdict()


## Do what the goal asks until it is done or changes.
func _pursue(goal: StringName) -> void:
	var changed := func() -> bool: return _story.goal != goal or not Game.is_in_session()
	match goal:
		&"readings":
			for gauge: StoryGauge in _nearest_first(_story.gauges):
				if not gauge.is_done():
					if await _walk_to(gauge.global_position, 1.7, false, changed):
						await _use(gauge, gauge.is_done)
						_say("read %s" % gauge.place)
					return
			await _stand(1.0)
		&"green":
			if await _walk_to(_story.centre(), 24.0, false, changed):
				await _stand(5.0)
		&"leave":
			if _linger > 0.0:
				await _stand(_linger)
				_linger = 0.0
			var way: StoryExit = _nearest_first(_story.exits)[0]
			if await _walk_to(way.global_position, 2.2, true, changed):
				await _use(way, func() -> bool: return not Game.is_in_session())
		&"warn", &"clear", &"away", &"quiet", &"run":
			if _watch > 0.0 and Emergence.primary != null:
				if not _watching:
					ViewPoint.stand(_watch)
				_watching = true
				await _stand(1.0)
				return
			_watching = false
			if _flat(_player.global_position, _story.centre()) < SAFE_DISTANCE - 20.0:
				await _walk_to(_safe_place(), 6.0, true, changed)
			await _stand(1.0)
		_:
			await _stand(1.0)


## A point on the way to the nearest road out, far enough from the green.
func _safe_place() -> Vector3:
	var way: StoryExit = _nearest_first(_story.exits)[0]
	for point in Game.world.find_road_path(_player.global_position, way.global_position):
		if _flat(point, _story.centre()) > SAFE_DISTANCE:
			return point
	return way.global_position


# --- Walking --------------------------------------------------------------------

## Returns whether the place was reached; false when `until` became true or there
## was no way.
func _walk_to(place: Vector3, near: float, hurry: bool, until: Callable) -> bool:
	var route := _route(place)
	var next := 0
	var best := INF
	var idle := 0.0
	var tries := 0
	while not until.call() and _clock < _limit:
		if _answer_at != INF:
			_let_go()
			idle = 0.0
			await _step()
			continue
		if _moved:
			_moved = false
			route = _route(place)
			next = 0
			best = INF
		var here := _player.global_position
		if _flat(here, place) <= near:
			_let_go()
			return true
		while next < route.size() - 1 and _flat(here, route[next]) < (0.9 if next < _narrow else 3.5):
			next += 1
		var left := _flat(here, route[next])
		for i in range(next + 1, route.size()):
			left += _flat(route[i - 1], route[i])
		var delta := get_physics_process_delta_time()
		if left < best - 0.8:
			best = left
			idle = 0.0
		else:
			idle += delta
		if idle > 14.0:
			idle = 0.0
			tries += 1
			_stuck.append(here)
			_say("stuck at %s, %.0f m to go" % [here.snapped(Vector3.ONE * 0.1), left])
			if tries >= 6:
				_gave_up += 1
				_say("gave up on the way to %s" % place.snapped(Vector3.ONE * 0.1))
				await _stand(5.0)
				return false
			# Do what people do: walk somewhere else first, then try again.
			_side = -_side
			await _wander(3.0 + tries, until)
			route = _route(place)
			next = 0
			best = INF
			continue
		_steer(route[next], delta)
		_press(hurry)
		await _step()
	_let_go()
	return false


func _route(place: Vector3) -> PackedVector3Array:
	var here := _player.global_position
	var straight := _flat(here, place)
	_narrow = 0
	if straight < 45.0:
		return _around(here, place)
	var road := Game.world.find_road_path(here, place)
	var first := 0
	# Join the road at its nearest point instead of walking back to its start.
	for i in road.size():
		if _flat(here, road[i]) < _flat(here, road[first]):
			first = i
	var length := 0.0
	for i in range(first + 1, road.size()):
		length += _flat(road[i - 1], road[i])
	# Nobody follows a road that goes far round.
	if road.is_empty() or length + _flat(here, road[first]) > straight * 2.2:
		return PackedVector3Array([place])
	var out := _around(here, road[first])
	out.append_array(road.slice(first + 1))
	out.append(place)
	return out


## The way to a near place as somebody goes who sees the houses and fences. Only
## settlements have a walking map; elsewhere it is a straight line.
func _around(here: Vector3, place: Vector3) -> PackedVector3Array:
	var map := _player.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		var path := NavigationServer3D.map_get_path(map, here, place, true)
		if path.size() > 1 and _flat(path[0], here) < 3.0 and _flat(path[-1], place) < 4.0:
			_narrow = path.size() - 2
			return path.slice(1)
	return PackedVector3Array([place])


func _steer(at: Vector3, delta: float) -> void:
	var here := _player.global_position
	var wanted := atan2(here.x - at.x, here.z - at.z)
	_probe -= delta
	if _probe <= 0.0:
		_probe = 0.12
		_heading = _free_heading(wanted)
	_player.view.yaw = rotate_toward(_player.view.yaw, _heading, TURN_RATE * delta)
	_player.view.pitch = move_toward(_player.view.pitch, 0.0, delta * 2.0)


## The direction closest to the wanted one in which there is room to walk.
func _free_heading(wanted: float) -> float:
	var space := _player.get_world_3d().direct_space_state
	var best := wanted
	var lowest := INF
	_feeler.transform = Transform3D(Basis.IDENTITY, _player.global_position + Vector3.UP * 1.0)
	_feeler.exclude = [_player.get_rid()]
	for turn: float in FAN:
		var yaw := wanted + turn
		var way := Vector3(-sin(yaw), 0.0, -cos(yaw))
		_feeler.motion = way * LOOK_AHEAD
		var room: float = space.cast_motion(_feeler)[0]
		for part: float in [0.4, 1.0]:
			var ahead := _player.global_position + way * LOOK_AHEAD * part
			if Game.world.get_water_depth(ahead.x, ahead.z) > 0.8 and absf(Game.world.get_floor_height(ahead.x, ahead.z) - Game.world.get_height(ahead.x, ahead.z)) < 0.3:
				room = minf(room, part * 0.5)
		var cost := absf(turn) + (1.0 - room) * 3.4 + (0.0 if turn * _side >= 0.0 else 0.12)
		if cost < lowest:
			lowest = cost
			best = yaw
	if absf(angle_difference(best, wanted)) > 0.5:
		_side = signf(angle_difference(wanted, best))
	return best


func _wander(seconds: float, until: Callable) -> void:
	var aside := _player.view.yaw + _side * randf_range(1.2, 2.4)
	var goal := _player.global_position + Vector3(-sin(aside), 0.0, -cos(aside)) * 60.0
	var ends := _clock + seconds
	while _clock < ends and not until.call():
		_steer(goal, get_physics_process_delta_time())
		_press(false)
		await _step()


func _press(hurry: bool) -> void:
	Input.action_press(&"move_forward")
	if hurry and not _player.winded and _player.stamina > 0.15:
		Input.action_press(&"sprint")
	elif _player.stamina < 0.12 or not hurry:
		Input.action_release(&"sprint")


func _let_go() -> void:
	for action: StringName in [&"move_forward", &"sprint", &"interact"]:
		Input.action_release(action)


# --- Everything else ------------------------------------------------------------

## Look at a thing and hold the button until it is done.
func _use(thing: Node3D, done: Callable) -> void:
	var ends := _clock + 15.0
	while not done.call() and _clock < ends:
		var away := thing.global_position + Vector3.UP * 0.5 - _player.view.global_position
		_player.view.yaw = rotate_toward(_player.view.yaw, atan2(-away.x, -away.z), TURN_RATE * get_physics_process_delta_time())
		_player.view.pitch = asin(clampf(away.normalized().y, -1.0, 1.0))
		Input.action_press(&"interact")
		await _step()
	Input.action_release(&"interact")
	if not done.call():
		_gave_up += 1
		_say("could not use %s at %s" % [thing.name, thing.global_position.snapped(Vector3.ONE * 0.1)])
	await _stand(0.5)


func _stand(seconds: float) -> void:
	_let_go()
	var ends := _clock + seconds
	while _clock < ends and Game.is_in_session():
		await _step()


func _step() -> void:
	await get_tree().physics_frame
	_clock += get_physics_process_delta_time()
	if _clock >= _answer_at:
		_answer_at = INF
		_go_on()
	if _watching and Emergence.primary != null and Emergence.primary.is_running():
		ViewPoint.face("event", 12.0 + 14.0 * Emergence.primary.get_rise_progress())
	if _pictures.is_empty():
		return
	if _clock >= _next_picture:
		_next_picture = _clock + _every
		await _keep_picture()
	elif _clock >= _next_empty:
		_next_empty = _clock + 1.0
		await ViewPoint.draw_empty()


## Press the button that lets the player go on, on the page as it stands on the screen.
func _go_on() -> void:
	for entry: UiEntry in get_tree().root.find_children("*", "UiEntry", true, false):
		if entry.is_visible_in_tree() and entry.caption.begins_with("Go on from"):
			entry.pressed.emit()
			_moved = true
			_say("went on from %s" % _player.global_position.snapped(Vector3.ONE))
			return
	_gave_up += 1
	_say("no way to go on after being taken")


## What the player sees at this moment, with everything that is on the screen.
func _keep_picture() -> void:
	var speed := Engine.time_scale
	Engine.time_scale = 1.0
	ViewPoint.draw(true)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0
	var memory := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	ViewPoint.draw(false)
	Engine.time_scale = speed
	image.save_jpg("%s/%02d%02d.jpg" % [_pictures, int(_clock) / 60, int(_clock) % 60], 0.92)
	_say("picture at %s, %d draws, %.2f M triangles, %.0f MB  %s; %s" % [_player.global_position.snapped(Vector3.ONE) if is_instance_valid(_player) else Vector3.ZERO,
		draws, triangles, memory, PhoneBudget.verdict(Settings.Quality.MEDIUM, draws, triangles, memory), ViewPoint.company(get_viewport().get_camera_3d())])


func _nearest_first(things: Array) -> Array:
	var from := _player.global_position
	var sorted := things.duplicate()
	sorted.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _flat(a.global_position, from) < _flat(b.global_position, from))
	return sorted


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _say(text: String) -> void:
	print("PLAY %02d:%02d  %-10s %s" % [int(_clock) / 60, int(_clock) % 60, Game.Phase.keys()[Game.phase], text])


func _verdict() -> void:
	var good := Game.outcome == &"escaped" and _gave_up == 0
	print("PLAY %s: %s after %d:%02d, %.1f km on foot, %d of %d readings, stuck %d times, gave up %d times, taken %d times" % [
		"ok" if good else "FAILED", Game.outcome if Game.outcome else &"not finished", int(_clock) / 60, int(_clock) % 60,
		_player.travelled / 1000.0 if is_instance_valid(_player) else 0.0, _story.record.readings, _story.record.readings_total,
		_stuck.size(), _gave_up, _taken])
	get_tree().quit(0 if good else 1)
