class_name CivClip
extends RefCounted
## One movement as a single figure plays it.

var name: StringName
var animation: Animation
## A round takes so many seconds and covers so many metres (0: stands).
var seconds := 1.0
var way := 0.0
## Shape of the hands, see CivAvatar.HANDS.
var hands := 0
var loops := false


func _init(library: AnimationLibrary, clip: String, time: float, metres: float, grip: int, repeats: int) -> void:
	name = StringName(clip)
	animation = library.get_animation(name)
	seconds = time
	way = metres
	hands = grip
	loops = repeats != 0
