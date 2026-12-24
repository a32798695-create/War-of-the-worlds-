extends Node
## Records what the game sounds like at one moment of the story, in real time. For people who cannot
## listen: tools/audio/heard.py says how loud each second is on headphones and on a phone's speaker.
## Use through tools/common/listen.sh.
##
##   --chapter=invasion   Game.chapter to start in (default prologue)
##   --phase=3 --at=0.2   phase of the first event to jump to, and how far into it
##   --stand=90           put the player this many metres from --by=event or --by=machine
##   --place=14,1318      or put them here
##   --advance=5          seconds to play before recording
##   --seconds=30         how long to record
##   --bus=Thunder        record one bus alone, after its effects (default Master)
##   --out=/abs/file.wav

var _options: Dictionary[String, String] = {}
var _since := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument: String in OS.get_cmdline_user_args():
		_options[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	Events.emergence_strike.connect(func(event: EmergenceEvent, i: int, _n: int, at: Vector3) -> void:
		if event.is_primary:
			_say("strike %d, %.0f m away" % [i + 1, _away(at)]))
	Events.machine_footfall.connect(func(_m: Node3D, at: Vector3, strength: float) -> void: _say("machine's foot, %.0f m away, strength %.2f" % [_away(at), strength]))
	Events.caption.connect(func(text: String, _seconds: float) -> void: _say(text))
	Events.machine_horn.connect(func(_m: Node3D, at: Vector3) -> void: _say("horn, %.0f m away" % _away(at)))
	Events.machine_weapon_fired.connect(func(_m: Node3D, _o: Vector3, at: Vector3) -> void: _say("ray, %.0f m away" % _away(at)))
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 60
	Game.chapter = StringName(_options.get("chapter", "prologue"))
	var session := (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	get_tree().root.add_child(session)
	if not session.is_ready:
		await Events.session_ready
	if _options.has("phase"):
		# The story sets the event going a moment after the game is ready.
		var guard := Time.get_ticks_msec() + 20000
		while Emergence.primary == null and Time.get_ticks_msec() < guard:
			await get_tree().process_frame
		if Emergence.primary == null:
			push_error("listen: no event in this chapter")
			get_tree().quit(1)
			return
		Emergence.primary.skip_to(int(_options["phase"]) as EmergenceEvent.Phase, float(_options.get("at", "0")))
	if _options.get("by", "event") == "machine":
		var guard := Time.get_ticks_msec() + 20000
		while Game.machines.get_machines().is_empty() and Time.get_ticks_msec() < guard:
			await get_tree().process_frame
	if _options.has("stand"):
		ViewPoint.stand(float(_options["stand"]), _options.get("by", "event"))
	if _options.has("place"):
		var place := (_options["place"] as String).split_floats(",")
		(Game.player as PlayerBody).place(Vector3(place[0], Game.world.get_height(place[0], place[1]) + 0.1, place[1]), 0.0)
	await get_tree().create_timer(float(_options.get("advance", "5"))).timeout
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(maxi(AudioServer.get_bus_index(_options.get("bus", "Master")), 0), record)
	record.set_recording_active(true)
	_since = Time.get_ticks_msec()
	await get_tree().create_timer(float(_options.get("seconds", "30"))).timeout
	record.set_recording_active(false)
	var heard := record.get_recording()
	_since = 0
	if heard == null or heard.save_to_wav(_options.get("out", "user://heard.wav")) != OK:
		push_error("listen: nothing was recorded")
	else:
		print("LISTEN %.1f s recorded" % heard.get_length())
	get_tree().quit()


func _away(at: Vector3) -> float:
	return Game.get_focus_position().distance_to(at)


func _say(what: String) -> void:
	if _since > 0:
		print("LISTEN %5.1f  %s" % [(Time.get_ticks_msec() - _since) / 1000.0, what])
