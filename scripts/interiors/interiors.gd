class_name Interiors
extends InteriorProvider
## Lets people into the houses of the valley. The one or two houses within reach have rooms; all others stand
## closed as part of the world. See docs/progress/interiors.md.

const PLAN_FROM := 40.0            ## Metres from the walls: fetch and set up.
const OPEN_FROM := 17.0            ## The shell with open doorways takes the place of the closed house.
const SHUT_FROM := 27.0
const DROP_FROM := 55.0
const MOST := 2
const LOOK_EVERY := 0.25
const FASTEST := 8.0               ## Metres per second: whoever drives past needs no rooms, nobody runs like that.
const LOST := 0.3                  ## Burnt by so much, a house is not entered any more (WorldObject.is_sound).
const STAYS := 2.5                 ## Metres from its walls at which a burning house stays open.
const KEPT := 60                   ## Houses whose doors and lamps are remembered.
const HIGHEST_LIFT := 0.14         ## Ground that stands higher above the floor keeps a house shut.

## Longest single step of setting up or opening a house so far, in milliseconds: for tests and measurements.
var longest_step := 0.0

## Light on open ground that also comes from sunlit ground and clouds.
@export var ground_share := 0.40

var houses: Array[InteriorHouse] = []

var _library := InteriorLibrary.new()
var _focus: Node3D
var _kinds: Array[StringName] = []
var _look_in := 0.0
var _looked_from := Vector3.INF
var _looked_at := 0
var _drives := false
var _coming := {}                  ## Row -> WorldObject of houses whose plan is on its way.
var _room: StringName = &""
var _building := -1
var _saved := {}
var _lifts: Dictionary[int, float] = {}
var _day := InteriorDaylight.new()
var _glow := InteriorGlow.new()
var _steps := InteriorDoorsteps.new()


func prepare() -> void:
	for kind: String in ["cottage_a", "cottage_b", "cottage_c", "terrace_a", "terrace_b", "semi_a", "semi_b", "villa_a", "villa_b",
			"bungalow_a", "bungalow_b", "estate_a", "estate_b", "clapboard_a", "clapboard_b", "farmhouse_a", "farmhouse_b"]:
		if _library.layouts_of(kind) > 0:
			_kinds.append(StringName(kind))
	Events.object_hurt.connect(_on_object_hurt)
	add_child(_glow)
	add_child(_steps)


func set_focus(node: Node3D) -> void:
	_focus = node
	_look_in = 0.0


func _process(delta: float) -> void:
	if _focus == null or not is_instance_valid(_focus) or _kinds.is_empty():
		return
	_look_in -= delta
	var began := Time.get_ticks_usec()
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_look_round()
	elif not _drives:
		# One step for one house in each picture.
		for house in houses:
			if house.state < InteriorHouse.State.READY:
				house.advance()
				break
	longest_step = maxf(longest_step, (Time.get_ticks_usec() - began) * 0.001)
	_light(delta)
	_follow_player()


func _physics_process(_delta: float) -> void:
	var player := Game.player as PlayerBody
	if player and player.seat and player.seat.get_parent() is InteriorHouse:
		if Input.is_action_just_pressed(&"interact") or Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back").length() > 0.5:
			_get_up(player)


# --- Which houses ----------------------------------------------------------------------------------------------------

func _look_round() -> void:
	var eye := _focus.global_position
	var now := Time.get_ticks_msec()
	_drives = _looked_from.is_finite() and eye.distance_to(_looked_from) > FASTEST * maxf((now - _looked_at) * 0.001, 0.1)
	_looked_from = eye
	_looked_at = now
	for i in range(houses.size() - 1, -1, -1):
		var house := houses[i]
		var far := _gap(house.object, eye)
		if far > DROP_FROM or house.burns() and far > STAYS:
			_drop(house)
		elif house.is_open() and far > SHUT_FROM:
			closed.emit(house.row)
			house.shut()
	if _drives:
		_steps.put_away()
		return
	_steps.look_round(eye, _has_rooms)
	var near := Game.world.find_objects(_kinds, eye, PLAN_FROM + 9.0)
	near.sort_custom(func(a: WorldObject, b: WorldObject) -> bool: return _gap(a, eye) < _gap(b, eye))
	var wanted := 0
	for object in near:
		if wanted >= MOST or _gap(object, eye) > PLAN_FROM:
			break
		if not object.is_sound() or object.moved or lift_of(object) > HIGHEST_LIFT:
			continue
		wanted += 1
		var house := house_of(object.id)
		if house == null:
			_begin(object, eye)
		elif house.state == InteriorHouse.State.READY and _gap(object, eye) < OPEN_FROM and house.open():
			_restore(house)
			opened.emit(house.row)
	if houses.is_empty() and near.is_empty() and not _library.is_empty():
		_library.let_go()


