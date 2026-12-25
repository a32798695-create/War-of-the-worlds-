class_name UiMapMarks
extends Control
## Everything written on the map sheet by hand: names, roads, ways out, readings,
## the place of the strikes, machines and the player.

const KIND_STYLE: Dictionary[int, StringName] = {
	SettlementInfo.Kind.TOWN: &"subheading", SettlementInfo.Kind.VILLAGE: &"body", SettlementInfo.Kind.INDUSTRIAL: &"body",
}

## A sawmill is no village, metres.
const SMALL := 100.0
## Where a name may stand: from its sign, in its own size. The first free place wins.
const BESIDE: Array[Vector2] = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
const UPON: Array[Vector2] = [Vector2(0, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0, 2), Vector2(0, -2), Vector2(0, 3)]

var knowledge: UiKnowledge
var roads: Array[PackedVector3Array] = []
var centre := Vector2.ZERO
var metres_per_pixel := 1.6
## Words and buttons that lie on the sheet. No name goes underneath.
var covered: Array[Rect2] = []

## What is taken already, and the names waiting to be written: style, middle, text, colour.
var _taken: Array[Rect2] = []
var _names: Array[Array] = []


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	accessibility_name = "Map"


func at(world: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(world.x, world.z) - centre) / metres_per_pixel


## Signs first, then all names over them: the engine draws what belongs together in one go. Who comes first
## gets the best place, so the order says what matters.
func _draw() -> void:
	var paper := UiStyle.color(&"paper")
	_taken.assign(covered)
	_names.clear()
	for road in roads:
		var line := PackedVector2Array()
		for point: Vector3 in road:
			line.append(at(point))
		draw_polyline(line, Color(paper, 0.42), clampf(5.0 / metres_per_pixel, 1.4, 5.0), true)
	for event: EmergenceEvent in Emergence.active:
		if event.strikes_done > 0 or event.phase == EmergenceEvent.Phase.COMPLETE:
			pit(self, at(event.position()), maxf(event.site.radius / metres_per_pixel, 17.0))
	var machine_played := Game.mode == Game.Mode.TRIPOD
	if machine_played:
		for goal: Vector3 in UiGameHud.goals():
			way_out(self, at(goal), 1.0)
			_take(at(goal), 20.0)
	else:
		for site: SiteInfo in Game.world.get_sites(&"evacuation"):
			way_out(self, at(site.position), 1.0)
			_take(at(site.position), 20.0)
		for gauge: Node in get_tree().get_nodes_in_group(&"gauge"):
			var here := at((gauge as Node3D).global_position)
			reading(self, here, 1.0, bool(gauge.call(&"is_done")))
			_take(here, 16.0)
		if knowledge:
			for left in knowledge.cars:
				car(self, at(left))
				_take(at(left), 16.0)
	if Game.player:
		_take(at(Game.player.global_position), 22.0)
	if not machine_played:
		for site: SiteInfo in Game.world.get_sites(&"evacuation"):
			_write(&"label", at(site.position), 24.0, site.name, UiStyle.color(&"accent"), BESIDE, true)
	var places := Game.world.get_settlements()
	for large: bool in [true, false]:
		for place: SettlementInfo in places:
			if (place.radius >= SMALL and KIND_STYLE.has(place.kind)) == large:
				_draw_place(place, large)
	for kind: StringName in [&"landmark", &"viewpoint", &"shelter"]:
		for site: SiteInfo in Game.world.get_sites(kind):
			if metres_per_pixel <= 2.6 and not site.name.is_empty() and not _is_named(site, places):
				_draw_note(site)
	for name_: Array in _names:
		UiStyle.draw_text(self, name_[0], name_[1], name_[2], name_[3])
	if knowledge:
		for machine: Node3D in knowledge.machines:
			_draw_machine(machine)
	if machine_played:
		# They hear one another across the whole valley.
		var own := (Game.player as MachinePlayer).get_machine() if Game.player is MachinePlayer else null
		for machine in Game.machines.get_machines():
			if machine != own:
				foot(self, at(machine.global_position), 1.0)
	if Game.player:
		you(self, at(Game.player.global_position), Game.view.yaw if Game.view else 0.0)


