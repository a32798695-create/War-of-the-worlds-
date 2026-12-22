class_name WeatherStrike
extends RefCounted
## Timing of one bolt after it touches the ground: return strokes, light and
## afterglow as functions of its age. No nodes, so tests can check it directly.

## Strength of a stroke falls to a third in this many seconds.
const STROKE_DECAY := 0.030
const LIGHT_DECAY := 0.034
## The discharge climbs back up the channel in this time, moving its light.
const CLIMB := 0.075

var bolt: WeatherBolt
var power := 1.0
var age := 0.0
## Start times and strengths of the return strokes.
var strokes := PackedVector2Array()
var gentle := false
var length := 1.2
## Length of the picture being drawn. A stroke is over in less time than a slow
## screen shows one picture, so each holds its full light for that long.
var frame := 0.0


static func create(p_bolt: WeatherBolt, p_power: float, seed_value: int, p_gentle: bool) -> WeatherStrike:
	var strike := WeatherStrike.new()
	strike.bolt = p_bolt
	strike.power = p_power
	strike.gentle = p_gentle
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	strike.strokes.append(Vector2(0.0, 1.0))
	if not p_gentle:
		var at := 0.0
		for i in int(rng.randf_range(1.6, 3.2) + p_power * 2.2):
			at += rng.randf_range(0.055, 0.150)
			strike.strokes.append(Vector2(at, rng.randf_range(0.30, 0.90)))
	strike.length = strike.strokes[-1].x + 0.95
	return strike


func is_over() -> bool:
	return age > length


## Brightness of the channel.
func current() -> float:
	if gentle:
		return 0.30 * _pulse()
	var total := 0.10 * exp(-age / 0.22)
	for stroke: Vector2 in strokes:
		if age >= stroke.x:
			total += stroke.y * exp(-maxf(age - stroke.x - frame, 0.0) / STROKE_DECAY)
	return total * power


## Brightness of the light it throws on land and cloud.
func light() -> float:
	if gentle:
		return 0.16 * _pulse()
	var total := 0.035 * exp(-age / 0.34)
	for stroke: Vector2 in strokes:
		if age >= stroke.x:
			total += stroke.y * exp(-maxf(age - stroke.x - frame, 0.0) / LIGHT_DECAY)
	return total * power


## Glow of the cooling channel, 1 at contact.
func afterglow() -> float:
	var since := maxf(age - strokes[-1].x, 0.0)
	return exp(-since / 0.24) * (0.35 if gentle else 1.0)


## Point on the channel that shines brightest now. Each stroke starts low and
## climbs, which sweeps the shadows of everything around.
func light_position() -> Vector3:
	var newest := 0
	for i in strokes.size():
		if age >= strokes[i].x:
			newest = i
	var climb := clampf((age - strokes[newest].x) / CLIMB, 0.0, 1.0)
	var low := 0.92 - 0.10 * fmod(newest * 0.37, 1.0)
	var high := 0.25 + 0.30 * fmod(newest * 0.61, 1.0)
	var t := 0.6 if gentle else lerpf(low, high, climb)
	var channel := bolt.channel
	var at := t * (channel.size() - 1)
	var i := mini(int(at), channel.size() - 2)
	return channel[i].lerp(channel[i + 1], at - i)


## One slow swell instead of flicker, for players who asked for calm light.
func _pulse() -> float:
	return smoothstep(0.0, 0.22, age) * exp(-maxf(age - 0.22, 0.0) / 0.42)
