class_name EmergenceProfile
extends Resource
## Timing of one emergence. The director's brief fixes the last three phases:
## 26 strikes, a 180 second wait and a 120 second rise. They are constants so a
## tuning pass can never change them by accident.

const STRIKE_COUNT := 26
const WAIT_SECONDS := 180.0
const RISE_SECONDS := 120.0

## Phase 1: the sky darkens, black clouds gather, the wind rises.
@export_range(10.0, 300.0, 1.0, "suffix:s") var dark_clouds_seconds := 75.0
## Phase 2: yellow light and cloud appear inside the storm.
@export_range(10.0, 300.0, 1.0, "suffix:s") var yellow_clouds_seconds := 50.0
## Pause between entering phase 3 and the first strike.
@export_range(0.0, 20.0, 0.1, "suffix:s") var first_strike_delay := 3.0
## Strikes start far apart and close in on each other as the storm peaks.
@export_range(0.3, 20.0, 0.1, "suffix:s") var strike_interval_start := 6.0
@export_range(0.3, 20.0, 0.1, "suffix:s") var strike_interval_end := 1.6
## Random variation of each interval, as a fraction.
@export_range(0.0, 0.6, 0.01) var strike_jitter := 0.35
@export var random_seed := 26


## Times of all strikes in seconds after phase 3 begins. Always STRIKE_COUNT
## entries, strictly increasing.
func build_strike_schedule() -> PackedFloat64Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var times := PackedFloat64Array()
	var t := first_strike_delay
	for i in STRIKE_COUNT:
		times.append(t)
		var progress := float(i) / float(STRIKE_COUNT - 1)
		var interval := lerpf(strike_interval_start, strike_interval_end, sqrt(progress))
		interval *= 1.0 + rng.randf_range(-strike_jitter, strike_jitter)
		t += maxf(interval, 0.25)
	return times