func _take(here: Vector2, reach: float) -> void:
	_taken.append(Rect2(here - Vector2(reach, reach), Vector2(reach, reach) * 2.0))


## Find a free place for a name beside or upon its sign. One that must be there is written in any case, if need be
## a little farther away.
func _write(style: StringName, here: Vector2, reach: float, content: String, tint: Color, places: Array[Vector2], must := false) -> void:
	var sheet := Rect2(Vector2.ZERO, size)
	if not sheet.has_point(here):
		return
	var box := Vector2(UiStyle.text_width(style, content), UiStyle.font_size(style) * 1.06)
	var step := box * 0.5 + Vector2(reach, reach) if places == BESIDE else box
	var chosen := Rect2()
	for side: Vector2 in places + places.map(func(near: Vector2) -> Vector2: return near * 1.8) if must else places:
		var rect := Rect2(here + side * step - box * 0.5, box)
		if must and not chosen.has_area():
			chosen = rect
		if sheet.encloses(rect) and _taken.all(func(other: Rect2) -> bool: return not other.intersects(rect)):
			chosen = rect
			break
	if chosen.has_area():
		_taken.append(chosen)
		_names.append([style, chosen.position + Vector2(0.0, box.y * 0.5), content, tint])


func _draw_place(place: SettlementInfo, large: bool) -> void:
	var here := at(place.center)
	var paper := UiStyle.color(&"paper")
	if not Rect2(Vector2.ZERO, size).grow(place.radius / metres_per_pixel).has_point(here):
		return
	draw_arc(here, maxf(place.radius / metres_per_pixel, 5.0), 0.0, TAU, 40, Color(paper, 0.16), 1.0, true)
	if not large and metres_per_pixel > 3.2:
		draw_circle(here, 2.5, Color(paper, 0.6))
		return
	_write(KIND_STYLE[place.kind] if large else &"small", here, 0.0, place.name, Color(paper, 0.92 if large else 0.7), UPON, large)


## Does a settlement with this name stand there already? The Forest Sawmill has a site called Sawmill.
func _is_named(site: SiteInfo, places: Array[SettlementInfo]) -> bool:
	for place in places:
		if place.name.ends_with(site.name) and place.center.distance_to(site.position) < place.radius + 60.0:
			return true
	return false


func _draw_note(site: SiteInfo) -> void:
	var here := at(site.position)
	if not Rect2(Vector2.ZERO, size).has_point(here):
		return
	var tint := UiStyle.color(&"paper", 0.55)
	draw_rect(Rect2(here - Vector2(5, 5), Vector2(10, 10)), tint, site.kind == &"shelter", 2.0 if site.kind != &"shelter" else -1.0)
	_write(&"small", here, 14.0, site.name, tint, BESIDE)


func _draw_machine(machine: Node3D) -> void:
	var sighting := knowledge.machines[machine]
	var known := knowledge.certainty(machine)
	var here := at(sighting.position)
	foot(self, here, 0.35 + 0.65 * known)
	if sighting.age > 6.0:
		# It could have walked this far since.
		draw_arc(here, 16.0 + sighting.age * 4.0 / metres_per_pixel, 0.0, TAU, 48, UiStyle.color(&"cold", 0.10 + 0.25 * known), 1.0, true)
		UiStyle.draw_text(self, &"small", here + Vector2(30, 0), "%d s ago" % int(sighting.age), UiStyle.color(&"cold", 0.3 + 0.5 * known))


# --- Signs, shared with the legend ----------------------------------------------

static func you(on: Control, here: Vector2, yaw: float) -> void:
	var out := Vector2(-sin(yaw), -cos(yaw))
	var side := out.orthogonal()
	var shape := PackedVector2Array([here + out * 24.0, here - out * 15.0 + side * 15.0, here - out * 7.0, here - out * 15.0 - side * 15.0])
	on.draw_colored_polygon(shape, UiStyle.color(&"paper"))
	shape.append(shape[0])
	on.draw_polyline(shape, UiStyle.color(&"ink"), 2.6, true)


