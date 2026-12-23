extends AtmosphereCase
## Main-thread time of sky, sound, player, story and interface together, in a
## session on the test ground where world, people and machines stand still but still
## answer questions. Budget: 1 ms.

const BUDGET_MS := 1.0


class Marker:
	extends Node
	var process_at := 0
	var physics_at := 0

	func _init(first: bool) -> void:
		process_priority = -1000000 if first else 1000000
		process_physics_priority = process_priority

	func _process(_delta: float) -> void:
		process_at = TestCase.work_clock()

	func _physics_process(_delta: float) -> void:
		physics_at = TestCase.work_clock()


func after_each() -> void:
	await stop()


## Middle value over the frames, best of a few runs because the machine is shared.
func _measure(frames := 240, runs := 3) -> float:
	var first := Marker.new(true)
	var last := Marker.new(false)
	for marker: Marker in [first, last]:
		get_tree().root.add_child(marker)
	var best := INF
	for run in runs:
		var values: Array[float] = []
		for i in frames:
			await get_tree().process_frame
			if i > 2:
				values.append((maxi(last.process_at - first.process_at, 0) + maxi(last.physics_at - first.physics_at, 0)) / 1000.0)
		values.sort()
		best = minf(best, values[values.size() / 2])
	first.queue_free()
	last.queue_free()
	return best


func test_each_chapter_stays_in_budget() -> void:
	for chapter: StringName in [&"prologue", &"lightning", &"invasion"]:
		await start(chapter)
		hold(&"move_forward")
		await seconds(1.0)
		for other: Node in [Game.world, Game.population, Game.machines]:
			other.process_mode = Node.PROCESS_MODE_DISABLED
		var cost := await _measure()
		print("        %s: %.2f ms per frame on the main thread" % [chapter, cost])
		check(cost < BUDGET_MS, "%s takes %.2f ms" % [chapter, cost])
		hold(&"move_forward", false)
		await stop()
