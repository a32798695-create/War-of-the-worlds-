class_name SoundEntry
extends Resource
## How one sound id plays. Several streams are picked from at random.

@export var streams: Array[AudioStream] = []
@export_range(-60.0, 24.0, 0.1, "suffix:dB") var volume_db := 0.0
@export_range(0.0, 12.0, 0.1, "suffix:dB") var volume_jitter_db := 1.0
@export_range(0.1, 4.0, 0.01) var pitch := 1.0
@export_range(0.0, 0.5, 0.01) var pitch_jitter := 0.05
@export var bus: StringName = &"Effects"
## Distance in metres at which the sound plays at its nominal level.
@export_range(0.1, 400.0, 0.1, "suffix:m") var unit_size := 10.0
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
