class_name UiTouchMachine
extends UiTouchHand
## The thumbs of whoever leads a machine. The one that fires also aims: it slides off its button and
## looks around while the ray burns.

const POWERS: Array[StringName] = [&"horn", &"signal", &"lamps", &"scan", &"stomp", &"stride"]


func _init(of: UiTouch) -> void:
	super(of)
	pad.get_button(&"halt").let_go.connect(func(meant: bool) -> void:
		if meant and pad.kind == UiTouchLayouts.Kind.MACHINE:
			pad.stick.reset())


func choose() -> void:
	var player := pad.subject as MachinePlayer
	var leads := player.is_in_control()
	for id: StringName in UiTouchLayouts.PARTS[UiTouchLayouts.Kind.MACHINE]:
		pad.get_button(id).wanted = leads
	pad.can_pinch = leads
	if not leads:
		return
	for power in player.get_abilities():
		var id: StringName = power.id
		if not POWERS.has(id):
			continue
		var button := pad.get_button(id)
		var share: float = power.share
		button.ready_ = power.ready
		button.lit = power.active
		button.share = share if share < 0.995 else 0.0
	var fire := pad.get_button(&"fire")
	var state := player.get_weapon_state()
	fire.ready_ = state != MachinePlayer.Weapon.COOLING
	fire.lit = state == MachinePlayer.Weapon.FIRING
	fire.share = 0.0 if state == MachinePlayer.Weapon.READY else player.get_weapon_share()


func steer(_delta: float) -> void:
	push(pad.stick.value(), &"machine_left", &"machine_right", &"machine_forward", &"machine_back")
