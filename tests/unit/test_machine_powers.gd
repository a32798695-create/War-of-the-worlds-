extends MachineCase
## Stomp, long strides and scan, and that nobody gets under a foot.


## Remembers whom the machine sends out of its way.
class Street:
	extends MachineCase.Crowd

	var told := 0
	var out := 0
	var frights := 0

	func make_way(_from: Vector3, _to: Vector3, _width: float, _seconds: float) -> int:
		told += 1
		return 1

	func step_out(_at: Vector3, _yaw: float, _fright := 0.0) -> bool:
		out += 1
		return true

	func raise_alarm(_at: Vector3, _radius: float, _level: float) -> void:
		frights += 1


var machine: Harrow
var driver: MachineDriver
var powers: MachinePowers
var care: MachineCare
var street: Street


func _take() -> void:
	street = Street.new()
	add_child(street)
	Game.population = street
	machine = director.spawn_machine(Vector3.ZERO) as Harrow
	machine.thinking = false
	driver = MachineDriver.new(machine)
	machine.driver = driver
	var waves: Array[MachineWave] = []
	for k in 2:
		var wave := MachineWave.new()
		wave.material_override = ShaderMaterial.new()
		add_child(wave)
		waves.append(wave)
	powers = MachinePowers.new(machine, driver, waves[0], waves[1])
	care = MachineCare.new(machine)


func _step(dt: float) -> void:
	powers.advance(dt)
	care.advance(dt)


func test_a_stomp_shakes_the_ground_once() -> void:
	_take()
	var shocks := [0]
	var count := func(_at: Vector3, _radius: float, strength: float) -> void: shocks[0] += int(strength >= 1.0)
	Events.ground_impact.connect(count)
	check(powers.start_stomp(Vector3(0, 0, -30)), "it can stamp")
	check(not powers.start_stomp(Vector3.INF), "not twice at once")
	var highest := [0.0]
	simulate(machine, 6.0, func(dt: float) -> void:
		_step(dt)
		for step in machine.walk.steps:
			highest[0] = maxf(highest[0], step.foot.origin.y))
	Events.ground_impact.disconnect(count)
	check(highest[0] > 15.0, "the foot goes up %.0f m" % highest[0])
	check(shocks[0] >= 1, "and comes down with all its weight")
	check(street.frights >= 1, "people run")
	check(not powers.is_stomping() and powers.stomp_wait > 0.0, "then it rests")
	check(machine.walk.is_planted(), "on three legs")
	simulate(machine, MachinePowers.STOMP_RESTS, _step)
	check(powers.start_stomp(Vector3.INF), "and can stamp again")


func test_long_strides_last_as_long_as_the_breath() -> void:
	_take()
	driver.steer(1.0, 0.0)
	simulate(machine, 6.0, _step)
	var usual := driver.get_speed()
	check(powers.toggle_strides(), "it begins to stride")
	simulate(machine, 9.0, _step)
	check(driver.get_speed() > usual + 1.5 or driver.way.stopped_by != MachineWay.Stop.NONE, "faster: %.1f instead of %.1f m/s" % [driver.get_speed(), usual])
	simulate(machine, 5.0, _step)
	check(not powers.striding, "until the breath is gone")
	check(not powers.toggle_strides(), "it has to get it back first")
	simulate(machine, MachinePowers.BREATH_BACK, _step)
	check_near(powers.breath, 1.0, 0.01, "which takes a while")


func test_strides_carry_it_on_without_the_stick() -> void:
	_take()
	driver.steer(0.0, 0.0)
	check(powers.toggle_strides(), "from standing")
	for k in 7:
		driver.steer(0.0, 0.0)
		simulate(machine, 1.0, _step)
	check(powers.striding and driver.get_speed() > 5.0, "it strides on by itself, %.1f m/s" % driver.get_speed())
	driver.steer(-1.0, 0.0)
	simulate(machine, 0.1, _step)
	check(not powers.striding, "until the stick is pulled back")
	driver.steer(0.0, 0.0)
	driver.armed = true
	check(not powers.toggle_strides(), "and not at all with the ray out")


func test_a_scan_counts_what_is_there() -> void:
	_take()
	var other := director.spawn_machine(Vector3(120, 0, 0))
	var found := [-1, 0.0]
	var note := func(_m: Node3D, _at: Vector3, radius: float, many: int) -> void:
		found[0] = many
		found[1] = radius
	Events.machine_scanned.connect(note)
	check(powers.start_scan(), "it can listen")
	check(not powers.start_scan(), "not twice at once")
	for i in 150:
		powers.advance(STEP)
	Events.machine_scanned.disconnect(note)
	check_eq(found[0], powers.count_around(machine.global_position, MachinePowers.SCAN_REACH), "it finds what is there")
	check(found[0] >= 1 and other != null, "at least the other machine")
	check_near(found[1], MachinePowers.SCAN_REACH, 0.1, "as far as the light has run")
	check(powers.is_scan_known(), "for a while it is known")
	powers.advance(MachinePowers.SCAN_LASTS)
	check(not powers.is_scan_known(), "and then forgotten")


func test_people_are_told_before_a_foot_comes_down() -> void:
	_take()
	driver.steer(1.0, 0.0)
	var late := [0]
	machine.walk.foot_landed.connect(func(_leg: int, _strength: float) -> void: late[0] += int(street.told == 0))
	simulate(machine, 10.0, _step)
	check(street.told > 5, "whoever stands there is told")
	check_eq(late[0], 0, "before the first foot lands")


func test_powers_come_back_as_tired_as_they_were() -> void:
	_take()
	powers.start_scan()
	powers.breath = 0.35
	var kept := powers.save_state()
	powers.breath = 1.0
	powers.scan_wait = 0.0
	powers.load_state(kept)
	check_near(powers.breath, 0.35, 0.001, "breath")
	check(powers.scan_wait > 10.0, "and rest")
	for entry in powers.get_entries():
		for key: String in ["id", "action", "title", "ready", "active", "share"]:
			check(entry.has(key), "%s tells its %s" % [entry.id, key])
