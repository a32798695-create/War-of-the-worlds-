extends Node
## Session state and service registry (autoload "Game").
##
## Subsystems are reached through typed contracts. Each starts as an inert
## default, so no caller ever needs a null check.

enum Phase { MENU, LOADING, PROLOGUE, STORM, WAIT, EMERGENCE, INVASION, ENDED }

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const SESSION_SCENE := "res://scenes/main/game.tscn"
const CONFIG_PATH := "res://resources/config/game_config.tres"

var phase: Phase = Phase.MENU
var config: GameConfig

var world: WorldProvider
var population: PopulationProvider
var machines: MachineProvider
var weather: WeatherProvider
## The player body (group "player"), or null outside a session.
var player: Node3D
var session: Node

## Where the next session begins: &"prologue", &"storm", &"lightning",
## &"wait", &"emergence", &"invasion" or &"free_roam".
var chapter: StringName = &"prologue"
## How the last session ended: &"", &"captured", &"escaped" or &"quit".
var outcome: StringName = &""
var stats: Dictionary = {}
## Keeps the frame rate steady by changing the 3D resolution.
var governor := FrameGovernor.new()
## How the game ran on this device, for testers to copy.
var report := PlayReport.new()
## The saved session that the next one continues, or empty.
var resume_state: Dictionary = {}
## Sessions started by a player are saved while they run; tests and tools are not.
var keeps_session := false
## Play on the small flat test ground instead of the valley (tests and tools).
var on_test_ground := false

var _defaults: Array[Node] = []


func _enter_tree() -> void:
	config = load(CONFIG_PATH) if ResourceLoader.exists(CONFIG_PATH) else GameConfig.new()
	if config.emergence_profile == null:
		config.emergence_profile = EmergenceProfile.new()
	_defaults = [WorldProvider.new(), PopulationProvider.new(), MachineProvider.new(), WeatherProvider.new()]
	clear_services()


func _ready() -> void:
	governor.name = "Governor"
	add_child(governor)
	report.name = "Report"
	add_child(report)
	add_child(SoundGuard.new())


func _exit_tree() -> void:
	for node: Node in _defaults:
		node.free()
	_defaults.clear()


## Point every service back at its inert default.
func clear_services() -> void:
	world = _defaults[0]
	population = _defaults[1]
	machines = _defaults[2]
	weather = _defaults[3]
	player = null
	session = null


func set_phase(next: Phase) -> void:
	if next == phase:
		return
	var previous := phase
	phase = next
	Events.game_phase_changed.emit(next, previous)


func is_in_session() -> bool:
	return phase >= Phase.PROLOGUE and phase <= Phase.INVASION


func start_session(from_chapter: StringName = &"prologue") -> void:
	resume_state = {}
	_open_session(from_chapter)


func has_saved_session() -> bool:
	return SavedSession.exists()


## Go on where the last session was interrupted.
func continue_session() -> void:
	resume_state = SavedSession.read()
	_open_session(StringName(resume_state.get("chapter", "prologue")))


func _open_session(from_chapter: StringName) -> void:
	keeps_session = true
	chapter = from_chapter
	outcome = &""
	stats = {}
	get_tree().paused = false
	set_phase(Phase.LOADING)
	get_tree().change_scene_to_file(SESSION_SCENE)


func end_session(result: StringName) -> void:
	if phase == Phase.ENDED:
		return
	outcome = result
	if keeps_session:
		SavedSession.clear()
	set_phase(Phase.ENDED)
	Events.session_ending.emit()


func return_to_menu() -> void:
	if session is GameSession:
		(session as GameSession).keep()
	keeps_session = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	Emergence.reset()
	clear_services()
	set_phase(Phase.MENU)
	if ResourceLoader.exists(MENU_SCENE):
		get_tree().change_scene_to_file(MENU_SCENE)


## Position level of detail should follow: active camera, else player, else 0.
func get_focus_position() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera:
		return camera.global_position
	return player.global_position if is_instance_valid(player) else Vector3.ZERO