## Whether a building can be entered, or will be once somebody comes close.
func _has_rooms(object: WorldObject) -> bool:
	var house := house_of(object.id)
	return house != null and house.is_open() or object.kind in _kinds and object.is_sound() and lift_of(object) <= HIGHEST_LIFT


## Makes room for a nearer house if need be, then fetches what it takes to build this one.
func _begin(object: WorldObject, eye: Vector3) -> void:
	var model := String(object.model)
	var path := _library.plan_path(model, object.look[4] % _library.layouts_of(model))
	if not _library.is_ready() or _library.fetch(path) == null:
		return
	if houses.size() >= MOST:
		var farthest := houses[0]
		for house in houses:
			if _gap(house.object, eye) > _gap(farthest.object, eye):
				farthest = house
		if _gap(farthest.object, eye) < _gap(object, eye) + 6.0 or farthest.row == _building:
			return
		_drop(farthest)
	var house := InteriorHouse.new()
	add_child(house)
	house.set_up(object, InteriorPlan.new(_library.fetch(path) as WorldTables), _library, lift_of(object))
	houses.append(house)


func house_of(row: int) -> InteriorHouse:
	for house in houses:
		if house.row == row:
			return house
	return null


## Metres from a point to the walls of a house.
func _gap(object: WorldObject, at: Vector3) -> float:
	var p := object.place.affine_inverse() * at
	return Vector2(maxf(absf(p.x) - object.size.x * 0.5, 0.0), maxf(absf(p.z) - object.size.z * 0.5, 0.0)).length()


## Metres by which the floor has to be raised so that the ground does not come through: nothing for most houses.
func lift_of(object: WorldObject) -> float:
	if not _lifts.has(object.id):
		var top := -1.0
		for i in 7:
			for j in 7:
				var p := object.place * Vector3(object.size.x * (i / 6.0 - 0.5) * 0.92, 0.0, object.size.z * (j / 6.0 - 0.5) * 0.92)
				top = maxf(top, Game.world.get_height(p.x, p.z) - p.y)
		_lifts[object.id] = maxf(top + 0.015, 0.0)
	return _lifts[object.id]


## A house on fire is shut for good, once nobody is in it any more. When it falls, whoever is left stands outside.
func _on_object_hurt(id: int, burnt: float, wrecked: bool) -> void:
	var house := house_of(id)
	if house == null:
		return
	if wrecked:
		var player := Game.player as PlayerBody
		if player and house.plan.room_at(house.to_local(player.global_position)) >= 0:
			player.place(house.exit_from(player.global_position))
			Events.notice.emit("You got out as the roof came down.", 2)
		_drop(house)
	elif burnt >= LOST:
		if house.is_open() and _gap(house.object, _focus.global_position) < STAYS:
			if not house.burns():
				Events.notice.emit("The house is on fire. Get out.", 2)
			house.burn(burnt)
		else:
			_drop(house)


func _drop(house: InteriorHouse) -> void:
	if house.is_open():
		closed.emit(house.row)
	_keep(house)
	houses.erase(house)
	house.queue_free()


# --- Every picture ------------------------------------------------------------------------------------------------------

func _light(delta: float) -> void:
	if houses.is_empty():
		_glow.visible = false
		return
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else _focus.global_position
	_day.update(delta, eye, ground_share, minf(_glow.strength * 1.6, 1.0))
	var power := Game.weather.get_power()
	var at := _focus.global_position + Vector3.UP * 0.4
	for house in houses:
		if house.is_open():
			house.light(delta, _day.colour, _day.gloom, power)
			house.show_from(at, eye)
	var inside := _at(at)
	var lighting := (Game.weather as WeatherAtmosphere).lighting if Game.weather is WeatherAtmosphere else null
	_glow.follow(delta, inside, inside.to_local(at) if inside else Vector3.ZERO, lighting.exposure if lighting else 1.0)


func _follow_player() -> void:
	var building := get_building_at(_focus.global_position)
	var room := get_room(_focus.global_position)
	if building != _building or room != _room:
		_building = building
		_room = room
		Events.room_entered.emit(building, room)


