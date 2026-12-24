extends "res://tests/harness/shot.gd"
## Pictures of people: finds a group, a walker or a line-up by itself and puts the camera there. Start it with
## tools/humans/look.sh. Further shot keys:
##   play     seconds the whole game runs before anybody is looked for
##   live     seconds only the crowd lives on, much quicker
##   find     "chat", "walk", "stand", "sit", "work", "flee", "leave", "watch", "up" (looks up or points), "help"
##            (makes one of those who run trip next to a helpful one), "busy" or "lineup"
##   away     metres between camera and people, up: camera height, side: extra turn of the camera in degrees
##   phase    of the first event to jump to before that, see EmergenceEvent.Phase
##   past     true: a walker from the side, not from the front
##   levels   the same moment with several levels of detail: ["fine", "plain", "near", "middle", "far"]
##   share    true: also print what the people add to the picture, shadows included
##   way      degrees by which a "lineup" and its camera are turned round the place: 180 looks south, into the sun
##   people   numbers of the outfits and heads for "lineup": [[outfit, head], ...] (default: one of each)

const MODES := {"chat": CrowdState.Mode.CHAT, "walk": CrowdState.Mode.WALK, "stand": CrowdState.Mode.STAND, "sit": CrowdState.Mode.SIT,
	"work": CrowdState.Mode.WORK, "flee": CrowdState.Mode.FLEE, "leave": CrowdState.Mode.LEAVE, "watch": CrowdState.Mode.WATCH}


func _run() -> void:
	Game.on_test_ground = _options.has("stage")
	await super()


func _take(shot: Dictionary) -> void:
	var people := Game.population as CrowdPopulation
	if shot.has("phase"):
		Emergence.primary.skip_to(int(shot["phase"]))
	await ViewPoint.play(float(shot.get("play", 0.0)))
	for step in int(float(shot.get("live", 0.0)) * 30.0):
		people._process(1.0 / 30.0)
	if shot.get("find", "") == "lineup":
		_line_up(people, shot)
	elif shot.has("find"):
		_find(people, shot)
		await _wait_for_ground(people, shot)
	if shot.has("levels"):
		await _compare(people, shot)
	else:
		await super(shot)
	if shot.get("share", false):
		await _count_share(people)


## People stand still until the ground there is loaded, or a walker would be gone before the picture.
func _wait_for_ground(people: CrowdPopulation, shot: Dictionary) -> void:
	_camera.global_position = _vector(shot["cam"])
	_camera.make_current()
	Game.world.set_focus(_camera)
	people.set_process(false)
	var guard := Time.get_ticks_msec() + 45000
	while not Game.world.is_ready_at(_camera.global_position) and Time.get_ticks_msec() < guard:
		await get_tree().process_frame
	people.set_process(true)


## Draws and triangles with and without the people.
func _count_share(people: CrowdPopulation) -> void:
	people.set_process(false)
	ViewPoint.draw(true)
	# The world goes on changing its levels of detail for a moment.
	var with_all := await _count()
	for n in 12:
		var before := with_all
		with_all = await _count()
		if with_all == before:
			break
	people.visible = false
	var without := await _count()
	people.visible = true
	ViewPoint.draw(false)
	people.set_process(true)
	print("look: people add %d draws, %.1f k triangles (whole picture %d draws, %.0f k)" % [with_all.x - without.x, (with_all.y - without.y) / 1000.0,
		with_all.x, with_all.y / 1000.0])


func _count() -> Vector2i:
	for n in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


## One moment drawn with one level of detail after the other: what somebody sees when it changes.
func _compare(people: CrowdPopulation, shot: Dictionary) -> void:
	var tuning := people.tuning
	var avatars := people.avatars
	var near := tuning.near_until
	var middle := tuning.middle_until
	var fine := avatars._fine
	var pool := avatars.pool
	var title: String = shot["name"]
	people.set_process(false)
	for level: String in shot["levels"]:
		avatars._fine = 99 if level == "fine" else 0
		if level != "fine" and level != "plain":
			avatars.choose(PackedInt64Array(), 0.0)
			avatars.pool = []
		tuning.near_until = 0.0 if level == "middle" or level == "far" else 1000.0
		tuning.middle_until = 0.0 if level == "far" else 1000.0
		_camera.global_position = _vector(shot["cam"])
		_camera.look_at(_vector(shot["look"]))
		people.drawing._sort(_camera)
		avatars.update(0.0, _camera.global_position)
		shot["name"] = "%s_%s" % [title, level]
		await super._take(shot)
	avatars.pool = pool
	avatars._fine = fine
	tuning.near_until = near
	tuning.middle_until = middle
	people.set_process(true)


## Two who run side by side, and one of them falls: the moment they are pulled up.
func _let_trip(people: CrowdPopulation) -> void:
	var crowd := people.crowd
	for i in crowd.count:
		if crowd.mode[i] != CrowdState.Mode.FLEE or crowd.home[i] != 0:
			continue
		for other in crowd.people_in(crowd.where(i), 9.0):
			if other != i and crowd.mode[other] == CrowdState.Mode.FLEE and CrowdFear.is_free(crowd.where(i).lerp(crowd.where(other), 0.5)):
				crowd.temper[other] = CrowdFear.Temper.HELPER
				crowd._trip(i, crowd.where(i))
				for step in 150:
					people._process(1.0 / 30.0)
					if crowd.clip_of(other) == crowd.clip_help and crowd.phase_of(other) > 0.25:
						print("look: %d helps %d up" % [other, i])
						return


