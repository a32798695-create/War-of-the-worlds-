class_name UiMapMarks
extends Control
## Everything written on the map sheet by hand: names, roads, ways out, readings,
## the place of the strikes, machines and the player.

const KIND_STYLE: Dictionary[int, StringName] = {
	SettlementInfo.Kind.TOWN: &"subheading", SettlementInfo.Kind.VILLAGE: &"body", SettlementInfo.Kind.INDUSTRIAL: &"body",
}

## A sawmill is no village, metres.
const SMALL := 100.0

var knowledge: UiKnowledge
var roads: Array[PackedVector3Array] = []
var centre := Vector2.ZERO
var metres_per_pixel := 1.6


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	accessibility_name = "Map"


func at(world: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(world.x, world.z) - centre) / metres_per_pixel


func _draw() -> void:
	var paper := UiStyle.color(&"paper")
	for road in roads:
		var line := PackedVector2Array()
		for point: Vector3 in road:
			line.append(at(point))
		draw_polyline(line, Color(paper, 0.42), clampf(5.0 / metres_per_pixel, 1.4, 5.0), true)
	for place: SettlementInfo in Game.world.get_settlements():
		_draw_place(place)
	for kind: StringName in [&"shelter", &"viewpoint", &"landmark"]:
		for site: SiteInfo in Game.world.get_sites(kind):
			if not _is_named(site):
				_draw_note(site)
	for site: SiteInfo in Game.world.get_sites(&"evacuation"):
		way_out(self, at(site.position), 1.0)
		UiStyle.draw_text(self, &"label", at(site.position) + Vector2(30, 0), site.name, UiStyle.color(&"accent"))
	for gauge: Node in get_tree().get_nodes_in_group(&"gauge"):
		reading(self, at((gauge as Node3D).global_position), 1.0, bool(gauge.call(&"is_done")))
	for event: EmergenceEvent in Emergence.active:
		if event.strikes_done > 0 or event.phase == EmergenceEvent.Phase.COMPLETE:
			pit(self, at(event.position()), maxf(event.site.radius / metres_per_pixel, 17.0))
	if knowledge:
		for machine: Node3D in knowledge.machines:
			_draw_machine(machine)
	if Game.player:
		var body := Game.player as PlayerBody
		you(self, at(body.global_position), body.view.yaw if body else 0.0)


func _draw_place(place: SettlementInfo) -> void:
	var here := at(place.center)
	var paper := UiStyle.color(&"paper")
	if not Rect2(Vector2.ZERO, size).grow(200.0).has_point(here):
		return
	draw_arc(here, maxf(place.radius / metres_per_pixel, 5.0), 0.0, TAU, 40, Color(paper, 0.16), 1.0, true)
	var style: StringName = KIND_STYLE.get(place.kind, &"small")
	if place.radius < SMALL:
		style = &"small"
	if style == &"small" and metres_per_pixel > 3.2:
		draw_circle(here, 2.5, Color(paper, 0.6))
		return
	UiStyle.draw_text(self, style, here + Vector2(-300, 0), place.name, Color(paper, 0.92 if style != &"small" else 0.7), HORIZONTAL_ALIGNMENT_CENTER, 600.0)


## Does a settlement of the same name stand there already?
func _is_named(site: SiteInfo) -> bool:
	for place: SettlementInfo in Game.world.get_settlements():
		if place.name == site.name:
			return true
	return false


func _draw_note(site: SiteInfo) -> void:
	if metres_per_pixel > 2.6 or site.name.is_empty():
		return
	var here := at(site.position)
	var tint := UiStyle.color(&"paper", 0.55)
	draw_rect(Rect2(here - Vector2(5, 5), Vector2(10, 10)), tint, site.kind == &"shelter", 2.0 if site.kind != &"shelter" else -1.0)
	UiStyle.draw_text(self, &"small", here + Vector2(16, 0), site.name, tint)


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
	const ROWS: Array[String] = ["You", "Way out of the valley", "Machine, last seen or heard", "Tremor gauge", "Where the lightning struck"]
	const HIGH := 52.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(600, ROWS.size() * HIGH)

	func _draw() -> void:
		for i in ROWS.size():
			var here := Vector2(24, i * HIGH + HIGH * 0.5)
			match i:
				0: UiMapMarks.you(self, here + Vector2(0, 2), 0.0)
				1: UiMapMarks.way_out(self, here, 1.0)
				2: UiMapMarks.foot(self, here + Vector2(0, 2), 1.0)
				3: UiMapMarks.reading(self, here + Vector2(0, 2), 1.0, false)
				4: UiMapMarks.pit(self, here, 17.0)
			UiStyle.draw_text(self, &"small", here + Vector2(44, 0), ROWS[i], UiStyle.color(&"paper", 0.85))
