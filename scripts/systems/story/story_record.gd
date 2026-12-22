class_name StoryRecord
extends RefCounted
## The figures of a session for the results page.

var readings := 0
var readings_total := 0
var warned := 0


## Fill Game.stats from the services and the player as they are now.
func write() -> void:
	var people := Game.population
	var player := Game.player as PlayerBody
	Game.stats = {
		"people": people.get_initial_count(),
		"evacuated": people.get_evacuated_count(),
		"taken": people.get_captured_count(),
		"left": people.get_active_count(),
		"warned": mini(warned, people.get_initial_count()),
		"time": (Game.session as GameSession).elapsed if Game.session else 0.0,
		"distance": player.travelled if player else 0.0,
		"times_taken": player.exposure.times_taken if player else 0,
		"readings": readings,
		"readings_total": readings_total,
	}
