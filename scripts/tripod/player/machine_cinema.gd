class_name MachineCinema
extends RefCounted
## A camera operator who follows the machine through the valley: stands among those who run, in a
## street, at a window, on a slope, right beside a foot, or hangs in the air, keeps the machine in
## the picture and moves on every few seconds.
##
## The next place is looked for while the present one is still on: one try per picture, so that a
## cut costs nothing. What counts is a free view of the machine, now and in a few seconds.

const CROWD := &"crowd"
const STREET := &"street"
const WINDOW := &"window"
const SLOPE := &"slope"
const FOOT := &"foot"
const AIR := &"air"
const RIDE := &"ride"
const KINDS: Array[StringName] = [CROWD, STREET, WINDOW, SLOPE, FOOT, AIR, RIDE]
## A march begins among the people in the street.
const FIRST: Array[StringName] = [CROWD, CROWD, STREET, WINDOW]
## The end of a march is seen from a rise and from above, with everybody in the picture.
const LAST: Array[StringName] = [SLOPE, AIR]
## Seconds one place is kept, and the shortest time when the view is lost.
const LASTS := Vector2(6.0, 10.0)
const LEAST := 1.6
## Tries per place; and when somewhere is wanted at once, the score that is good enough after a few.
const TRIES := 40
const GOOD := 6.4
## Look at most this far ahead of the machine's walk, seconds.
const AHEAD := 3.5
## Metres between the camera and the middle of the machine: nearer and it walks over the camera.
const NEAREST := 15.0
const FARTHEST := 250.0
## People who run are looked for this far from the machine; the camera waits for them so many metres
## farther on, and fewer than MANY are nobody.
const CROWDS := Vector2(50.0, 190.0)
const AWAITS := 20.0
const MANY := 3


## Where a camera can stand.
class Place:
	var kind := &""
	var at := Vector3.ZERO
	var fov := 55.0
	## Share of the way from the ground to the crown that it looks at.
	var share := 0.55
	## Moves with the machine: metres from its middle, seen from its heading; or INF.
	var beside := Vector3.INF
	## Goes round the machine, rad/s, for places in the air.
	var orbit := 0.0
	## People who come towards the camera.
	var people := 0
	var score := -INF


## Which of the KINDS may be used now.
var kinds: Array[StringName] = KINDS

## What is filmed. Fill these before every call.
var ground := Vector3.ZERO
var crown := Vector3.ZERO
var velocity := Vector3.ZERO
var heading := 0.0
var feet: Array[Vector3] = []
## The middles of others that stand with it, when they shall be in the picture too.
var others := PackedVector3Array()
## Nobody may stand closer to the middle than this, metres: the ground opens there.
var keep_off := 0.0

## What the camera shows now.
var at := Vector3.ZERO
var gaze := Basis.IDENTITY
var fov := 55.0
var kind: StringName = &""
## Counts the cuts.
var cuts := 0

var _place: Place
var _next: Place
var _tries := 0
var _time := 0.0
var _lasts := 7.0
var _lost := 0.0
var _check := 0.0
var _recent: Array[StringName] = []
var _rng := RandomNumberGenerator.new()
var _leaves := MachineLeaves.new()


func _init() -> void:
	_rng.randomize()


## Begin anew at the next picture.
func restart() -> void:
	_place = null
	_next = null
	_recent.clear()


func advance(delta: float) -> void:
	if _place == null:
		for k in TRIES:
			_scout()
			if k > 12 and _next and _next.score > GOOD:
				break
		_cut()
		return
	_time += delta
	_check -= delta
	if _check <= 0.0:
		_check = 0.25
		_lost = 0.0 if _is_good() else _lost + 0.25
	if _time > _lasts - 1.2 or _lost > 0.7:
		_scout()
		if _time >= _lasts or _lost > 1.0 and _time > LEAST and _tries >= TRIES / 2:
			_cut()
			return
	_follow(delta)


# --- The present place ------------------------------------------------------------------------------

