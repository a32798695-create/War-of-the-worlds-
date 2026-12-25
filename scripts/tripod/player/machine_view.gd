class_name MachineView
extends GameView
## What the player sees as a machine: from behind it on a long pole, from its crown, or as a
## cameraman who follows it through the valley sees it (MachineCinema). The same cameraman films
## the machine while it is still coming out of the ground.
##
## The gaze belongs to the world, not to the machine; when the machine turns, the picture turns
## with it a little later. Left alone for a while on the march it comes back behind it. The pole
## ends above the land, never inside it: it is held by the heights the world knows, so it does
## not jump at every roof.

enum Film { NONE, RISE, OPEN, WAKE, END }

## Kept in Settings as 0, 1, 2.
const MODES: Array[StringName] = [&"behind", &"eyes", &"cinema"]
const PITCH := Vector2(-1.22, 0.55)
const CLEARANCE := 3.5
## The picture is calmer than that of a person: share of the field of view chosen in the settings.
const LENS := 0.8
## Seconds without a touch after which the gaze comes back.
const COME_BACK := 3.2
## Nobody films from closer than this while the ground opens, metres.
const KEEP_OFF := 72.0
## Metres beside the machine's middle between which one looks past it to aim, and the half width of
## the bell with its lamps.
const GAP := Vector2(12.0, 32.0)
const BELL := 7.0
## Where a machine without a gaze of its own aims: so many metres ahead for one of height.
const AHEAD := 4.6

@export var will: MachineWill
@export_group("Behind")
## Metres from the pivot to the camera at the usual distance.
@export var back := 82.0
## The pivot over the ground, and how far the picture is moved aside and up, so that the middle
## of it is free: usually, and while the ray is out.
@export var pivot := 20.0
@export var shoulder := Vector2(12.0, 7.0)
@export var shoulder_armed := Vector2(18.0, 13.0)
## While it stamps the camera goes far enough aside to see the foot in front of the bell.
@export var shoulder_stomp := Vector2(30.0, 9.0)
## The slope the gaze comes back to.
@export var calm_pitch := -0.05
@export_group("Crown")
## Place of the eye over the yoke, seen from the gaze: right, up, back.
@export var crown_eye := Vector3(6.5, 10.0, 1.0)

## Seconds since the player last turned the picture.
var untouched := 100.0
## The machine is not the player's yet: its rising is filmed, or its awakening.
var film := Film.NONE:
	set(value):
		if film != value:
			film = value
			_filmed = 0.0
			_glance = Vector2.ZERO
			match film:
				Film.OPEN:
					cinema.kinds = MachineCinema.FIRST
				Film.END:
					cinema.kinds = MachineCinema.LAST
				_:
					cinema.kinds = MachineCinema.KINDS
			cinema.restart()
var cinema := MachineCinema.new()

var _at := Vector3.INF
var _heading := 0.0
var _follow := false
var _aimed := 0.0
var _stamped := 0.0
var _gap := 18.0
var _short := 1.0
var _lift := 0.0
## Buildings near the camera, and where it was when they were asked for.
var _walls := PackedFloat32Array()
var _walls_at := Vector3.INF
var _filmed := 0.0
## How far the player looks aside from what the cameraman shows, radians.
var _glance := Vector2.ZERO
var _shakes: Array[Dictionary] = []
var _noise := FastNoiseLite.new()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_noise.frequency = 1.0
	_noise.fractal_octaves = 2
	Events.camera_shake.connect(shake)
	yaw = will.global_rotation.y
	pitch = calm_pitch
	settle()
	take_over()


func get_modes() -> Array[StringName]:
	return MODES


func get_mode() -> StringName:
	return MODES[clampi(int(Settings.get_value(&"gameplay", &"machine_view")), 0, MODES.size() - 1)]


func set_mode(mode: StringName) -> void:
	Settings.set_value(&"gameplay", &"machine_view", maxi(MODES.find(mode), 0))
	Settings.save_settings()
	_glance = Vector2.ZERO
	cinema.restart()
	mode_changed.emit(mode)


func magnify(by: float) -> void:
	if get_mode() == &"behind":
		Settings.set_value(&"gameplay", &"machine_distance", float(Settings.get_value(&"gameplay", &"machine_distance")) - by)


