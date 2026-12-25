extends MachineCase
## A machine under the player's hand: what stick and buttons make of its legs, on the test ground
## and without a picture.

const WALK_HEIGHT := 21.2

var machine: Harrow
var driver: MachineDriver
## Worst values since the last call of _watch().
var slip := 0.0
var miss := 0.0
var buried := INF
var knee := INF
var strain := 0.0
var landed := 0
var _planted: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
var _stood: Array[bool] = [false, false, false]


func _take(at := Vector3(150.0, 0.0, 260.0), yaw := 0.0) -> void:
	machine = director.spawn_machine(at, yaw) as Harrow
	machine.thinking = false
	driver = MachineDriver.new(machine)
	machine.driver = driver
	machine.walk.foot_landed.connect(func(_leg: int, _strength: float) -> void: landed += 1)
	_forget()


func _forget() -> void:
	slip = 0.0
	miss = 0.0
	buried = INF
	knee = INF
	strain = 0.0
	landed = 0


## Hold the stick for some seconds and watch the promises of every walk meanwhile.
func _steer(forward: float, right: float, seconds: float) -> void:
	for k in int(seconds * 60.0):
		driver.steer(forward, right)
		driver.advance(STEP)
		machine.walk.tick(STEP)
		var walk := machine.walk
		for i in 3:
			var on := walk.steps[i].state == HarrowStep.State.PLANTED
			if on and _stood[i]:
				slip = maxf(slip, _planted[i].origin.distance_to(walk.pose.feet[i].origin))
			_planted[i] = walk.pose.feet[i]
			_stood[i] = on
		machine.rig.apply(walk.pose, Vector3.ZERO, true)
		for i in 3:
			miss = maxf(miss, machine.rig.miss[i])
			knee = minf(knee, machine.rig.knee[i].y - walk.pose.yoke.origin.y)
		buried = minf(buried, walk.height - WALK_HEIGHT - stage.get_height(walk.body.x, walk.body.y))
		strain = maxf(strain, walk.strain)


func _promises(when: String) -> void:
	check(slip < 0.001, "no foot slides %s: %.4f m" % [when, slip])
	check(miss < 0.01, "every leg reaches its foot %s: %.3f m" % [when, miss])
	check(buried > 1.5, "the bell hangs free %s: %.1f m" % [when, buried])
	check(knee > 4.0, "the knees stay above the body %s: %.1f m" % [when, knee])


func test_the_farther_the_stick_the_faster_the_walk() -> void:
	_take()
	var speeds: PackedFloat32Array = []
	for push: float in [0.34, 0.67, 1.0]:
		_steer(push, 0.0, 9.0)
		speeds.append(driver.get_speed())
	check_near(speeds[0], 4.0, 0.6, "a third of the way: stalking")
	check_near(speeds[1], 8.0, 1.0, "two thirds: walking")
	check(speeds[2] > 11.0 and speeds[2] < 13.5, "all the way: hunting, %.1f m/s" % speeds[2])
	check(landed >= 12, "%d steps in 27 s" % landed)
	_promises("walking")
	check(MachineDriver.pace_of(0.05) == 0.0, "a thumb that rests on the stick is no order")


func test_backwards_it_goes_too() -> void:
	_take()
	var from := machine.walk.body
	_steer(-1.0, 0.0, 10.0)
	check(driver.get_speed() < -3.5 and driver.get_speed() > -5.5, "%.1f m/s backwards" % driver.get_speed())
	var gone := machine.walk.body - from
	check(gone.dot(HarrowLocomotion.direction(driver.heading)) < -30.0, "it has moved back %.0f m" % gone.length())
	check_near(driver.heading, 0.0, 0.01, "and still looks the same way")
	_promises("walking backwards")


