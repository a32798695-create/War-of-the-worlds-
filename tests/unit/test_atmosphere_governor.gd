extends TestCase
## The picture gets coarser when the graphics chip is late and not when it is the processor: with traffic
## round the car, and with the ray of the player's machine burning. Phones here are made of numbers.

## Milliseconds of one picture at 60 pictures a second on the screen of the phone.
const REFRESH := 1000.0 / 60.0

var governor: FrameGovernor


func before_each() -> void:
	governor = FrameGovernor.new()


func after_each() -> void:
	governor.free()


## So many seconds of play. gpu and cpu tell the milliseconds a picture takes, from the time and the share of the
## pixels; reports: whether the phone tells how long its graphics chip took. Returns how often the size changed.
func _play(seconds: float, target: float, gpu: Callable, cpu: Callable, reports := true) -> int:
	var clock := 0.0
	var changes := 0
	var last := governor.share
	while clock < seconds:
		var goal := 1000.0 / governor.settled_fps if governor.settled_fps > 0 else target
		var drawn: float = gpu.call(clock, governor.share)
		var worked: float = cpu.call(clock)
		var shown := ceilf(maxf(maxf(drawn, worked), goal) / REFRESH - 0.02) * REFRESH
		governor.observe(shown / 1000.0, drawn if reports else 0.0, worked, goal)
		if governor.share != last:
			last = governor.share
			changes += 1
		clock += shown / 1000.0
	return changes


## Every third picture has to wait for cars, streets and houses.
func _traffic(clock: float) -> float:
	return 41.0 if int(clock * 30.0) % 3 == 0 else 17.0


func test_a_busy_street_does_not_make_the_picture_coarse() -> void:
	_play(120.0, 1000.0 / 30.0, func(_clock: float, share: float) -> float: return 8.0 + 17.0 * share * share, _traffic)
	check_eq(governor.share, 1.0, "a phone that tells its times keeps its pixels")
	governor.share = 1.0
	_play(120.0, 1000.0 / 30.0, func(_clock: float, share: float) -> float: return 8.0 + 17.0 * share * share, _traffic, false)
	check_eq(governor.share, 1.0, "and so does one that does not")


func test_a_processor_that_is_late_at_60_gets_a_steady_30() -> void:
	_play(30.0, REFRESH, func(_clock: float, share: float) -> float: return 4.0 + 7.0 * share * share, func(_clock: float) -> float: return 19.0)
	check_eq(governor.settled_fps, 30, "the game settles for 30")
	check_eq(governor.share, 1.0, "with all its pixels")


func test_the_ray_makes_it_smaller_once() -> void:
	var gpu := func(clock: float, share: float) -> float:
		var burns := 14.0 * (0.3 + 0.7 * share * share) if fmod(clock, 9.0) < 2.5 else 0.0
		return 8.0 + 19.0 * share * share + burns
	_play(90.0, 1000.0 / 30.0, gpu, func(_clock: float) -> float: return 15.0)
	check(governor.share < 1.0 and governor.share > 0.75, "while it burns there are fewer pixels (%.2f)" % governor.share)
	check_eq(_play(120.0, 1000.0 / 30.0, gpu, func(_clock: float) -> float: return 15.0), 0, "and then the picture stays as it is")


func test_a_weak_graphics_chip_still_gets_fewer_pixels() -> void:
	for reports: bool in [true, false]:
		governor.share = 1.0
		_play(60.0, 1000.0 / 30.0, func(_clock: float, share: float) -> float: return 9.0 + 40.0 * share * share, func(_clock: float) -> float: return 14.0, reports)
		check(governor.share < 0.85, "%s its times: %.2f of the lines" % ["telling" if reports else "hiding", governor.share])


func test_who_is_late_for_the_processor_keeps_its_pixels_while_the_chip_is_busy() -> void:
	# The chip has much to do and is in time; every third picture waits for cars and streets.
	_play(120.0, 1000.0 / 30.0, func(_clock: float, share: float) -> float: return 8.0 + 20.0 * share * share, _traffic)
	check_eq(governor.share, 1.0, "a busy chip that is in time is not the reason")


func test_60_pictures_that_are_late_now_and_then_become_30() -> void:
	var work := func(clock: float) -> float: return 24.0 if fmod(clock, 1.0) < 0.55 else 10.0
	_play(180.0, REFRESH, func(_clock: float, share: float) -> float: return 4.0 + 7.0 * share * share, work)
	check_eq(governor.settled_fps, 30, "more than a third of the pictures were late")
	check_eq(governor.share, 1.0, "with all its pixels")
