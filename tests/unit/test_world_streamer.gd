extends TestCase
## The streamer alone, with cells that take as long as the test wants.

const NEAR := Vector3.ZERO
const AWAY := Vector3(2000, 0, 0)


class SlowLayer extends WorldLayer:
	## Every worker waits here before it starts.
	var gate := Semaphore.new()
	var standing: Dictionary[int, bool] = {}

	func _init() -> void:
		reach = 100.0

	func build(key: int) -> Variant:
		gate.wait()
		return key

	func commit(key: int, _payload: Variant, _until: int) -> bool:
		standing[key] = true
		return true

	func drop(key: int) -> void:
		standing.erase(key)


var streamer: WorldStreamer
var slow: SlowLayer


func before_each() -> void:
	slow = SlowLayer.new()
	streamer = WorldStreamer.new()
	streamer.add_layer(slow)
	add_child(streamer)


func after_each() -> void:
	for i in 64:
		slow.gate.post()
	streamer.free()


func test_turning_back_while_cells_are_built() -> void:
	for at: Vector3 in [NEAR, AWAY, NEAR]:
		streamer.follow(at, 0.016)
	await _finish()
	check_eq(slow.standing.size(), 4, "cells around the focus")


func test_turning_back_while_cells_wait_to_be_dropped() -> void:
	streamer.follow(NEAR, 0.016)
	await _finish()
	streamer.burst_usec = 0
	streamer.slice_usec = 0
	streamer.follow(AWAY, 0.016)
	check_eq(slow.standing.size(), 4, "no time to drop anything yet")
	streamer.follow(NEAR, 0.016)
	streamer.burst_usec = 30000
	await _finish()
	check_eq(slow.standing.size(), 4, "cells around the focus")


func test_new_settings_while_cells_are_built() -> void:
	streamer.follow(NEAR, 0.016)
	streamer.reload(slow)
	streamer.follow(NEAR, 0.016)
	await _finish()
	check_eq(slow.standing.size(), 4, "cells around the focus")
	check_eq(slow.state.size(), 4, "cells the streamer knows")


func test_a_slow_start_is_waited_for_while_something_gets_done() -> void:
	streamer.patience = 3.0
	streamer.follow(NEAR, 0.016)
	for i in 4:
		await _go_on(1.1)
		check(not streamer.settled, "still waited for with %d of 4 cells" % slow.standing.size())
		slow.gate.post()
	await _go_on(1.1)
	check(streamer.settled and slow.standing.size() == 4, "and it was worth it: %d cells" % slow.standing.size())


func test_a_start_that_is_stuck_goes_on_with_what_there_is() -> void:
	streamer.patience = 1.0
	streamer.follow(NEAR, 0.016)
	slow.gate.post()
	await _go_on(0.6)
	check(not streamer.settled, "one cell stands, the others may still come")
	await _go_on(1.6)
	check(streamer.settled and slow.standing.size() == 1, "nothing gets done any more: %d cells" % slow.standing.size())
	streamer.patience = 60.0
	streamer.longest_wait = 0.5
	streamer.follow(AWAY, 0.016)
	await _go_on(0.8, AWAY)
	check(streamer.settled, "and nobody waits longer than the longest wait")


## By the clock on the wall, which the workers keep to.
func _go_on(seconds: float, at := NEAR) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		streamer.follow(at, 0.016)


func _finish() -> void:
	for i in 32:
		slow.gate.post()
	streamer.follow(NEAR, 0.016)
	# The valley of the other tests may keep the workers busy for a while.
	var until := Time.get_ticks_msec() + 15000
	while streamer.pending() > 0 and Time.get_ticks_msec() < until:
		await get_tree().process_frame
		streamer.follow(NEAR, 0.016)
