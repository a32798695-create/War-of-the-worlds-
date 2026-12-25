class_name CarKind
extends Resource
## How one kind of car drives and sounds. Real numbers of ordinary cars of its size.

enum Drive { FRONT, REAR, ALL }

## What the screen calls it.
@export var title := "Saloon"
## The name of the thing in the world: &"car", &"pickup", &"van", &"utility".
@export var thing: StringName = &"car"
@export var shape: CarShape
@export_group("Weight")
@export_range(600.0, 4000.0, 10.0, "suffix:kg") var mass := 1150.0
## Share of the weight that rests on the front wheels.
@export_range(0.35, 0.65, 0.01) var front_share := 0.58
## Height of the centre of mass.
@export_range(0.3, 1.2, 0.01, "suffix:m") var mass_height := 0.52
@export_group("Springs")
## How often a second the body swings on its springs, front and rear.
@export_range(0.8, 3.0, 0.05, "suffix:Hz") var front_beat := 1.35
@export_range(0.8, 3.0, 0.05, "suffix:Hz") var rear_beat := 1.5
## 1 lets it swing not at all.
@export_range(0.1, 1.0, 0.01) var damping := 0.36
## Anti-roll bars, as a share of the springs.
@export_range(0.0, 2.0, 0.05) var front_bar := 0.7
@export_range(0.0, 2.0, 0.05) var rear_bar := 0.3
## How far a wheel can rise from where it is when the car stands.
@export_range(0.04, 0.25, 0.005, "suffix:m") var bump := 0.10
@export_group("Engine")
@export var drive := Drive.FRONT
@export_range(20.0, 200.0, 1.0, "suffix:kW") var power := 62.0
@export var power_revs := 5400.0
@export_range(50.0, 500.0, 1.0, "suffix:Nm") var torque := 122.0
@export var torque_revs := 3200.0
@export var idle_revs := 850.0
@export var top_revs := 6000.0
@export var gears := PackedFloat32Array([3.55, 2.05, 1.36, 0.97])
@export var reverse_gear := 3.4
@export var final_drive := 4.0
@export_group("Road")
## How hard the brakes can bite, as a share of the car's weight.
@export_range(0.5, 1.5, 0.05) var brakes := 1.05
@export_range(0.5, 0.85, 0.01) var front_brakes := 0.68
## The farthest the front wheels turn.
@export_range(20.0, 50.0, 0.5, "radians_as_degrees") var lock := deg_to_rad(36.0)
## Drag coefficient times frontal area.
@export_range(0.3, 3.0, 0.05, "suffix:m²") var drag := 0.85
## How well the tyres hold on tarmac and on soft ground, 1: an ordinary road tyre.
@export_range(0.6, 1.4, 0.01) var road_grip := 1.0
@export_range(0.6, 1.8, 0.01) var soft_grip := 1.0
@export_group("Sound")
@export var engine_sound: StringName = &"engine_car_loop"
@export var load_sound: StringName = &"engine_car_load_loop"
@export var horn: StringName = &"car_horn_a"
