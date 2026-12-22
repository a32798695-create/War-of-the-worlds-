extends Node
## Runs every EmergenceEvent (autoload "Emergence").
##
## Time only moves in _physics_process, so pausing the tree pauses the event and
## Engine.time_scale speeds the whole sequence up for tests.

## The event that opens the invasion, or null.
var primary: EmergenceEvent
var active: Array[EmergenceEvent] = []
## Events whose machine has risen, in the order they ended.
var finished: Array[EmergenceEvent] = []

var _next_id := 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_physics_priority = -100


func _physics_process(delta: float) -> void:
	for event: EmergenceEvent in active.duplicate():
		event.advance(delta)
		_sort_out(event)


## Start the full six-phase sequence at a site.
func begin_primary(site: SiteInfo, profile: EmergenceProfile = null) -> EmergenceEvent:
	primary = _begin(site, profile, true)
	return primary


## A later machine: 26 strikes, 180 s, 120 s, without the weather build-up.
func begin_remote(site: SiteInfo, profile: EmergenceProfile = null) -> EmergenceEvent:
	return _begin(site, profile, false)


## Every event so far, the finished ones first.
func save_state() -> Array[Dictionary]:
	var states: Array[Dictionary] = []
	for event: EmergenceEvent in finished + active:
		states.append(event.save_state())
	return states


## Bring saved events back, each through the usual signals. A finished one goes
## straight to COMPLETE, so whoever opens the ground and raises the machine leaves
## both as they are after the event. find_site turns a position into its SiteInfo.
func continue_from(states: Array, find_site: Callable, primary_profile: EmergenceProfile) -> void:
	for state: Dictionary in states:
		var profile := primary_profile
		if not state.primary:
			profile = EmergenceProfile.new()
			profile.random_seed = state.seed
		var event := EmergenceEvent.new(find_site.call(state.position), profile, state.primary)
		event.id = _next_id
		_next_id += 1
		if state.primary:
			primary = event
		active.append(event)
		event.continue_from(state)
		_sort_out(event)


func reset() -> void:
	for event: EmergenceEvent in active:
		event.cancel()
	active.clear()
	finished.clear()
	primary = null


func _sort_out(event: EmergenceEvent) -> void:
	if event.is_running() or not active.has(event):
		return
	active.erase(event)
	if event.phase == EmergenceEvent.Phase.COMPLETE:
		finished.append(event)


func _begin(site: SiteInfo, profile: EmergenceProfile, is_primary: bool) -> EmergenceEvent:
	if profile == null:
		profile = EmergenceProfile.new()
		profile.random_seed = 26 + _next_id * 7919
	var event := EmergenceEvent.new(site, profile, is_primary)
	event.id = _next_id
	_next_id += 1
	active.append(event)
	event.start()
	return event
