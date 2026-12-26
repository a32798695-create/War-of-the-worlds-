extends Node
## Global signal bus (autoload "Events").
##
## Systems never hold hard references to each other's nodes. They emit here and
## listen here. Payloads are plain types or the contract classes in
## scripts/core/contracts, so any module can be replaced or run on its own.

# --- Session -----------------------------------------------------------------
## Emitted when Game.phase changes. Values are Game.Phase constants.
signal game_phase_changed(phase: int, previous: int)
## The session scene has built every subsystem and gameplay can begin.
signal session_ready
signal session_ending
## Loading progress for the loading screen, 0..1.
signal loading_progress(ratio: float, label: String)

# --- World -------------------------------------------------------------------
signal world_ready
signal chunk_loaded(coord: Vector2i)
signal chunk_unloaded(coord: Vector2i)
## Something heavy hit the ground or a structure (machine foot, debris, strike).
signal ground_impact(position: Vector3, radius: float, strength: float)
## A blow is about to hit the world, kind as in WorldProvider.apply_impact(). Whoever has taken something
## out of the world puts it back first, so that the blow finds it.
signal blow_coming(position: Vector3, radius: float, kind: StringName)
## A house that has burnt through or was trodden down comes down. place: the middle of its
## floor; size: width, height and depth of what it was; burnt: 0..1.
signal building_fell(place: Transform3D, size: Vector3, burnt: float)
## A house, a car or anything else that stands in the world burns (0..1), was knocked over or
## has come down. id: WorldObject.id.
signal object_hurt(id: int, burnt: float, wrecked: bool)

# --- Emergence timeline (see EmergenceEvent.Phase) ------------------------------
signal emergence_started(event: EmergenceEvent)
signal emergence_phase_changed(event: EmergenceEvent, phase: int, previous: int)
## index is 1-based: 1..26. Emitted exactly once per strike.
signal emergence_strike(event: EmergenceEvent, index: int, total: int, position: Vector3)
signal emergence_completed(event: EmergenceEvent)

# --- Machines ----------------------------------------------------------------
signal machine_spawned(machine: Node3D)
signal machine_removed(machine: Node3D)
signal machine_state_changed(machine: Node3D, state: StringName)
signal machine_footfall(machine: Node3D, position: Vector3, strength: float)
signal machine_horn(machine: Node3D, position: Vector3)
signal machine_weapon_charging(machine: Node3D, seconds: float)
signal machine_weapon_fired(machine: Node3D, origin: Vector3, target: Vector3)
signal machine_weapon_stopped(machine: Node3D)
signal machine_spotted_player(machine: Node3D)
signal machine_lost_player(machine: Node3D)
## A machine feels for people and vehicles around it. found: how many.
signal machine_scanned(machine: Node3D, position: Vector3, radius: float, found: int)

# --- People --------------------------------------------------------------------
signal population_changed(active: int, evacuated: int, captured: int)
signal civilians_captured(count: int, position: Vector3)
signal civilians_evacuated(count: int, site: SiteInfo)
## A wave of fear, e.g. from a horn or beam. level is 0..1.
signal alarm_raised(position: Vector3, radius: float, level: float)

# --- Player --------------------------------------------------------------------
signal player_spawned(player: Node3D)
signal player_captured(by: Node3D)
signal player_exposure_changed(ratio: float)
signal player_rallied(position: Vector3, radius: float)
signal player_flare_landed(position: Vector3, duration: float)
## Another view is in charge: somebody got into a car or out, a machine woke up.
signal view_changed(view: GameView)

# --- Houses and vehicles ---------------------------------------------------------
signal door_moved(position: Vector3, open: bool)
## The player has walked into another room; &"" stands for the open air.
signal room_entered(building: int, room: StringName)
signal vehicle_entered(vehicle: Node3D)
signal vehicle_left(vehicle: Node3D)
## A driven vehicle hits something. strength 0..1.
signal vehicle_crashed(vehicle: Node3D, position: Vector3, strength: float)

# --- Atmosphere ----------------------------------------------------------------
signal weather_changed(state: StringName)
signal lightning_struck(position: Vector3, intensity: float)

# --- Presentation ----------------------------------------------------------------
## Ask for camera shake. Falls off to nothing at radius metres from position.
signal camera_shake(position: Vector3, strength: float, radius: float, duration: float)
signal objective_changed(title: String, detail: String)
## Short on-screen message. priority: 0 ambient, 1 normal, 2 urgent.
signal notice(text: String, priority: int)
## Closed-caption style description of an important sound.
signal caption(text: String, seconds: float)
signal settings_changed(section: StringName)
