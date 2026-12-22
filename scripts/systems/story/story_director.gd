class_name StoryDirector
extends Node3D
## Tells the day: a county surveyor reads tremor gauges around a small town, the
## sky turns, and in the end there is one road out.
##
## The event's own phase and progress drive every line, so skipping ahead or
## fast-forward always lands in the right place. The director never ends a
## session by itself; the player leaves through an exit or is taken.

const GAUGE: PackedScene = preload("res://scenes/player/gauge.tscn")
const BOX: PackedScene = preload("res://scenes/player/supply_box.tscn")
const EXIT: PackedScene = preload("res://scenes/player/barrier.tscn")
const GAUGES := 4
const RADIO_KINDS: Array[StringName] = [&"clear", &"broken", &"lost"]
## Seconds before "it has seen you" may be said again.
const SPOTTED_PAUSE := 22.0
## Who has read every gauge and felt the green hum has nothing left to wait for:
## the first dark cloud comes this many seconds later.
const STORM_AFTER_HUM := 12.0

var radio := StoryRadio.new()
var record := StoryRecord.new()
## What the HUD, the map and the pause menu show.
var goal: StringName = &""
var title := ""
var detail := ""
var gauges: Array[StoryGauge] = []
var boxes: Array[PlayerSupplyBox] = []
var exits: Array[StoryExit] = []

var _stage := -1
var _cues: Array = []
var _next := 0
var _stage_time := 0.0
var _seen_at := -INF
var _clock := 0.0
var _once: Dictionary[StringName, bool] = {}
var _slow := 0.0
var _storm_in := INF
var _over := false


func _ready() -> void:
	add_to_group(&"story")
	add_child(radio)
	Events.session_ready.connect(_begin)
	Events.session_ending.connect(_finish)
	Events.emergence_phase_changed.connect(_on_event_phase)
	Events.emergence_strike.connect(_on_strike)
	Events.machine_spotted_player.connect(func(_machine: Node3D) -> void: _on_spotted())
	Events.machine_lost_player.connect(func(_machine: Node3D) -> void:
		if Game.is_in_session():
			Events.notice.emit("It has lost you.", 1))


func _begin() -> void:
	var player := Game.player as PlayerBody
	if player:
		player.tools.shouted.connect(_on_shouted)
	_place_things()
	if Game.chapter == &"prologue":
		_enter(EmergenceEvent.Phase.PENDING)
		set_goal(&"readings")
	elif Game.chapter == &"free_roam":
		set_goal(&"walk")
	record.write()


func _place_things() -> void:
	var start := Game.player.global_position if Game.player else Vector3.ZERO
	_place_gauges(StorySites.gauges(start, centre(), GAUGES))
	var spots := StorySites.supplies()
	for i in spots.size():
		spots[i].y = Game.world.get_floor_height(spots[i].x, spots[i].z)
	_place_boxes(spots)
	for site in StorySites.exits():
		var way := EXIT.instantiate() as StoryExit
		way.site = site
		way.position = Vector3(site.position.x, Game.world.get_floor_height(site.position.x, site.position.z), site.position.z)
		way.rotation.y = site.yaw
		add_child(way)
		way.left.connect(_on_left)
		exits.append(way)


func _place_gauges(spots: PackedVector3Array) -> void:
	for gauge in gauges:
		gauge.free()
	gauges.clear()
	for i in spots.size():
		var gauge := GAUGE.instantiate() as StoryGauge
		gauge.place = "Gauge %d of %d" % [i + 1, spots.size()]
		gauge.base = 0.10 + 0.05 * i
		gauge.position = spots[i]
		gauge.rotation.y = i * 1.9 + 0.4
		add_child(gauge)
		gauge.was_read.connect(_on_gauge_read)
		gauges.append(gauge)
	record.readings_total = gauges.size()


func _place_boxes(spots: PackedVector3Array) -> void:
	for box in boxes:
		box.free()
	boxes.clear()
	for spot in spots:
		var box := BOX.instantiate() as PlayerSupplyBox
		box.position = spot
		box.rotation.y = fposmod(spot.x * 1.7 + spot.z, TAU)
		add_child(box)
		boxes.append(box)


