extends Node
## Positional sound service (autoload "Sfx").
##
## Play by id: Sfx.play_3d(&"machine_step", position). Unknown ids are ignored
## (and reported once in debug builds), so systems never depend on audio files.
## Ambience, score and the mix itself live in `director`.

const SPEED_OF_SOUND := 343.0
const POOL_SIZE := 48
## Voices of the pool that may sound at once, by quality. With the layers of the
## ambience, the places and the score a phone never mixes more than 32.
const VOICES: PackedInt32Array = [14, 20, 28, 48]
const UI_VOICES := 6
## The same caption is not repeated within this time.
const CAPTION_GAP := 9.0
## Whoever is a machine reads nothing about its own steps, pipes and ray: what sounds nearer than this, metres,
## is its own. And of the others only now and then: they are no danger.
const OWN_REACH := 130.0
const COMPANY_GAP := 60.0
## A loop below this many decibels is silent.
const UNHEARD := -50.0
## So many loops of machines, people and places the voices of the pool leave room for. A car brings more: then
## the pool gets smaller, down to this many.
const LOOPS := 6
const FEWEST := 9
## A loop played once (play_3d) lasts so long and fades away in the last part of it, seconds.
const MOMENT := 1.4
const MOMENT_FADES := 0.6
const BANKS: PackedStringArray = [
	"res://audio/banks/tripod.tres",
	"res://audio/banks/environment.tres",
	"res://audio/banks/crowd.tres",
	"res://audio/banks/player.tres",
	"res://audio/banks/interface.tres",
	"res://audio/banks/houses.tres",
	"res://audio/banks/cars.tres",
	"res://audio/banks/machine.tres",
]

var _entries: Dictionary[StringName, SoundEntry] = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _playing: Dictionary[AudioStreamPlayer3D, StringName] = {}
var director: AudioDirector

var _ui: Array[AudioStreamPlayer] = []
var _next_ui := 0
var _delayed: Array[Dictionary] = []
var _captioned: Dictionary[String, float] = {}
var _clock := 0.0
var _reported: Dictionary[StringName, bool] = {}
var _limit := POOL_SIZE
## Voices that others own (attach), and how much of a voice came through the walls when last asked.
var _lent: Array[AudioStreamPlayer3D] = []
var _next_wall := 0
var _next_rest := 0
var _walls_until := 0.0
## Loops that were asked for once, and when they are over.
var _moments: Dictionary[AudioStreamPlayer3D, float] = {}


func _ready() -> void:
	for path: String in BANKS:
		if ResourceLoader.exists(path):
			register_bank(load(path))
	for i in POOL_SIZE:
		var voice := AudioStreamPlayer3D.new()
		_prepare(voice)
		add_child(voice)
		voice.finished.connect(_release.bind(voice))
		_pool.append(voice)
	for i in UI_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(voice)
		_ui.append(voice)
	director = AudioDirector.new()
	director.name = "Director"
	add_child(director)
	Events.game_phase_changed.connect(_on_phase_changed)
	Events.settings_changed.connect(_on_settings_changed)
	_on_settings_changed(&"graphics")


## Slow phones mix fewer voices and leave out the echo of hills and streets.
func _on_settings_changed(section: StringName) -> void:
	if section != &"graphics":
		return
	var quality := Settings.level()
	_limit = VOICES[quality]
	for bus in AudioServer.bus_count:
		for i in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus, i) is AudioEffectReverb:
				AudioServer.set_bus_effect_enabled(bus, i, quality > 0)


func _process(delta: float) -> void:
	_clock += delta
	_end_moments(delta)
	for i in range(_delayed.size() - 1, -1, -1):
		if _delayed[i].at <= _clock:
			var item: Dictionary = _delayed[i]
			_delayed.remove_at(i)
			_start(item.id, item.position, item.volume, item.pitch)
	_hear_through_walls()
	_let_the_silent_rest()


## A loop that was asked for once, like the squeal of somebody else's tyres, ends by itself.
func _end_moments(delta: float) -> void:
	for voice: AudioStreamPlayer3D in _moments.keys():
		var left := _moments[voice] - _clock
		if left <= 0.0:
			voice.stop()
			_release(voice)
		elif left < MOMENT_FADES:
			voice.volume_db -= delta * 55.0 / MOMENT_FADES


