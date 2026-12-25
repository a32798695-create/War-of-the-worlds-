class_name UiTouchLayouts
extends RefCounted
## Where the thumbs find everything on foot, at the wheel and as a machine, in one table each.
## Places are counted from the lower corner of the hand that looks around, in design pixels at
## touch size 1; the table for the walking hand counts from the other corner.

enum Kind { FOOT, DRIVE, MACHINE }
## HOLD keeps the action down while the finger stays, SEND does the same with an event for each end,
## TAP gives it once when the finger leaves. OWN is looked after by the class of its layout.
enum How { HOLD, SEND, TAP, OWN }

## Free glass between the side of the picture and the first line or button.
const SIDE := 52.0
## The buttons along the upper edge, which every layout has: half width and room for one.
const EDGE_HALF := 70.0
const EDGE_STEP := 172.0
## Free glass between the upper edge's buttons and the highest one below them.
const UNDER_EDGE := 195.0


class Part:
	extends RefCounted
	var sign_: StringName
	var action: StringName
	var how: How
	var half: float
	## Words for a wide button; empty for a round one.
	var words := ""
	## Fingers slide between buttons of the same family without leaving the glass.
	var family: StringName

	static func make(sign_name: StringName, pressed: StringName, way := How.TAP, wide := 75.0, said := "", kin := &"") -> Part:
		var part := Part.new()
		part.sign_ = sign_name
		part.action = pressed
		part.how = way
		part.half = wide
		part.words = said
		part.family = kin
		return part


## What the buttons are, for every layout. Names are unique among all of them.
static var PARTS: Array[Dictionary] = [
	{
		&"jump": Part.make(&"jump", &"jump", How.HOLD, 88.0),
		&"crouch": Part.make(&"crouch", &"crouch", How.HOLD),
		&"run": Part.make(&"run", &"sprint", How.OWN),
		&"use": Part.make(&"use", &"interact", How.HOLD, 75.0, "Use"),
		&"ride": Part.make(&"car", &"vehicle", How.TAP, 75.0, "Get in"),
		&"glasses": Part.make(&"glasses", &"binoculars", How.OWN),
		&"lamp": Part.make(&"lamp", &"flashlight"),
		&"flare": Part.make(&"flare", &"flare"),
		&"shout": Part.make(&"shout", &"shout"),
		&"drink": Part.make(&"drink", &"drink"),
	},
	{
		&"go": Part.make(&"go", &"drive_accelerate", How.HOLD, 122.0, "", &"pedal"),
		&"brake": Part.make(&"brake", &"drive_brake", How.HOLD, 100.0, "", &"pedal"),
		&"reverse": Part.make(&"reverse", &"drive_reverse", How.HOLD, 78.0, "", &"pedal"),
		&"handbrake": Part.make(&"handbrake", &"handbrake", How.HOLD),
		&"klaxon": Part.make(&"klaxon", &"vehicle_horn", How.SEND),
		&"headlights": Part.make(&"headlights", &"vehicle_lights"),
		&"leave": Part.make(&"leave", &"vehicle"),
	},
	{
		&"fire": Part.make(&"ray", &"machine_fire", How.SEND, 112.0),
		&"stomp": Part.make(&"stomp", &"machine_stomp"),
		&"stride": Part.make(&"stride", &"machine_stride"),
		&"horn": Part.make(&"crown", &"machine_horn"),
		&"signal": Part.make(&"signal", &"machine_signal"),
		&"scan": Part.make(&"scan", &"machine_scan"),
		&"lamps": Part.make(&"searchlight", &"machine_lamps"),
		&"halt": Part.make(&"halt", &"machine_halt"),
	},
]
## Along the upper edge, from the side inwards.
static var EDGE: Dictionary[StringName, Part] = {
	&"pause": Part.make(&"pause", &"pause", How.TAP, EDGE_HALF),
	&"map": Part.make(&"map", &"map", How.TAP, EDGE_HALF),
	&"view": Part.make(&"view", &"camera_mode", How.TAP, EDGE_HALF),
}
## From the side and from below. The thumb rests on the lower corner; what is needed most often and
## in a hurry is nearest to it.
const PLACES: Array[Dictionary] = [
	{
		&"jump": Vector2(155, 165), &"crouch": Vector2(372, 128), &"run": Vector2(548, 128),
		&"use": Vector2(225, 326), &"ride": Vector2(225, 480), &"glasses": Vector2(100, 378), &"lamp": Vector2(100, 548),
		&"flare": Vector2(270, 634), &"shout": Vector2(440, 634), &"drink": Vector2(610, 634),
	},
	{
		&"go": Vector2(158, 208), &"brake": Vector2(400, 160), &"reverse": Vector2(338, 372), &"handbrake": Vector2(592, 130),
		&"klaxon": Vector2(104, 424), &"headlights": Vector2(104, 594), &"leave": Vector2(276, 556),
	},
	{
		&"fire": Vector2(168, 184), &"stomp": Vector2(396, 134), &"stride": Vector2(572, 134), &"horn": Vector2(112, 404),
		&"scan": Vector2(324, 344), &"signal": Vector2(104, 576), &"lamps": Vector2(278, 520), &"halt": Vector2(500, 306),
	},
]
## Steering by tilting leaves the other hand free, so the brakes move there.
const TILTED: Dictionary[StringName, Vector2] = {&"brake": Vector2(160, 180), &"reverse": Vector2(350, 130)}
## Middle of the stick, and of the arrows or the wheel, from the walking hand's corner.
const STICK := Vector2(262, 262)
const WHEEL := Vector2(318, 246)


## Middle (x, y) and half width (z) of every control of one kind for a picture of this size.
## `covered` are the strips that cannot be used. Used by the game, by the drawing on the controls
## page and by the tests.
static func places(kind: Kind, area: Vector2, covered: Vector4, grown: float, left_hand: bool, tilted := false) -> Dictionary[StringName, Vector3]:
	var right := area.x - covered.z
	var bottom := area.y - covered.w
	var top := covered.y
	var parts: Dictionary = PARTS[kind]
	var spots: Dictionary = PLACES[kind]
	var highest := 0.0
	for id: StringName in spots:
		highest = maxf(highest, (spots[id] as Vector2).y + (parts[id] as Part).half)
	# The upper tools stay clear of the buttons at the top edge.
	var g := minf(grown, (bottom - top - UNDER_EDGE) / highest)
	var out: Dictionary[StringName, Vector3] = {}
	for id: StringName in spots:
		var from: Vector2 = spots[id]
		var half := (parts[id] as Part).half * g
		if tilted and TILTED.has(id):
			from = TILTED[id]
			out[id] = Vector3(covered.x + from.x * g, bottom - from.y * g, half)
		else:
			out[id] = Vector3(right - from.x * g, bottom - from.y * g, half)
	var rest := WHEEL if kind == Kind.DRIVE else STICK
	out[&"stick"] = Vector3(covered.x + rest.x * g, bottom - rest.y * g, (UiTouchWheel.RADIUS if kind == Kind.DRIVE else UiTouchStick.RING) * g)
	var along := SIDE + EDGE_HALF
	for id: StringName in EDGE:
		out[id] = Vector3(right - along, top + 100.0, EDGE_HALF)
		along += EDGE_STEP
	if left_hand:
		for id: StringName in out:
			out[id].x = covered.x + right - out[id].x
	return out


## Which layout belongs to what the player is doing now.
static func wanted() -> Kind:
	if Game.mode == Game.Mode.TRIPOD:
		return Kind.MACHINE
	return Kind.DRIVE if Game.vehicles.get_driven() else Kind.FOOT
