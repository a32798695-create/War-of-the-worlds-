extends MachineCase
## Whoever films the machine: where the camera stands, and what is in the picture.

const HERE := Vector3(0.0, 0.0, 0.0)
const TALL := 52.0


func _camera(kinds: Array[StringName]) -> MachineCinema:
	var cinema := MachineCinema.new()
	cinema._rng.seed = 11
	cinema.ground = Vector3(HERE.x, stage.get_height(HERE.x, HERE.z), HERE.z)
	cinema.crown = cinema.ground + Vector3.UP * TALL
	cinema.kinds = kinds
	return cinema


## People, and the machine, in a picture 1 high and 2.2 wide.
func _in_picture(cinema: MachineCinema, at: Vector3) -> bool:
	var seen := cinema.gaze.inverse() * (at - cinema.at)
	var half := tan(deg_to_rad(cinema.fov * 0.5))
	return seen.z < 0.0 and absf(seen.y / seen.z) < half and absf(seen.x / seen.z) < half * 2.2


func test_a_march_opens_before_those_who_run() -> void:
	var group := Vector3(95.0, 0.0, -60.0)
	crowd.gather(group, 40, 7.0)
	var before := 0
	for k in 10:
		var cinema := _camera(MachineCinema.FIRST)
		cinema._rng.seed = 100 + k
		cinema.advance(STEP)
		check(cinema.kind in MachineCinema.FIRST, "on the ground: %s" % cinema.kind)
		check(_in_picture(cinema, cinema.ground.lerp(cinema.crown, 0.5)), "with the machine in the picture")
		if cinema.kind != MachineCinema.CROWD:
			continue
		before += 1
		check(cinema.at.distance_to(cinema.ground) > group.length(), "farther out than those who run")
		var seen := 0
		for p in crowd.people:
			seen += 1 if _in_picture(cinema, p + Vector3.UP) else 0
		check(seen >= 5, "%d people come towards it" % seen)
	check(before >= 6, "%d of 10 marches begin among people" % before)


func test_without_people_the_camera_finds_another_place() -> void:
	var cinema := _camera(MachineCinema.FIRST)
	cinema.advance(STEP)
	check(cinema.kind != MachineCinema.CROWD and cinema.kind != &"", "it stands somewhere else: %s" % cinema.kind)
	check(_in_picture(cinema, cinema.crown.lerp(cinema.ground, 0.4)), "and sees the machine")


func test_a_walk_is_seen_from_many_sides() -> void:
	crowd.gather(Vector3(0.0, 0.0, 110.0), 40, 9.0)
	var cinema := _camera(MachineCinema.KINDS)
	cinema.velocity = Vector3(0.0, 0.0, 9.0)
	var kinds: Dictionary[StringName, int] = {}
	var lost := 0
	var looks := 0
	for k in int(80.0 / STEP):
		cinema.ground += cinema.velocity * STEP * 0.2
		cinema.crown = cinema.ground + Vector3.UP * TALL
		cinema.feet = [cinema.ground + Vector3(16, 0, 0), cinema.ground + Vector3(-9, 0, 14), cinema.ground + Vector3(-9, 0, -14)]
		var was := cinema.cuts
		cinema.advance(STEP)
		if cinema.cuts != was:
			kinds[cinema.kind] = kinds.get(cinema.kind, 0) + 1
		looks += 1
		lost += 0 if _in_picture(cinema, cinema.ground.lerp(cinema.crown, 0.5)) else 1
	check(kinds.size() >= 4, "%d cuts in 80 s: %s" % [cinema.cuts, kinds])
	check(cinema.cuts <= 24, "and none in a hurry")
	check(lost < looks * 0.03, "the machine is out of the picture %.1f %% of the time" % (100.0 * lost / looks))


func test_the_end_has_everybody_in_the_picture() -> void:
	var seen := 0
	for k in 8:
		var cinema := _camera(MachineCinema.LAST)
		cinema._rng.seed = 40 + k
		for angle: float in [0.4, 2.3, 4.4]:
			cinema.others.append(cinema.ground + Vector3(cos(angle), 0.0, sin(angle)) * 125.0 + Vector3.UP * 31.0)
		cinema.advance(STEP)
		check(_in_picture(cinema, cinema.ground.lerp(cinema.crown, 0.5)), "the player's own machine")
		for other in cinema.others:
			seen += 1 if _in_picture(cinema, other) else 0
	check(seen >= 20, "and %d of 24 others" % seen)
