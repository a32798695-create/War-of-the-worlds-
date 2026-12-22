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


func wait_physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


## Optional hooks around every test method.
func before_each() -> void:
	pass


func after_each() -> void:
	pass