## What a stored day needs to go on with the same errand. The places are kept too:
## where a gauge finds free ground depends on what stood around the player then.
func save_state() -> Dictionary:
	var state := {
		"goal": String(goal), "readings": record.readings, "warned": record.warned, "said": PackedStringArray(_once.keys()),
		"stage_time": _stage_time, "storm_in": _storm_in,
		"gauges": PackedVector3Array(), "read": PackedByteArray(), "boxes": PackedVector3Array(), "opened": PackedByteArray(),
	}
	for gauge in gauges:
		state.gauges.append(gauge.position)
		state.read.append(int(gauge.is_done()))
	for box in boxes:
		state.boxes.append(box.position)
		state.opened.append(int(box.is_open()))
	return state


## Runs after the event is back at its moment, which has already begun the right
## stage. Whatever belongs to the time before now has been said.
func load_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	radio.hush()
	_place_gauges(state.gauges)
	for i in gauges.size():
		if state.read[i]:
			gauges[i].stand_read()
	_place_boxes(state.boxes)
	for i in boxes.size():
		if state.opened[i]:
			boxes[i].stand_open()
	record.readings = state.readings
	record.warned = state.warned
	for id: String in state.said:
		_once[StringName(id)] = true
	_storm_in = state.storm_in
	_stage_time = state.stage_time
	while _next < _cues.size() and _now() >= float(_cues[_next][0]):
		_next += 1
	set_goal(StringName(state.goal))
	record.write()


## Where the event happens, whether it has begun or not.
func centre() -> Vector3:
	if Emergence.primary:
		return Emergence.primary.position()
	var sites := Game.world.get_sites(&"emergence")
	return sites[0].position if not sites.is_empty() else Vector3.ZERO


func has_people() -> bool:
	return Game.population.get_initial_count() > 0


## Places to walk to for the current goal, nearest first.
func get_goals() -> PackedVector3Array:
	var from := Game.get_focus_position()
	var out := PackedVector3Array()
	match goal:
		&"readings":
			for gauge in gauges:
				if not gauge.is_done():
					out.append(gauge.global_position)
		&"green":
			out.append(centre())
		&"warn", &"away", &"quiet":
			for spot: Dictionary in Game.population.get_hotspots(4):
				out.append(spot.position)
		&"leave":
			for way in exits:
				out.append(way.global_position)
	var sorted := Array(out)
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	return PackedVector3Array(sorted.slice(0, 3 if goal == &"leave" else 1))


func set_goal(id: StringName) -> void:
	goal = id
	if id == &"":
		title = ""
		detail = ""
	else:
		var words := StoryLines.GOALS[id]
		title = fill(words[0])
		var text: String = words[1] if has_people() or str(words[2]).is_empty() else words[2]
		detail = fill(text % [record.readings, record.readings_total] if id == &"readings" else text)
	Events.objective_changed.emit(title, detail)


## Put names into a line, and the key of an action where there is one: under
## fingers its button says what it does.
func fill(text: String) -> String:
	var values := {"town": _town(), "exit": _exit_name()}
	for action: StringName in [&"shout", &"flare", &"map"]:
		var key := UiDevice.name_of(action)
		values[action] = "" if key.is_empty() else " [%s]" % key
	return text.format(values)


func _town() -> String:
	var at := centre()
	for place: SettlementInfo in Game.world.get_settlements():
		if Vector2(place.center.x - at.x, place.center.z - at.z).length() < place.radius:
			return place.name
	return "Fennick"


func _exit_name() -> String:
	var from := Game.get_focus_position()
	var best := "road south"
	var near := INF
	for way in exits:
		var away := way.global_position.distance_to(from)
		if away < near and not way.site.name.is_empty():
			near = away
			best = way.site.name
	return best


func _process(delta: float) -> void:
	_clock += delta
	if _over or Game.session == null or not Game.is_in_session():
		return
	_stage_time += delta
	_run_cues()
	_storm_in -= delta
	if _storm_in <= 0.0:
		_storm_in = INF
		(Game.session as GameSession).begin_emergence()
	_slow -= delta
	if _slow <= 0.0:
		_slow = 1.0
		record.write()
		_notice_places()


# --- Stages -------------------------------------------------------------------

func _enter(stage: int) -> void:
	_stage = stage
	_stage_time = 0.0
	_cues = StoryLines.STAGES.get(stage, [])
	_next = 0


func _run_cues() -> void:
	while _next < _cues.size() and _now() >= float(_cues[_next][0]):
		var cue: Array = _cues[_next]
		_next += 1
		_speak(cue[1], fill(cue[2]))


