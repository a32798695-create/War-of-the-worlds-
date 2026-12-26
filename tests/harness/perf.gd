extends Node
## Measures main-thread cost while travelling through the running game.
## "frame" is wall time between frames without rendering, "process" and
## "physics" are the node callbacks alone.
## Use through tools/common/perf.sh. Script and physics times are meaningful in
## headless mode; draw statistics need shot.sh.
##
## "phone frame" is what one picture costs at 30 a second: one process and two
## physics steps. A phone's processor is about three times slower than the one
## this runs on, so keep it under SCRIPT_BUDGET_MS here.
##
## A camera flies along the roads. With --mode=tripod the player's machine walks instead, with
## everything that belongs to it.
##
## Options: --chapter=invasion --seconds=30 --speed=20 (metres per second)
##          --quality=0..3 (default 1, Medium)
##          --parts: also what every part of the game takes of it, --parts=Sfx: the same for the parts of one

const WARMUP_FRAMES := 60
const SCRIPT_BUDGET_MS := 4.0
## Ordinary memory of the whole game. Phones share it with the pictures, and one
## with 4 GB closes a game that takes about 1.2 GB together.
const MEMORY_BUDGET_MB := 480.0


## Timestamps the start or end of everyone else's processing.
class Marker:
	extends Node
	var process_at := 0
	var physics_at := 0

	func _init(first: bool) -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -1000000 if first else 1000000
		process_physics_priority = process_priority

	func _process(_delta: float) -> void:
		process_at = TestCase.work_clock()

	func _physics_process(_delta: float) -> void:
		physics_at = TestCase.work_clock()


## What lies between this one and the marker before it, frame by frame.
class Between:
	extends Node
	static var clock := 0
	var part := ""
	var process_ms := PackedFloat32Array()
	var physics_ms := PackedFloat32Array()

	func _init(of: String) -> void:
		part = of
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		var now := TestCase.work_clock()
		process_ms.append((now - clock) / 1000.0)
		clock = now

	func _physics_process(_delta: float) -> void:
		var now := TestCase.work_clock()
		physics_ms.append((now - clock) / 1000.0)
		clock = now


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


## Markers in the tree: nodes of equal rank work in the order of the tree, parents before their children.
func _mark_parts(session: Node, of: String) -> Array[Between]:
	var marks: Array[Between] = []
	var nodes := get_tree().root.get_children() + session.get_children()
	if of != "":
		var whole := get_tree().root.find_child(of, true, false)
		var before := Between.new("(before it)")
		whole.get_parent().add_child(before)
		whole.get_parent().move_child(before, whole.get_index())
		var own := Between.new("%s itself" % of)
		nodes = whole.get_children()
		whole.add_child(own)
		whole.move_child(own, 0)
		marks.append(own)
	for node: Node in nodes:
		if node == session:
			continue
		var before := Between.new("(between)")
		var after := Between.new("%s %s" % [node.name, node.get_class()])
		node.add_sibling(after)
		node.get_parent().add_child(before)
		node.get_parent().move_child(before, node.get_index())
		marks.append(after)
	return marks


func _ready_parts(marks: Array[Between]) -> void:
	for mark in marks:
		mark.process_ms.clear()
		mark.physics_ms.clear()


func _print_parts(marks: Array[Between]) -> void:
	marks.sort_custom(func(a: Between, b: Between) -> bool: return _cost(a) > _cost(b))
	for mark in marks:
		if _cost(mark) >= 0.01:
			print("PERF part %-28s %.2f ms a phone frame: process mean %.2f p95 %.2f, physics mean %.2f p95 %.2f" % [mark.part, _cost(mark),
				_mean(mark.process_ms), _top(mark.process_ms), _mean(mark.physics_ms), _top(mark.physics_ms)])


func _cost(mark: Between) -> float:
	return _mean(mark.process_ms) + 2.0 * _mean(mark.physics_ms)


func _mean(values: PackedFloat32Array) -> float:
	var total := 0.0
	for v in values:
		total += v
	return total / maxi(values.size(), 1)


