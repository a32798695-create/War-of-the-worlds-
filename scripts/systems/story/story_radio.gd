class_name StoryRadio
extends Node
## The survey radio on the player's belt. Voices without words, and what they
## say in writing. One line at a time, in order, with room to breathe.

enum Reception { CLEAR, BROKEN, LOST }

const SOUNDS: Dictionary[int, StringName] = {Reception.CLEAR: &"radio_calm", Reception.BROKEN: &"radio_broken", Reception.LOST: &"radio_lost"}
const SECONDS_PER_LETTER := 0.062
const GAP := 1.6

## Everything said so far, for the pause menu and for tests.
var said := PackedStringArray()

var _queue: Array[Dictionary] = []
var _wait := 0.0


## Say a line after what is already waiting. after is extra silence before it.
func say(text: String, quality := Reception.CLEAR, after := 0.0) -> void:
	_queue.append({"text": text, "reception": quality, "after": after})
	if _queue.size() == 1:
		_wait = maxf(_wait, after)


## Drop lines that have been overtaken by events.
func hush() -> void:
	_queue.clear()


func is_busy() -> bool:
	return not _queue.is_empty() or _wait > 0.0


static func seconds_for(text: String) -> float:
	return clampf(text.length() * SECONDS_PER_LETTER + 1.2, 3.0, 9.0)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _queue.is_empty():
		return
	var line: Dictionary = _queue.pop_front()
	var length := seconds_for(line.text)
	Sfx.play_ui(SOUNDS[line.reception])
	Events.caption.emit(line.text, length)
	said.append(line.text)
	_wait = length + GAP + (float(_queue[0].after) if not _queue.is_empty() else 0.0)
