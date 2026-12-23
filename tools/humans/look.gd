extends "res://tests/harness/shot.gd"
## Pictures of people: finds a group, a walker or a line-up by itself and puts the camera there. Start it with
## tools/humans/look.sh. Further shot keys:
##   play     seconds the whole game runs before anybody is looked for
##   live     seconds only the crowd lives on, much quicker
##   find     "chat", "walk", "stand", "sit", "work", "flee", "busy" or "lineup"
##   away     metres between camera and people, up: camera height, side: extra turn of the camera in degrees
##   people   numbers of the outfits and heads for "lineup": [[outfit, head], ...] (default: one of each)

const MODES := {"chat": CrowdState.Mode.CHAT, "walk": CrowdState.Mode.WALK, "stand": CrowdState.Mode.STAND, "sit": CrowdState.Mode.SIT,
	"work": CrowdState.Mode.WORK, "flee": CrowdState.Mode.FLEE, "leave": CrowdState.Mode.LEAVE, "watch": CrowdState.Mode.WATCH}


func _run() -> void:
	Game.on_test_ground = _options.has("stage")
	await super()


func _take(shot: Dictionary) -> void:
	var people := Game.population as CrowdPopulation
	await ViewPoint.play(float(shot.get("play", 0.0)))
	for step in int(float(shot.get("live", 0.0)) * 30.0):
		people._process(1.0 / 30.0)
	if shot.get("find", "") == "lineup":
		_line_up(people, shot)
	elif shot.has("find"):
		_find(people, shot)
	await super(shot)


func _find(people: CrowdPopulation, shot: Dictionary) -> void:
	var crowd := people.crowd
	var kind: String = shot["find"]
	var best := -1
	var most := -1.0
	for i in crowd.count:
		if crowd.home[i] != int(shot.get("place", 0)) or crowd.mode[i] <= CrowdState.Mode.INSIDE:
			continue
		if kind != "busy" and crowd.mode[i] != MODES[kind]:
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
			score += 1.5 * Vector3(sin(angle), 0.0, cos(angle)).dot(-Basis(Vector3.UP, crowd.yaw_of(best)).z)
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
	for n in wanted.size():
		var i := n * 3
		@warning_ignore("integer_division")
		var row := n / columns
		var at := center + Vector3((n % columns - (columns - 1) * 0.5) * gap, 0.0, -row * gap * 1.6)
		at.y = Game.world.get_floor_height(at.x, at.z)
		# Someone who is on show already must change clothes there too.
		people.avatars.drop(i)
		people.looks.dress(cast, i, int(wanted[n][0]), int(wanted[n][1]), people.crowd.rng)
		people.crowd.place(i, at, PI + deg_to_rad(float(shot.get("turn", 0.0))))
		var clip := cast.clip(StringName(shot.get("clip", "idle")))
		people.crowd.play(i, clip, float(shot.get("rate", 1.0)) / people.crowd.clip_seconds[clip])
		people.crowd.mode[i] = CrowdState.Mode.STAND
		people.crowd.wake_in(i, 50.0)
	people.looks.commit()
	var away := float(shot.get("away", 4.0))
	shot["cam"] = [center.x, center.y + float(shot.get("up", 1.5)), center.z + away]
	shot["look"] = [center.x, center.y + float(shot.get("up", 1.5)) - float(shot.get("down", 0.55)), center.z]
	shot["ground"] = true
