class_name CarWatch
extends RefCounted
## Nobody is ever run over. Whoever is on the way of a car is told to jump aside in time, and as long
## as somebody is still there within the distance the car needs to stop, it brakes by itself, whatever
## its driver does.

## Seconds between two looks.
const LOOK := 0.1
## Seconds of the way for which people are warned.
const AHEAD := 2.6
## Room kept beside the car, before a person, and the time until the brakes bite.
const BESIDE := 0.22
const BEFORE := 1.4
const DELAY := 0.25
## Once it has braked for somebody it does not creep up to him: so much farther he must be away.
const PATIENCE := 1.6
## Share of the grip that is counted on for stopping.
const TRUST := 0.7
## From this speed on, and from so far beside its nose, a car counts as sliding (m/s, degrees).
const SLIDES := 1.5
const ASIDE := 25.0

var _wait := 0.0


func look(car: CarBody, delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK
	if Game.population == null:
		car.held = 0.0
		return
	var slide := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	if slide.length() > SLIDES and absf(slide.normalized().dot(car.global_basis.z)) < cos(deg_to_rad(ASIDE)):
		car.held = 1.0 if _look_along(car, slide) else 0.0
		return
	var way := signf(car.speed) if absf(car.speed) > 0.4 else signf(car.pedal - car.back)
	if way == 0.0:
		car.held = 0.0
		return
	var s := car.kind.shape
	var from := car.global_transform * Vector3(0.0, 0.3, -way * s.size.z * 0.5)
	var fast := absf(car.speed)
	var wide := s.size.x * 0.5 + BESIDE
	var stop := _stop(car, fast)
	var pace := maxf(fast, 2.0)
	Game.population.make_way(from, _reach(car, from, way, pace * AHEAD), wide, AHEAD)
	car.held = 1.0 if Game.population.make_way(from, _reach(car, from, way, stop), wide, stop / pace) > 0 else 0.0


## A car that slides goes where it is thrown, not where its nose points: who is there gets out of the
## way. From the middle of the car on and as wide as it lies across. True: somebody is still there.
func _look_along(car: CarBody, slide: Vector3) -> bool:
	var fast := slide.length()
	var to := slide / fast
	var s := car.kind.shape.size
	var nose := absf(to.dot(car.global_basis.z))
	var flank := absf(to.dot(car.global_basis.x))
	var wide := s.x * 0.5 * nose + s.z * 0.5 * flank + BESIDE
	var edge := s.x * 0.5 * flank + s.z * 0.5 * nose
	var from := car.global_position + Vector3.UP * 0.3
	Game.population.make_way(from, from + to * (edge + fast * AHEAD), wide, AHEAD)
	var stop := _stop(car, fast)
	return Game.population.make_way(from, from + to * (edge + stop), wide, stop / fast) > 0


## Metres it needs from this speed, with what is kept before a person.
func _stop(car: CarBody, fast: float) -> float:
	var grip := 0.0
	for w in car.wheels:
		grip += w.grip * 0.25
	return fast * fast / (2.0 * 9.81 * maxf(grip, 0.2) * TRUST) + fast * DELAY + BEFORE + (PATIENCE if car.held > 0.0 else 0.0)


## The place the end of the car gets to after so many metres, as the wheels are turned now.
func _reach(car: CarBody, from: Vector3, way: float, far: float) -> Vector3:
	# Along the chord of the bend. Wheels turned to the left count as positive.
	var bend := clampf(tan(car.steering.angle) / car.kind.shape.wheelbase() * far * 0.5, -1.2, 1.2)
	var ahead := -car.global_basis.z * way
	return from + ahead.rotated(Vector3.UP, bend * way) * far * (1.0 - bend * bend / 6.0)