## Look along a yaw at once, from the place that belongs to it.
func face(to: float) -> void:
	yaw = to
	pitch = calm_pitch
	_follow = false
	settle()


func settle() -> void:
	_at = Vector3.INF
	_place(0.0)


func is_filmed() -> bool:
	return film != Film.NONE or get_mode() == &"cinema"


## Where the player aims from, and along which way. Filmed from somewhere else the machine aims
## at the ground ahead of it.
func get_sight() -> Array[Vector3]:
	if not is_filmed() or will.driver == null:
		return [camera.global_position, -camera.global_basis.z]
	var ahead := HarrowLocomotion.direction(will.driver.heading)
	var from := will.get_eye_position()
	return [from, Vector3(ahead.x, -1.0 / AHEAD, ahead.y).normalized()]


## strength about 1 is a foot that lands close by.
func shake(at: Vector3, strength: float, radius: float, duration: float) -> void:
	var near := 1.0 - clampf(at.distance_to(camera.global_position) / maxf(radius, 1.0), 0.0, 1.0)
	if near > 0.0 and strength > 0.0:
		_shakes.append({"power": strength * near * near, "left": duration, "length": maxf(duration, 0.05), "seed": randf() * 1000.0})


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if not is_in_charge():
		return
	if event.is_action_pressed(&"zoom_in"):
		magnify(0.12)
	elif event.is_action_pressed(&"zoom_out"):
		magnify(-0.12)


func _process(delta: float) -> void:
	var turn := take_turn(delta) if is_in_charge() else Vector2.ZERO
	untouched = 0.0 if turn.length_squared() > 1e-9 else untouched + delta
	if is_filmed():
		_glance = Vector2(clampf(_glance.x - turn.x, -2.6, 2.6), clampf(_glance.y - turn.y, -0.9, 0.9))
		if untouched > COME_BACK:
			_glance *= exp(-delta * 1.5)
	else:
		yaw -= turn.x
		pitch = clampf(pitch - turn.y, PITCH.x, PITCH.y)
	_go_along(delta)
	_place(delta)


## The picture turns with the machine, and comes back behind it when nobody holds it.
func _go_along(delta: float) -> void:
	var driver := will.driver
	if driver == null:
		_follow = false
		return
	if not _follow:
		_follow = true
		_heading = driver.heading
	var before := _heading
	_heading = lerpf(_heading, driver.heading, 1.0 - exp(-delta * 5.0))
	yaw += _heading - before
	if untouched > COME_BACK and not driver.armed and driver.get_speed() > 1.5:
		var pull := smoothstep(COME_BACK, COME_BACK + 2.0, untouched) * delta
		yaw += angle_difference(yaw, _heading) * minf(pull * 0.7, 1.0)
		pitch = lerpf(pitch, calm_pitch, minf(pull * 0.4, 1.0))


func _place(delta: float) -> void:
	var machine := will.get_machine() as Harrow
	var tremble := _tremble(delta)
	if film == Film.WAKE and machine:
		_from_before(machine, tremble, delta)
		return
	if is_filmed():
		_through_cinema(machine, tremble, delta)
		return
	var armed := will.driver != null and will.driver.armed
	_aimed = move_toward(_aimed, 1.0 if armed else 0.0, delta * 0.9)
	var level := Basis(Vector3.UP, yaw)
	if get_mode() == &"eyes" and machine:
		_from_crown(machine, level, tremble)
	else:
		_from_behind(machine, level, tremble, delta)
	var wide := float(Settings.get_value(&"graphics", &"fov")) * LENS
	var hurry := smoothstep(9.0, 17.0, absf(will.get_speed())) * 4.0
	var goal := wide + hurry - 6.0 * smoothstep(0.0, 1.0, _aimed)
	camera.fov = goal if delta <= 0.0 else lerpf(camera.fov, goal, 1.0 - exp(-delta * 4.0))


# --- Behind it and from its crown -------------------------------------------------------------------

