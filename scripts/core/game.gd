extends Node
## Session state and service registry (autoload "Game").
##
## Subsystems are reached through typed contracts. Each starts as an inert
## default, so no caller ever needs a null check.

enum Phase { MENU, LOADING, PROLOGUE, STORM, WAIT, EMERGENCE, INVASION, ENDED }
## Who the player is: somebody in the valley, or one of the machines.
enum Mode { HUMAN, TRIPOD }

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const SESSION_SCENE := "res://scenes/main/game.tscn"
const CONFIG_PATH := "res://resources/config/game_config.tres"
const SERVICES: Array[StringName] = [&"world", &"population", &"machines", &"weather", &"interiors", &"vehicles"]

var phase: Phase = Phase.MENU
## The mode of the running session, and in the menu the one chosen last.
var mode: Mode = Mode.HUMAN
var config: GameConfig

## A service that leaves the tree is replaced by its default in the same moment: a call to a freed
## node ends the whole game outside the editor.
var world: WorldProvider:
	set(node):
		world = node
		_watch(node)
var population: PopulationProvider:
	set(node):
		population = node
		_watch(node)
var machines: MachineProvider:
	set(node):
		machines = node
		_watch(node)
var weather: WeatherProvider:
	set(node):
		weather = node
		_watch(node)
var interiors: InteriorProvider:
	set(node):
		interiors = node
		_watch(node)
var vehicles: VehicleProvider:
	set(node):
		vehicles = node
		_watch(node)
## Who is played (group "player"): a PlayerBody, also while it sits in a car, or in
## Mode.TRIPOD a MachinePlayer. Null outside a session.
var player: Node3D
## What the player sees through right now, or null outside a session.
var view: GameView
var session: Node

## Where the next session begins. Mode.HUMAN: &"prologue", &"storm", &"lightning",
## &"wait", &"emergence", &"invasion" or &"free_roam". Mode.TRIPOD: &"rising", &"march"
## or &"quiet".
var chapter: StringName = &"prologue"
## How the last session ended: &"", &"captured", &"escaped", &"done" or &"quit".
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

## In the order of SERVICES.
var _defaults: Array[Node] = []


func _enter_tree() -> void:
	config = load(CONFIG_PATH) if ResourceLoader.exists(CONFIG_PATH) else GameConfig.new()
	if config.emergence_profile == null:
		config.emergence_profile = EmergenceProfile.new()
	_defaults = [WorldProvider.new(), PopulationProvider.new(), MachineProvider.new(), WeatherProvider.new(), InteriorProvider.new(), VehicleProvider.new()]
	clear_services()


func _ready() -> void:
	mode = int(Settings.get_value(&"gameplay", &"mode")) as Mode
	for argument: String in OS.get_cmdline_user_args():
		# For tools and tests; what the player has chosen stays stored.
		if argument.begins_with("--mode="):
			mode = Mode.TRIPOD if argument.get_slice("=", 1) == "tripod" else Mode.HUMAN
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
	interiors = _defaults[4]
	vehicles = _defaults[5]
	player = null
	view = null
	session = null


func _watch(service: Node) -> void:
	if service != null and not _defaults.has(service) and not service.tree_exiting.is_connected(_on_service_gone):
		service.tree_exiting.connect(_on_service_gone.bind(service))


func _on_service_gone(service: Node) -> void:
	for i in SERVICES.size():
		if get(SERVICES[i]) == service:
			set(SERVICES[i], _defaults[i])


func set_phase(next: Phase) -> void:
	if next == phase:
		return
	var previous := phase
	phase = next
	Events.game_phase_changed.emit(next, previous)


func is_in_session() -> bool:
	return phase >= Phase.PROLOGUE and phase <= Phase.INVASION


## The mode the player wants from now on. It is chosen again when the game starts next time.
func choose_mode(next: Mode) -> void:
	mode = next
	Settings.set_value(&"gameplay", &"mode", int(next))
	Settings.save_settings()


## Begins in the present mode. An unknown chapter begins like the first one of the mode.
func start_session(from_chapter: StringName = &"") -> void:
	resume_state = {}
	_open_session(from_chapter if from_chapter != &"" else (&"rising" if mode == Mode.TRIPOD else &"prologue"))


## Each mode keeps its own interrupted session.
func has_saved_session(of := mode) -> bool:
	return SavedSession.exists(of)


## Go on where the last session of the present mode was interrupted.
func continue_session() -> void:
	resume_state = SavedSession.read(mode)
	_open_session(StringName(resume_state.get("chapter", "")))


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
		SavedSession.clear(mode)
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
