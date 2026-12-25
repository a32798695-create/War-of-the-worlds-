class_name MachineFellow
extends MachineReins
## Another machine in the player's valley. It walks far away on its own ways, answers the horn,
## and comes when it is gathered. It burns nothing and follows nobody.
##
## It finds its ways with the pilot of its own brain, whose will is silent meanwhile.

enum Does { ROAM, GO, COME }

const ROAMS := 6.2
const COMES := 11.5
## Metres round its home within which it walks about, and how long it stands in between, seconds.
const HOME := 420.0
const RESTS := Vector2(18.0, 50.0)
## It stands so far away from the player when it has come.
const STANDS_OFF := 118.0
const HORN := 5.0

var machine: Harrow
var does := Does.ROAM
var home := Vector2.ZERO
## Where it goes, or the side on which it stands beside the player.
var goal := Vector2.ZERO
var side := 0.0

var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _rest := 0.0
var _due := 0.0
var _horn := INF


func _init(of: Harrow, number: int) -> void:
	machine = of
	_rng.seed = 401 + number * 97
	_clock = number * 13.0
	_rest = _rng.randf_range(4.0, 20.0)
	home = machine.walk.body
	machine.thinking = false
	machine.brain.pilot.stop()
	machine.walk.hold = false
	machine.driver = self


## Walk there and stay near it.
func go(to: Vector2) -> void:
	does = Does.GO
	goal = to
	home = to
	machine.brain.pilot.go(to, ROAMS * 1.4, 30.0)


## Come to the player and stand on one side of them (world angle).
func come(angle: float) -> void:
	does = Does.COME
	side = angle
	_due = 0.0


## Close enough to the player to stand with them.
func is_there() -> bool:
	return Game.player != null and machine.global_position.distance_to(Game.player.global_position) < STANDS_OFF + 110.0


## Its answer: bell back, dampers open, and the note. From very far away one hears where it is
## and that it is far, but one hears it.
func sound() -> void:
	_horn = 0.0
	var at := machine.get_crown()
	var ear := Game.get_focus_position()
	Sfx.play_3d(&"horn_answer" if Sfx.has_sound(&"horn_answer") else &"machine_horn", ear + (at - ear).limit_length(900.0), 0.0, 0.94 + 0.04 * (machine.seed_value % 4))
	Events.machine_horn.emit(machine, at)


func advance(dt: float) -> void:
	_clock += dt
	_horn += dt
	_due -= dt
	var pilot := machine.brain.pilot
	if does == Does.COME and Game.player and _due <= 0.0:
		_due = 2.0
		var to := Vector2(Game.player.global_position.x, Game.player.global_position.z) + Vector2.from_angle(side) * STANDS_OFF
		if to.distance_to(machine.walk.body) > 45.0:
			# Whoever runs away from it is followed faster.
			pilot.go(to, COMES if to.distance_to(machine.walk.body) < 700.0 else 13.0, 34.0)
	elif does != Does.COME and pilot.arrived:
		_rest -= dt
		if _rest <= 0.0:
			_rest = _rng.randf_range(RESTS.x, RESTS.y)
			pilot.go(home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.4, 1.0) * HOME, ROAMS, 20.0)
	pilot.advance(dt)
	_carry(dt)


## Bell, lamps and temper: along its way, or towards the player it has come to.
func _carry(dt: float) -> void:
	var walk := machine.walk
	var wanted := walk.yaw + sin(_clock * 0.17) * 1.2
	var player := Game.player
	if walk.velocity.length_squared() > 1.0:
		wanted = HarrowLocomotion.yaw_of(walk.velocity) + sin(_clock * 0.21) * 0.4
	elif does == Does.COME and player:
		wanted = atan2(walk.body.x - player.global_position.x, walk.body.y - player.global_position.z)
	walk.face_goal = walk.face_yaw + angle_difference(walk.face_yaw, wanted)
	machine.lamps.sweep_range = 85.0
	machine.lamps.targets[0] = Vector3.INF
	machine.lamps.targets[1] = Vector3.INF
	var blows := sin(clampf(_horn / HORN, 0.0, 1.0) * PI) if _horn < HORN else 0.0
	walk.bell_lean = walk.bell_lean.move_toward(-HarrowLocomotion.direction(walk.face_yaw) * 0.12 * blows, 0.08 * dt)
	walk.pose.caps = maxf(move_toward(walk.pose.caps, 0.0, 0.9 * dt), blows)
	machine.breath.agitation = move_toward(machine.breath.agitation, 0.15 + 0.7 * blows, 0.5 * dt)


func save_state() -> Dictionary:
	return {"does": int(does), "home": home, "goal": goal, "side": side}


func load_state(state: Dictionary) -> void:
	home = state.get("home", home)
	side = state.get("side", 0.0)
	var was: int = state.get("does", Does.ROAM)
	if was == Does.COME:
		come(side)
	elif was == Does.GO:
		go(state.get("goal", home))
