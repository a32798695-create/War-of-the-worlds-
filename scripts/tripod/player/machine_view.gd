class_name MachineView
extends GameView
## What the player sees as a machine: from behind it on a long pole, or from its crown.
##
## The gaze belongs to the world, not to the machine; when the machine turns, the picture turns
## with it a little later. Left alone for a while on the march it comes back behind it. The pole
## ends above the land, never inside it: it is held by the heights the world knows, so it does
## not jump at every roof.

## Kept in Settings as 0, 1, 2.
const MODES: Array[StringName] = [&"behind", &"eyes"]
const PITCH := Vector2(-1.22, 0.55)
const CLEARANCE := 3.5
## The picture is calmer than that of a person: share of the field of view chosen in the settings.
const LENS := 0.8
## Seconds without a touch after which the gaze comes back.
const COME_BACK := 3.2

@export var will: MachineWill
@export_group("Behind")
## Metres from the pivot to the camera at the usual distance.
@export var back := 98.0
## The pivot over the ground, and how far the picture is moved aside and up, so that the middle
## of it is free: usually, and while the ray is out.
@export var pivot := 27.0
@export var shoulder := Vector2(13.0, 11.0)
@export var shoulder_armed := Vector2(19.0, 9.0)
## The slope the gaze comes back to.
@export var calm_pitch := -0.2

## Seconds since the player last turned the picture.
var untouched := 100.0

var _at := Vector3.INF
var _heading := 0.0
var _follow := false
var _aimed := 0.0
var _short := 1.0
var _roll := 0.0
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


## The way through the middle of the picture.
func get_gaze() -> Vector3:
	return -camera.global_basis.z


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
	var armed := will.driver != null and will.driver.armed
	_aimed = move_toward(_aimed, 1.0 if armed else 0.0, delta * 0.9)
	var level := Basis(Vector3.UP, yaw)
	var tremble := _tremble(delta)
	if get_mode() == &"eyes" and machine:
		_from_crown(machine, level, tremble)
	else:
		_from_behind(machine, level, tremble, delta)
	var wide := float(Settings.get_value(&"graphics", &"fov")) * LENS
	var hurry := smoothstep(9.0, 17.0, absf(will.get_speed())) * 4.0
	var goal := wide + hurry - 6.0 * smoothstep(0.0, 1.0, _aimed)
	camera.fov = goal if delta <= 0.0 else lerpf(camera.fov, goal, 1.0 - exp(-delta * 4.0))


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
	var aside := shoulder.lerp(shoulder_armed, smoothstep(0.0, 1.0, _aimed))
	var middle := _at + Vector3.UP * (pivot + aside.y) + level.x * aside.x
	var far := back * float(Settings.get_value(&"gameplay", &"machine_distance"))
	# Nearer at once when a hill comes in between, farther out again slowly.
	var free := _free_share(middle, turned.z * far)
	_short = free if free < _short or delta <= 0.0 else lerpf(_short, free, 1.0 - exp(-delta * 1.2))
	var at := middle + turned.z * far * _short
	at.y = maxf(at.y, world.get_height(at.x, at.z) + CLEARANCE)
	camera.global_position = at + turned * Vector3(tremble.z, tremble.x, 0.0) * 9.0
	camera.global_basis = turned * Basis.from_euler(Vector3(tremble.x, tremble.y, tremble.z))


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
	var way := level * Vector3(0.0, 0.0, -1.0)
	camera.global_position = yoke.origin + yoke.basis.y * 13.0 + way * 9.0 + Vector3.UP * tremble.x * 4.0
	var sway := Basis(Quaternion(Vector3.UP, Vector3.UP.lerp(yoke.basis.y, 0.6).normalized()))
	camera.global_basis = sway * level * Basis(Vector3.RIGHT, pitch) * Basis.from_euler(tremble)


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
