class_name VehiclesTownCase
extends VehiclesCase
## Base for tests of cars among others: a small town with three roads and parked cars far out, a crowd
## that writes down who got out of a car, and one machine at most.

const MODELS: Array[StringName] = [&"car_a", &"car_b", &"car_c", &"pickup", &"van", &"utility"]


## Two roads that cross in the middle of the map, and one round them; parked cars far out.
class Town:
	extends Ground
	var graph := RoadGraph.new()
	var parked: Dictionary[int, WorldObject] = {}
	var out: Dictionary[int, bool] = {}
	var wrecks := 0
	## Things that break: body -> the strength it takes.
	var brittle: Dictionary[StaticBody3D, float] = {}

	func make() -> void:
		_road([Vector3(-600, 0, 0), Vector3(600, 0, 0)], 3.5, 13.0)
		_road([Vector3(0, 0, -600), Vector3(0, 0, 600)], 2.8, 11.0)
		_road([Vector3(-600, 0, -600), Vector3(600, 0, -600), Vector3(600, 0, 600), Vector3(-600, 0, 600), Vector3(-600, 0, -600)], 3.5, 20.0)
		graph.build()
		for i in 60:
			var one := WorldObject.new()
			one.id = i
			one.model = MODELS[i % MODELS.size()]
			one.kind = &"car" if i % MODELS.size() < 3 else one.model
			var a := TAU * (i + 0.5) / 60.0
			one.place = Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0.0, cos(a)) * (190.0 + (i * 37) % 230))
			one.size = Vector3(1.75, 1.5, 4.4)
			parked[i] = one

	## Points every ten metres; where a point is there already, it is used again.
	func _road(corners: Array[Vector3], half: float, pace: float) -> void:
		var before := -1
		for c in corners.size() - 1:
			var steps := roundi(corners[c].distance_to(corners[c + 1]) / 10.0)
			for n in steps + 1:
				var at := corners[c].lerp(corners[c + 1], float(n) / steps)
				var i := -1
				for old in graph.points.size():
					if graph.points[old].distance_to(at) < 1.0:
						i = old
				if i < 0:
					i = graph.points.size()
					graph.points.append(at)
					graph.half.append(half)
					graph.pace.append(pace)
					graph.way.append(0)
					graph.cost.append(1.0)
				if before >= 0 and before != i:
					graph.edges.append_array([before, i])
				before = i

	func get_road_graph() -> RoadGraph:
		return graph

	## Like the valley: everybody is told first, then whatever stands there burns or is flattened.
	func apply_impact(at: Vector3, radius: float, strength: float, kind := &"") -> void:
		Events.blow_coming.emit(at, radius, kind)
		super(at, radius, strength, kind)
		if kind == &"beam" or kind == &"foot":
			for id in parked:
				if not out.has(id) and parked[id].place.origin.distance_to(at) < radius + 1.6:
					parked[id].wrecked = true
		for body in brittle:
			var size := ((body.get_child(0) as CollisionShape3D).shape as BoxShape3D).size
			var off := (at - body.position).abs()
			if strength >= brittle[body] and off.x < size.x * 0.5 + radius and off.z < size.z * 0.5 + radius:
				body.collision_layer = 0

	func find_objects(_kinds: Array[StringName], center: Vector3, radius: float) -> Array[WorldObject]:
		var found: Array[WorldObject] = []
		for id in parked:
			if not out.has(id) and parked[id].place.origin.distance_to(center) < radius:
				found.append(parked[id])
		return found

	func get_object(id: int) -> WorldObject:
		return parked.get(id)

	func take_object(id: int) -> bool:
		if out.has(id):
			return false
		out[id] = true
		return true

	func place_object(id: int, at: Transform3D, wrecked := false) -> bool:
		out.erase(id)
		parked[id].place = at
		parked[id].wrecked = wrecked
		wrecks += int(wrecked)
		return true


class Machines:
	extends MachineProvider
	var one: Node3D

	func get_nearest(_at: Vector3) -> Node3D:
		return one


class Crowd:
	extends Statues
	var came_out: Array[Vector3] = []

	func step_out(at: Vector3, _yaw: float, _fright := 0.0) -> bool:
		came_out.append(at)
		return true


var fleet: VehicleFleet
var traffic: VehicleTraffic
var town: Town
var focus: Node3D
var crowd: Crowd
var _machines: MachineProvider
var _phase: Game.Phase


func before_each() -> void:
	super()
	town = Town.new()
	town.make()
	add_child(town)
	Game.world = town
	crowd = Crowd.new()
	add_child(crowd)
	people = crowd
	Game.population = crowd
	_machines = Game.machines
	_phase = Game.phase
	var machines := Machines.new()
	add_child(machines)
	Game.machines = machines
	Game.phase = Game.Phase.PROLOGUE
	focus = Node3D.new()
	add_child(focus)
	var camera := Camera3D.new()
	camera.position.y = 1.7
	focus.add_child(camera)
	camera.make_current()
	fleet = (load("res://scenes/vehicles/vehicles.tscn") as PackedScene).instantiate() as VehicleFleet
	add_child(fleet)
	await fleet.prepare()
	fleet.set_focus(focus)
	traffic = fleet.traffic


func after_each() -> void:
	Game.machines = _machines
	Game.phase = _phase
	super()
