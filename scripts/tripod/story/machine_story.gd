class_name MachineStory
extends Node3D
## The machine's own day: it wakes under the green of a town, finds its legs, calls the others,
## empties the streets, walks to the works, lights them, and when the others stand around it the
## long note ends the march (Game.end_session(&"done")).
##
## Every goal can be reached in more than one way, and none of them waits for a deed of violence:
## the streets also empty for a warning or for time, the works also burn when their sheds are
## trodden down, and the others come whether they are gathered or not. In the chapter "quiet" there
## are no goals: two others walk on the hills and answer.

const STAGES: Array[StringName] = [&"walk", &"call", &"town", &"works", &"light", &"others", &"note"]
## Metres to walk before the first goal is reached.
const LEGS := 90.0
## The streets are empty when so many of those are left who were there; or after so many seconds.
const EMPTY := 0.32
const TOWN_REACH := 170.0
const TOWN_LEAST := 25.0
const TOWN_PATIENCE := 100.0
## Who walks this far away has left the town behind.
const TOWN_LEFT := 620.0
const TOWN_TAKES := 45
## So close to the works counts as there, and so many seconds of the ray set them alight. A
## shed that is trodden down is worth some of them.
const WORKS_REACH := 330.0
const WORKS_FIRE := 300.0
const LIGHT_SECONDS := 5.0
const SHED_WORTH := 2.0
## So many of the others have to stand beside the player.
const NEEDED := 2
const OTHERS_PATIENCE := 200.0
## The end: when the others sound, all together, and when the day is over.
const LAST_ANSWERS: Array[float] = [3.2, 5.0, 6.6]
const LAST_CHORD := 10.0
const LAST_SECONDS := 15.0

var goal: StringName = &""
var title := ""
var detail := ""
var company := MachineCompany.new()
var beacons := MachineBeacons.new()
var embers := MachineEmbers.new()
var steam := MachineSteam.new()
var columns := MachineColumns.new()
var record := MachineRecord.new()

var _will: MachineWill
var _town := Vector3.ZERO
var _town_name := "Fennick"
var _works := Vector3.ZERO
var _works_name := "the works"
var _time := 0.0
var _due := 0.0
var _crowd := 0
var _lit := 0.0
var _spread := 0
var _spread_due := 0.0
var _fire_at := Vector3.INF
var _once: Dictionary[StringName, bool] = {}
## Others that have answered the present call.
var _answers := 0
var _end := -1.0
var _begun := false
## Lines that wait for a quiet moment, and seconds until it comes.
var _lines: Array[String] = []
var _quiet := 0.0
var _resumed := false


func _ready() -> void:
	add_to_group(&"story")
	_will = Game.player as MachineWill
	if _will == null:
		set_process(false)
		return
	_resumed = not Game.resume_state.is_empty()
	_will.took_control.connect(_on_took_control)
	Events.building_fell.connect(_on_building_fell)
	Events.session_ready.connect(_on_session_ready)
	Events.session_ending.connect(func() -> void:
		record.write(_will)
		set_process(false))
	_find_places()


func _find_places() -> void:
	var town: SettlementInfo = null
	var works: SettlementInfo = null
	for place: SettlementInfo in Game.world.get_settlements():
		if town == null or place.population > town.population:
			town = place
		if place.kind == SettlementInfo.Kind.INDUSTRIAL and (works == null or place.population > works.population):
			works = place
	if town:
		_town = town.plaza
		_town_name = town.name
	if works:
		_works = works.center
		_works_name = works.name
		steam.find(_works)
	else:
		_works = _town


func _on_session_ready() -> void:
	if not _resumed and Game.chapter != &"quiet" and Game.chapter != &"march":
		Events.notice.emit(MachineLines.RISING, 0)


func _on_took_control(machine: Node3D) -> void:
	record.follow(machine as Harrow)
	_will.horn.sounded.connect(_on_horn)
	if not _resumed:
		_begin()


## The first minute of a new day.
func _begin() -> void:
	_begun = true
	if Game.chapter == &"quiet":
		company.settle(_open(PackedVector2Array([Vector2(740, -850), Vector2(-1130, -480)])))
		set_goal(&"free")
		return
	company.settle(_open(PackedVector2Array([Vector2(2830, -1390), Vector2(2280, 2860), Vector2(3560, 1500)])))
	_crowd = maxi(Game.population.count_in_radius(_town, TOWN_REACH), 1)
	_say(&"wake", MachineLines.WAKE)
	set_goal(&"walk")


