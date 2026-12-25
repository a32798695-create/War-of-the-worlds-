extends MachineCase
## What the four signals of the horn do to those who hear them.


## Counts who has been told to leave and who has been frightened.
class Ears:
	extends MachineCase.Crowd

	var warned := 0
	var frights := 0

	func rally(_position: Vector3, _radius: float) -> int:
		warned += 7
		return 7

	func raise_alarm(_position: Vector3, _radius: float, _level: float) -> void:
		frights += 1


var machine: Harrow
var horn: MachineHorn
var ears: Ears


func _take() -> void:
	ears = Ears.new()
	add_child(ears)
	Game.population = ears
	machine = director.spawn_machine(Vector3.ZERO) as Harrow
	machine.thinking = false
	machine.driver = MachineDriver.new(machine)
	horn = MachineHorn.new(machine)


func _play(seconds: float) -> void:
	for k in int(seconds * 60.0):
		horn.advance(STEP)


func test_a_call_is_answered_one_after_the_other() -> void:
	_take()
	var others := [director.spawn_machine(Vector3(300.0, 0.0, 100.0)), director.spawn_machine(Vector3(-350.0, 0.0, -300.0))]
	var heard: Array[Node3D] = []
	var note := func(who: Node3D, _at: Vector3) -> void: heard.append(who)
	Events.machine_horn.connect(note)
	horn.choose(&"call")
	check(horn.sound(), "it sounds")
	check_eq(heard, [machine] as Array[Node3D], "the player's machine first")
	_play(7.0)
	check(heard.size() == 2 and heard[1] == others[0], "then the nearest of the others")
	_play(8.0)
	check(heard.size() == 3 and heard[2] == others[1], "then the next")
	Events.machine_horn.disconnect(note)


func test_gathering_brings_them() -> void:
	_take()
	director.get_nav().finish_build()
	var other := director.spawn_machine(Vector3(420.0, 0.0, 60.0)) as Harrow
	horn.choose(&"gather")
	horn.sound()
	var from := other.global_position.distance_to(machine.global_position)
	simulate(other, 25.0)
	check(other.global_position.distance_to(machine.global_position) < from - 60.0, "from %.0f m to %.0f m" % [from, other.global_position.distance_to(machine.global_position)])


func test_a_warning_sends_people_away_without_fright() -> void:
	_take()
	horn.choose(&"warning")
	horn.sound()
	check_eq(ears.warned, 7, "they have been told to leave")
	check_eq(horn.warned, 7, "and are counted")
	check_eq(ears.frights, 0, "nobody is frightened by it")


func test_the_long_note_frightens_and_shakes() -> void:
	_take()
	var shakes := {"n": 0}
	var note := func(_at: Vector3, _strength: float, _radius: float, _duration: float) -> void: shakes.n += 1
	Events.camera_shake.connect(note)
	horn.choose(&"long")
	horn.sound()
	_play(5.0)
	check_eq(ears.frights, 1, "people take fright")
	check(shakes.n >= 6, "the ground trembles as long as it lasts")
	Events.camera_shake.disconnect(note)


func test_every_signal_rests_by_itself() -> void:
	_take()
	horn.choose(&"call")
	horn.sound()
	check(not horn.sound(), "not twice at once")
	horn.choose_next()
	check_eq(horn.get_signal().id, &"gather", "the next signal")
	check(not horn.is_ready(), "one breath at a time")
	_play(5.0)
	check(horn.is_ready(), "another signal is ready as soon as the horn is free")
	horn.choose(&"call")
	check(not horn.is_ready() and horn.get_share() > 0.3 and horn.get_share() < 0.6, "the same one has to rest: %.2f" % horn.get_share())
	_play(7.0)
	check(horn.is_ready(), "and is ready again")
