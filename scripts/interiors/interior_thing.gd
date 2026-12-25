class_name InteriorThing
extends Node3D
## Something in a room one can use: a switch, a lamp, a tap, a cupboard, the television, a seat.

const HAND_BELOW := 0.4
const REACH := 1.7

var house: InteriorHouse
var kind: StringName
var room := 0
var mover := -1
var is_on := false


func set_up(p_house: InteriorHouse, p_kind: StringName, at: Vector3, yaw: float, p_room: int, p_mover := -1) -> void:
	house = p_house
	kind = p_kind
	room = p_room
	mover = p_mover
	position = at + Vector3.DOWN * HAND_BELOW
	rotation.y = yaw
	add_to_group(&"interactable")


func get_reach() -> float:
	return REACH


func get_prompt() -> String:
	match kind:
		&"switch":
			return "Light off" if house.lights.is_on(room, 0) else "Light on"
		&"lamp":
			return "Lamp off" if house.lights.is_on(room, 1) else "Lamp on"
		&"fridge", &"cupboard":
			return "Close" if is_on else "Open"
		&"curtain":
			return "Open curtains" if is_on else "Draw curtains"
		&"tap", &"bath":
			return "Run the tap"
		&"toilet":
			return "Flush"
		&"tv":
			return "Television off" if is_on else "Television on"
		&"radio":
			return "Radio off" if is_on else "Radio on"
		&"telephone":
			return "Pick up the telephone"
		&"sit":
			return "Sit down"
	return ""


func interact(player: PlayerBody) -> void:
	var at := global_position + Vector3.UP * HAND_BELOW
	match kind:
		&"switch", &"lamp":
			house.lights.toggle(room, 0 if kind == &"switch" else 1)
			Sfx.play_3d(&"switch_click", at, -8.0)
		&"fridge", &"cupboard":
			is_on = not is_on
			house.move(mover, 1.5 if is_on else 0.0)
			Sfx.play_3d(&"cupboard_open" if is_on else &"cupboard_close", at, -6.0)
		&"curtain":
			is_on = not is_on
			house.draw(mover, is_on)
			Sfx.play_3d(&"curtain", at, -6.0)
		&"tap", &"bath":
			Sfx.play_3d(&"tap_water", at, -8.0)
		&"toilet":
			Sfx.play_3d(&"toilet_flush", at, -5.0)
		&"tv":
			is_on = not is_on
			house.set_screen(is_on)
			Sfx.play_3d(&"switch_click", at, -8.0)
		&"radio":
			is_on = not is_on
			Sfx.play_3d(&"radio_murmur" if is_on else &"switch_click", at, -10.0)
		&"telephone":
			Events.caption.emit("No dialling tone. Only a crackle on the line.", 3.0)
		&"sit":
			Sfx.play_3d(&"sofa_sit", at, -8.0)
			var seat := house.seat_at(self)
			player.sit_down(seat)
			_look_ahead(player, seat.global_basis.get_euler().y)


## Who sits down turns round and looks into the room.
func _look_ahead(player: PlayerBody, yaw: float) -> void:
	var view := player.view
	var from := view.yaw
	var way := wrapf(yaw - from, -PI, PI)
	var pitch := view.pitch
	var turn := func(t: float) -> void:
		if player.seat:
			view.yaw = from + way * t
			view.pitch = lerpf(pitch, -0.06, t)
	create_tween().set_trans(Tween.TRANS_SINE).tween_method(turn, 0.0, 1.0, 0.8)
