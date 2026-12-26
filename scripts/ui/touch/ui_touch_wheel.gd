class_name UiTouchWheel
extends UiTouchStick
## Steering with a thumb, three ways. Two arrows, whose pull grows while the thumb rests on one; a
## wheel that turns with the thumb and springs back; or the phone itself, tilted like a wheel.

enum Way { ARROWS, WHEEL, TILT }

## Half the width of the whole thing, and of one arrow.
const RADIUS := 236.0
const ARROW := 112.0
## Share of the sharpest bend the tyres could hold that an arrow asks for.
const FIRM := 0.7
## Seconds from full lock to straight on after letting go.
const SPRINGS := 0.24
## The wheel is at full lock after so many degrees; tilting the phone needs less.
const LOCK_TURN := 105.0
const LOCK_TILT := 26.0
## Tilt that counts as straight on.
const TILT_REST := 1.6

var way := Way.ARROWS:
	set(value):
		if way != value:
			way = value
			reset()
## Tilt in degrees that a test puts in place of the phone's own; INF for the real one.
static var pretend_tilt := INF

var _steer := 0.0
var _pull := 0
var _at := Vector2.ZERO


## Steering from -1 (left) to 1, in x.
func value() -> Vector2:
	return Vector2(_steer, 0.0)


func press(at: Vector2) -> void:
	held = true
	_at = at
	_choose_arrow()
	queue_redraw()


func move(at: Vector2) -> void:
	if way == Way.WHEEL:
		var before := _at - home
		var after := at - home
		# Close to the hub a small step would be a great turn.
		var least := RADIUS * grown * 0.55
		var turned := before.cross(after) / (maxf(before.length(), least) * maxf(after.length(), least))
		_steer = clampf(_steer + rad_to_deg(asin(clampf(turned, -1.0, 1.0))) / LOCK_TURN, -1.0, 1.0)
	_at = at
	_choose_arrow()
	queue_redraw()


func release() -> void:
	held = false
	_pull = 0
	queue_redraw()


func reset() -> void:
	held = false
	running = false
	_pull = 0
	_steer = 0.0
	queue_redraw()


## How far the phone is turned like a wheel, in degrees, right is positive.
static func read_tilt() -> float:
	if pretend_tilt != INF:
		return pretend_tilt
	var pull := Input.get_accelerometer()
	if pull.length() < 2.0:
		pull = Input.get_gravity()
	return rad_to_deg(asin(clampf(pull.x / pull.length(), -1.0, 1.0))) if pull.length() > 2.0 else 0.0


func _choose_arrow() -> void:
	if way == Way.ARROWS and held:
		_pull = -1 if _at.x < home.x else 1


## How fast an arrow that is held turns the wheel now, in whole locks a second: the car's own way with a key,
## gentle at first and calmer on a fast road, so that a tap is a small correction.
func _hands() -> float:
	var car := Game.vehicles.get_driven() as Car
	var fast := absf(car.speed) if car else 0.0
	return lerpf(CarSteering.QUICK, CarSteering.CALM, smoothstep(4.0, 26.0, fast)) * CarSteering.BEGIN * (1.0 + 2.0 * absf(_steer))


## How far a held arrow turns the wheel at most: as far as the road holds the car, no further. A thumb is late by
## a moment, and what is turned beyond that only makes the car swing.
func _reach() -> float:
	var car := Game.vehicles.get_driven() as Car
	if car == null or car.handbrake > 0.1:
		return 1.0
	var bends := car.steering.wheelbase * CarSteering.SHARPEST / maxf(car.speed * car.speed, 0.5)
	return minf(atan(bends * FIRM), car.steering.lock) / minf(atan(bends) + CarSteering.SLACK, car.steering.lock)


func _process(delta: float) -> void:
	if not visible:
		return
	var before := _steer
	var sharp := float(Settings.get_value(&"controls", &"steer_speed"))
	match way:
		Way.ARROWS:
			if _pull == 0:
				_steer = move_toward(_steer, 0.0, delta / SPRINGS)
			else:
				if _steer * _pull < 0.0:
					_steer = 0.0
				_steer = move_toward(_steer, float(_pull) * _reach(), delta * sharp * _hands())
		Way.WHEEL:
			if not held:
				_steer = move_toward(_steer, 0.0, delta / SPRINGS)
		Way.TILT:
			var turned := read_tilt() - float(Settings.get_value(&"controls", &"tilt_zero"))
			var goal := clampf(signf(turned) * maxf(absf(turned) - TILT_REST, 0.0) * sharp / LOCK_TILT, -1.0, 1.0)
			_steer = lerpf(_steer, goal, 1.0 - exp(-delta * 14.0))
	if not is_equal_approx(before, _steer):
		queue_redraw()


func _draw() -> void:
	var paper := UiStyle.color(&"paper")
	var accent := UiStyle.color(&"accent")
	match way:
		Way.ARROWS:
			for side: int in [-1, 1]:
				var spot := home + Vector2(side * (RADIUS - ARROW), 0.0) * grown
				var on := _pull == side
				UiSigns.draw(self, &"ring_lit" if on else &"ring", spot, ARROW * grown, accent if on else paper)
				UiSigns.draw(self, &"steer_left" if side < 0 else &"steer_right", spot, ARROW * grown, paper)
				if on:
					var from := -PI * 0.5
					draw_arc(spot, ARROW * grown + 7.0, from, from + TAU * absf(_steer) * side, 40, accent, 5.0, true)
		Way.WHEEL:
			var size_ := RADIUS * 0.92 * grown
			draw_set_transform(home, deg_to_rad(_steer * LOCK_TURN))
			# The drawn rim lies at 0.545 of a sign's half width.
			UiSigns.draw(self, &"wheel", Vector2.ZERO, size_ / 0.545 * UiSigns.RIM, Color(accent if held else paper, 0.95 if held else 0.75))
			draw_set_transform(Vector2.ZERO)
			draw_circle(home + Vector2(0, -size_ - 24.0), 6.0, Color(paper, 0.8), true, -1.0, true)
		Way.TILT:
			# A spirit level: how far the phone is turned.
			var wide := RADIUS * 0.8 * grown
			var spot := home + Vector2(0, (RADIUS - 262.0) * grown)
			draw_line(spot - Vector2(wide, 0), spot + Vector2(wide, 0), Color(paper, 0.5), 4.0, true)
			draw_line(spot - Vector2(0, 14), spot + Vector2(0, 14), Color(paper, 0.7), 4.0, true)
			draw_circle(spot + Vector2(wide * _steer, 0), 15.0, accent if absf(_steer) > 0.02 else paper, true, -1.0, true)
