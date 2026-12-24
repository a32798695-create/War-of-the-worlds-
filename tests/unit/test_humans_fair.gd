extends HumansCase
## The harvest fair and the market: who sells, who buys, who looks on, and how all of them get away.

const FAIR := "Harvest Fair"
const MOMENTS := 8


func _fair() -> int:
	for here in people.crowd.places:
		if here.info.name == FAIR:
			return here.info.index
	return -1


func _count(place: int) -> Dictionary:
	var crowd := people.crowd
	var out := {"all": 0, "in": 0, "sell": 0, "look": 0, "sit": 0, "chat": 0, "walk": 0, "stand": 0}
	for i in crowd.count:
		if crowd.home[i] != place or crowd.mode[i] == CrowdState.Mode.GONE:
			continue
		out.all += 1
		if crowd.mode[i] <= CrowdState.Mode.INSIDE:
			out["in"] += 1
		elif crowd.sells(i):
			out.sell += 1
		elif crowd.plan[i] == CrowdDaily.Plan.LOOK and crowd.mode[i] == CrowdState.Mode.WATCH:
			out.look += 1
		elif crowd.mode[i] == CrowdState.Mode.SIT:
			out.sit += 1
		elif crowd.mode[i] == CrowdState.Mode.CHAT:
			out.chat += 1
		elif crowd.mode[i] == CrowdState.Mode.WALK:
			out.walk += 1
		else:
			out.stand += 1
	return out


func test_a_day_at_the_fair() -> void:
	await _start(false)
	var place := _fair()
	check(place >= 0, "the fair is a place of its own")
	if place < 0:
		return
	var crowd := people.crowd
	var here := crowd.places[place]
	check(here.stalls.size() >= 12, "%d stalls" % here.stalls.size())
	check(here.sights.size() >= 20, "%d rows to stand in" % here.sights.size())
	check(here.roofed.size() > 5, "%d points under the big tent" % here.roofed.size())
	await _live(75.0)
	# People come and go: at one moment 9 look on, at another 25. What counts is how many it is over two minutes.
	var calm := {}
	for moment in MOMENTS:
		await _live(15.0)
		var now := _count(place)
		check_eq(now.sell, here.stalls.size(), "somebody at every stall")
		for what: String in now:
			calm[what] = calm.get(what, 0.0) + float(now[what]) / MOMENTS
	print("fair, afternoon: ", calm)
	check(calm.look > 15.0, "%.1f look on or buy something" % calm.look)
	check(calm.sit > 4.0, "%.1f sit" % calm.sit)
	check(calm.all - calm["in"] > 90.0, "%.1f are out and about" % (calm.all - calm["in"]))
	# Every seller behind the counter, every row without two in one place, nobody in a wall.
	var rows := {}
	var in_walls := 0
	for i in crowd.count:
		if crowd.home[i] != place or crowd.mode[i] <= CrowdState.Mode.INSIDE:
			continue
		var at := crowd.where(i)
		if crowd.sells(i):
			check(at.distance_to(here.spots[crowd.goal[i]].position) < 0.05, "a seller stands beside the stall")
		elif crowd.plan[i] == CrowdDaily.Plan.LOOK and crowd.mode[i] == CrowdState.Mode.WATCH:
			var row: Array = rows.get_or_add(crowd.goal[i], [])
			for other: Vector3 in row:
				check(crowd.target_of(i).distance_to(other) > 0.45, "two in one place of a row (%.2f m)" % crowd.target_of(i).distance_to(other))
			row.append(crowd.target_of(i))
			in_walls += 0 if CrowdFear.is_free(crowd.target_of(i)) else 1
	check(in_walls == 0, "%d stand in something solid" % in_walls)
	_check_sum("at the fair")
	# Rain: who finds no house goes into the tent.
	crowd.homewards = 2.0
	var before := crowd.homewards
	await _live(100.0)
	var dry := 0
	var tent := Vector3.INF
	for roof in Game.world.get_sites(&"shelter"):
		if roof.name == "Big Tent":
			tent = roof.position
	for i in crowd.people_in(tent, 12.0):
		if crowd.mode[i] > CrowdState.Mode.INSIDE:
			dry += 1
	print("fair, rain (%.1f, %.1f): " % [before, crowd.homewards], _count(place), ", in the tent ", dry)
	check(tent != Vector3.INF, "the big tent is a shelter")


func test_sellers_get_away() -> void:
	await _start(false)
	var place := _fair()
	if place < 0:
		return
	var crowd := people.crowd
	await _live(20.0)
	var sellers := PackedInt32Array()
	for i in crowd.count:
		if crowd.home[i] == place and crowd.sells(i):
			sellers.append(i)
	check(sellers.size() > 10, "%d sell something" % sellers.size())
	# A machine walks right through the middle.
	var fake := _send_machine(crowd.places[place].info.center + Vector3(160.0, 0.0, 0.0))
	for step in 30:
		fake.machine.global_position = crowd.places[place].info.center + Vector3(160.0 - step * 6.0, 0.0, 0.0)
		await _live(1.0)
	var still := 0
	var stuck := 0
	for i in sellers:
		if crowd.sells(i):
			still += 1
		elif crowd.mode[i] > CrowdState.Mode.INSIDE and not CrowdFear.is_free(crowd.where(i)):
			stuck += 1
	print("sellers: %d, still there %d, in a wall %d, %s" % [sellers.size(), still, stuck, _count(place)])
	check_eq(still, 0, "nobody minds a stall while a machine stands over it")
	check(stuck <= 1, "%d of the sellers stand in a wall" % stuck)
	_check_sum("after the machine came to the fair")


func test_the_market_has_sellers() -> void:
	await _start(false)
	var crowd := people.crowd
	var stalls := 0
	for here in crowd.places:
		if here.info.name != FAIR:
			stalls += here.stalls.size()
	check(stalls >= 4, "%d market stalls in the villages and towns" % stalls)
	var sellers := 0
	for i in crowd.count:
		if crowd.home[i] != _fair() and crowd.sells(i):
			sellers += 1
	check_eq(sellers, stalls, "somebody at every one of them")
