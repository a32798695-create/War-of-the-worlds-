class_name SoundGuard
extends Node
## Keeps a fault of Godot 4.8 from crashing the game in its sound thread.
##
## When a voice changes its volume, the engine frees the old values two frames later, even
## if the sound thread was interrupted while it copied them (AudioServer::_mix_step). Taking
## that thread's lock once a frame proves that it is done with them.
##
## Phones and Macs do without it. Their sound thread goes before all others, so it is not
## held up that long, and it plays a gap whenever it finds the lock taken.

const PLATFORMS: PackedStringArray = ["Linux", "Windows"]


func _init() -> void:
	name = "SoundGuard"
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Behind everything else, so that a wait is not counted as somebody's work.
	process_priority = 2000000


func _ready() -> void:
	set_process(PLATFORMS.has(OS.get_name()))


func _process(_delta: float) -> void:
	AudioServer.lock()
	AudioServer.unlock()
