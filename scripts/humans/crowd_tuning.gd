class_name CrowdTuning
extends Resource
## Numbers that shape the crowd. Edit resources/humans/crowd_tuning.tres.

@export_group("Drawing at MEDIUM (times Settings.gfx(crowd) / 0.7)")
## People with a real skeleton.
@export var avatars := 12
## How many of them may use the finest meshes.
@export var fine_avatars := 6
## Distances at which the crowd's three figures change, metres at 75 degrees of view.
@export var near_until := 24.0
@export var middle_until := 60.0
@export var far_until := 210.0
## At most this many people per figure.
@export var near_limit := 14
@export var middle_limit := 60
@export var far_limit := 220
## People throw a shadow up to here.
@export var shadow_until := 55.0

@export_group("Thinking")
## Most decisions per physics step, and how many are enough as long as nobody waits.
@export var decisions := 26
@export var usual_decisions := 10
## Share of the people who are at home at any moment of a calm afternoon.
@export_range(0.0, 1.0) var indoors := 0.55
## People off the pavement nearer to the player than this are led round houses and fences, at most so many at once.
@export var guided_until := 40.0
@export var guides := 8

@export_group("Fear")
## A machine nearer than this frightens for certain, and one farther than `sight` not at all.
@export var danger := 95.0
@export var sight := 420.0
## Fear that fades per second once nothing is near.
@export var calm_down := 0.012
## At most this share of everybody hides in houses while machines walk.
@export_range(0.0, 1.0) var hiding := 0.35