## Only places that lie in this valley.
static func _open(places: PackedVector2Array) -> PackedVector2Array:
	var most := Game.world.get_half_extent() - 150.0
	var out := PackedVector2Array()
	for at in places:
		if maxf(absf(at.x), absf(at.y)) < most:
			out.append(at)
	return out


# --- Goals ------------------------------------------------------------------------------------------

func set_goal(id: StringName) -> void:
	goal = id
	_time = 0.0
	if id == &"":
		title = ""
		detail = ""
	else:
		title = _fill(MachineLines.GOALS[id][0])
		detail = _fill(MachineLines.GOALS[id][1])
	match id:
		&"works":
			var ring := PackedVector2Array()
			for angle: float in [-1.65, 1.75, 0.35]:
				ring.append(Vector2(_works.x, _works.z) + Vector2.from_angle(angle) * 860.0)
			company.send(_open(ring))
		&"others":
			company.gather()
	Events.objective_changed.emit(title, detail)


func _fill(text: String) -> String:
	return MachineLines.fill(text, _town_name, _works_name)


## Places to go to for the present goal, nearest first.
func get_goals() -> PackedVector3Array:
	match goal:
		&"town":
			for spot: Dictionary in Game.population.get_hotspots(8):
				if (spot.position as Vector3).distance_to(_town) < 420.0:
					return PackedVector3Array([spot.position])
			return PackedVector3Array([_town])
		&"works", &"light":
			return PackedVector3Array([_works])
		&"others":
			var out := PackedVector3Array()
			for fellow in company.fellows:
				if not fellow.is_there():
					out.append(fellow.machine.global_position)
			return out
	return PackedVector3Array()


func _process(delta: float) -> void:
	if not Game.is_in_session() or _will.get_machine() == null:
		return
	beacons.advance(delta, _will.get_machine() as Harrow)
	if _begun and Game.chapter != &"quiet":
		var machine := _will.get_machine() as Harrow
		embers.advance(delta, machine, record, columns, self)
		steam.advance(delta, (goal == &"works" or goal == &"light") and _lit < LIGHT_SECONDS, columns, self, machine.global_position)
		columns.advance(delta, machine.fx)
	_speak(delta)
	if _end >= 0.0:
		_finish(delta)
		return
	_time += delta
	_burn(delta)
	_due -= delta
	if _due > 0.0:
		return
	_due = 0.5
	if _will.is_in_control():
		record.advance(_will.get_machine() as Harrow)
		record.write(_will)
		_check()


## Looks twice a second whether the present goal has been reached.
func _check() -> void:
	var here := _will.global_position
	match goal:
		&"walk":
			if record.distance > LEGS * 0.5:
				_say(&"steps", MachineLines.FIRST_STEPS)
			if record.distance > LEGS:
				set_goal(&"call")
		&"town":
			_check_town(here)
		&"works":
			if Game.world.get_water_depth(here.x, here.z) > 1.5:
				_say(&"wading", MachineLines.WADING)
			var away := here.distance_to(_works)
			if away < 1300.0:
				_say(&"near", MachineLines.NEAR_WORKS)
			if away < WORKS_REACH:
				set_goal(&"light")
		&"light":
			if _lit >= LIGHT_SECONDS:
				_say(&"lit", MachineLines.LIT)
				_spread = 9
				set_goal(&"others")
		&"others":
			var there := company.count_there()
			record.others = maxi(record.others, there)
			if there > 0:
				_say(&"first", MachineLines.FIRST_HERE)
			if there >= mini(NEEDED, company.fellows.size()) or _time > OTHERS_PATIENCE:
				if there > 1:
					_say(&"all", MachineLines.ALL_HERE)
				set_goal(&"note")
		&"free":
			if _time > 14.0:
				set_goal(&"")


func _check_town(here: Vector3) -> void:
	var left := Game.population.count_in_radius(_town, TOWN_REACH) / float(_crowd)
	if left < 0.75:
		_say(&"half", MachineLines.HALF_GONE)
	if here.distance_to(_town) > TOWN_LEFT:
		_say(&"town", MachineLines.TOWN_LEFT)
		set_goal(&"works")
	elif left < EMPTY and _time > TOWN_LEAST or _will.trigger.taken >= TOWN_TAKES or _time > TOWN_PATIENCE:
		_say(&"town", MachineLines.TOWN_DONE)
		set_goal(&"works")


## A line, once. While the ray is out, and for a moment after another line, it waits.
func _say(id: StringName, text: String) -> void:
	if not _once.has(id):
		_once[id] = true
		_lines.append(_fill(text))