func _cut() -> void:
	if _next == null or _next.score == -INF:
		_next = _from_the_air()
	var from := at
	_place = _next
	_next = null
	_tries = 0
	_time = 0.0
	_lost = 0.0
	_check = 0.5
	_lasts = _rng.randf_range(LASTS.x, LASTS.y) * (0.75 if _place.kind == FOOT else 1.0)
	kind = _place.kind
	_recent.push_front(kind)
	if _recent.size() > 3:
		_recent.pop_back()
	cuts += 1
	at = _stand()
	fov = _place.fov
	gaze = _towards(_target())
	if from.distance_to(at) < 1.0:
		_lasts *= 0.5


## Where the camera is: standing still, going along, or circling.
func _stand() -> Vector3:
	if _place.beside != Vector3.INF:
		var to := ground + Basis(Vector3.UP, heading) * _place.beside
		to.y = maxf(ground.y, Game.world.get_height(to.x, to.z)) + _place.beside.y
		return to
	if _place.orbit != 0.0:
		var out := (_place.at - ground).rotated(Vector3.UP, _place.orbit * _time)
		var to := ground + out
		to.y = maxf(_place.at.y, Game.world.get_height(to.x, to.z) + 12.0)
		return to
	return _place.at


func _target(one := _place) -> Vector3:
	# Close to a foot one looks up the leg, from far away at the whole machine.
	return ground.lerp(crown, one.share) + velocity * 0.5


func _towards(to: Vector3) -> Basis:
	var way := to - at
	return Basis.looking_at(way) if way.length_squared() > 1.0 and absf(way.normalized().y) < 0.995 else gaze


## The camera turns after the machine like a hand on a tripod's handle: a little late.
func _follow(delta: float) -> void:
	var goal := _stand()
	if _place.beside == Vector3.INF:
		at = goal
	else:
		# Over trees and roofs that come, and never through them.
		goal.y = maxf(goal.y, _leaves.clear_height(at + velocity * 1.4))
		at = at.lerp(goal, 1.0 - exp(-delta * 1.6))
		at.y = maxf(at.y, _leaves.clear_height(at, 0.8))
	gaze = Basis(gaze.get_rotation_quaternion().slerp(_towards(_target()).get_rotation_quaternion(), 1.0 - exp(-delta * 2.6)))
	fov = _place.fov - 3.0 * smoothstep(0.0, _lasts, _time)


func _is_good() -> bool:
	var far := Vector2(at.x - ground.x, at.z - ground.z).length()
	if far < maxf(NEAREST - 4.0, keep_off * 0.9) or far > FARTHEST:
		return false
	for foot in feet:
		if foot.distance_to(at) < 5.0:
			return false
	if _leaves.is_in(at, 0.3):
		return false
	return _sees(at, crown) or _sees(at, ground.lerp(crown, 0.5))


static func _sees(from: Vector3, to: Vector3) -> bool:
	return Game.world.has_line_of_sight(from, to)


# --- Looking for the next one -----------------------------------------------------------------------

func _scout() -> void:
	if _tries >= TRIES:
		return
	_tries += 1
	var one := _propose(kinds[_tries % kinds.size()])
	if one:
		_judge(one)
		if one.score > -INF and (_next == null or one.score > _next.score):
			_next = one


