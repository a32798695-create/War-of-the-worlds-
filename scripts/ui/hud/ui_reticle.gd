class_name UiReticle
extends Control
## Where the ray of the machine will go. Three arcs, one for each leg: apart while the weapon rests,
## closing while it gathers light, wide open while it cools. They turn pale over ground that is out
## of reach, and a small cross shows what stands in the way.

const REST := 74.0
const CLOSED := 34.0
const SPREAD := 96.0
## Share of a third of the circle that each arc covers.
const COVERS := 0.62

var player: MachinePlayer
var shown := 1.0

var _radius := REST
var _reach := 0.0
var _turn := 0.0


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


func _draw() -> void:
	if player == null:
		return
	var middle := size * 0.5
	var state := player.get_weapon_state()
	var hot := state == MachinePlayer.Weapon.CHARGING or state == MachinePlayer.Weapon.FIRING
	var tint := UiStyle.color(&"cold") if hot else UiStyle.color(&"paper")
	var strength := lerpf(0.34, 0.95, _reach)
	var half := TAU / 3.0 * COVERS * 0.5
	for i in 3:
		var from := -PI * 0.5 + _turn + i * TAU / 3.0
		draw_arc(middle, _radius, from - half, from + half, 24, UiStyle.color(&"ink", 0.42 * strength), 9.0, true)
		draw_arc(middle, _radius, from - half, from + half, 24, Color(tint, strength), 4.4 if not hot else 6.0, true)
	draw_circle(middle, 6.0, UiStyle.color(&"ink", 0.4 * strength), true, -1.0, true)
	draw_circle(middle, 3.6, Color(tint, strength), true, -1.0, true)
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
	for side: float in [-1.0, 1.0]:
		draw_line(at + Vector2(-9, -9 * side), at + Vector2(9, 9 * side), UiStyle.color(&"ink", 0.5), 8.0, true)
		draw_line(at + Vector2(-9, -9 * side), at + Vector2(9, 9 * side), UiStyle.color(&"alert"), 4.0, true)
