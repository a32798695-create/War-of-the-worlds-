class_name MachineCase
extends TestCase
## What every test of the machines needs: the flat test ground, a director, and a
## stand-in population that counts who has been taken.

const STAGE := "res://tests/harness/stage_world.tscn"
const DIRECTOR := "res://scenes/tripod/machine_director.tscn"
const STEP := 1.0 / 60.0


## People as plain points. Those hit by the beam are gone.
class Crowd:
	extends PopulationProvider

	var people := PackedVector3Array()
	var captured := 0
	var calls := 0

	func gather(at: Vector3, count: int, spread: float) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for i in count:
			var x := at.x + rng.randfn(0.0, spread)
			var z := at.z + rng.randfn(0.0, spread)
			people.append(Vector3(x, Game.world.get_height(x, z), z))

	func get_active_count() -> int:
		return people.size()

	func find_nearest(at: Vector3, radius: float) -> Vector3:
		var best := Vector3.INF
		var limit := radius * radius
		for p in people:
			var d := p.distance_squared_to(at)
			if d < limit:
				limit = d
				best = p
		return best

	func count_in_radius(at: Vector3, radius: float) -> int:
		var n := 0
		for p in people:
			if p.distance_squared_to(at) < radius * radius:
				n += 1
		return n

	func get_hotspots(max_results := 6) -> Array[Dictionary]:
		var cells: Dictionary[Vector2i, Array] = {}
		for p in people:
			var key := Vector2i(floori(p.x / 80.0), floori(p.z / 80.0))
			if not cells.has(key):
				cells[key] = [Vector3.ZERO, 0]
			cells[key][0] += p
			cells[key][1] += 1
		var spots: Array[Dictionary] = []
		for key in cells:
			spots.append({"position": cells[key][0] / cells[key][1], "count": cells[key][1]})
		spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.count > b.count)
		return spots.slice(0, max_results)

	func capture_along(from: Vector3, to: Vector3, radius: float) -> int:
		calls += 1
		var left := PackedVector3Array()
		var taken := 0
		for p in people:
			if Geometry3D.get_closest_point_to_segment(p, from, to).distance_to(p) < radius:
				taken += 1
			else:
				left.append(p)
		people = left
		captured += taken
		return taken


var stage: WorldProvider
var director: MachineDirector
var crowd: Crowd


func before_each() -> void:
	stage = (load(STAGE) as PackedScene).instantiate() as WorldProvider
	add_child(stage)
	@warning_ignore("redundant_await")
	await stage.prepare()
	Game.world = stage
	crowd = Crowd.new()
	add_child(crowd)
	Game.population = crowd
	director = (load(DIRECTOR) as PackedScene).instantiate() as MachineDirector
	add_child(director)
	@warning_ignore("redundant_await")
	await director.prepare()
	Game.machines = director


func after_each() -> void:
	Emergence.reset()
	Engine.time_scale = 1.0
	Game.clear_services()


## How far the soles of a machine are from the ground, the worst of three.
func gap_under_feet(machine: Harrow) -> float:
	var worst := 0.0
	for foot in machine.shown.feet:
		var sole := foot.origin - foot.basis.y * machine.rig.ankle_height
		worst = maxf(worst, absf(sole.y - Game.world.get_height(sole.x, sole.z)))
	return worst


## Let a machine live for some seconds without waiting for them. extra is called
## before every tick, e.g. to steer by hand.
func simulate(machine: Harrow, seconds: float, extra := Callable()) -> void:
	for k in int(seconds * 60.0):
		if extra.is_valid():
			extra.call(STEP)
		machine._physics_process(STEP)
		director._physics_process(STEP)
		# Paths come from a worker thread. Waiting for them after every tick makes the
		# run the same on a busy computer as on an idle one.
		director.get_nav().finish_work()
		if k % 6 == 5:
			machine._process(STEP * 6.0)


func wait_for_path(nav: MachineNav, ticket: int) -> void:
	nav.finish_work()
	check(nav.has(ticket), "the path has been worked out")
