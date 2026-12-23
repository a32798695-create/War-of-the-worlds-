class_name TestCase
extends Node
## Base class for tests in tests/unit/test_*.gd. Every method whose name starts
## with "test_" runs once and may await. Nodes added as children are freed after.

var failures: PackedStringArray = []
var checks := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s: expected %s, got %s" % [message, expected, actual])


func check_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(absf(actual - expected) <= tolerance, "%s: expected %.4f +/- %.4f, got %.4f" % [message, expected, tolerance, actual])


## Microseconds this thread has had to itself: the clock on the wall less the time it stood waiting
## for a processor. Other programs on the computer do not make a test fail that way.
static func work_clock() -> int:
	var words := FileAccess.get_file_as_string("/proc/thread-self/schedstat").split(" ")
	return Time.get_ticks_usec() - (words[1].to_int() / 1000 if words.size() > 1 else 0)


func wait_physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


## Optional hooks around every test method.
func before_each() -> void:
	pass


func after_each() -> void:
	pass