func test_it_turns_on_the_spot_with_all_its_legs() -> void:
	_take()
	var from := machine.walk.body
	_steer(0.0, 1.0, 1.0)
	check(driver.heading < -0.15, "to the right after one second: %.0f degrees" % rad_to_deg(driver.heading))
	_steer(0.0, 1.0, 7.0)
	var turned := driver.heading
	check(turned < -2.2, "%.0f degrees in 8 s" % rad_to_deg(turned))
	check(absf(machine.walk.yaw - turned) < 0.8, "the legs come round with it")
	check(machine.walk.body.distance_to(from) < 14.0, "on the spot")
	check(landed >= 4, "on its feet: %d steps" % landed)
	_steer(0.0, 0.0, 4.0)
	check(absf(driver.heading - turned) < 0.25, "let go, it stops turning")
	_steer(0.0, -1.0, 6.0)
	check(driver.heading > turned + 1.2, "and to the left")
	_promises("turning")


func test_a_turn_while_walking_is_a_bend() -> void:
	_take()
	_steer(1.0, 0.0, 7.0)
	var heading := driver.heading
	_steer(1.0, 0.6, 5.0)
	check(driver.heading < heading - 0.35, "it bends to the right: %.0f degrees" % rad_to_deg(heading - driver.heading))
	check(driver.get_speed() > 5.0, "and walks on at %.1f m/s" % driver.get_speed())
	var ahead := HarrowLocomotion.direction(driver.heading)
	check(machine.walk.velocity.normalized().dot(ahead) > 0.9, "it goes where it looks")
	_promises("in a bend")


func test_halt_brings_it_to_rest_and_holds() -> void:
	_take()
	_steer(1.0, 0.0, 8.0)
	var fast := driver.get_speed()
	var from := machine.walk.body
	driver.halt()
	_steer(1.0, 0.0, 6.0)
	check(machine.walk.velocity.length() < 0.1, "it stands although the stick is still pushed")
	var gone := machine.walk.body.distance_to(from)
	check(gone < fast * fast / 5.0 + 6.0, "from %.1f m/s within %.0f m" % [fast, gone])
	_steer(0.0, 0.0, 0.2)
	_steer(0.8, 0.0, 4.0)
	check(driver.get_speed() > 3.0, "let go and pushed again, it walks")
	# Without the button the great mass needs longer.
	from = machine.walk.body
	fast = driver.get_speed()
	_steer(0.0, 0.0, 9.0)
	check(machine.walk.velocity.length() < 0.1, "it also comes to rest by itself")
	_promises("braking")


func test_an_order_is_answered_at_once() -> void:
	_take()
	_steer(0.0, 0.0, 2.0)
	var heard: Array[StringName] = []
	driver.answered.connect(func(order: StringName) -> void: heard.append(order))
	var crouch := machine.walk.crouch
	var face := machine.walk.face_yaw
	_steer(0.0, -0.9, 0.1)
	check_eq(heard.size(), 1, "one answer within a tenth of a second")
	check(machine.walk.pose.caps > 0.3, "the dampers of the crown open")
	check(machine.walk.crouch > crouch, "it bends its knees")
	_steer(0.0, -0.9, 0.4)
	check(machine.walk.face_yaw > face + 0.05, "and the bell turns before the legs do")
	check(machine.walk.steps.all(func(step: HarrowStep) -> bool: return step.state != HarrowStep.State.SWINGING), "no foot is in the air yet")


func test_it_goes_round_what_is_too_tall_or_too_deep() -> void:
	# The pond of the test ground lies straight ahead.
	_take(Vector3(-230.0, 0.0, 300.0))
	var deepest := 0.0
	for k in 60:
		_steer(0.9, 0.0, 0.5)
		deepest = maxf(deepest, stage.get_water_depth(machine.walk.body.x, machine.walk.body.y))
	check(deepest < MachineWay.DEEPEST, "never over deep water: %.1f m" % deepest)
	check(machine.walk.body.y < 110.0, "it is past the pond at %s" % machine.walk.body.snapped(Vector2.ONE))
	_promises("round the pond")


func test_the_edge_of_the_map_stops_it() -> void:
	var rim := stage.get_half_extent() - MachineWay.BORDER
	_take(Vector3(rim - 70.0, 0.0, -300.0), -PI * 0.5)
	var farthest := -INF
	for k in 50:
		_steer(1.0, 0.0, 0.5)
		farthest = maxf(farthest, maxf(absf(machine.walk.body.x), absf(machine.walk.body.y)))
	check(farthest < rim + 8.0, "%.0f m from the middle, the rim is at %.0f" % [farthest, rim])
	_promises("at the edge")
