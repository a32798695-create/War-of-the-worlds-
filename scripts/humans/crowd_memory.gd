class_name CrowdMemory
extends RefCounted
## What of the people survives when the phone closes the game: who is still in the valley, how many left and
## how many were taken, and exactly where those stand who were near the player. Everybody else finds a new
## place in their own settlement.

const REACH := 180.0
const MOST := 160
const FIELDS := 6


static func write(people: CrowdPopulation) -> Dictionary:
	var crowd := people.crowd
	var gone := PackedByteArray()
	@warning_ignore("integer_division")
	gone.resize(crowd.count / 8 + 1)
	for i in crowd.count:
		if crowd.mode[i] == CrowdState.Mode.GONE:
			gone[i >> 3] |= 1 << (i & 7)
	var near := PackedFloat32Array()
	for i in crowd.people_in(Game.get_focus_position(), REACH):
		if crowd.mode[i] > CrowdState.Mode.INSIDE and near.size() < MOST * FIELDS:
			var at := crowd.where(i)
			near.append_array([i, at.x, at.z, crowd.yaw_of(i), crowd.mode[i], crowd.fear[i]])
	return {"count": crowd.count, "gone": gone, "near": near, "evacuated": people.evacuated, "captured": people.captured, "given_up": _left(crowd)}


## Seconds until each settlement gives up, on a clock that starts anew.
static func _left(crowd: CrowdFear) -> PackedFloat64Array:
	var out := crowd.given_up.duplicate()
	for p in out.size():
		out[p] -= crowd.now
	return out


static func read(people: CrowdPopulation, state: Dictionary) -> void:
	var crowd := people.crowd
	# Another number of people lives here now: the old list says nothing about them.
	if int(state.get("count", -1)) != crowd.count:
		return
	var gone: PackedByteArray = state["gone"]
	for i in crowd.count:
		if gone[i >> 3] & (1 << (i & 7)) and crowd.mode[i] != CrowdState.Mode.GONE:
			people.take_out(i)
	var left: PackedFloat64Array = state["given_up"]
	for p in left.size():
		crowd.given_up[p] = crowd.now + left[p]
	var near: PackedFloat32Array = state["near"]
	for k in range(0, near.size(), FIELDS):
		var i := int(near[k])
		if crowd.mode[i] == CrowdState.Mode.GONE:
			continue
		crowd.put_down(i, Vector3(near[k + 1], Game.world.get_floor_height(near[k + 1], near[k + 2]), near[k + 2]), near[k + 3])
		crowd.fear[i] = near[k + 5]
	people.evacuated = state["evacuated"]
	people.captured = state["captured"]
