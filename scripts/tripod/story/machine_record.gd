class_name MachineRecord
extends RefCounted
## The figures of a march for the results page (Game.stats).
##
##   people, evacuated, taken, left   of the whole valley, as in the people's story
##   warned    people who heard the warning in time
##   time      seconds in the valley
##   distance  metres walked, steps: feet set down
##   houses    trodden down, burnt: things the ray has set alight
##   others    machines that came when they were called

var distance := 0.0
var steps := 0
var burnt: int:
	get:
		return _before + _alight.size()
var others := 0
## While true, what catches fire is not the machine's doing.
var deaf := false
var _last := Vector2.INF
var _alight: Dictionary[int, bool] = {}
var _before := 0


func follow(machine: Harrow) -> void:
	_last = machine.walk.body
	machine.walk.foot_landed.connect(func(_leg: int, _strength: float) -> void: steps += 1)
	Events.object_hurt.connect(func(id: int, fire: float, _wrecked: bool) -> void:
		if fire > 0.0 and not deaf:
			_alight[id] = true)


func advance(machine: Harrow) -> void:
	var now := machine.walk.body
	if _last != Vector2.INF:
		distance += now.distance_to(_last)
	_last = now


func write(will: MachineWill) -> void:
	var people := Game.population
	Game.stats = {
		"people": people.get_initial_count(), "evacuated": people.get_evacuated_count(),
		"taken": people.get_captured_count(), "left": people.get_active_count(),
		"warned": mini(will.horn.warned, people.get_initial_count()) if will.horn else 0,
		"time": (Game.session as GameSession).elapsed if Game.session else 0.0,
		"distance": distance, "steps": steps, "houses": will.care.trodden if will.care else 0, "burnt": burnt, "others": others,
	}


func save_state() -> Dictionary:
	return {"distance": distance, "steps": steps, "burnt": burnt, "others": others}


func load_state(state: Dictionary) -> void:
	distance = state.get("distance", 0.0)
	steps = state.get("steps", 0)
	_before = state.get("burnt", 0)
	others = state.get("others", 0)