## A place of a kind somewhere round the machine, not yet looked at.
func _propose(wanted: StringName) -> Place:
	var one := Place.new()
	one.kind = wanted
	var soon := ground + velocity * AHEAD
	var angle := _rng.randf() * TAU
	if velocity.length() > 2.0 and wanted != SLOPE:
		# Before it rather than behind it.
		angle = atan2(velocity.z, velocity.x) + _rng.randf_range(0.35, 1.9) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var out := Vector3(cos(angle), 0.0, sin(angle))
	match wanted:
		CROWD:
			if not _among_people(one):
				return null
		STREET:
			one.at = _on_land(soon + out * maxf(_rng.randf_range(42.0, 88.0), keep_off + _rng.randf_range(0.0, 45.0)), _rng.randf_range(1.6, 2.6))
			one.fov = 62.0
			one.share = 0.6
		WINDOW:
			if not _at_a_window(one, soon):
				return null
			one.fov = 58.0
		SLOPE:
			one.at = _on_land(soon + out * maxf(_rng.randf_range(105.0, 170.0), keep_off + 40.0), _rng.randf_range(9.0, 24.0))
			one.fov = 38.0 if others.is_empty() else 52.0
			one.share = 0.5
		FOOT:
			if feet.is_empty() or keep_off > 0.0:
				return null
			var foot := feet[_rng.randi() % feet.size()]
			var away := (foot - ground) * Vector3(1.0, 0.0, 1.0)
			one.at = _on_land(foot + away.normalized().rotated(Vector3.UP, _rng.randf_range(-1.1, 1.1)) * _rng.randf_range(9.0, 15.0), _rng.randf_range(1.3, 2.4))
			one.fov = 76.0
			one.share = 0.5
		AIR:
			one = _from_the_air()
		RIDE:
			if velocity.length() < 1.0 or keep_off > 0.0:
				return null
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			one.beside = Vector3(side * _rng.randf_range(30.0, 48.0), _rng.randf_range(7.0, 15.0), _rng.randf_range(-52.0, 38.0))
			one.at = _on_land(ground + Basis(Vector3.UP, heading) * (one.beside * Vector3(1.0, 0.0, 1.0)), one.beside.y)
			one.at.y = maxf(one.at.y, _leaves.clear_height(one.at))
			one.fov = 60.0
	return one


## Before those who run away from the machine: they come towards the camera, and it stands behind
## them, large through a long lens.
func _among_people(one: Place) -> bool:
	for attempt in 3:
		var angle := _rng.randf() * TAU
		var spot := ground + Vector3(cos(angle), 0.0, sin(angle)) * maxf(_rng.randf_range(CROWDS.x, CROWDS.y), keep_off)
		var who := Game.population.find_nearest(_on_land(spot, 0.0), 40.0)
		if who == Vector3.INF:
			continue
		var out := (who - ground) * Vector3(1.0, 0.0, 1.0)
		var count := Game.population.count_in_radius(who, AWAITS * 0.8)
		if count > maxi(one.people, MANY - 1) and out.length() > 1.0:
			var far := maxf(out.length(), CROWDS.x) + AWAITS
			one.people = count
			one.at = _on_land(ground + out.normalized() * far, _rng.randf_range(1.5, 2.1))
			one.fov = clampf(rad_to_deg(2.0 * atan(46.0 / far)), 26.0, 62.0)
	one.share = 0.5
	return one.people > 0


func _on_land(p: Vector3, over: float) -> Vector3:
	var world := Game.world
	return Vector3(p.x, maxf(world.get_height(p.x, p.z), world.get_water_height(p.x, p.z)) + over, p.z)


## High up and slowly round it. There is always room in the air.
func _from_the_air() -> Place:
	var one := Place.new()
	one.kind = AIR
	var angle := _rng.randf() * TAU
	# Farther out when there are others round it.
	var far := _rng.randf_range(88.0, 125.0) * (1.0 if others.is_empty() else 1.45)
	one.at = _on_land(ground + Vector3(cos(angle), 0.0, sin(angle)) * far, 0.0)
	one.at.y = maxf(crown.y, one.at.y + 30.0) + _rng.randf_range(12.0, 38.0)
	one.fov = 52.0
	one.share = 0.45
	one.orbit = _rng.randf_range(0.03, 0.055) * (1.0 if _rng.randf() < 0.5 else -1.0)
	return one


