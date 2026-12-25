class_name ViewPoint
extends RefCounted
## Puts the player where he has a free view of the event or of the nearest machine. For pictures
## and measurements.


## Stop or go on drawing. Without the render loop alone the engine still draws whole pictures as
## long as it has memory to give back, and that is nearly always.
static func draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	(Engine.get_main_loop() as SceneTree).root.disable_3d = not on


## The renderer gives memory back only while it draws: one empty picture for games that are not drawn.
static func draw_empty() -> void:
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false


## The renderer builds some tables during its very first 3D frame and runs waiting commands in the
## middle of it. The game's menu draws that frame long before the valley exists; so does this. With
## glow, like every picture of the game: one single frame without it, and the engine builds each
## material's program a second time for a way of drawing that is never used.
static func first_frame(owner: Node) -> void:
	var camera := Camera3D.new()
	camera.environment = Environment.new()
	camera.environment.glow_enabled = true
	owner.add_child(camera)
	camera.make_current()
	await RenderingServer.frame_post_draw
	camera.queue_free()
	await owner.get_tree().process_frame


## Let the game run on without drawing it, with an empty picture once a second.
static func play(seconds: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var clock := 0.0
	var drawn := 0.0
	draw(false)
	while clock < seconds:
		await tree.physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		if clock - drawn >= 1.0:
			drawn = clock
			await draw_empty()


static func subject(what := "event") -> Vector3:
	if what == "machine" and not Game.machines.get_machines().is_empty():
		return Game.machines.get_machines()[0].global_position
	return Emergence.primary.position() if Emergence.primary else Vector3.ZERO


## Open, dry ground this far away, best on a road, from where the subject can be seen from foot to head.
static func stand(far: float, what := "event", aim := 14.0) -> void:
	var goal := subject(what)
	var best := goal + Vector3(far, 0.0, 0.0)
	var best_score := -INF
	for ring: float in [1.0, 0.88, 1.12, 0.76, 1.24]:
		for k in 40:
			var p := goal + Vector3(cos(TAU * k / 40.0), 0.0, sin(TAU * k / 40.0)) * far * ring
			p.y = Game.world.get_height(p.x, p.z)
			if Game.world.get_water_depth(p.x, p.z) > 0.05 or Game.world.is_sheltered(p):
				continue
			var score := -absf(ring - 1.0) * 6.0
			for up: float in [3.0, 12.0, 28.0]:
				if Game.world.has_line_of_sight(p + Vector3.UP * 1.7, Vector3(goal.x, Game.world.get_height(goal.x, goal.z) + up, goal.z)):
					score += 5.0
			if Game.world.get_surface(p.x, p.z) == WorldProvider.Surface.ASPHALT:
				score += 2.0
			if score > best_score:
				best_score = score
				best = p
	put(best + Vector3.UP * 0.1)
	face(what, aim)


## Puts the player somewhere. Only a person can be put; a machine has to walk.
static func put(at: Vector3, yaw := 0.0) -> void:
	var person := Game.player as PlayerBody
	if person:
		person.place(at, yaw)
	else:
		push_error("A machine cannot be put somewhere: it stands where it stands")


static func face(what := "event", aim := 14.0) -> void:
	var view := Game.view
	var goal := subject(what)
	var away := Vector3(goal.x, Game.world.get_height(goal.x, goal.z) + aim, goal.z) - view.global_position
	view.yaw = atan2(-away.x, -away.z)
	view.pitch = asin(clampf(away.normalized().y, -1.0, 1.0))


## How lively it is here: people out of doors within `reach`, and how many of them can be seen from the camera.
static func company(camera: Camera3D, reach := 120.0) -> String:
	var crowd: CrowdState = Game.population.get("crowd")
	if crowd == null or camera == null:
		return "nobody"
	var out := 0
	var seen := 0
	var space := camera.get_world_3d().direct_space_state
	for i in crowd.people_in(camera.global_position, reach):
		if crowd.mode[i] <= CrowdState.Mode.INSIDE:
			continue
		out += 1
		var head := crowd.where(i) + Vector3.UP * 1.5
		if camera.is_position_in_frustum(head) and space.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, head, 1)).is_empty():
			seen += 1
	return "%d people out within %d m, %d in sight" % [out, reach, seen]
