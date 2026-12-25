class_name MachineCompany
extends RefCounted
## The others: machines that stand somewhere far away in the player's valley (MachineFellow).

var fellows: Array[MachineFellow] = []


## Let one stand at each of these places.
func settle(places: PackedVector2Array) -> void:
	for at in places:
		var ground := Vector3(at.x, Game.world.get_height(at.x, at.y), at.y)
		var machine := Game.machines.spawn_machine(ground, HarrowLocomotion.yaw_of(-at)) as Harrow
		if machine:
			fellows.append(MachineFellow.new(machine, fellows.size()))


## Send each of them to a place of its own.
func send(places: PackedVector2Array) -> void:
	for i in mini(fellows.size(), places.size()):
		fellows[i].go(places[i])


## All of them come to the player, each from the side on which it is.
func gather() -> void:
	var middle := Vector2(Game.player.global_position.x, Game.player.global_position.z)
	var taken: Array[float] = []
	for fellow in fellows:
		var angle := (fellow.machine.walk.body - middle).angle()
		while taken.any(func(other: float) -> bool: return absf(angle_difference(angle, other)) < 0.8):
			angle += 0.45
		taken.append(angle)
		fellow.come(angle)


func count_there() -> int:
	return fellows.filter(func(one: MachineFellow) -> bool: return one.is_there()).size()


func save_state() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for fellow in fellows:
		var state := fellow.save_state()
		state["machine"] = Game.machines.get_machines().find(fellow.machine)
		list.append(state)
	return list


## The machines stand again already, in the order they had.
func load_state(list: Array) -> void:
	fellows.clear()
	var machines := Game.machines.get_machines()
	for state: Dictionary in list:
		var index: int = state.get("machine", -1)
		if index >= 0 and index < machines.size():
			var fellow := MachineFellow.new(machines[index] as Harrow, fellows.size())
			fellow.load_state(state)
			fellows.append(fellow)
