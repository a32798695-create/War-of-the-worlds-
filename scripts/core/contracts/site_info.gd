class_name SiteInfo
extends RefCounted
## A named location with gameplay meaning.

## &"emergence", &"evacuation", &"landmark", &"player_start", &"supply",
## &"shelter", &"viewpoint", &"menu_view"
var kind: StringName = &"landmark"
var name: String = ""
var position: Vector3 = Vector3.ZERO
## Facing in radians around +Y (0 looks along -Z).
var yaw: float = 0.0
## Clear area around the site in metres.
var radius: float = 20.0
var data: Dictionary = {}


static func make(p_kind: StringName, p_name: String, p_position: Vector3, p_radius := 20.0, p_yaw := 0.0) -> SiteInfo:
	var s := SiteInfo.new()
	s.kind = p_kind
	s.name = p_name
	s.position = p_position
	s.radius = p_radius
	s.yaw = p_yaw
	return s
