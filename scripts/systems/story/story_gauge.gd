class_name StoryGauge
extends Node3D
## One of the county's tremor gauges. Holding still beside it for a few seconds
## takes a reading. Its lamp blinks until it has been read.

signal was_read(gauge: StoryGauge)

const HOLD := 4.0

@export var lamp: OmniLight3D

## Shown on the reading panel.
var place := "Gauge"
## How strongly the ground hums here, 0..1, before the story adds to it.
var base := 0.15

var _done := false
var _clock := randf() * 2.0


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"gauge")


func is_done() -> bool:
	return _done


## Read before the day was interrupted.
func stand_read() -> void:
	_done = true


func get_prompt() -> String:
	return "" if _done else "Read the gauge"


func get_hold_seconds() -> float:
	return HOLD


func get_reach() -> float:
	return 2.8


func get_place() -> String:
	return place


## 0..1. The ground gets louder as the event goes on.
func get_tremor() -> float:
	var event := Emergence.primary
	if event == null:
		return base
	match event.phase:
		EmergenceEvent.Phase.WAIT:
			return lerpf(0.5, 0.0, smoothstep(0.0, 0.35, event.get_phase_progress()))
		EmergenceEvent.Phase.EMERGENCE:
			return 1.0
		EmergenceEvent.Phase.COMPLETE:
			return 0.6
	return clampf(base + 0.12 * event.phase + 0.4 * event.strikes_done / EmergenceProfile.STRIKE_COUNT, 0.0, 1.0)


func interact(_player: PlayerBody) -> void:
	_done = true
	was_read.emit(self)


func _process(delta: float) -> void:
	_clock += delta
	lamp.visible = not _done and fmod(_clock, 1.9) < 0.14