func _top(values: PackedFloat32Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[int(sorted.size() * 0.95)]


func _run() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		options[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	Settings.set_quality(int(options.get("quality", "1")) as Settings.Quality)
	Game.chapter = StringName(options.get("chapter", "invasion"))
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	var walks := Game.player as MachinePlayer
	var rider: Camera3D
	if walks:
		var latest := Time.get_ticks_msec() + 120000
		while not walks.is_in_control() and Time.get_ticks_msec() < latest:
			await get_tree().process_frame
		Input.action_press(&"machine_forward")
	else:
		rider = Camera3D.new()
		get_tree().root.add_child(rider)
		rider.make_current()
		for service: Node in [Game.world, Game.population, Game.machines, Game.weather, Game.interiors, Game.vehicles]:
			service.call(&"set_focus", rider)
	var route := _route()
	var speed := float(options.get("speed", "20"))
	var seconds := float(options.get("seconds", "30"))
	var first := Marker.new(true)
	var last := Marker.new(false)
	get_tree().root.add_child(first)
	get_tree().root.add_child(last)
	var marks: Array[Between] = []
	if options.has("parts"):
		marks = _mark_parts(session, options["parts"] if options["parts"] != "--parts" else "")
	var frame_ms := PackedFloat32Array()
	var process_ms := PackedFloat32Array()
	var physics_ms := PackedFloat32Array()
	var travelled := 0.0
	var previous := TestCase.work_clock()
	for i in WARMUP_FRAMES + int(seconds * 60.0):
		travelled += speed / 60.0
		if rider:
			var at := _along(route, travelled)
			at.y = Game.world.get_floor_height(at.x, at.z) + 1.7
			rider.global_position = at
		await get_tree().process_frame
		var now := TestCase.work_clock()
		if i == WARMUP_FRAMES:
			_ready_parts(marks)
		if i >= WARMUP_FRAMES:
			frame_ms.append((now - previous) / 1000.0)
			process_ms.append(maxi(last.process_at - first.process_at, 0) / 1000.0)
			physics_ms.append(maxi(last.physics_at - first.physics_at, 0) / 1000.0)
		previous = now
	_print_stats("frame", frame_ms)
	_print_stats("process", process_ms)
	_print_stats("physics", physics_ms)
	var phone_ms := PackedFloat32Array()
	for i in process_ms.size():
		phone_ms.append(process_ms[i] + physics_ms[i] * 2.0)
	_print_stats("phone frame", phone_ms)
	_print_parts(marks)
	phone_ms.sort()
	var usual := phone_ms[int(phone_ms.size() * 0.95)]
	print("PERF %s: 95 of 100 phone frames stay under %.2f ms, budget %.1f ms" % [
		"within budget" if usual <= SCRIPT_BUDGET_MS else "OVER", usual, SCRIPT_BUDGET_MS])
	var memory := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	print("PERF %s: %d MB of memory, budget %d MB" % ["within budget" if memory <= MEMORY_BUDGET_MB else "OVER", memory, MEMORY_BUDGET_MB])
	print("PERF nodes %d  objects %d  orphans %d" % [
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	get_tree().quit()


func _route() -> PackedVector3Array:
	var stops := Game.world.get_settlements()
	if stops.size() < 2:
		return PackedVector3Array([Vector3(-150, 0, 60), Vector3(150, 0, 60)])
	return Game.world.find_road_path(stops[0].center, stops[1].center)


func _along(route: PackedVector3Array, distance: float) -> Vector3:
	var left := distance
	for i in range(1, route.size()):
		var length := route[i - 1].distance_to(route[i])
		if left <= length and length > 0.0:
			return route[i - 1].lerp(route[i], left / length)
		left -= length
	return route[route.size() - 1]


func _print_stats(label: String, values: PackedFloat32Array) -> void:
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for v: float in values:
		total += v
	print("PERF %-11s mean %.2f ms  median %.2f  p95 %.2f  p99 %.2f  worst %.2f  over 8 ms: %d of %d" % [
		label, total / values.size(), sorted[sorted.size() / 2], sorted[int(sorted.size() * 0.95)],
		sorted[int(sorted.size() * 0.99)], sorted[-1], sorted.size() - sorted.bsearch(8.0), sorted.size()])
