class_name MachineCare
extends RefCounted
## Nobody gets under a foot of the player's machine. While a foot is on its way, whoever stands
## where it will come down is told to jump aside; when it is going to come down on a house, people
## run out of it first, and the house falls as the foot reaches its roof.

## Room round a foot, metres, and how often people are told, seconds.
const WIDE := 5.2
const EVERY := 0.25
## So many people come out of a house before it falls.
const COME_OUT := 3

## Houses that have been trodden down.
var trodden := 0
## People who had to jump aside, counted once per warning.
var warned := 0

var _machine: Harrow
var _due := 0.0
var _rng := RandomNumberGenerator.new()


func _init(machine: Harrow) -> void:
	_machine = machine
	_rng.seed = 11
	machine.walk.foot_lifted.connect(_on_foot_lifted)
	machine.walk.roof_touched.connect(_on_roof_touched)


func advance(dt: float) -> void:
	_due -= dt
	if _due > 0.0:
		return
	_due = EVERY
	for step in _machine.walk.steps:
		if step.state != HarrowStep.State.PLANTED and step.progress < 0.96:
			_clear(step)


## People where this foot will stand have to go, in the time that is left.
func _clear(step: HarrowStep) -> void:
	var to := step.to.origin
	var way := to - step.from.origin
	way.y = 0.0
	way = way.normalized() if way.length_squared() > 4.0 else Vector3.FORWARD
	var left := maxf((1.0 - step.progress) * step.duration, 0.15)
	to.y = Game.world.get_height(to.x, to.z)
	# Told as if something came along the way of the foot: those in the middle have the most time.
	warned += Game.population.make_way(to - way * WIDE * 1.6, to + way * WIDE, WIDE, left * 1.3)


func _on_foot_lifted(leg: int) -> void:
	var step := _machine.walk.steps[leg]
	_clear(step)
	var box := _machine.walk.footing.house_under(step.to.origin) if _machine.walk.treads else PackedFloat32Array()
	if not box.is_empty():
		empty_house(box, _machine.walk.body, _rng)


## Those inside run out on the side that looks away from the machine. box: one of get_blockers().
static func empty_house(box: PackedFloat32Array, from: Vector2, rng: RandomNumberGenerator) -> void:
	var middle := Vector2(box[0], box[1])
	var axis := Vector2(cos(box[4]), -sin(box[4]))
	var other := Vector2(sin(box[4]), cos(box[4]))
	var away := (middle - from).normalized()
	var best := axis * (box[2] + 1.6)
	for side: Vector2 in [-axis * (box[2] + 1.6), other * (box[3] + 1.6), -other * (box[3] + 1.6)]:
		if side.normalized().dot(away) > best.normalized().dot(away):
			best = side
	var along := Vector2(-best.y, best.x).normalized()
	for k in COME_OUT:
		var at := middle + best + along * (k - 1) * 1.7
		Game.population.step_out(Vector3(at.x, Game.world.get_height(at.x, at.y), at.y), HarrowLocomotion.yaw_of(best.normalized()) + rng.randf_range(-0.4, 0.4), 1.0)


func _on_roof_touched(_leg: int, at: Vector3) -> void:
	trodden += 1
	Game.world.apply_impact(at, 4.2, HarrowSteered.TREAD, &"foot")
