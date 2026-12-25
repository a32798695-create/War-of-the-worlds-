class_name MachineBeacons
extends RefCounted
## How the valley answers from afar: a place that sees the machine come sends up a red signal
## rocket, and a town a second one. They climb on a trail of smoke, burst into a star, and sink
## slowly under a small parachute; in the dark the roofs below turn red. Seen from the machine it
## is the valley warning itself, from town to town.

## Metres beyond the edge of a place from which the machine is noticed there.
const SEEN_FROM := 260.0
## Places with a smaller radius have nobody with a rocket.
const SMALLEST := 90.0
## Seconds until the first rocket, and until the second one of a town.
const FIRST := Vector2(0.7, 2.6)
const SECOND := Vector2(7.0, 12.0)
const HEIGHT := 150.0
const CLIMBS := 2.9
const BURNS := 19.0
const SINKS := 3.4
const RED := Color(1.0, 0.13, 0.05)
## More than two or three at a time would be fireworks.
const MOST := 3


class Rocket:
	var place: SettlementInfo
	var from := Vector3.ZERO
	var at := Vector3.ZERO
	## Seconds since it was lit, below 0 before that.
	var clock := 0.0
	var lean := Vector3.ZERO
	var smoke := 0.0
	var seed := 0.0


## Places that have sent theirs up, by their index.
var sent: Dictionary[int, bool] = {}
var rockets: Array[Rocket] = []

var _look := 0.0
var _rng := RandomNumberGenerator.new()
var _light: OmniLight3D


func advance(dt: float, machine: Harrow) -> void:
	_look -= dt
	if _look <= 0.0:
		_look = 0.7
		_watch(machine.walk.body)
	var brightest: Rocket = null
	for i in range(rockets.size() - 1, -1, -1):
		var one := rockets[i]
		if one.clock < 0.0 and one.clock + dt >= 0.0:
			_light_up(one)
		one.clock += dt
		if one.clock > CLIMBS + BURNS:
			rockets.remove_at(i)
		elif one.clock >= 0.0:
			_burn(one, dt, machine.fx)
			brightest = one
	_shine(brightest, machine)


## Does anybody see the machine for the first time?
func _watch(middle: Vector2) -> void:
	for place in Game.world.get_settlements():
		if sent.has(place.index) or place.radius < SMALLEST or rockets.size() >= MOST:
			continue
		if Vector2(place.center.x, place.center.z).distance_to(middle) > place.radius + SEEN_FROM:
			continue
		sent[place.index] = true
		_send(place, _rng.randf_range(FIRST.x, FIRST.y))
		if place.kind == SettlementInfo.Kind.TOWN:
			_send(place, _rng.randf_range(SECOND.x, SECOND.y))


func _send(place: SettlementInfo, later: float) -> void:
	var one := Rocket.new()
	one.place = place
	one.clock = -later
	one.lean = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)) * 16.0
	one.seed = _rng.randf() * 100.0
	rockets.append(one)


## Somewhere in the place, best where the star will stand over the roofs before the player's eyes:
## neither behind them nor straight over their head.
func _light_up(one: Rocket) -> void:
	var most := -INF
	for k in 12:
		var off := Vector2.from_angle(_rng.randf() * TAU) * one.place.radius * _rng.randf_range(0.15, 0.85)
		var spot := Vector3(one.place.center.x + off.x, 0.0, one.place.center.z + off.y)
		spot.y = Game.world.get_height(spot.x, spot.z) + 2.0
		var score := _rng.randf() * 0.3 - _out_of_sight(spot + Vector3.UP * HEIGHT)
		if score > most:
			most = score
			one.from = spot
	one.at = one.from
	Sfx.play_3d(&"flare_throw", one.from, 6.0, 0.7)


## How far from the middle of the picture something will be, radians; a little over it is right.
static func _out_of_sight(at: Vector3) -> float:
	if Game.view == null or Game.view.camera == null:
		return 0.0
	var eye := Game.view.camera
	var way := (at - eye.global_position) * eye.global_basis
	return absf(atan2(way.x, -way.z)) + 2.0 * maxf(absf(atan2(way.y, Vector2(way.x, way.z).length()) - 0.18) - 0.12, 0.0)


func _burn(one: Rocket, dt: float, fx: MachineFx) -> void:
	var before := one.at
	var t := one.clock / CLIMBS
	if t < 1.0:
		one.at = one.from + one.lean * t * t + Vector3.UP * HEIGHT * (1.0 - pow(1.0 - t, 2.2))
		fx.show_glow(one.at, 2.6, Color(1.0, 0.55, 0.22) * 1.6)
		fx.spark(one.at, (before - one.at) / maxf(dt, 0.001) * 0.12, 0.22, Color(1.0, 0.45, 0.15) * 1.8, 0.5, 2.0, 0.6, 0.06)
	else:
		if (one.clock - dt) / CLIMBS < 1.0:
			_burst(one, fx)
		var left := 1.0 - smoothstep(CLIMBS + BURNS - 3.0, CLIMBS + BURNS, one.clock)
		var flicker := (0.86 + 0.14 * sin(one.clock * 23.0 + one.seed) * sin(one.clock * 7.3)) * left
		one.at += (fx.wind * 0.25 + Vector3(sin(one.clock * 0.9 + one.seed), 0.0, cos(one.clock * 0.7)) * 1.2 + Vector3.DOWN * SINKS) * dt
		fx.show_glow(one.at, 3.4, Color(1.0, 0.62, 0.45) * 2.6 * flicker)
		fx.show_glow(one.at, 11.0, RED * 1.3 * flicker)
		fx.show_glow(one.at, 46.0, RED * 0.22 * flicker)
	one.smoke -= dt
	if one.smoke <= 0.0:
		one.smoke = 0.06 if t < 1.0 else 0.24
		fx.puff(fx.steam, before, Vector3(0.0, 0.4, 0.0), one.from.y, 0.55 if t < 1.0 else 0.8, 0.0, 0.55, 0.0 if t < 1.0 else 0.35)


func _burst(one: Rocket, fx: MachineFx) -> void:
	Sfx.play_3d(&"flare_ignite", one.at, 8.0, 0.8)
	for k in 14:
		var way := Vector3(_rng.randfn(), _rng.randfn() * 0.7, _rng.randfn()).normalized()
		fx.spark(one.at, way * _rng.randf_range(9.0, 22.0), 0.16, Color(1.0, 0.3, 0.12) * 1.8, _rng.randf_range(0.7, 1.5), 6.0, 1.6, 0.08)


## In the dark the ground below the star is red. One light has to do for all of them.
func _shine(one: Rocket, machine: Harrow) -> void:
	var dark := smoothstep(0.35, 0.8, Game.weather.get_darkness())
	var wanted := one != null and one.clock > CLIMBS and dark > 0.0 and Settings.level() != Settings.Quality.LOW
	if not wanted:
		if _light:
			_light.queue_free()
			_light = null
		return
	if _light == null:
		_light = OmniLight3D.new()
		_light.light_color = RED
		_light.omni_range = 210.0
		_light.omni_attenuation = 0.9
		_light.light_specular = 0.0
		machine.get_parent().add_child(_light)
	var left := 1.0 - smoothstep(CLIMBS + BURNS - 3.0, CLIMBS + BURNS, one.clock)
	_light.global_position = one.at
	_light.light_energy = 9.0 * dark * left * (0.88 + 0.12 * sin(one.clock * 23.0 + one.seed)) * smoothstep(CLIMBS, CLIMBS + 0.4, one.clock)


func save_state() -> Array:
	return sent.keys()


func load_state(places: Array) -> void:
	for index: int in places:
		sent[index] = true
