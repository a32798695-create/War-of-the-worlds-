extends Node
## Runs every EmergenceEvent (autoload "Emergence").
##
## Time only moves in _physics_process, so pausing the tree pauses the event and
## Engine.time_scale speeds the whole sequence up for tests.

## The event that opens the invasion, or null.
var primary: EmergenceEvent
var active: Array[EmergenceEvent] = []

var _next_id := 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_physics_priority = -100


func _physics_process(delta: float) -> void:
	for event: EmergenceEvent in active.duplicate():
		event.advance(delta)
		if not event.is_running():
			active.erase(event)


## Start the full six-phase sequence at a site.
func begin_primary(site: SiteInfo, profile: EmergenceProfile = null) -> EmergenceEvent:
	primary = _begin(site, profile, true)
	return primary


## A later machine: 26 strikes, 180 s, 120 s, without the weather build-up.
func begin_remote(site: SiteInfo, profile: EmergenceProfile = null) -> EmergenceEvent:
	return _begin(site, profile, false)


func reset() -> void:
	for event: EmergenceEvent in active:
		event.cancel()
	active.clear()
	primary = null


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