func _from_behind(machine: Harrow, level: Basis, tremble: Vector3, delta: float) -> void:
	var world := Game.world
	var foot := machine.shown.yoke.origin if machine else will.global_position
	foot.y = machine.global_position.y if machine else foot.y
	if _at == Vector3.INF or delta <= 0.0 or _at.distance_squared_to(foot) > 10000.0:
		_at = foot
	# It follows like something heavy itself: late over the ground, and later still up and down.
	_at.x = lerpf(_at.x, foot.x, 1.0 - exp(-delta * 3.4))
	_at.z = lerpf(_at.z, foot.z, 1.0 - exp(-delta * 3.4))
	_at.y = lerpf(_at.y, foot.y, 1.0 - exp(-delta * 1.5))
	var turned := level * Basis(Vector3.RIGHT, pitch)
	_stamped = move_toward(_stamped, 1.0 if will.powers != null and will.powers.is_stomping() else 0.0, delta * 0.8)
	var gap := _find_gap(machine, level, delta) if machine and _aimed > 0.0 else shoulder_armed.x
	if _aimed >= 1.0:
		# Whoever steps aside keeps looking at the same place.
		yaw += atan2(gap - _gap, clampf(camera.global_position.distance_to(will.aim.point), 80.0, 400.0))
	_gap = gap
	var aside := shoulder.lerp(Vector2(_gap, shoulder_armed.y), smoothstep(0.0, 1.0, _aimed)).lerp(shoulder_stomp, smoothstep(0.0, 1.0, _stamped))
	var middle := _at + Vector3.UP * (pivot + aside.y) + level.x * aside.x
	var far := back * float(Settings.get_value(&"gameplay", &"machine_distance"))
	# Nearer at once when a hill comes in between, farther out again slowly.
	var free := _free_share(middle, turned.z * far)
	_short = free if free < _short or delta <= 0.0 else lerpf(_short, free, 1.0 - exp(-delta * 1.2))
	var at := middle + turned.z * far * _short
	at.y = maxf(at.y, world.get_height(at.x, at.z) + CLEARANCE)
	at.y += _lift_over_roofs(at, delta)
	camera.global_position = at + turned * Vector3(tremble.z, tremble.x, 0.0) * 9.0
	camera.global_basis = turned * Basis.from_euler(tremble)


## Metres to the right of the machine's middle where one aims past it: beside the bell, and with no
## leg before the target. Legs move, so the gap is followed slowly.
func _find_gap(machine: Harrow, level: Basis, delta: float) -> float:
	var high := _at.y + pivot + shoulder_armed.y
	var legs := PackedFloat32Array()
	for leg in 3:
		var knee := machine.rig.knee[leg]
		var foot := machine.shown.feet[leg].origin
		var before := 0.0
		for k in 7:
			var p := knee.lerp(foot, k / 6.0)
			# The gaze sinks on its way past the machine.
			var over := p.y - high - tan(pitch) * (_at - p).dot(level.z)
			if over <= 0.0 and k > 0:
				p = knee.lerp(foot, (k - over / (over - before)) / 6.0) if over != before else p
				legs.append((p - _at).dot(level.x))
				break
			before = over
	var best := _gap
	var most := -INF
	for k in 13:
		var x := lerpf(GAP.x, GAP.y, k / 12.0)
		var room := minf(x - BELL, 9.0)
		for leg in legs:
			room = minf(room, absf(x - leg))
		room -= 0.10 * absf(x - _gap) + 0.06 * absf(x - shoulder_armed.x)
		if room > most:
			most = room
			best = x
	return move_toward(_gap, best, delta * 6.0)


## Metres a low camera has to rise so that it goes over the houses in its way, not through them.
func _lift_over_roofs(at: Vector3, delta: float) -> float:
	if _walls_at.distance_squared_to(at) > 225.0:
		_walls_at = at
		_walls = Game.world.get_blockers(at, 45.0)
	var goal := 0.0
	var least := 0.0
	for i in range(0, _walls.size(), 6):
		var over := _walls[i + 5] + 2.0 - at.y
		if over <= 0.0:
			continue
		var beside := HarrowFooting.distance_to_box(at.x, at.z, _walls, i)
		goal = maxf(goal, over * (1.0 - smoothstep(1.0, 11.0, beside)))
		if beside < 1.0:
			least = maxf(least, over - 1.0)
	_lift = maxf(goal if delta <= 0.0 else lerpf(_lift, goal, 1.0 - exp(-delta * (5.0 if goal > _lift else 1.4))), least)
	return _lift


