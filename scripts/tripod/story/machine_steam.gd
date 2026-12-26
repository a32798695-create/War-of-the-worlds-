class_name MachineSteam
extends RefCounted
## The works let go of their steam when the machine comes: white columns over the tallest chimneys.
## From far across the fields they show the way, and nearer one hears them roar. Halls that burn
## have no steam left.

const VENTS := 2
## Metres round the middle of the works, between two vents, and height of a roof that has a valve.
const REACH := 260.0
const APART := 70.0
const TALL := 9.0
const HEARD := 520.0
## Seconds until the pressure is there or gone.
const RISES := 5.0

## Mouths of the vents.
var vents := PackedVector3Array()
## 0 .. 1.
var pressure := 0.0

var _columns: Array[MachineColumns.Column] = []
var _roar := 1.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


## The tallest roofs and chimneys of the works, not two on the same hall.
func find(works: Vector3) -> void:
	vents.clear()
	var halls: Array[Vector4] = []
	var houses := Game.world.get_blockers(works, REACH)
	for i in range(0, houses.size(), 6):
		var low := Game.world.get_height(houses[i], houses[i + 1])
		if houses[i + 5] - low >= TALL:
			halls.append(Vector4(houses[i], houses[i + 5], houses[i + 1], houses[i + 5] - low))
	halls.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w > b.w)
	for hall in halls:
		var mouth := Vector3(hall.x, hall.y, hall.z)
		var near := false
		for other in vents:
			near = near or Vector2(other.x - mouth.x, other.z - mouth.z).length() < APART
		if not near:
			vents.append(mouth)
		if vents.size() >= VENTS:
			return


func advance(dt: float, blows: bool, columns: MachineColumns, host: Node3D, here: Vector3) -> void:
	pressure = move_toward(pressure, 1.0 if blows else 0.0, dt / RISES)
	if pressure <= 0.0 or vents.is_empty():
		return
	if _columns.is_empty():
		for vent in vents:
			_columns.append(columns.add(host, vent, MachineColumns.Kind.STEAM))
	_clock += dt
	for i in _columns.size():
		# It comes in long breaths, each valve by itself.
		_columns[i].thick = pressure * (0.72 + 0.28 * sin(_clock * 0.9 + i * 2.1))
	_roar -= dt
	if _roar <= 0.0 and blows:
		_roar = _rng.randf_range(2.2, 3.6)
		var nearest := vents[0]
		for vent in vents:
			if vent.distance_squared_to(here) < nearest.distance_squared_to(here):
				nearest = vent
		if nearest.distance_to(here) < HEARD:
			Sfx.play_3d(&"machine_vent", nearest, 9.0, 0.55)
