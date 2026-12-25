extends TestCase
## Single figures: the player as seen from behind, drivers. Their feet stay on the ground they stand on, hands go where
## they are led.

const CLIPS: Array[StringName] = [&"stand", &"idle", &"idle_b", &"stroll", &"walk", &"walk_brisk", &"jog", &"run", &"run_back", &"sprint", &"step_back",
	&"crouch", &"crouch_walk", &"leap", &"jump", &"fall", &"land", &"swim", &"swim_idle", &"sit", &"drive", &"get_in", &"get_out", &"reach", &"throw", &"call",
	&"drink", &"look_up", &"shield", &"cower", &"stumble", &"wave", &"point", &"talk"]
const STEP := 1.0 / 60.0

var _wardrobe: CivWardrobe
var _figure: CivFigure


func before_each() -> void:
	if _wardrobe == null:
		_wardrobe = CivWardrobe.new(load(CrowdPopulation.CAST), load("res://materials/humans/civ_body.tres"), load("res://materials/humans/civ_head.tres"), load("res://materials/humans/civ_hair.tres"))
	_figure = _wardrobe.make(-1)
	add_child(_figure)
	_figure.set_process(false)


func after_each() -> void:
	_figure.queue_free()


func _live(seconds: float) -> void:
	for i in int(seconds / STEP):
		_figure._process(STEP)


func _foot(side: int) -> Vector3:
	return _figure._skeleton.global_transform * _figure._pose.at[CivPose.FOOT_L if side < 0 else CivPose.FOOT_R]


func _ball(side: int) -> Vector3:
	return _figure._skeleton.global_transform * _figure._pose.at[CivPose.BALL_L if side < 0 else CivPose.BALL_R]


func test_every_movement_is_there() -> void:
	for clip in CLIPS:
		check(_wardrobe.clips.has(clip), "there is a movement %s" % clip)
	for who in PackedInt32Array([-1, -2, -6, 0, 1, 17, 90]):
		var other := _wardrobe.make(who)
		check(other._body.mesh != null and other._head.mesh != null, "somebody for %d" % who)
		check((other._body.material_override as ShaderMaterial).get_shader_parameter(&"people_palette") == _wardrobe.looks.palette, "in clothes of their own colours")
		other.free()


## Three changes in a row, the last after the others have ended: what is seen is the last one.
func test_hurried_changes() -> void:
	_live(0.5)
	var tall := _figure.get_eyes().y
	_figure.play(&"jog", 0.3)
	_live(0.1)
	_figure.play(&"stand", 0.3)
	_live(1.0)
	_figure.play(&"crouch", 0.3)
	_live(1.0)
	check(_figure.get_eyes().y < tall - 0.4, "ducks after a hurry (%.2f m, %.2f m upright)" % [_figure.get_eyes().y, tall])
	_figure.play(&"stand", 0.3)
	_live(1.0)
	check_near(_figure.get_eyes().y, tall, 0.05, "and gets up")


## Whatever the speed: the foot that carries does not slide. Who runs only touches the ground with the ball of the foot.
func test_feet_stay_where_they_are_set() -> void:
	for speed: float in [1.0, 1.7, 3.2, 6.1, -0.9]:
		_figure.global_position = Vector3.ZERO
		_figure.walk(speed)
		_live(0.6)
		var low := [INF, INF]
		var slid := 0.0
		var stood := 0
		var before := [_ball(-1), _ball(1)]
		var track: Array[Array] = [[], []]
		for i in 150:
			_figure.global_position.z -= speed * STEP
			_figure.walk(speed)
			_figure._process(STEP)
			for k in 2:
				var now := _ball(-1 if k == 0 else 1)
				track[k].append([now.y, Vector2(now.x - before[k].x, now.z - before[k].z).length() / STEP])
				low[k] = minf(low[k], now.y)
				before[k] = now
		for k in 2:
			for one: Array in track[k]:
				if one[0] < low[k] + 0.012:
					slid += one[1]
					stood += 1
		slid /= maxi(stood, 1)
		check(stood > 20 and slid < 0.22 * absf(speed) + 0.12, "at %.1f m/s a standing foot slides %.2f m/s (%d looks, %s)" % [speed, slid, stood, _figure.movement])


func test_gaits_follow_the_speed() -> void:
	for pair: Array in [[0.0, &"stand"], [1.0, &"stroll"], [1.7, &"walk_brisk"], [3.2, &"jog"], [6.1, &"sprint"], [-1.0, &"step_back"], [0.05, &"stand"]]:
		_figure.walk(pair[0])
		_live(0.3)
		check_eq(_figure.movement, pair[1], "at %.2f m/s" % float(pair[0]))