## Two people come to the first bench of a place and sit down.
func _let_sit(people: CrowdPopulation, place: int) -> void:
	var crowd := people.crowd
	var here := crowd.places[place]
	if here.benches.is_empty():
		return
	var bench := here.spots[here.benches[0]]
	var number := 0
	for i in crowd.count:
		if crowd.home[i] == place and crowd.mode[i] > CrowdState.Mode.INSIDE and crowd.mode[i] != CrowdState.Mode.SIT:
			crowd.put_down(i, bench.position + Vector3(0.7 * number, 0.0, -1.6).rotated(Vector3.UP, bench.yaw), bench.yaw + PI)
			crowd._find_bench(i)
			number += 1
			if number == 2:
				break
	for step in 150:
		people._process(1.0 / 30.0)


func _find(people: CrowdPopulation, shot: Dictionary) -> void:
	var crowd := people.crowd
	var kind: String = shot["find"]
	if kind == "help":
		_let_trip(people)
	elif kind == "sit":
		_let_sit(people, int(shot.get("place", 0)))
	var gestures: Array[int] = []
	for clip_name: StringName in ([&"look_up", &"point", &"shield"] if kind == "up" else [&"help_up"]):
		gestures.append(people.cast.clip(clip_name))
	var best := -1
	var most := -1.0
	for i in crowd.count:
		if crowd.home[i] != int(shot.get("place", 0)) or crowd.mode[i] <= CrowdState.Mode.INSIDE:
			continue
		if kind == "up" or kind == "help":
			if not gestures.has(crowd.clip_of(i)):
				continue
		elif kind != "busy" and crowd.mode[i] != MODES[kind]:
			continue
		var near := 0.0
		for other in crowd.people_in(crowd.where(i), 7.0):
			if crowd.mode[other] > CrowdState.Mode.INSIDE:
				near += 1.0 if crowd.mode[other] == crowd.mode[i] else 0.4
		if near > most and near <= float(shot.get("most", 40)):
			most = near
			best = i
	if best < 0:
		push_error("look: nobody does %s" % kind)
		return
	var middle := Vector3.ZERO
	var number := 0
	for other in crowd.people_in(crowd.where(best), 3.0):
		if crowd.mode[other] > CrowdState.Mode.INSIDE:
			middle += crowd.where(other)
			number += 1
	middle = middle / number + Vector3(0.0, 1.25, 0.0)
	var sun := Vector3(-0.4, 0.6, 0.5)
	for light: Node in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		sun = (light as DirectionalLight3D).global_basis.z
	var away := float(shot.get("away", 4.0))
	var eye := middle
	var value := -INF
	for n in 16:
		var angle := TAU * n / 16.0 + deg_to_rad(float(shot.get("side", 0.0)))
		var at := middle + Vector3(sin(angle), 0.0, cos(angle)) * away
		at.y = Game.world.get_floor_height(at.x, at.z) + float(shot.get("up", 1.65))
		var score := Vector3(sin(angle), 0.0, cos(angle)).dot(sun) + (0.0 if CrowdFear.is_free(at) else -5.0) + (0.0 if Game.world.has_line_of_sight(at, middle) else -5.0)
		# From the front of somebody who walks.
		if kind in ["walk", "flee", "leave"]:
			var way := Basis(Vector3.UP, crowd.yaw_of(best))
			var from := Vector3(sin(angle), 0.0, cos(angle))
			score += 2.5 * absf(from.dot(way.x)) if shot.get("past", false) else 1.5 * from.dot(-way.z)
		if score > value:
			value = score
			eye = at
	shot["cam"] = [eye.x, eye.y, eye.z]
	shot["look"] = [middle.x, middle.y + float(shot.get("tilt", 0.0)), middle.z]
	shot["ground"] = false
	print("look: %s %s around %s, %d people in 7 m" % [kind, best, middle, int(most)])


## Everybody in a row on open ground, each with a different outfit and head.
func _line_up(people: CrowdPopulation, shot: Dictionary) -> void:
	var cast := people.cast
	var wanted: Array = shot.get("people", [])
	if wanted.is_empty():
		for h in cast.head_names.size():
			wanted.append([h % cast.body_names.size(), h])
	var center := _vector(shot.get("at", [0, 0, 30]))
	var columns := int(shot.get("columns", wanted.size()))
	var gap := float(shot.get("gap", 0.75))
	var way := Basis(Vector3.UP, deg_to_rad(float(shot.get("way", 0.0))))
	for n in wanted.size():
		var i := n * 3
		@warning_ignore("integer_division")
		var row := n / columns
		var at := center + way * Vector3((n % columns - (columns - 1) * 0.5) * gap, 0.0, -row * gap * 1.6)
		at.y = Game.world.get_floor_height(at.x, at.z)
		# Someone who is on show already must change clothes there too.
		people.avatars.drop(i)
		people.looks.dress(cast, i, int(wanted[n][0]), int(wanted[n][1]), people.crowd.rng)
		people.crowd.place(i, at, PI + deg_to_rad(float(shot.get("turn", 0.0)) + float(shot.get("way", 0.0))))
		var clip := cast.clip(StringName(shot.get("clip", "idle")))
		people.crowd.play(i, clip, float(shot.get("rate", 1.0)) / people.crowd.clip_seconds[clip])
		people.crowd.mode[i] = CrowdState.Mode.STAND
		people.crowd.wake_in(i, 50.0)
	people.looks.commit()
	var away := float(shot.get("away", 4.0))
	var eye := center + way * Vector3(0.0, 0.0, away)
	shot["cam"] = [eye.x, eye.y + float(shot.get("up", 1.5)), eye.z]
	shot["look"] = [center.x, center.y + float(shot.get("up", 1.5)) - float(shot.get("down", 0.55)), center.z]
	shot["ground"] = true