static func _goes_on(stream: AudioStream) -> bool:
	if stream is AudioStreamOggVorbis:
		return (stream as AudioStreamOggVorbis).loop
	return stream is AudioStreamWAV and (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED


## A loop that nobody can hear, because its owner holds it down or it is too far away, is not mixed.
## A few are looked at in each picture.
func _let_the_silent_rest() -> void:
	for i in mini(6, _lent.size()):
		_next_rest = (_next_rest + 1) % _lent.size()
		var voice := _lent[_next_rest]
		if not is_instance_valid(voice):
			_lent.remove_at(_next_rest)
			return
		if voice.is_inside_tree():
			voice.stream_paused = voice.volume_db < UNHEARD or voice.global_position.distance_to(director.scene.ears) > voice.max_distance * 1.1


## Voices that go on while the listener walks in or out of a house: a few of them in each picture.
func _hear_through_walls() -> void:
	var scene := director.scene
	if scene.walled > 0.0 or scene.cabin > 0.0:
		_walls_until = _clock + 1.0
	if _clock > _walls_until:
		return
	var all := _pool.size() + _lent.size()
	for i in 4:
		_next_wall = (_next_wall + 1) % all
		if _next_wall < _pool.size():
			var voice := _pool[_next_wall]
			if _playing.has(voice):
				_wall_off(voice, _entries[_playing[voice]])
			continue
		var lent := _lent[_next_wall - _pool.size()]
		if not is_instance_valid(lent):
			_lent.remove_at(_next_wall - _pool.size())
			return
		if lent.is_inside_tree():
			_wall_off(lent, lent.get_meta(&"entry") as SoundEntry)


## What a wall leaves of a voice: less of it, and nothing of its upper half.
func _wall_off(voice: AudioStreamPlayer3D, entry: SoundEntry) -> void:
	var share := director.scene.passes(voice.global_position)
	if entry.muffled and share >= 1.0:
		return
	voice.unit_size = entry.unit_size * lerpf(0.22, 1.0, share)
	voice.attenuation_filter_cutoff_hz = entry.distance_cutoff_hz if share >= 1.0 else minf(entry.distance_cutoff_hz, 700.0 * pow(12.0, share))


func register_bank(bank: SoundBank) -> void:
	for id: StringName in bank.entries:
		_entries[id] = bank.entries[id]


func has_sound(id: StringName) -> bool:
	return _entries.has(id)


func get_entry(id: StringName) -> SoundEntry:
	return _entries.get(id)


## Play once in the world. volume_db and pitch are offsets on the entry.
## Returns the voice, or null when inaudible, delayed or unknown.
func play_3d(id: StringName, position: Vector3, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer3D:
	var entry := _find(id)
	if entry == null:
		return null
	var distance := Game.get_focus_position().distance_to(position)
	if distance > entry.max_distance:
		return null
	if entry.travel_delay and distance > 20.0:
		_delayed.append({"at": _clock + distance / SPEED_OF_SOUND, "id": id, "position": position, "volume": volume_db, "pitch": pitch})
		return null
	return _start(id, position, volume_db, pitch)


## Play without a position (menus, stingers).
func play_ui(id: StringName, volume_db := 0.0) -> void:
	var entry := _find(id)
	if entry == null or entry.is_silent():
		return
	var voice := _ui[_next_ui]
	_next_ui = (_next_ui + 1) % UI_VOICES
	voice.stream = entry.pick()
	voice.volume_db = entry.volume_db + volume_db
	voice.pitch_scale = maxf(0.05, entry.pitch * randf_range(1.0 - entry.pitch_jitter, 1.0 + entry.pitch_jitter))
	voice.bus = entry.bus
	voice.play()


## Create a player that follows a node, e.g. an engine loop. The caller owns it
## and may change volume_db or pitch_scale, or free it.
func attach(id: StringName, parent: Node3D, autoplay := true) -> AudioStreamPlayer3D:
	var entry := _find(id)
	if entry == null or entry.is_silent():
		return null
	var voice := AudioStreamPlayer3D.new()
	_prepare(voice)
	parent.add_child(voice)
	_configure(voice, entry, 0.0, 1.0)
	voice.set_meta(&"entry", entry)
	for i in range(_lent.size() - 1, -1, -1):
		if not is_instance_valid(_lent[i]):
			_lent.remove_at(i)
	_lent.append(voice)
	if autoplay:
		voice.play(randf() * voice.stream.get_length() * 0.9)
	return voice


## Where voices of this sound stand that somebody has attached to something, except to `besides`. One that its
## owner has turned down by 20 dB and more does not count.
func get_attached(id: StringName, besides: Node = null) -> PackedVector3Array:
	var places := PackedVector3Array()
	var entry: SoundEntry = _entries.get(id)
	for i in _lent.size():
		if not is_instance_valid(_lent[i]) or not _lent[i].is_inside_tree() or _lent[i].is_queued_for_deletion():
			continue
		var voice := _lent[i]
		if voice.get_meta(&"entry") == entry and voice.get_parent() != besides and voice.volume_db > entry.volume_db - 20.0:
			places.append(voice.global_position)
	return places


func _find(id: StringName) -> SoundEntry:
	var entry: SoundEntry = _entries.get(id)
	if entry == null and OS.is_debug_build() and not _reported.has(id):
		_reported[id] = true
		print_verbose("Sfx: no sound registered for '%s'" % id)
	return entry


func _start(id: StringName, position: Vector3, volume_db: float, pitch: float) -> AudioStreamPlayer3D:
	var entry: SoundEntry = _entries.get(id)
	if entry == null or entry.is_silent():
		return null
	var voice := _claim(id, entry, position)
	if voice == null:
		return null
	_configure(voice, entry, volume_db, pitch)
	voice.global_position = position
	if _clock <= _walls_until:
		_wall_off(voice, entry)
	voice.play()
	_playing[voice] = id
	if _goes_on(voice.stream):
		_moments[voice] = _clock + MOMENT
	else:
		_moments.erase(voice)
	if entry.muffled and not Game.world.has_line_of_sight(Game.get_focus_position(), position):
		voice.volume_db -= 5.0
		voice.attenuation_filter_cutoff_hz = minf(entry.distance_cutoff_hz, 1400.0)
	_caption(entry, position)
	return voice


func _caption(entry: SoundEntry, position: Vector3) -> void:
	var text := entry.caption
	if text.is_empty() or not Settings.get_value(&"gameplay", &"captions"):
		return
	var gap := CAPTION_GAP
	if director.scene.leads and entry.bus == &"Machines":
		if position.distance_to(Game.get_focus_position()) < OWN_REACH:
			return
		gap = COMPANY_GAP
	if _clock - _captioned.get(text, -INF) < gap:
		return
	_captioned[text] = _clock
	# Where a machine is matters more than what it does.
	if entry.bus == &"Machines" and text.ends_with("]"):
		text = text.left(-1) + _whence(position) + "]"
	Events.caption.emit(text, 2.8)


## ", behind you, far away"
func _whence(position: Vector3) -> String:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return ""
	var to := camera.to_local(position)
	var away := to.length()
	var words := ""
	if away > 15.0:
		var angle := rad_to_deg(atan2(to.x, -to.z))
		if absf(angle) < 45.0:
			words = ", ahead"
		elif absf(angle) > 135.0:
			words = ", behind you"
		else:
			words = ", to the right" if angle > 0.0 else ", to the left"
	if away > 900.0:
		words += ", far away"
	elif away < 130.0:
		words += ", close"
	return words


## Nothing from one session may ring on into the next.
func _on_phase_changed(phase: int, _previous: int) -> void:
	if phase != Game.Phase.LOADING and phase != Game.Phase.MENU:
		return
	_delayed.clear()
	_captioned.clear()
	for voice: AudioStreamPlayer3D in _playing.keys():
		voice.stop()
	_playing.clear()


## No areas change our sound, so the voices need not ask the physics for any.
func _prepare(voice: AudioStreamPlayer3D) -> void:
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	voice.area_mask = 0


func _configure(voice: AudioStreamPlayer3D, entry: SoundEntry, volume_db: float, pitch: float) -> void:
	voice.stream = entry.pick()
	voice.volume_db = entry.volume_db + volume_db + randf_range(-entry.volume_jitter_db, entry.volume_jitter_db)
	voice.max_db = entry.volume_db + maxf(volume_db, 0.0) + entry.near_db
	voice.pitch_scale = maxf(0.05, entry.pitch * pitch * randf_range(1.0 - entry.pitch_jitter, 1.0 + entry.pitch_jitter))
	voice.unit_size = entry.unit_size
	voice.max_distance = entry.max_distance
	voice.attenuation_filter_cutoff_hz = entry.distance_cutoff_hz
	voice.bus = entry.bus


func _claim(id: StringName, entry: SoundEntry, position: Vector3) -> AudioStreamPlayer3D:
	var listener := Game.get_focus_position()
	var same := 0
	var free: AudioStreamPlayer3D = null
	var spent_same: AudioStreamPlayer3D = null
	var spent_same_d := -1.0
	var weakest: AudioStreamPlayer3D = null
	var weakest_score := INF
	for voice: AudioStreamPlayer3D in _pool:
		if not _playing.has(voice):
			free = voice
			continue
		var d := voice.global_position.distance_to(listener)
		if _playing[voice] == id:
			same += 1
			# Far away counts, and so does having sounded for a while: of 26 strikes on one spot the
			# newest must be heard, not the tail of an old one.
			var spent := d + 30.0 * voice.get_playback_position()
			if spent > spent_same_d:
				spent_same_d = spent
				spent_same = voice
		var score := float(_entries[_playing[voice]].priority) - d * 0.002
		if score < weakest_score:
			weakest_score = score
			weakest = voice
	if same >= entry.max_voices:
		if position.distance_to(listener) >= spent_same_d:
			return null
		spent_same.stop()
		return spent_same
	if free and _playing.size() < _room():
		return free
	if float(entry.priority) - position.distance_to(listener) * 0.002 <= weakest_score:
		return null
	weakest.stop()
	return weakest


## How many voices of the pool may sound now, next to the loops of others.
func _room() -> int:
	var loops := 0
	for lent in _lent:
		if is_instance_valid(lent) and lent.playing:
			loops += 1
	return maxi(_limit - maxi(loops - LOOPS, 0), FEWEST)


func _release(voice: AudioStreamPlayer3D) -> void:
	_playing.erase(voice)
	_moments.erase(voice)
