class_name InteriorsCase
extends AtmosphereCase
## Walks into a house of the valley with the keys a player would use, and finds the way from room to room.

const CELL := 0.08
const BODY := 0.345                ## The capsule of the player has 0.32.
const STEPS_OVER := 0.12

var house: InteriorHouse


## A running session in the real valley.
func start(chapter: StringName) -> void:
	Game.chapter = chapter
	Game.outcome = &""
	Game.stats = {}
	Settings.path = "user://test_settings.cfg"
	Game.on_test_ground = false
	session = (load(Game.SESSION_SCENE) as PackedScene).instantiate() as GameSession
	add_child(session)
	if not session.is_ready:
		await Events.session_ready
	player = Game.player as PlayerBody
	await wait_physics(2)


## Puts the player in front of the front door of a house and waits until its rooms are there.
func visit(row: int, before := 4.0) -> bool:
	var object := Game.world.get_object(row)
	var at := object.place * Vector3(0.0, 0.0, -object.size.z * 0.5 - before)
	at.y = Game.world.get_height(at.x, at.z) + 0.05
	player.place(at, object.place.basis.get_euler().y + PI)
	for i in 900:
		await get_tree().physics_frame
		house = (Game.interiors as Interiors).house_of(row)
		if house and house.is_open():
			return true
	return false


func local() -> Vector3:
	return house.to_local(player.global_position)


## Walks to a place in the frame of the house, opening the doors in the way. False when stuck.
func walk(to: Vector3, patience := 12.0) -> bool:
	var still := 0.0
	var last := player.global_position
	hold(&"move_forward")
	while patience > 0.0:
		await get_tree().physics_frame
		patience -= 1.0 / 60.0
		var way := house.to_global(to) - player.global_position
		var flat := Vector2(way.x, way.z)
		if flat.length() < 0.18 and absf(way.y) < 0.6:
			hold(&"move_forward", false)
			return true
		player.view.set_heading(atan2(-way.x, -way.z))
		still = still + 1.0 / 60.0 if player.global_position.distance_to(last) < 0.004 else 0.0
		last = player.global_position
		if still > 0.25 and player.reach.prompt == "Open door":
			tap(&"interact")
			still = 0.0
	hold(&"move_forward", false)
	return false


# --- Finding the way ----------------------------------------------------------------------------------------------

## Walks to a place in the house through its rooms, over the stairs if need be.
func go_to(to: Vector3) -> bool:
	for attempt in 5:
		var way := route(local(), to)
		if way.is_empty():
			return false
		var got_there := true
		for corner in way:
			got_there = await walk(corner, 1.5 + 1.2 * local().distance_to(corner))
			if not got_there:
				break
		if got_there:
			return true
	return false


## Corners of the way between two places in the frame of the house, round furniture and leaves that stand open. Empty
## when there is none.
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _storey(from)
	var b := _storey(to)
	if a == b:
		return _path(a, from, to)
	for flight in house.plan.flights:
		var out_of := flight.into.affine_inverse()
		var foot := out_of * Vector3(flight.width * 0.5, 0.0, 0.42)
		var head := out_of * Vector3(flight.width * 0.5, flight.rise * flight.count, -flight.going * flight.count - 0.40)
		foot.y = house.plan.data["levels"][0][0]
		head.y = house.plan.data["levels"][1][0]
		var first := _path(a, from, foot if a == 0 else head)
		var second := _path(b, head if a == 0 else foot, to)
		if not first.is_empty() and not second.is_empty():
			return first + second
	return PackedVector3Array()


## A place in a room with space all round, nearest to its middle, or INF.
func middle_of(room: int) -> Vector3:
	var r: Dictionary = house.plan.rooms[room]
	var box: Array = r["box"]
	var y := float(r["level"])
	var grid := _grid(_storey(Vector3(0.0, y, 0.0)))
	var middle := Vector2(float(box[0]) + float(box[1]), float(box[2]) + float(box[3])) * 0.5
	var best := Vector3.INF
	var least := INF
	for j in grid.region.size.y:
		for i in grid.region.size.x:
			var cell := Vector2i(i, j)
			var at := grid.get_point_position(cell)
			if grid.is_point_solid(cell) or at.distance_to(middle) >= least:
				continue
			if house.plan.room_at(Vector3(at.x, y + 0.2, at.y)) == room and not route(local(), Vector3(at.x, y, at.y)).is_empty():
				least = at.distance_to(middle)
				best = Vector3(at.x, y, at.y)
	return best


func _storey(at: Vector3) -> int:
	var levels: Array = house.plan.data["levels"]
	return 1 if levels.size() > 1 and at.y > float(levels[1][0]) - 0.9 else 0