## Before the front of a house that looks at the machine, as high as its upper windows.
func _at_a_window(one: Place, soon: Vector3) -> bool:
	var houses := Game.world.get_blockers(soon, 95.0)
	if houses.is_empty():
		return false
	for attempt in 6:
		var i := (_rng.randi() % (houses.size() / 6)) * 6
		var middle := Vector3(houses[i], 0.0, houses[i + 1])
		var low := Game.world.get_height(middle.x, middle.z)
		var tall := houses[i + 5] - low
		var to := (soon - middle) * Vector3(1.0, 0.0, 1.0)
		if tall < 6.0 or tall > 22.0 or to.length() < maxf(38.0, keep_off):
			continue
		var turn := Basis(Vector3.UP, houses[i + 4])
		var best := Vector3.ZERO
		for side: Vector3 in [turn.x * (houses[i + 2] + 0.7), -turn.x * (houses[i + 2] + 0.7), turn.z * (houses[i + 3] + 0.7), -turn.z * (houses[i + 3] + 0.7)]:
			if side.normalized().dot(to.normalized()) > maxf(0.6, best.normalized().dot(to.normalized()) if best != Vector3.ZERO else 0.0):
				best = side
		if best == Vector3.ZERO:
			continue
		one.at = Vector3(middle.x + best.x, low + clampf(tall * 0.5, 3.6, 9.0), middle.z + best.z)
		return true
	return false


## Whether something would be in the picture from there, on any phone.
func _shows(one: Place, what: Vector3) -> bool:
	var seen := Basis.looking_at(_target(one) - one.at).inverse() * (what - one.at)
	var half := tan(deg_to_rad(one.fov * 0.5)) * -seen.z
	return seen.z < -1.0 and absf(seen.x) < half * 1.7 and absf(seen.y) < half * 0.9


## How good a place is. -INF: impossible.
func _judge(one: Place) -> void:
	var world := Game.world
	var p := one.at
	if maxf(absf(p.x), absf(p.z)) > world.get_half_extent() - 10.0 or p.y < world.get_height(p.x, p.z) + 1.0:
		return
	if one.kind != AIR:
		if world.get_water_depth(p.x, p.z) > 0.3 and one.kind != SLOPE:
			return
		var room := 0.4 if one.kind == WINDOW else 2.5
		var houses := world.get_blockers(p, 30.0)
		for i in range(0, houses.size(), 6):
			if p.y < houses[i + 5] + 2.0 and HarrowFooting.distance_to_box(p.x, p.z, houses, i) < room:
				return
	var soon := velocity * AHEAD
	for t in 3:
		var there := ground + soon * t
		if one.beside == Vector3.INF and Vector2(p.x - there.x, p.z - there.z).length() < maxf(NEAREST if one.kind == FOOT else 32.0, keep_off):
			return
	for foot in feet:
		if foot.distance_to(p) < 7.0:
			return
	var middle := ground.lerp(crown, 0.55)
	if not _sees(p, middle) or _leaves.is_in(p):
		return
	var score := 1.5 - 3.0 * _leaves.covers(p, middle) + (1.0 if _sees(p, crown) else 0.0) + (0.7 if _sees(p, ground + Vector3.UP * 5.0) else 0.0)
	var later := p + soon if one.beside != Vector3.INF else p
	score += 1.6 if _sees(later, middle + soon) else -1.5
	if one.kind == CROWD:
		score += minf(one.people * 0.15, 2.4)
	elif one.kind == STREET:
		score += 0.8 if world.get_surface(p.x, p.z) == WorldProvider.Surface.ASPHALT else 0.0
		score += minf(Game.population.count_in_radius(p.lerp(ground, 0.3), 16.0) * 0.15, 0.9)
	elif one.kind == AIR:
		score -= 0.5
	elif one.kind == WINDOW:
		score += 0.8
	elif one.kind == FOOT:
		score += 0.6
	for other in others:
		score += 1.2 if _shows(one, other) and _sees(p, other) else 0.0
	# Never the same twice, and never from nearly the same side.
	var last := _recent.find(one.kind)
	score -= [3.0, 1.4, 0.7][last] if last >= 0 else 0.0
	if _place:
		var turned := absf(Vector2(at.x - ground.x, at.z - ground.z).angle_to(Vector2(p.x - ground.x, p.z - ground.z)))
		score -= 1.5 * (1.0 - smoothstep(0.3, 0.7, turned))
	one.score = score + _rng.randf() * 0.8
