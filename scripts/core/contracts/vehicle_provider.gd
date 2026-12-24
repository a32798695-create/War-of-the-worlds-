class_name VehicleProvider
extends Node3D
## Contract for everything that drives.
##
## A parked vehicle is part of the world (WorldObject). Only one that moves is a vehicle of its
## own: it is taken out of the world (WorldProvider.take_object), driven, and put back where it
## stops for good (WorldProvider.place_object).

## The vehicle the player may get into right now has changed; null: none.
signal offer_changed(offer: WorldObject)

## Called once by the session after the node enters the tree. May await. Report
## progress with Events.loading_progress (the session scales it). Others reach
## this node through Game only when it has finished.
func prepare() -> void:
	pass


func set_focus(_node: Node3D) -> void:
	pass


## The vehicle within reach of a player on foot, or null.
func get_offer() -> WorldObject:
	return null


## The vehicle the player sits in, or null.
func get_driven() -> Node3D:
	return null


## Get into what is offered (see get_offer) or out of what is driven. False when it cannot be
## done now, for example because nothing is near or the car is too fast to jump out of.
func toggle_ride() -> bool:
	return false


## Vehicles that move or are about to, with the driven one.
func get_vehicles() -> Array[Node3D]:
	return []


## What the instruments of the driven vehicle show; empty on foot. Keys:
##   title: String       what it is, for the HUD
##   speed: float        metres per second, below 0 backwards
##   gear: int           -1 reverse, 0 standing, 1 ..
##   revs: float         0 .. 1
##   lights: bool, handbrake: bool, braking: bool
##   condition: float    1 whole .. 0 broken down
##   slip: float         0 .. 1 how much the tyres slide
func get_dashboard() -> Dictionary:
	return {}


## Optional: what has to survive when the phone closes the game (plain values only), and
## putting it back; a player who was driving sits in the same car again. {}: nothing was saved.
func save_state() -> Dictionary:
	return {}


func load_state(_state: Dictionary) -> void:
	pass