## Share of the pole that stays above the land.
static func _free_share(from: Vector3, pole: Vector3) -> float:
	var world := Game.world
	for k in range(1, 11):
		var p := from + pole * (k / 10.0)
		if p.y < world.get_height(p.x, p.z) + CLEARANCE:
			# A gaze upwards slides the camera in along the ground instead of through it.
			var before := (k - 1) / 10.0
			var after := k / 10.0
			for n in 5:
				var middle := (before + after) * 0.5
				p = from + pole * middle
				if p.y < world.get_height(p.x, p.z) + CLEARANCE:
					after = middle
				else:
					before = middle
			return maxf(before, 0.12)
	return 1.0


## High up between the stacks, carried along by every step.
func _from_crown(machine: Harrow, level: Basis, tremble: Vector3) -> void:
	var yoke := machine.shown.yoke
	camera.global_position = yoke.origin + yoke.basis.y * crown_eye.y + level * Vector3(crown_eye.x, tremble.x * 4.0, crown_eye.z)
	var sway := Basis(Quaternion(Vector3.UP, Vector3.UP.lerp(yoke.basis.y, 0.6).normalized()))
	camera.global_basis = sway * level * Basis(Vector3.RIGHT, pitch) * Basis.from_euler(tremble)


# --- Filmed by somebody else ---------------------------------------------------------------------------

func _through_cinema(machine: Harrow, tremble: Vector3, delta: float) -> void:
	_filmed += delta
	var subject := machine if machine else will.get_rising()
	cinema.feet.clear()
	cinema.velocity = Vector3.ZERO
	cinema.keep_off = 0.0 if machine else KEEP_OFF
	if subject and subject.visible:
		cinema.ground = Vector3(subject.shown.yoke.origin.x, subject.global_position.y, subject.shown.yoke.origin.z)
		cinema.crown = subject.get_crown()
		cinema.crown.y = maxf(cinema.crown.y, cinema.ground.y + 9.0)
	else:
		cinema.ground = will.global_position
		cinema.crown = cinema.ground + Vector3.UP * 9.0
	if machine:
		for foot in machine.shown.feet:
			cinema.feet.append(foot.origin)
		cinema.velocity = Vector3(machine.walk.velocity.x, 0.0, machine.walk.velocity.y)
		cinema.heading = will.driver.heading if will.driver else machine.walk.face_yaw
	cinema.advance(delta)
	camera.global_position = cinema.at + cinema.gaze * Vector3(tremble.z, tremble.x, 0.0) * 2.0
	camera.global_basis = _glanced(cinema.gaze) * Basis.from_euler(tremble)
	camera.fov = cinema.fov


## The player looks round from where the cameraman stands.
func _glanced(gaze: Basis) -> Basis:
	return Basis(Vector3.UP, _glance.x) * gaze * Basis(Vector3.RIGHT, _glance.y)


## Its first moment: seen from below, before its lamps, while they come on.
func _from_before(machine: Harrow, tremble: Vector3, delta: float) -> void:
	_filmed += delta
	var yoke := machine.shown.yoke.origin
	var side := HarrowLocomotion.direction(machine.walk.face_yaw + 0.42)
	var near := 47.0 - 5.0 * smoothstep(0.0, 4.0, _filmed)
	var at := Vector3(yoke.x + side.x * near, 0.0, yoke.z + side.y * near)
	at.y = maxf(Game.world.get_height(at.x, at.z) + 5.0, machine.global_position.y + 8.0)
	camera.global_position = at
	camera.global_basis = _glanced(Basis.looking_at(yoke + Vector3.UP * 1.5 - at)) * Basis.from_euler(tremble)
	camera.fov = 58.0


func _tremble(delta: float) -> Vector3:
	var total := Vector3.ZERO
	for i in range(_shakes.size() - 1, -1, -1):
		var one := _shakes[i]
		one.left -= delta
		if one.left <= 0.0:
			_shakes.remove_at(i)
			continue
		var age: float = one.length - one.left
		var fade := pow(float(one.left) / float(one.length), 1.6) * smoothstep(0.0, 0.05, age + 0.01)
		var t := age * 9.0 + float(one.seed)
		total += Vector3(_noise.get_noise_1d(t), _noise.get_noise_1d(t + 90.0) * 0.6, _noise.get_noise_1d(t + 190.0) * 0.7) * float(one.power) * fade
	return (total * 0.06 * float(Settings.get_value(&"gameplay", &"camera_shake"))).limit_length(0.06)