## The measure the cues of this stage are written in.
func _now() -> float:
	var event := Emergence.primary
	if _stage == EmergenceEvent.Phase.PENDING:
		return 1.0 if _stage_time > 3.0 else -1.0
	if event == null or event.phase != _stage:
		return -1.0
	match _stage:
		EmergenceEvent.Phase.LIGHTNING:
			return event.strikes_done
		EmergenceEvent.Phase.COMPLETE:
			return _stage_time
	return event.get_phase_progress()


func _speak(kind: StringName, text: String) -> void:
	if RADIO_KINDS.has(kind):
		radio.say(text, RADIO_KINDS.find(kind) as StoryRadio.Reception)
	else:
		Events.notice.emit(text, 2 if kind == &"alert" else 0)


func _on_event_phase(event: EmergenceEvent, phase: int, _previous: int) -> void:
	if not event.is_primary:
		if phase == EmergenceEvent.Phase.LIGHTNING:
			_say_once(&"another", StoryLines.ANOTHER_SITE)
		return
	# Lines about the last stage would come too late now.
	radio.hush()
	_enter(phase)
	match phase:
		EmergenceEvent.Phase.DARK_CLOUDS, EmergenceEvent.Phase.YELLOW_CLOUDS:
			set_goal(&"warn" if has_people() else &"clear")
		EmergenceEvent.Phase.LIGHTNING:
			if goal == &"" or goal == &"walk" or goal == &"readings":
				set_goal(&"away")
		EmergenceEvent.Phase.WAIT:
			set_goal(&"quiet")
		EmergenceEvent.Phase.EMERGENCE:
			set_goal(&"run")
		EmergenceEvent.Phase.COMPLETE:
			for way in exits:
				way.is_open = true
			set_goal(&"leave")


func _on_strike(event: EmergenceEvent, index: int, _total: int, _position: Vector3) -> void:
	if event.is_primary and index >= 3 and goal in [&"warn", &"clear"]:
		set_goal(&"away")


# --- What the player does -------------------------------------------------------

func _on_gauge_read(_gauge: StoryGauge) -> void:
	record.readings += 1
	Sfx.play_ui(&"ui_notice")
	if Emergence.primary:
		_say_once(&"late", StoryLines.LATE_READING)
		return
	radio.hush()
	radio.say(StoryLines.READINGS[mini(record.readings, StoryLines.READINGS.size()) - 1], StoryRadio.Reception.CLEAR, 0.6)
	if goal == &"readings":
		set_goal(&"readings" if record.readings < record.readings_total else &"green")


func _on_shouted(heard: int) -> void:
	record.warned += heard
	if record.warned >= 30:
		_say_once(&"some", StoryLines.WARNED_SOME)
	if record.warned >= 150:
		_say_once(&"many", StoryLines.WARNED_MANY)


func _on_spotted() -> void:
	if _clock - _seen_at < SPOTTED_PAUSE or not Game.is_in_session():
		return
	_seen_at = _clock
	Events.notice.emit("It has seen you. Get something in between.", 2)


## Things that happen because of where the player stands.
func _notice_places() -> void:
	if Game.player == null:
		return
	var here := Game.player.global_position
	if goal == &"green" and here.distance_to(centre()) < 38.0:
		if not _once.has(&"hum"):
			_once[&"hum"] = true
			Events.notice.emit("The ground hums through the soles of your boots.", 0)
			Sfx.play_3d(&"ground_tremor", centre())
			Events.camera_shake.emit(centre(), 0.25, 120.0, 2.4)
			if Emergence.primary == null:
				_storm_in = STORM_AFTER_HUM
	if goal == &"walk" and _clock > 14.0:
		set_goal(&"")
	if goal == &"leave":
		for way in exits:
			if way.global_position.distance_to(here) < 170.0:
				_say_once(&"near", StoryLines.NEARLY_OUT)


func _say_once(id: StringName, text: String) -> void:
	if not _once.has(id):
		_once[id] = true
		radio.say(fill(text), StoryRadio.Reception.BROKEN if Game.phase == Game.Phase.INVASION else StoryRadio.Reception.CLEAR)


func _on_left(_exit: StoryExit) -> void:
	Game.end_session(&"escaped")


func _finish() -> void:
	_over = true
	radio.hush()
	record.write()
