class_name GameConfig
extends Resource
## Session-wide tuning. Edit resources/config/game_config.tres.

@export_group("Start")
## Local time when the prologue begins.
@export_range(0.0, 24.0, 0.1, "suffix:h") var start_hour := 15.2
## Quiet time in the valley before the sky changes.
@export_range(10.0, 1200.0, 1.0, "suffix:s") var prologue_seconds := 300.0
## In-game minutes per real second.
@export_range(0.0, 10.0, 0.05) var clock_minutes_per_second := 0.12

@export_group("People")
@export_range(100, 6000, 50) var initial_population := 3600

@export_group("Invasion")
## Machines that may be operating at once.
@export_range(1, 12) var max_machines := 5
## Delay between the first machine walking and the next emergence elsewhere.
@export_range(10.0, 1200.0, 1.0, "suffix:s") var first_remote_delay := 150.0
@export_range(30.0, 1800.0, 1.0, "suffix:s") var remote_interval := 260.0
@export var emergence_profile: EmergenceProfile

@export_group("Tripod mode")
## How far the machine has risen when the player's own story as a machine begins (0..1 of the
## 120 seconds). The people's story always shows all of it.
@export_range(0.0, 0.95, 0.01) var rising_from := 0.45