## Nothing jumps when movements follow each other faster than they blend.
func test_changes_are_soft() -> void:
	var order: Array[StringName] = [&"stand", &"jog", &"leap", &"fall", &"land", &"crouch", &"crouch_walk", &"stand", &"swim", &"swim_idle", &"sit", &"stand"]
	_figure.play(&"stand", 0.0)
	_live(0.2)
	var worst := 0.0
	var at := ""
	var before := _figure._pose.at.duplicate()
	for clip in order:
		_figure.play(clip, 0.25)
		for i in 7:
			_figure._process(STEP)
			for b: int in [CivPose.HEAD, CivPose.PELVIS, CivPose.HAND_L, CivPose.HAND_R, CivPose.FOOT_L, CivPose.FOOT_R]:
				var moved := _figure._pose.at[b].distance_to(before[b])
				if moved > worst:
					worst = moved
					at = "%s, bone %d" % [clip, b]
			before = _figure._pose.at.duplicate()
	check(worst < 0.17, "most a joint moves from one picture to the next: %.3f m (%s)" % [worst, at])


func test_hands_hold_the_wheel() -> void:
	var up := Vector3(0.0, cos(DriverSeat.WHEEL_LEAN), -sin(DriverSeat.WHEEL_LEAN))
	var middle := DriverSeat.WHEEL + Vector3.UP * PlayerBody.SEAT_HEIGHT
	var driver := _wardrobe.make(3)
	add_child(driver)
	driver.set_lively(false)
	for share: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		driver.hold(&"drive", share, 0.0)
		for side: int in [-1, 1]:
			var hand := driver.get_hand(side).origin - middle
			var round_rim := Vector2(hand.x, hand.dot(up)).length()
			var off := absf(hand.dot(Vector3.RIGHT.cross(up)))
			# Arms cross when the wheel is all the way over: the hands lose it a little.
			var slack := 0.08 if share == 0.0 or share == 1.0 else 0.05
			check(absf(round_rim - DriverSeat.RIM) < slack and off < slack + 0.01, "hand %d at %.2f: %.3f m from the middle, %.3f m off the wheel" % [side, share, round_rim, off])
	driver.queue_free()


func test_a_hand_goes_where_it_is_led() -> void:
	_figure.global_position = Vector3(3.0, 1.0, -2.0)
	_figure.rotation.y = 0.8
	for side: int in [-1, 1]:
		var to := _figure.global_transform * Transform3D(Basis.looking_at(Vector3(0.1, 0.1, -1.0), Vector3.UP), Vector3(0.22 * side, 1.25, -0.42))
		_figure.lead_hand(side, to, 1.0)
		_live(0.1)
		var now := _figure.get_hand(side)
		check(now.origin.distance_to(to.origin) < 0.02, "hand %d is %.3f m away" % [side, now.origin.distance_to(to.origin)])
		check(rad_to_deg((-now.basis.z).angle_to(-to.basis.z)) < 6.0, "and points %.0f degrees off" % rad_to_deg((-now.basis.z).angle_to(-to.basis.z)))
		_figure.lead_hand(side, to, 0.0)


func test_feet_find_a_slope() -> void:
	var slope := func(at: Vector3) -> float: return -at.z * 0.3
	_figure.stand_on(slope)
	_figure.play(&"stand", 0.0)
	for turn: float in [0.0, 1.2, PI]:
		_figure.rotation.y = turn
		_live(1.0)
		for side: int in [-1, 1]:
			var foot := _foot(side)
			var high: float = foot.y - float(slope.call(foot))
			check(high > 0.05 and high < 0.14, "ankle %.3f m over the slope, turned %.1f" % [high, turn])
	_figure.stand_on(Callable())


## One lively figure is always there: it has to be cheap.
func test_a_figure_costs_little() -> void:
	_figure.stand_on(func(at: Vector3) -> float: return sin(at.x) * 0.05)
	_figure.lead_hand(1, _figure.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.2, 1.2, -0.4)), 1.0)
	_figure.look(0.4, 0.1)
	_figure.walk(3.2)
	_live(1.0)
	var before := TestCase.work_clock()
	for i in 400:
		if i % 40 == 0:
			_figure.play([&"stand", &"jog"][(i / 40) % 2], 0.4)
		_figure._process(STEP)
	var took := (TestCase.work_clock() - before) / 400.0
	print("        a lively figure takes %.0f us per picture" % took)
	check(took < 400.0, "%.0f us per picture" % took)