func _get_up(player: PlayerBody) -> void:
	var house := player.seat.get_parent() as InteriorHouse
	var ahead := -player.seat.global_basis.z
	var at := player.seat.global_position + ahead * 0.62
	at.y = house.to_global(Vector3(0.0, house.plan.floor_at(house.to_local(at)), 0.0)).y
	player.stand_up(at, atan2(-ahead.x, -ahead.z))


# --- Contract: asking -------------------------------------------------------------------------------------------------------

func _at(position_: Vector3) -> InteriorHouse:
	for house in houses:
		if house.is_open() and house.plan.zone_at(house.to_local(position_)) >= 0:
			return house
	return null


func is_inside(position_: Vector3) -> bool:
	return _at(position_) != null


func get_building_at(position_: Vector3) -> int:
	var house := _at(position_)
	return house.row if house else -1


func get_room(position_: Vector3) -> StringName:
	var house := _at(position_)
	if house == null:
		return &""
	var at := house.to_local(position_)
	return &"stairs" if house.plan.on_stairs(at) else StringName(str(house.plan.rooms[house.plan.room_at(at)]["kind"]))


func get_surface(position_: Vector3) -> int:
	var house := _at(position_)
	if house == null:
		return -1
	var room: Dictionary = house.plan.rooms[house.plan.room_at(house.to_local(position_))]
	match str(room["floor"]):
		"FLOOR_BATH", "FLOOR_KITCHEN", "FLOOR_HALL":
			return WorldProvider.Surface.TILE
		"FLOOR_LIVING":
			return WorldProvider.Surface.WOOD
	return WorldProvider.Surface.CARPET


func get_floor_height(position_: Vector3) -> float:
	var house := _at(position_)
	if house == null:
		return -INF
	return house.global_position.y + house.plan.floor_at(house.to_local(position_))


func get_openness(position_: Vector3) -> float:
	var house := _at(position_)
	return house.openness_at(house.to_local(position_)) if house else 1.0


## What the light worked out for the rooms says about whoever stands in them.
func get_dimness(position_: Vector3) -> float:
	var house := _at(position_)
	if house == null:
		return 0.0
	return 1.0 - clampf(house.brightness_at(house.to_local(position_)) * _day.share, 0.0, 1.0)


func get_rooms(building: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var house := house_of(building)
	if house:
		for r: Dictionary in house.plan.rooms:
			var b: Array = r["box"]
			out.append({"kind": StringName(str(r["kind"])), "place": house.to_global(Vector3((float(b[0]) + float(b[1])) * 0.5, float(r["level"]), (float(b[2]) + float(b[3])) * 0.5)),
				"size": Vector2(float(b[1]) - float(b[0]), float(b[3]) - float(b[2]))})
	return out


func get_spots(building: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var house := house_of(building)
	if house:
		for s: Array in house.plan.data["spots"]:
			out.append({"kind": StringName(str(s[0])), "place": house.global_transform * Transform3D(Basis(Vector3.UP, float(s[4]) + PI), Vector3(s[1], house.plan.raised(s[2]), s[3]))})
	return out


func get_exit(position_: Vector3) -> Vector3:
	var house := _at(position_)
	return house.exit_from(position_) if house else position_


func pass_door(position_: Vector3) -> void:
	for house in houses:
		if not house.is_open():
			continue
		for door in house.doors:
			if door.global_position.distance_to(position_) < 1.8:
				door.open_from(position_, true)


# --- Contract: a stored day ----------------------------------------------------------------------------------------------------

func save_state() -> Dictionary:
	for house in houses:
		_keep(house)
	return _saved.duplicate()


## Doors and lamps of a house somebody has been in, also when it is far away; of the last KEPT houses.
func _keep(house: InteriorHouse) -> void:
	if house.doors.is_empty():
		return
	var angles := []
	for door in house.doors:
		angles.append(door.goal)
	_saved.erase(house.row)
	_saved[house.row] = {"doors": angles, "lamps": house.lights.save()}
	while _saved.size() > KEPT:
		_saved.erase(_saved.keys()[0])


func load_state(state: Dictionary) -> void:
	_saved = state.duplicate()
	for house in houses:
		if house.is_open():
			_restore(house)


func _restore(house: InteriorHouse) -> void:
	var kept: Dictionary = _saved.get(house.row, {})
	if kept.is_empty():
		return
	var angles: Array = kept["doors"]
	for i in mini(angles.size(), house.doors.size()):
		house.doors[i].restore(angles[i])
	house.lights.restore(kept["lamps"])
