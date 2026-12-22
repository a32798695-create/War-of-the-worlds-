class_name EmergenceEvent
extends RefCounted
## One underground emergence, as a deterministic timeline.
##
## The timeline owns time and nothing else. Weather, machine, sound and crowd
## systems follow `phase`, `phase_time` and the signals on Events, which keeps
## them synchronised with each other however heavy the frame is.
##
## advance() walks across phase borders carrying the remainder over, so
## durations are exact in event time and never drift with the frame rate.

enum Phase { PENDING, DARK_CLOUDS, YELLOW_CLOUDS, LIGHTNING, WAIT, EMERGENCE, COMPLETE, CANCELLED }

const PHASE_NAMES: Dictionary[int, StringName] = {
	Phase.PENDING: &"pending",
	Phase.DARK_CLOUDS: &"dark_clouds",
	Phase.YELLOW_CLOUDS: &"yellow_clouds",
	Phase.LIGHTNING: &"lightning",
	Phase.WAIT: &"wait",
	Phase.EMERGENCE: &"emergence",
	Phase.COMPLETE: &"complete",
	Phase.CANCELLED: &"cancelled",
}

var id := 0
## The designated location every strike hits and the machine rises from.
var site: SiteInfo
var profile: EmergenceProfile
## The first event also drives the regional weather. Later ones happen under a
## sky that is already dark and start at the lightning.
var is_primary := true

var phase: Phase = Phase.PENDING
## Seconds since the current phase began.
var phase_time := 0.0
## Seconds since the event began.
var event_time := 0.0
var strikes_done := 0

## Event-time stamps, for tests and debugging.
var last_strike_at := -1.0
var wait_started_at := -1.0
var rise_started_at := -1.0
var rise_ended_at := -1.0

var _schedule := PackedFloat64Array()


func _init(p_site: SiteInfo = null, p_profile: EmergenceProfile = null, p_primary := true) -> void:
	site = p_site if p_site else SiteInfo.make(&"emergence", "", Vector3.ZERO, 30.0)
	profile = p_profile if p_profile else EmergenceProfile.new()
	is_primary = p_primary
	_schedule = profile.build_strike_schedule()


func position() -> Vector3:
	return site.position


func is_running() -> bool:
	return phase != Phase.PENDING and phase != Phase.COMPLETE and phase != Phase.CANCELLED


## Length of a phase in seconds. Lightning lasts until its final strike.
func get_phase_duration(p: Phase = phase) -> float:
	match p:
		Phase.DARK_CLOUDS:
			return profile.dark_clouds_seconds
		Phase.YELLOW_CLOUDS:
			return profile.yellow_clouds_seconds
		Phase.LIGHTNING:
			return _schedule[_schedule.size() - 1]
		Phase.WAIT:
			return EmergenceProfile.WAIT_SECONDS
		Phase.EMERGENCE:
			return EmergenceProfile.RISE_SECONDS
	return 0.0


## 0..1 through the current phase.
func get_phase_progress() -> float:
	var d := get_phase_duration()
	return clampf(phase_time / d, 0.0, 1.0) if d > 0.0 else 1.0


## 0 before the ground opens .. 1 when fully emerged.
func get_rise_progress() -> float:
	match phase:
		Phase.EMERGENCE:
			return get_phase_progress()
		Phase.COMPLETE:
			return 1.0
	return 0.0


func get_strike_time(index_1_based: int) -> float:
	return _schedule[index_1_based - 1]


func start() -> void:
	if phase != Phase.PENDING:
		return
	Events.emergence_started.emit(self)
	_enter(Phase.DARK_CLOUDS if is_primary else Phase.LIGHTNING)


func cancel() -> void:
	if is_running():
		_enter(Phase.CANCELLED)


## Advance by delta seconds of game time, crossing as many borders as needed.
func advance(delta: float) -> void:
	var remaining := delta
	while remaining > 0.0 and is_running():
		var step := remaining
		if phase == Phase.LIGHTNING:
			# Stop exactly on the next strike so it carries the right timestamp.
			step = minf(step, maxf(_schedule[strikes_done] - phase_time, 0.0))
		else:
			step = minf(step, maxf(get_phase_duration() - phase_time, 0.0))
		phase_time += step
		event_time += step
		remaining -= step
		if phase == Phase.LIGHTNING:
			if phase_time >= _schedule[strikes_done] - 1e-9:
				_strike()
		elif phase_time >= get_phase_duration() - 1e-9:
			_enter((phase + 1) as Phase)


## Jump to a moment, for testing and chapter select. progress is 0..1 through that
## phase. Skipped strikes are counted as done but not replayed.
func skip_to(target: Phase, progress := 0.0) -> void:
	_jump(target, clampf(progress, 0.0, 1.0) * get_phase_duration(target))


## Everything continue_from() needs to go on from this very moment.
func save_state() -> Dictionary:
	return {
		"primary": is_primary, "position": site.position, "seed": profile.random_seed,
		"phase": phase, "phase_time": phase_time, "event_time": event_time,
	}


func continue_from(state: Dictionary) -> void:
	_jump(state.phase, state.phase_time)
	event_time = state.event_time


func _jump(target: Phase, seconds: float) -> void:
	if phase == Phase.PENDING:
		Events.emergence_started.emit(self)
	strikes_done = 0
	if target > Phase.LIGHTNING:
		strikes_done = EmergenceProfile.STRIKE_COUNT
	elif target == Phase.LIGHTNING:
		# The last strike ends the phase, so it can never be already done.
		while strikes_done < EmergenceProfile.STRIKE_COUNT - 1 and _schedule[strikes_done] <= seconds:
			strikes_done += 1
	_enter(target, seconds)


func _strike() -> void:
	strikes_done += 1
	last_strike_at = event_time
	Events.emergence_strike.emit(self, strikes_done, EmergenceProfile.STRIKE_COUNT, site.position)
	if strikes_done >= EmergenceProfile.STRIKE_COUNT:
		_enter(Phase.WAIT)


func _enter(next: Phase, at := 0.0) -> void:
	var previous := phase
	phase = next
	phase_time = at
	match next:
		Phase.WAIT:
			wait_started_at = event_time
		Phase.EMERGENCE:
			rise_started_at = event_time
		Phase.COMPLETE:
			rise_ended_at = event_time
	Events.emergence_phase_changed.emit(self, next, previous)
	if next == Phase.COMPLETE:
		Events.emergence_completed.emit(self)
