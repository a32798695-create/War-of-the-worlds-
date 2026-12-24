class_name MachinePlayer
extends Node3D
## Contract for the player who is a machine: Game.player in Game.Mode.TRIPOD (group "player").
##
## This node stands on the ground under the machine, so that everything that follows the player
## (scenery, people, map) works as it does for somebody on foot. Until the machine has risen it
## stands where it will come out.

enum Weapon { READY, CHARGING, FIRING, CLOSING, COOLING }

## The player has a machine and steers it from now on.
signal took_control(machine: Node3D)
signal weapon_changed(state: Weapon)
## One of get_abilities() was used, became ready or ended.
signal ability_changed(id: StringName)

## The machine that is steered, or null before it has risen.
func get_machine() -> Node3D:
	return null


## False while it rises, falls or a scene plays.
func is_in_control() -> bool:
	return false


## Over the ground in m/s, below 0 backwards.
func get_speed() -> float:
	return 0.0


## Where a creature of this size looks from.
func get_eye_position() -> Vector3:
	return global_position


# --- Weapon ----------------------------------------------------------------------------------

func get_weapon_state() -> Weapon:
	return Weapon.READY


## 0 .. 1: how far the present state of the weapon has come. While COOLING, 1 means ready.
func get_weapon_share() -> float:
	return 1.0


## Seconds until it can be fired again.
func get_weapon_wait() -> float:
	return 0.0


## The point aimed at.
func get_aim() -> Vector3:
	return Vector3.ZERO


## Whether the ray reaches that point: far enough from the feet, near enough, not hidden.
func is_aim_in_reach() -> bool:
	return false


# --- Everything else it can do ---------------------------------------------------------------

## Abilities in the order of their buttons:
##   id: StringName      &"horn", &"signal", &"lamps", &"scan", &"stomp", &"stride" ...
##   action: StringName  the input action that triggers it
##   title: String       one or two words for the button
##   ready: bool, active: bool
##   share: float        0 .. 1 of the way back to ready, or of the time it lasts
func get_abilities() -> Array[Dictionary]:
	return []


## The horn signal the next blast will use: {"id": StringName, "title": String}.
func get_horn_signal() -> Dictionary:
	return {}


# --- What the rest of the game asks any player -------------------------------------------------

## No machine hunts another one.
func get_detectability() -> float:
	return 0.0


func expose(_amount: float, _source: Node3D) -> void:
	pass


func save_state() -> Dictionary:
	return {}


func load_state(_state: Dictionary) -> void:
	pass