func _path(storey: int, from: Vector3, to: Vector3) -> PackedVector3Array:
	var y := float(house.plan.data["levels"][storey][0])
	var grid := _grid(storey)
	var a := _free_cell(grid, from)
	var b := _free_cell(grid, to)
	var out := PackedVector3Array()
	if a.x < 0 or b.x < 0:
		return out
	var cells := grid.get_id_path(a, b)
	if cells.is_empty():
		return out
	var i := 0
	while i < cells.size() - 1:
		var j := cells.size() - 1
		while j > i + 1 and not _sees(grid, cells[i], cells[j]):
			j -= 1
		var at := grid.get_point_position(cells[j])
		out.append(Vector3(at.x, y, at.y))
		i = j
	if out.is_empty():
		var at := grid.get_point_position(b)
		out.append(Vector3(at.x, y, at.y))
	return out


func _free_cell(grid: AStarGrid2D, at: Vector3) -> Vector2i:
	var middle := Vector2i(((Vector2(at.x, at.z) - grid.offset) / CELL).round())
	for reach in 9:
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				var cell := middle + Vector2i(x, z)
				if maxi(absi(x), absi(z)) == reach and grid.is_in_boundsv(cell) and not grid.is_point_solid(cell):
					return cell
	return Vector2i(-1, -1)


func _sees(grid: AStarGrid2D, a: Vector2i, b: Vector2i) -> bool:
	var count := maxi(absi(b.x - a.x), absi(b.y - a.y)) * 2
	for i in count + 1:
		if grid.is_point_solid(Vector2i((Vector2(a).lerp(Vector2(b), float(i) / count)).round())):
			return false
	return true


var _grids: Dictionary[int, AStarGrid2D] = {}
var _doors_then := ""


## Where the middle of a body can be on a storey, with the doors as they stand now.
func _grid(storey: int) -> AStarGrid2D:
	var doors_now := "%d" % house.row
	for door in house.doors:
		doors_now += " %.1f" % door.goal
	if doors_now != _doors_then:
		_doors_then = doors_now
		_grids.clear()
	if _grids.has(storey):
		return _grids[storey]
	var plan := house.plan
	var y := float(plan.data["levels"][storey][0])
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for zone in plan.zones:
		if absf(zone.y0 - y) < 0.3:
			low = low.min(zone.low)
			high = high.max(zone.high)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i(((high - low) / CELL).ceil()))
	grid.cell_size = Vector2(CELL, CELL)
	grid.offset = low + Vector2(CELL, CELL) * 0.5
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for j in grid.region.size.y:
		for i in grid.region.size.x:
			var at := grid.get_point_position(Vector2i(i, j))
			var there := Vector3(at.x, y + 0.2, at.y)
			var zone := plan.zone_at(there)
			if zone < 0 or absf(plan.zones[zone].y0 - y) > 0.3 or plan.zones[zone].top(at.x, at.y) < y + 1.85 or _on_flight(plan, there):
				grid.set_point_solid(Vector2i(i, j))
	var b := plan.solids
	for i in b.size() / 8:
		var o := i * 8
		if b[o + 1] + b[o + 4] > y + STEPS_OVER and b[o + 1] - b[o + 4] < y + 1.75:
			_block(grid, Transform2D(-b[o + 6], Vector2(b[o], b[o + 2])), Vector2(b[o + 3], b[o + 5]))
	for i in house.doors.size():
		var door := house.doors[i]
		var d: Dictionary = plan.doors[i]
		if absf(door.goal) > 0.1 and int(d["storey"]) == storey:
			var pivot := InteriorPlan.vector(d["pivot"])
			var along := (InteriorPlan.vector(d["middle"]) - pivot).slide(Vector3.UP).normalized().rotated(Vector3.UP, door.goal)
			var half := float(d["width"]) * 0.5
			_block(grid, Transform2D(atan2(along.z, along.x), Vector2(pivot.x + along.x * half, pivot.z + along.z * half)), Vector2(half, 0.03))
	_grids[storey] = grid
	return grid


func _on_flight(plan: InteriorPlan, at: Vector3) -> bool:
	for f in plan.flights:
		var p := f.into * at
		if p.x > -0.1 and p.x < f.width + 0.1 and p.z < 0.05 and p.z > -f.going * f.count - 0.05 and at.y < f.y + 1.0:
			return true
	return false


## Nobody can stand on or beside a box: `into` its middle and turn on the floor, `half` its half size.
func _block(grid: AStarGrid2D, into: Transform2D, half: Vector2) -> void:
	var reach := half.length() + BODY
	var middle := (into.origin - grid.offset) / CELL
	var n := ceili(reach / CELL)
	var back := into.affine_inverse()
	for j in range(maxi(int(middle.y) - n, 0), mini(int(middle.y) + n + 2, grid.region.size.y)):
		for i in range(maxi(int(middle.x) - n, 0), mini(int(middle.x) + n + 2, grid.region.size.x)):
			var p := back * grid.get_point_position(Vector2i(i, j))
			if Vector2(maxf(absf(p.x) - half.x, 0.0), maxf(absf(p.y) - half.y, 0.0)).length() < BODY:
				grid.set_point_solid(Vector2i(i, j))
