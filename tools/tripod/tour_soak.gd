extends RefCounted
## A restless hand on the machine: from place to place through the whole valley, with ray, horn,
## stomp, strides, scan, lamps and every view on the way. One line for every minute, and in the end
## whether anything has grown, got stuck or lost.

## Where it goes, round and round.
const ROUTE: Array[Vector3] = [Vector3(0, 0, 600), Vector3(1400, 0, 500), Vector3(2720, 0, 250), Vector3(1500, 0, -700), Vector3(-300, 0, -500), Vector3(-900, 0, 900)]
## Seconds between two uses of each button.
const HABITS: Dictionary[StringName, float] = {
	&"machine_horn": 23.0, &"machine_signal": 31.0, &"machine_scan": 37.0, &"machine_stomp": 41.0, &"machine_lamps": 53.0,
}
const RAY_EVERY := 19.0
const VIEW_EVERY := 47.0
## How much more there may be at the end than in the beginning, MB and a share.
const MORE_MEMORY := 12.0
const MORE_NODES := 1.25

var _tour: MachineTour
var _due: Dictionary[StringName, float] = {}
var _lost := 0.0
var _stood := 0.0
var _longest := 0.0
var _last := Vector2.ZERO
var _shots := 0
var _fell := 0


func _init(tour: MachineTour) -> void:
	_tour = tour


func play(minutes: float) -> void:
	var from := _tour.clock
	var stop := 0
	var report := 0.0
	var nodes := 0
	# The valley comes and goes in pieces, so only the least of each third says something.
	var least: Array[float] = [INF, INF, INF]
	for habit in HABITS:
		_due[habit] = HABITS[habit] * 0.5
	_due[&"ray"] = 11.0
	_due[&"view"] = VIEW_EVERY
	_last = _tour.machine.walk.body
	Events.machine_weapon_fired.connect(func(_m: Node3D, _from: Vector3, _to: Vector3) -> void: _shots += 1)
	Events.building_fell.connect(func(_place: Transform3D, _size: Vector3, _burnt: float) -> void: _fell += 1)
	while _tour.clock - from < minutes * 60.0:
		var now := _tour.clock - from
		if await _tour.walk_to(ROUTE[stop % ROUTE.size()], 90.0, 2.0, true):
			stop += 1
		await _use_things(now)
		_watch(_tour.clock - from - now)
		var third := clampi(int(now / (minutes * 20.0)), 0, 2)
		least[third] = minf(least[third], Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
		if now >= report:
			report += 60.0
			_tell(now, stop)
			if now < minutes * 60.0 * 0.2 + 60.0:
				nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_tour.let_go()
	_tour.expect(least[2] - least[0] < MORE_MEMORY, "least memory in each third: %.0f, %.0f, %.0f MB" % least)
	var now_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_tour.expect(now_nodes < nodes * MORE_NODES, "%d nodes, %d at the beginning" % [now_nodes, nodes])
	_tour.expect(_longest < 40.0, "it never stood longer than %.0f s" % _longest)
	_tour.expect(_lost == 0.0, "and was always where a machine can be")
	_tour.expect(stop >= int(minutes / 4.0), "%d places reached" % stop)
	_tour.expect(_shots > minutes, "the ray broke out %d times" % _shots)


func _use_things(now: float) -> void:
	for habit in HABITS:
		if now >= _due[habit]:
			_due[habit] = now + HABITS[habit]
			await _tour.tap(habit)
	if now >= _due[&"ray"]:
		_due[&"ray"] = now + RAY_EVERY
		_tour.look(randf_range(-0.8, 0.8), -0.3, 0.5)
		_tour.press(&"machine_fire")
		await _tour.wait(5.0)
		_tour.release(&"machine_fire")
	if now >= _due[&"view"]:
		_due[&"view"] = now + VIEW_EVERY
		await _tour.tap(&"camera_mode")


func _watch(seconds: float) -> void:
	var at := _tour.machine.walk.body
	var ground := Game.world.get_height(at.x, at.y)
	var high := _tour.machine.shown.yoke.origin.y - ground
	if not _tour.machine.global_position.is_finite() or high < 12.0 or high > 90.0:
		_lost += seconds
		_tour.say("lost at %s, the yoke %.0f m over the ground" % [at, high])
	if at.distance_to(_last) > 12.0:
		_last = at
		_stood = 0.0
	else:
		_stood += seconds
		_longest = maxf(_longest, _stood)


func _tell(now: float, stop: int) -> void:
	var at := _tour.machine.walk.body
	_tour.say("minute %2d  at (%.0f, %.0f) on the way to place %d  people %d  evacuated %d  taken %d  shots %d  houses down %d, %d of them trodden  machines %d  memory %.0f MB  nodes %d  objects %d" % [
		int(now / 60.0), at.x, at.y, stop, Game.population.get_active_count(), Game.population.get_evacuated_count(), _tour.will.trigger.taken,
		_shots, _fell, _tour.will.care.trodden, Game.machines.get_machines().size(), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT))])