## A car from the side.
static func car(on: Control, here: Vector2) -> void:
	var paper := UiStyle.color(&"paper")
	var body := PackedVector2Array([Vector2(-21, 5), Vector2(-20, -3), Vector2(-12, -5), Vector2(-6, -13), Vector2(8, -13), Vector2(14, -5), Vector2(21, -2), Vector2(21, 5)])
	for i in body.size():
		body[i] += here
	on.draw_colored_polygon(body, paper)
	for side: float in [-11.5, 11.5]:
		on.draw_circle(here + Vector2(side, 6.0), 6.0, UiStyle.color(&"ink"), true, -1.0, true)
		on.draw_circle(here + Vector2(side, 6.0), 4.0, paper, true, -1.0, true)


static func way_out(on: Control, here: Vector2, alpha: float) -> void:
	var tint := UiStyle.color(&"accent", alpha)
	on.draw_arc(here, 17.0, 0.0, TAU, 32, tint, 4.0, true)
	on.draw_circle(here, 6.5, tint, true, -1.0, true)


static func foot(on: Control, here: Vector2, alpha: float) -> void:
	var tint := UiStyle.color(&"cold", alpha)
	for i in 3:
		var out := Vector2.from_angle(-PI * 0.5 + i * TAU / 3.0)
		on.draw_line(here + out * 5.0, here + out * 22.0, tint, 5.0, true)


static func pit(on: Control, here: Vector2, radius: float) -> void:
	var tint := UiStyle.color(&"alert", 0.9)
	on.draw_arc(here, radius, 0.0, TAU, 40, tint, 2.0, true)
	for i in range(-3, 4):
		var x := i * radius / 4.0
		var y := sqrt(maxf(radius * radius - x * x, 0.0)) * 0.92
		on.draw_line(here + Vector2(x - y * 0.35, y * 0.93), here + Vector2(x + y * 0.35, -y * 0.93), Color(tint, 0.45), 1.2, true)


static func reading(on: Control, here: Vector2, alpha: float, done: bool) -> void:
	var tint := UiStyle.color(&"accent" if not done else &"paper", alpha * (1.0 if not done else 0.6))
	on.draw_line(here + Vector2(0, 14), here + Vector2(0, -20), tint, 3.0, true)
	on.draw_polyline(PackedVector2Array([here + Vector2(-15, -6), here + Vector2(-7, -6), here + Vector2(-3, -16), here + Vector2(3, 5), here + Vector2(7, -6), here + Vector2(15, -6)]), tint, 3.0, true)


## The key to the signs.
class Legend:
	extends Control
	const ROWS: Dictionary[StringName, String] = {
		&"you": "You", &"way_out": "Way out of the valley", &"foot": "Machine, last seen or heard",
		&"reading": "Tremor gauge", &"pit": "Where the lightning struck", &"car": "Car you left",
	}
	## The same signs mean other things to a machine.
	const ORDERS: Dictionary[StringName, String] = {
		&"you": "You", &"way_out": "Where you are expected", &"foot": "Another machine", &"pit": "Where the lightning struck",
	}
	const HIGH := 52.0

	var _rows: Dictionary[StringName, String] = ROWS

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(600, ROWS.size() * HIGH)

	## The rows of this game; that of the cars only once one was left somewhere.
	func recall(cars: bool) -> void:
		_rows = (ORDERS if Game.mode == Game.Mode.TRIPOD else ROWS).duplicate()
		if not cars:
			_rows.erase(&"car")
		custom_minimum_size.y = _rows.size() * HIGH
		queue_redraw()

	func _draw() -> void:
		var here := Vector2(24, HIGH * 0.5)
		for sign_ in _rows:
			match sign_:
				&"you": UiMapMarks.you(self, here + Vector2(0, 2), 0.0)
				&"way_out": UiMapMarks.way_out(self, here, 1.0)
				&"foot": UiMapMarks.foot(self, here + Vector2(0, 2), 1.0)
				&"reading": UiMapMarks.reading(self, here + Vector2(0, 2), 1.0, false)
				&"pit": UiMapMarks.pit(self, here, 17.0)
				&"car": UiMapMarks.car(self, here)
			UiStyle.draw_text(self, &"small", here + Vector2(44, 0), _rows[sign_], UiStyle.color(&"paper", 0.85))
			here.y += HIGH
