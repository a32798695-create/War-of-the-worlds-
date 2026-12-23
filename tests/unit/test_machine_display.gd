extends TestCase
## The machine behind the main menu: no world, no session, no director.


func test_it_stands_alone_without_a_world() -> void:
	var before := Game.world
	Game.world = null
	var ground := HollowField.new()
	add_child(ground)
	ground.rotation.y = 0.4
	var shown := (load("res://scenes/tripod/harrow_display.tscn") as PackedScene).instantiate() as HarrowDisplay
	shown.position = Vector3(12.0, HollowField.level(12.0, -30.0), -30.0)
	ground.add_child(shown)
	var feet: Array[Transform3D] = []
	for i in 3:
		feet.append(shown.pose.feet[i])
		var sole := feet[i].origin - feet[i].basis.y * shown.rig.ankle_height
		var local := ground.global_transform.affine_inverse() * sole
		check_near(local.y, HollowField.level(local.x, local.z), 0.01, "foot %d stands on the field" % i)
	var lowest := INF
	var miss := 0.0
	var moved := 0.0
	var start := shown.pose.yoke.origin
	for k in 1200:
		shown._process(1.0 / 30.0)
		for i in 3:
			miss = maxf(miss, shown.rig.miss[i])
			lowest = minf(lowest, shown.rig.knee[i].y - shown.pose.yoke.origin.y)
		moved = maxf(moved, start.distance_to(shown.pose.yoke.origin))
	for i in 3:
		check(feet[i].is_equal_approx(shown.pose.feet[i]), "foot %d has not moved" % i)
	check(miss < 0.01, "every leg reaches its foot (%.3f m)" % miss)
	check(lowest > 5.0, "the knees stay above the yoke (%.1f m)" % lowest)
	check(moved > 0.4 and moved < 4.0, "it shifts its weight by %.1f m" % moved)
	ground.queue_free()
	Game.world = before


## A field that offers its height the way the menu backdrop does.
class HollowField:
	extends Node3D

	static func level(x: float, z: float) -> float:
		return 1.5 * sin(x * 0.05) + z * 0.02

	func height_at(x: float, z: float) -> float:
		return level(x, z)
