class_name UiTouchDrive
extends UiTouchHand
## The thumbs of a driver: steering on one side, pedals on the other.


func choose() -> void:
	var shows := Game.vehicles.get_dashboard()
	pad.get_button(&"headlights").lit = shows.get("lights", false)
	pad.get_button(&"handbrake").lit = shows.get("handbrake", false)
	pad.get_button(&"reverse").lit = int(shows.get("gear", 0)) < 0
	pad.can_pinch = Game.view.get_mode() == &"behind"


func steer(_delta: float) -> void:
	var turn := pad.stick.value().x
	pad.press(&"steer_left", -turn)
	pad.press(&"steer_right", turn)
