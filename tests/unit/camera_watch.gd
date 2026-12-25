class_name CameraWatch
extends RefCounted
## Looks after the camera behind the person while a test walks about: whether something stands
## between the eyes and the lens, or in the lens itself, and in which rooms the person was seen.

## What was seen through walls, the first few times.
var found := PackedStringArray()
## Room to [pictures, pictures with the person in them, metres to the camera added up].
var rooms: Dictionary[StringName, Array] = {}
## Changes between the view from behind and through the eyes.
var changes := 0

var _body: PlayerBody
var _shown := false


func _init(body: PlayerBody) -> void:
	_body = body
	_shown = body.view.shows_player()
	body.get_tree().process_frame.connect(_look)


func stop() -> void:
	_body.get_tree().process_frame.disconnect(_look)


## [pictures, share with the person in them, mean metres to the camera] of one room, or of all.
func sum(room := &"") -> Array:
	var all := [0, 0, 0.0]
	for name_: StringName in rooms:
		if room.is_empty() or room == name_:
			for i in 3:
				all[i] += rooms[name_][i]
	var pictures := maxi(all[0], 1)
	return [all[0], float(all[1]) / pictures, float(all[2]) / pictures]


func _look() -> void:
	if not is_instance_valid(_body) or not _body.is_inside_tree():
		return
	var view := _body.view
	var what := through(view)
	if not what.is_empty() and found.size() < 5:
		found.append("%s in %s" % [what, Game.interiors.get_room(_body.global_position)])
	var room := Game.interiors.get_room(_body.global_position)
	var line: Array = rooms.get_or_add(room, [0, 0, 0.0])
	line[0] += 1
	line[1] += int(view.shows_player())
	line[2] += view.camera.global_position.distance_to(view.global_position)
	if view.shows_player() != _shown:
		_shown = not _shown
		changes += 1


## What the camera would look through now, or an empty text.
static func through(view: PlayerView) -> String:
	var space := view.get_world_3d().direct_space_state
	var camera := view.camera
	var eye := view.global_position
	var lens := camera.global_position
	var skip: Array[RID] = [view.body.get_rid()]
	if eye.distance_to(lens) > 0.02:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, lens, 1, skip))
		if not hit.is_empty():
			return "something at %s between the eyes %s and the lens %s" % [hit["position"], eye, lens]
	# The corners of what the lens cuts off in front of it lie on this side of every wall.
	var glass := camera.get_viewport().get_visible_rect().size
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
		var query := PhysicsRayQueryParameters3D.create(lens, camera.project_position(corner * glass, camera.near + 0.001), 1, skip)
		query.hit_from_inside = true
		if not space.intersect_ray(query).is_empty():
			return "corner %s of the lens at %s" % [corner, lens]
	return ""