func _speak(delta: float) -> void:
	_quiet -= delta
	if _lines.is_empty() or _quiet > 0.0 or _will.trigger != null and _will.trigger.is_open():
		return
	_quiet = 4.0
	Events.notice.emit(_lines.pop_front(), 0)


# --- What the player does -------------------------------------------------------------------------------

func _on_horn(id: StringName) -> void:
	if id == &"gather":
		company.gather()
	if goal == &"call" and id != &"warning":
		if company.fellows.is_empty():
			Events.notice.emit(MachineLines.NO_ONE, 0)
		else:
			_will.horn.answered.connect(_on_answered)
			get_tree().create_timer(18.0, false).timeout.connect(_after_call)
	elif goal == &"note" and id == &"long":
		_begin_end()


func _on_answered(_other: Harrow) -> void:
	if goal != &"call":
		return
	if _answers < MachineLines.ANSWERS.size():
		Events.caption.emit(MachineLines.ANSWERS[_answers], 4.0)
	_answers += 1
	if _answers >= company.fellows.size():
		_after_call()


func _after_call() -> void:
	if goal == &"call":
		_say(&"answered", MachineLines.ANSWERED)
		set_goal(&"town")


## The ray on the works sets them alight, and the fire goes on by itself.
func _burn(delta: float) -> void:
	var trigger := _will.trigger
	if trigger and trigger.weapon.phase == HarrowWeapon.Phase.FIRE and trigger.weapon.impact.distance_to(_works) < WORKS_FIRE:
		_lit += delta
		_fire_at = trigger.weapon.impact
	_spread_due -= delta
	if _spread > 0 and _spread_due <= 0.0 and _fire_at != Vector3.INF:
		_spread -= 1
		_spread_due = 1.3
		var near := Game.world.get_blockers(_fire_at, 70.0)
		if near.size() >= 6:
			var i := (_spread * 5) % (near.size() / 6) * 6
			Game.world.apply_impact(Vector3(near[i], Game.world.get_height(near[i], near[i + 1]) + 2.0, near[i + 1]), 7.0, 1.0, &"beam")


func _on_building_fell(place: Transform3D, _size: Vector3, _burnt: float) -> void:
	if place.origin.distance_to(_works) < WORKS_FIRE:
		_lit += SHED_WORTH
		_fire_at = place.origin


# --- The end ----------------------------------------------------------------------------------------------

func _begin_end() -> void:
	_end = 0.0
	_answers = 0
	goal = &""
	title = ""
	detail = ""
	Events.objective_changed.emit("", "")
	_will.let_go()


func _finish(delta: float) -> void:
	_end += delta
	while _answers < mini(company.fellows.size(), LAST_ANSWERS.size()) and _end > LAST_ANSWERS[_answers]:
		company.fellows[_answers].sound()
		_answers += 1
	if _end > LAST_CHORD and not _once.has(&"chord"):
		_say(&"chord", MachineLines.LAST)
		for fellow in company.fellows:
			fellow.sound()
	if _end > LAST_SECONDS:
		set_process(false)
		record.write(_will)
		Game.end_session(&"done")


# --- Saved games ---------------------------------------------------------------------------------------------

func save_state() -> Dictionary:
	# Whoever leaves during the last note sounds it again.
	return {
		"goal": "note" if _end >= 0.0 else String(goal), "time": _time, "crowd": _crowd, "lit": _lit, "fire": _fire_at, "said": PackedStringArray(_once.keys()),
		"record": record.save_state(), "company": company.save_state(), "began": _begun, "beacons": beacons.save_state(),
		"embers": embers.save_state(),
	}


func load_state(state: Dictionary) -> void:
	# Kept before the machine stood: the march begins when it does.
	if state.is_empty() or not state.get("began", false):
		_resumed = false
		if _will.is_in_control():
			_begin()
		return
	_begun = true
	for id: String in state.said:
		_once[StringName(id)] = true
	record.load_state(state.record)
	company.load_state(state.company)
	beacons.load_state(state.get("beacons", []))
	embers.load_state(state.get("embers", {}))
	_lit = state.lit
	_fire_at = state.fire
	var was := StringName(state.goal)
	# Setting a goal sends the others away; they already know where they go.
	goal = was
	title = _fill(MachineLines.GOALS[was][0]) if was != &"" else ""
	detail = _fill(MachineLines.GOALS[was][1]) if was != &"" else ""
	_time = state.time
	_crowd = maxi(state.crowd, 1)
	Events.objective_changed.emit(title, detail)
