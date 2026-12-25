extends "res://tests/harness/shot.gd"
## Pictures of the machine that are staged: shot.gd with a few helpers, to be called
## in the "run" of a shot. Started by pose_shot.sh.
##
## The first shot at a new place should be a dummy: the game runs on while the valley
## around it loads. Spawn a machine in one shot and command it in the next.


func machine(i: int) -> Harrow:
	return Game.machines.get_machines()[i]


func spawn(x: float, z: float, yaw: float) -> void:
	Game.machines.spawn_machine(_on_ground(x, z), yaw)


## Bring on the first event of the valley, up to a phase and a share of it.
func storm(progress: float, phase := EmergenceEvent.Phase.EMERGENCE) -> void:
	if Emergence.primary == null:
		Emergence.begin_primary(Game.world.get_sites(&"emergence")[0])
	Emergence.primary.skip_to(phase, progress)


func walk(i: int, x: float, z: float, yaw: float, pace: float) -> void:
	stand(i, x, z, yaw)
	machine(i).walk.desired = Vector2(sin(yaw), cos(yaw)) * pace


func stand(i: int, x: float, z: float, yaw: float) -> void:
	var m := machine(i)
	m.thinking = false
	m.start_at(Vector3(x, 0.0, z), yaw)
	m.walk.desired = Vector2.ZERO


## Fire at a point so many metres over the ground: 3.4 s to gather, 5.5 s of light.
func ray(i: int, x: float, up: float, z: float) -> void:
	var weapon := machine(i).brain.weapon
	weapon.phase = HarrowWeapon.Phase.READY
	weapon.time = 0.0
	weapon.charge(_on_ground(x, z) + Vector3.UP * up)


## Put people of the valley down around a point, and frighten them.
func people(x: float, z: float, count: int, spread: float, fright := 1.0) -> void:
	var crowd: Variant = Game.population.crowd
	var put := 0
	for i: int in crowd.count:
		if put >= count:
			break
		if crowd.mode[i] == CrowdState.Mode.GONE or crowd.mode[i] == CrowdState.Mode.LEAVE:
			continue
		var a := put * 2.399
		var r := spread * sqrt((put + 0.5) / count)
		crowd.put_down(i, _on_ground(x + cos(a) * r, z + sin(a) * r), a)
		put += 1
	if fright > 0.0:
		crowd.alarm(_on_ground(x, z), spread + 20.0, fright)


## The emblem: the machine turned to a viewer at (x, z), two legs like a gate, the
## third behind it, the ray gathered under the bell and a lamp to either side of them.
func portrait(i: int, x: float, z: float, hour: float) -> void:
	Game.weather.set_time_of_day(hour)
	var m := machine(i)
	var middle := m.walk.body
	var way := Vector2(x, z) - middle
	stand(i, middle.x, middle.y, atan2(way.x, way.y))
	m.walk.face_yaw = atan2(-way.x, -way.y)
	m.walk.face_goal = m.walk.face_yaw
	way = way.normalized()
	for k in 2:
		var at := middle + way * 44.0 + Vector2(-way.y, way.x) * (17.0 if k == 0 else -17.0)
		m.lamps.targets[k] = _on_ground(at.x, at.y)
	ray(i, x, 8.0, z)


func _on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, Game.world.get_height(x, z), z)
