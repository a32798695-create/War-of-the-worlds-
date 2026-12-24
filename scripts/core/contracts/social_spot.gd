class_name SocialSpot
extends RefCounted
## Somewhere people naturally spend time: a bench, a shop front, a green.

## &"bench", &"shopfront", &"plaza", &"doorway", &"bus_stop", &"yard",
## &"work", &"field", &"church"; &"viewpoint" and &"counter": side by side, all
## with the yaw of the spot; &"stall": who sells there; &"table": the bench of a
## picnic table, which one reaches from behind.
var kind: StringName = &"plaza"
var position: Vector3 = Vector3.ZERO
var yaw: float = 0.0
## How many people can use it at once.
var capacity: int = 3


static func make(p_kind: StringName, p_position: Vector3, p_yaw := 0.0, p_capacity := 3) -> SocialSpot:
	var s := SocialSpot.new()
	s.kind = p_kind
	s.position = p_position
	s.yaw = p_yaw
	s.capacity = p_capacity
	return s
