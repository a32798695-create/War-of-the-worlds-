class_name WeatherWind
extends RefCounted
## Wind with gusts that rise and fall like weather, not like a sine wave.

## Metres per second at a strength of 1.
const FULL_SPEED := 21.0

## 0 calm .. 1 gale .. 1.5 the worst gusts. What trees and grass see.
var strength := 0.2
## Unit xz.
var direction := Vector2(0.8, 0.6)
## Grows with the strength; scroll by this so gusts never make things jump.
var phase := 0.0
## 0..1, how hard the current gust is blowing. For sound and leaves.
var gust := 0.0

var _noise := FastNoiseLite.new()
var _clock := 0.0
var _heading := 0.0


func _init() -> void:
	_noise.seed = 4
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	_heading = Vector2(0.8, 0.6).angle()


## base 0..1.5, gustiness 0..1. inflow turns the wind towards a point (unit xz,
## length 0..1 for how much).
func update(delta: float, base: float, gustiness: float, inflow: Vector2) -> void:
	_clock += delta * (0.10 + 0.16 * base)
	var slow := _noise.get_noise_1d(_clock)
	var quick := _noise.get_noise_1d(_clock * 3.7 + 90.0)
	# Gusts come in fronts: quiet stretches, then a push.
	gust = clampf(smoothstep(-0.15, 0.55, slow + quick * 0.35), 0.0, 1.0)
	strength = clampf(base * (1.0 + gustiness * (gust * 0.75 - 0.32 + quick * 0.22)), 0.0, 1.5)
	var wander := _noise.get_noise_1d(_clock * 0.35 + 500.0) * 0.7
	var target := Vector2.from_angle(_heading + wander)
	if inflow.length_squared() > 0.0001:
		target = target.lerp(inflow.normalized(), clampf(inflow.length(), 0.0, 1.0))
	direction = direction.lerp(target.normalized(), 1.0 - exp(-delta * 0.4)).normalized()
	phase += delta * (0.25 + strength * 2.6)


func velocity() -> Vector3:
	return Vector3(direction.x, 0.0, direction.y) * strength * FULL_SPEED
