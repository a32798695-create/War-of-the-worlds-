extends WorldCase
## The parked cars of the valley: they stand free, and look like the ones that are driven.

const KINDS: Array[StringName] = [&"car", &"pickup", &"van", &"utility"]
const TIGHT := 1 << 0 | 1 << 1 | 1 << 6 | 1 << 9


func test_parked_cars_stand_free() -> void:
	var seen := 0
	var wedged := PackedStringArray()
	for at: Vector2 in [Vector2(-150, 430), Vector2(2320, 2380), Vector2(-21, 743)]:
		await go(at.x, at.y)
		var space := world.get_world_3d().direct_space_state
		for car in world.find_objects(KINDS, Vector3(at.x, 0.0, at.y), 140.0):
			seen += 1
			var box := BoxShape3D.new()
			box.size = Vector3(1.55, 0.9, minf(car.size.z, 4.6) - 0.5)
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = box
			query.collision_mask = TIGHT
			query.transform = Transform3D(car.place.basis.orthonormalized(), car.place * Vector3(0.0, 0.75, 0.0))
			var solids := 0
			for hit in space.intersect_shape(query, 8):
				var shape := PhysicsServer3D.body_get_shape(hit.rid, hit.shape)
				solids += int(PhysicsServer3D.shape_get_type(shape) != PhysicsServer3D.SHAPE_HEIGHTMAP)
			# One is the car itself.
			if solids > 1:
				wedged.append("%s %d at %s" % [car.model, car.id, car.place.origin.snapped(Vector3.ONE * 0.1)])
	check(seen > 60, "there are cars to look at: %d" % seen)
	check(wedged.size() <= seen / 40, "%d of %d stand in something: %s" % [wedged.size(), seen, ", ".join(wedged)])


## Who gets into a parked car must not see it become another one.
func test_parked_and_driven_cars_have_one_shape() -> void:
	for named: String in ["car_a", "car_b", "car_c", "pickup", "van", "utility"]:
		var kind := load("res://resources/vehicles/%s.tres" % named) as CarKind
		var parked := world.kit.meshes.get(StringName(named)) as Mesh
		check(parked != null, "%s stands in the valley" % named)
		if parked == null:
			continue
		var there := parked.get_aabb()
		check_near(there.end.y, kind.shape.size.y, 0.12, "%s: as high" % named)
		check_near(there.size.z, kind.shape.size.z, 0.16, "%s: as long" % named)
