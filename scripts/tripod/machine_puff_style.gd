class_name MachinePuffStyle
extends Resource
## How one kind of smoke, dust or steam looks and moves. See MachineFx.puff().

@export var tint := Color(0.40, 0.34, 0.27)
@export_range(0.0, 1.0) var opacity := 0.6
## Width at birth and at the end, metres.
@export var size := Vector2(1.0, 6.0)
## Shortest and longest life, seconds.
@export var life := Vector2(3.0, 5.0)
## How quickly the first speed is lost, per second.
@export var drag := 1.4
## Upward speed it settles to, m/s.
@export var rise := 0.4
## Share of the wind it drifts with.
@export var wind := 0.6
## Random speed in every direction, m/s.
@export var spread := 0.6
## Light from the inside at birth, 0..8. Negative is the blue of the furnace.
@export var glow := 0.0
