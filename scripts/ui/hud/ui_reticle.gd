class_name UiReticle
extends Control
## Where the ray of the machine will go. Three arcs, one for each leg: apart while the weapon rests,
## closing while it gathers light, wide open while it cools. They turn pale over ground that is out
## of reach, and a small cross shows what stands in the way.

## How far the arcs are from the middle.
const REST := 74.0
const CLOSED := 34.0
const SPREAD := 96.0
## Each arc is this part of a circle of this size, wherever it stands.
const BEND := 62.0
const HALF := deg_to_rad(34.0)

var player: MachinePlayer
var shown := 1.0

var _radius := REST
var _reach := 0.0
var _turn := 0.0
var _legs: Array[UiInk] = []
var _whole: Array[UiInk] = []
var _cross := UiInk.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update(delta: float) -> void:
	modulate.a = move_toward(modulate.a, shown, delta * 3.0)
	visible = modulate.a > 0.0
	if not visible or player == null:
		return
	var share := player.get_weapon_share()
	var goal := REST
	match player.get_weapon_state():
		MachinePlayer.Weapon.CHARGING:
			goal = lerpf(REST, CLOSED, share)
			_turn += delta * (0.6 + 3.4 * share)
		MachinePlayer.Weapon.FIRING:
			goal = CLOSED
			_turn += delta * 4.0
		MachinePlayer.Weapon.CLOSING, MachinePlayer.Weapon.COOLING:
			goal = lerpf(SPREAD, REST, share)
	_radius = lerpf(_radius, goal, 1.0 - exp(-delta * 14.0))
	_reach = lerpf(_reach, 1.0 if player.is_aim_in_reach() else 0.0, 1.0 - exp(-delta * 10.0))
	queue_redraw()


## The arcs and the dot in the middle, all in one: while the weapon rests, and while it works.
func _prepare() -> void:
	for hot: bool in [false, true]:
		var tint := UiStyle.color(&"cold") if hot else UiStyle.color(&"paper")
		var leg := UiInk.new()
		leg.arc(BEND, -PI * 0.5 - HALF, -PI * 0.5 + HALF, 9.0, UiStyle.color(&"ink", 0.42))
		leg.arc(BEND, -PI * 0.5 - HALF, -PI * 0.5 + HALF, 6.0 if hot else 4.4, tint)
		var whole := UiInk.new()
		for i in 3:
			whole.add(leg)
		_legs.append(leg)
		_whole.append(whole.dot(Vector2.ZERO, 6.0, UiStyle.color(&"ink", 0.4)).dot(Vector2.ZERO, 3.6, tint))
	for shade: bool in [true, false]:
		for side: float in [-1.0, 1.0]:
			_cross.stroke([Vector2(-9, -9 * side), Vector2(9, 9 * side)], 8.0 if shade else 4.0, UiStyle.color(&"ink", 0.5) if shade else UiStyle.color(&"alert"))


func _draw() -> void:
	if player == null:
		return
	if _whole.is_empty():
		_prepare()
	var middle := size * 0.5
	var state := player.get_weapon_state()
	var hot := int(state == MachinePlayer.Weapon.CHARGING or state == MachinePlayer.Weapon.FIRING)
	self_modulate.a = lerpf(0.34, 0.95, _reach)
	var leg := _legs[hot].points
	var points := PackedVector2Array()
	for i in 3:
		var angle := _turn + i * TAU / 3.0
		points.append_array(Transform2D(angle, Vector2.from_angle(angle - PI * 0.5) * (_radius - BEND)) * leg)
	points.append_array(_whole[hot].points.slice(points.size()))
	_whole[hot].draw(self, Transform2D(0.0, middle), points)
	if state == MachinePlayer.Weapon.COOLING:
		var share := player.get_weapon_share()
		draw_arc(middle, _radius + 15.0, -PI * 0.5, -PI * 0.5 + TAU * share, 48, UiStyle.color(&"accent", 0.8), 4.0, true)
	_draw_hindrance(middle)


## The place the light really reaches, when that is not where the player looks.
func _draw_hindrance(middle: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	var aim := player.get_aim()
	if camera == null or not aim.is_finite() or camera.is_position_behind(aim):
		return
	var at := camera.unproject_position(aim)
	# The picture may be larger than the glass is counted here.
	at *= size / Vector2(get_viewport().get_visible_rect().size)
	if at.distance_to(middle) < 26.0:
		return
	_cross.draw(self, Transform2D(0.0, at))
