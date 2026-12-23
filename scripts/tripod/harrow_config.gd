class_name HarrowConfig
extends Resource
## Tunables of the walking machine. All machines share one resource; seeded
## personality scales a few of these per machine.

@export_group("Gaits")
## Speeds in m/s that the arrays below belong to: standing, stalk, walk, hunt.
@export var gait_speed := PackedFloat32Array([0.0, 4.0, 8.0, 13.0])
## Ground a planted foot covers under its hip before it steps, metres.
@export var gait_sweep := PackedFloat32Array([8.0, 18.5, 20.5, 24.0])
## Seconds a foot is in the air.
@export var gait_swing := PackedFloat32Array([1.8, 1.62, 1.5, 1.25])
## Apex of a step above the line between footholds, metres.
@export var gait_lift := PackedFloat32Array([6.0, 7.0, 7.5, 8.5])
## Seconds a leg takes to give up its load before it peels off the ground.
@export var gait_unload := PackedFloat32Array([0.5, 0.36, 0.24, 0.12])
## How far the yoke moves over the feet that carry it (0..1 of the distance).
@export var gait_shift := PackedFloat32Array([0.30, 0.33, 0.22, 0.13])
## Yoke height change per gait, metres.
@export var gait_height := PackedFloat32Array([0.0, -1.2, 0.0, -0.8])
@export var acceleration := 1.25
@export var braking := 1.7
## Fastest yoke turn, rad/s, and how quickly it builds up.
@export var turn_rate := 0.26
@export var turn_acceleration := 0.22

@export_group("Body")
@export var shift_limit := 6.5
@export var yoke_stiffness := 2.3
@export var yoke_damping := 0.85
@export var bounce_stiffness := 3.1
@export var bounce_damping := 0.42
## Downward speed the yoke picks up when a foot slams down, m/s.
@export var impact_dip := 2.9
## Share of the ground slope the deck follows, and the most it may lean, radians.
@export var slope_follow := 0.28
@export var tilt_limit := 0.12
## Flattest a femur may lie, radians. Keeps every knee clearly above the yoke.
@export var lowest_femur := 0.52
## Extra height available to clear roofs and tree tops, metres.
@export var extra_height := 5.5
## Free room kept between the bell and whatever is under it.
@export var bell_clearance := 1.6

@export_group("Bell")
@export var pendulum_length := 11.0
@export var pendulum_damping := 0.34
## How much of the yoke's jolts reaches the bell. The gimbal is stiff with grease.
@export var pendulum_drive := 0.55
@export var swing_limit := 0.2
@export var ring_rate := 0.42
@export var ring_acceleration := 0.30

@export_group("Footing")
@export var search_step := 3.4
## Room kept between the ankle and a wall.
@export var wall_margin := 4.6
@export var steepest := 0.62
@export var deepest_water := 7.0
@export var highest_step := 18.0

@export_group("Lamps")
## Fastest gimbal turn, rad/s, and how quickly it builds up. The carts on the
## rail follow more slowly.
@export var lamp_rate := 0.62
@export var lamp_acceleration := 0.9
@export var cart_rate := 0.22
@export var lamp_color := Color(1.0, 0.68, 0.34)
## Longest visible beam, metres, and half its opening angle, radians.
@export var beam_length := 170.0
@export var beam_spread := 0.095
## The real light behind a beam: reach in metres and strength.
@export var lamp_range := 190.0
@export var lamp_energy := 15.0

@export_group("Crown")
## Puffs of smoke per second at rest and when furious, close to the eye.
@export var smoke_rate := Vector2(2.4, 4.4)

@export_group("Weapon")
@export var weapon_range := 210.0
@export var weapon_minimum := 16.0
@export var charge_seconds := 3.4
@export var fire_seconds := 5.5
@export var cooldown_seconds := 11.0
@export var beam_radius := 3.4
## Player exposure per second in the core of the beam.
@export var exposure_rate := 0.85
## Fastest the beam can sweep, rad/s. The player can outrun this up close.
@export var beam_rate := 0.17

@export_group("Senses")
@export var sight_range := 460.0
@export var sight_half_angle := 0.62
@export var near_sense := 42.0
## Suspicion gained per second at full visibility, and lost when unseen.
@export var suspicion_gain := 0.55
@export var suspicion_fade := 0.085
@export var hearing_range := 520.0


## Value of one of the gait curves at a speed in m/s.
func at(curve: PackedFloat32Array, speed: float) -> float:
	for i in range(1, gait_speed.size()):
		if speed <= gait_speed[i]:
			return lerpf(curve[i - 1], curve[i], (speed - gait_speed[i - 1]) / (gait_speed[i] - gait_speed[i - 1]))
	return curve[-1]
