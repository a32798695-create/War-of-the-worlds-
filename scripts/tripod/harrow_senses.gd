class_name HarrowSenses
extends RefCounted
## What one machine sees and hears.
##
## Looking costs line-of-sight tests, so it happens a few times a second near the
## player and once a second far away. The player is not simply seen or unseen:
## suspicion builds with visibility and fades without it, which gives a fair
## warning before a machine is sure.

## Suspicion at which a machine turns to look closer.
const SUSPECTS := 0.35
## Seconds out of sight after which a machine has lost the player.
const LOST_AFTER := 7.0
const PEOPLE_RANGE := 250.0

## 0 nothing .. 1 sure that the player is there.
var suspicion := 0.0
## True from the moment suspicion is full until the player has been lost.
var spotted := false
## Where the player was last seen, and how long ago that was.
var player_at := Vector3.INF
var unseen_for := 1000.0
## The closest person in sight, or INF, and how many stand around them.
var people_at := Vector3.INF
var people_count := 0
## The latest noise worth a look, and how loud it was here.
var noise_at := Vector3.INF
var noise := 0.0
## Personality: how far and how quickly this one notices things.
var keenness := 1.0

var _config: HarrowConfig
var _due := 0.0
var _people_due := 0.0


func _init(config: HarrowConfig, seed_value: int) -> void:
	_config = config
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 101 + 9
	keenness = rng.randf_range(0.85, 1.2)
	_due = rng.randf() * 0.3
	_people_due = rng.randf()


## Forget everything, e.g. after the player has been taken.
func clear() -> void:
	suspicion = 0.0
	spotted = false
	unseen_for = 1000.0
	noise = 0.0
	noise_at = Vector3.INF


## A sound at a point. loudness 1 carries over the whole hearing range.
func hear(at: Vector3, loudness: float, own: Vector3) -> void:
	var level := loudness * keenness - at.distance_to(own) / _config.hearing_range
	if level > maxf(noise, 0.0):
		noise = level
		noise_at = at


## Look around. eye is the middle of the bell, facing its front, spots are where
## the lamps meet the ground.
func advance(dt: float, eye: Vector3, facing: float, lamps: HarrowLamps) -> void:
	unseen_for += dt
	noise = maxf(noise - dt * 0.05, 0.0)
	_due -= dt
	_people_due -= dt
	if _due <= 0.0:
		var pause := 0.2
		if Game.player:
			var d := eye.distance_to(Game.player.global_position)
			pause = 0.2 if d < 300.0 else (0.5 if d < 700.0 else 1.2)
			_look_for_player(pause, eye, facing, lamps, d)
		_due += pause
	if _people_due <= 0.0:
		_people_due += 1.1
		_look_for_people(eye)


func _look_for_player(dt: float, eye: Vector3, facing: float, lamps: HarrowLamps, distance: float) -> void:
	var clarity := 0.0
	if distance < _config.sight_range * 1.2 and Game.player.has_method(&"get_detectability"):
		clarity = _clarity(eye, facing, lamps, distance)
	if clarity > 0.02:
		player_at = Game.player.global_position
		unseen_for = 0.0
		suspicion = minf(suspicion + _config.suspicion_gain * keenness * clarity * dt, 1.0)
		if suspicion >= 1.0:
			spotted = true
	else:
		suspicion = maxf(suspicion - _config.suspicion_fade * dt, 0.0)
	if spotted and unseen_for > LOST_AFTER:
		spotted = false
		suspicion = minf(suspicion, 0.6)


## How clearly the player can be seen, 0..2.
func _clarity(eye: Vector3, facing: float, lamps: HarrowLamps, distance: float) -> float:
	var target: Vector3 = Game.player.call(&"get_eye_position") if Game.player.has_method(&"get_eye_position") else Game.player.global_position + Vector3.UP * 1.6
	var shows: float = Game.player.call(&"get_detectability")
	if shows <= 0.0:  # taken: there is nobody left to see
		return 0.0
	var reach := _config.sight_range * keenness * lerpf(0.30, 1.0, shows)
	var seen := clampf(1.0 - distance / reach, 0.0, 1.0) * lerpf(0.45, 1.0, shows)
	# The slits look forward, the rest of the machine only feels what is close.
	var aside := absf(angle_difference(facing, atan2(eye.x - target.x, eye.z - target.z)))
	seen *= 1.0 if aside < _config.sight_half_angle else lerpf(0.45, 0.08, clampf((aside - _config.sight_half_angle) / 1.6, 0.0, 1.0))
	for i in HarrowLamps.LAMPS:
		# Whoever stands in a light is seen from any side.
		if lamps.power[i] > 0.5:
			var spot := lamps.spots[i]
			var wide := 4.0 + eye.distance_to(spot) * _config.beam_spread * 1.3
			seen += 1.1 * shows * clampf(1.6 - Vector2(spot.x - target.x, spot.z - target.z).length() / wide, 0.0, 1.0)
	if distance < _config.near_sense:
		seen = maxf(seen, 0.5 * shows + 0.2 * (1.0 - distance / _config.near_sense))
	if spotted:
		seen *= 1.5
	if seen < 0.02 or not Game.world.has_line_of_sight(eye, target):
		return 0.0
	return minf(seen, 2.0)


func _look_for_people(eye: Vector3) -> void:
	people_at = Vector3.INF
	people_count = 0
	var found := Game.population.find_nearest(eye, PEOPLE_RANGE) if Game.population else Vector3.INF
	if found == Vector3.INF or not Game.world.has_line_of_sight(eye, found + Vector3.UP * 1.6):
		return
	people_at = found
	people_count = maxi(Game.population.count_in_radius(found, 26.0), 1)
