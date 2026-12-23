class_name SoundEntry
extends Resource
## How one sound id plays. Several streams are picked from at random.

@export var streams: Array[AudioStream] = []
## A long loop stays on the disk until somebody wants to hear it, and leaves the
## memory with its last voice. `streams` is empty then.
@export_file("*.ogg") var loop_file := ""
@export_range(-60.0, 24.0, 0.1, "suffix:dB") var volume_db := 0.0
@export_range(0.0, 12.0, 0.1, "suffix:dB") var volume_jitter_db := 1.0
@export_range(0.1, 4.0, 0.01) var pitch := 1.0
@export_range(0.0, 0.5, 0.01) var pitch_jitter := 0.05
@export var bus: StringName = &"Effects"
## Distance in metres at which the sound plays at its nominal level.
@export_range(0.1, 400.0, 0.1, "suffix:m") var unit_size := 10.0
## How much louder than at `unit_size` it may get close by.
@export_range(0.0, 24.0, 0.1, "suffix:dB") var near_db := 3.0
## Inaudible beyond this distance; the voice is not started at all.
@export_range(1.0, 8000.0, 1.0, "suffix:m") var max_distance := 200.0
## High frequencies are lost with distance down to this cutoff.
@export_range(200.0, 20500.0, 1.0, "suffix:Hz") var distance_cutoff_hz := 5000.0
## Arrive late at the speed of sound (thunder, distant footfalls).
@export var travel_delay := false
## Voices of this id allowed at once. The furthest is dropped first.
@export_range(1, 32) var max_voices := 6
## Kept when the pool is full. Higher wins.
@export_range(0, 10) var priority := 5
## Dull and quieten the sound when terrain or buildings stand in between.
@export var muffled := false
## Closed caption shown when captions are on, e.g. "[metal groans]".
@export var caption := ""


func is_silent() -> bool:
	return streams.is_empty() and loop_file.is_empty()


## Begins to read a long loop in the background. True as soon as pick() need not
## wait for the disk.
func fetch() -> bool:
	if loop_file.is_empty():
		return true
	match ResourceLoader.load_threaded_get_status(loop_file):
		ResourceLoader.THREAD_LOAD_LOADED:
			return true
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			# Nobody is reading it: it is here already, or somebody has to begin.
			if ResourceLoader.has_cached(loop_file):
				return true
			ResourceLoader.load_threaded_request(loop_file)
	return false


## One of the recordings, or null.
func pick() -> AudioStream:
	if loop_file.is_empty():
		return null if streams.is_empty() else streams.pick_random()
	if ResourceLoader.load_threaded_get_status(loop_file) == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(loop_file)
	return load(loop_file)
