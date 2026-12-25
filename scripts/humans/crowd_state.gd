class_name CrowdState
extends RefCounted
## The people as packed arrays: where each one is and goes, when they decide next, who is near.
## Everybody moves along short straight stretches that are written once and read by the crowd's
## shader as they are, so nothing has to be done for a person between two decisions.

enum Mode { GONE, INSIDE, STAND, WALK, SIT, CHAT, WORK, WATCH, FLEE, HIDE, COWER, LEAVE, FALL }

## Floats of one record, see shaders/humans/crowd.gdshader.
const REC := 20
const X0 := 0
const YAW0 := 3
const X1 := 4
const YAW1 := 7
const T0 := 8
const SPAN := 9
const WHO := 10
const CLIPS := 11
const OFF_A := 12
const RATE_A := 13
const OFF_B := 14
const RATE_B := 15
const BLEND := 16
const TURN := 17
const LIFT := 18
## How much less of the sky's light than outside reaches somebody: 0 in the open.
const DIM := 19
const CLIP_STRIDE := 64

## Fine cells of the map for neighbour queries, and coarse ones for counting.
const CELL := 32.0
const SIDE := 256
const COARSE := 4
const COARSE_SIDE := 64
const ORIGIN := -4096.0

## Decisions are filed by time in a ring of slots.
const TICK := 0.05
const SLOTS := 1024

var count := 0
var now := 0.0
## The camera and where it looks; INF while there is none. Only small courtesies to the eye depend on it.
var eye := Vector3.INF
var gaze := Vector3.FORWARD
var record := PackedFloat32Array()
var mode := PackedByteArray()
## 1: somebody inside a house whose rooms are set up, and there they can be seen (see CrowdRooms).
var room := PackedByteArray()
## Settlement a person belongs to.
var home := PackedInt32Array()
var cell_of := PackedInt32Array()
var cell_head := PackedInt32Array()
var cell_next := PackedInt32Array()
var cell_prev := PackedInt32Array()
var coarse_count := PackedInt32Array()
## Clip data of the cast: seconds per round and metres per round.
var clip_seconds := PackedFloat32Array()
var clip_way := PackedFloat32Array()
## 1: a gesture that is played from its first picture, and only one time.
var clip_once := PackedByteArray()
## Size of a person: how much longer their steps are than the captured ones.
var stride := PackedFloat32Array()

var _slot_head := PackedInt32Array()
var _slot_next := PackedInt32Array()
var _slot_prev := PackedInt32Array()
var _slot_of := PackedInt32Array()
var _tick := 0


func setup(people: int, clips: PackedVector4Array) -> void:
	count = people
	record.resize(people * REC)
	for i in people:
		record[i * REC + WHO] = i
		record[i * REC + SPAN] = 0.1
	mode.resize(people)
	room.resize(people)
	for list: PackedInt32Array in [home, cell_of, cell_next, cell_prev, _slot_next, _slot_prev, _slot_of]:
		list.resize(people)
		list.fill(-1)
	stride.resize(people)
	stride.fill(1.0)
	cell_head.resize(SIDE * SIDE)
	cell_head.fill(-1)
	coarse_count.resize(COARSE_SIDE * COARSE_SIDE)
	_slot_head.resize(SLOTS)
	_slot_head.fill(-1)
	for clip in clips:
		clip_seconds.append(clip.z)
		clip_way.append(clip.w)
	clip_once.resize(clips.size())


static func cell_at(x: float, z: float) -> int:
	return clampi(int((x - ORIGIN) / CELL), 0, SIDE - 1) * SIDE + clampi(int((z - ORIGIN) / CELL), 0, SIDE - 1)


# -- time -----------------------------------------------------------------------------------

## Decide again in `seconds`.
func wake_in(i: int, seconds: float) -> void:
	_unfile(i)
	var slot := (_tick + clampi(int(seconds / TICK), 1, SLOTS - 2)) % SLOTS
	var first := _slot_head[slot]
	_slot_of[i] = slot
	_slot_next[i] = first
	_slot_prev[i] = -1
	if first >= 0:
		_slot_prev[first] = i
	_slot_head[slot] = i


func sleep(i: int) -> void:
	_unfile(i)


func _unfile(i: int) -> void:
	var slot := _slot_of[i]
	if slot < 0:
		return
	var next := _slot_next[i]
	var prev := _slot_prev[i]
	if prev >= 0:
		_slot_next[prev] = next
	else:
		_slot_head[slot] = next
	if next >= 0:
		_slot_prev[next] = prev
	_slot_of[i] = -1


## Moves the clock and lets at most `limit` people decide. Who does not get a turn is asked next time.
func advance(delta: float, limit: int) -> void:
	now += delta
	var target := int(now / TICK)
	while _tick < target:
		var slot := _tick % SLOTS
		var i := _slot_head[slot]
		while i >= 0:
			if limit <= 0:
				return
			_unfile(i)
			decide(i)
			limit -= 1
			i = _slot_head[slot]
		_tick += 1


## Steps of the clock for which somebody still waits for a turn.
func ticks_behind() -> int:
	return int(now / TICK) - _tick


## What a person does next. Behaviour lives in the classes built on this one.
func decide(_i: int) -> void:
	pass


# -- places ---------------------------------------------------------------------------------

func where(i: int) -> Vector3:
	var k := i * REC
	var f := clampf((now - record[k + T0]) / record[k + SPAN], 0.0, 1.0)
	var x := record[k]
	var y := record[k + 1]
	var z := record[k + 2]
	return Vector3(x + (record[k + 4] - x) * f, y + (record[k + 5] - y) * f, z + (record[k + 6] - z) * f)


func yaw_of(i: int) -> float:
	var k := i * REC
	var span := record[k + SPAN]
	return lerpf(record[k + YAW0], record[k + YAW1], smoothstep(0.0, 1.0, (now - record[k + T0]) / clampf(span, 0.05, 0.5)))


func target_of(i: int) -> Vector3:
	var k := i * REC
	return Vector3(record[k + 4], record[k + 5], record[k + 6])


## Seconds until the present stretch ends.
func left_of(i: int) -> float:
	var k := i * REC
	return record[k + T0] + record[k + SPAN] - now


func speed_of(i: int) -> float:
	var k := i * REC
	if now > record[k + T0] + record[k + SPAN]:
		return 0.0
	return Vector2(record[k + 4] - record[k], record[k + 6] - record[k + 2]).length() / record[k + SPAN]


## Put somebody somewhere without a way in between.
func place(i: int, at: Vector3, yaw: float) -> void:
	var k := i * REC
	record[k] = at.x
	record[k + 1] = at.y
	record[k + 2] = at.z
	record[k + YAW0] = yaw
	record[k + 4] = at.x
	record[k + 5] = at.y
	record[k + 6] = at.z
	record[k + YAW1] = yaw
	record[k + T0] = now
	record[k + SPAN] = 0.1
	_move_cell(i, cell_at(at.x, at.z))


## Start a straight stretch from here to `to`. Returns how long it takes.
func go(i: int, to: Vector3, speed: float, clip: int) -> float:
	var k := i * REC
	var from := where(i)
	var yaw := yaw_of(i)
	var dx := to.x - from.x
	var dz := to.z - from.z
	var way := sqrt(dx * dx + dz * dz)
	var span := maxf(way / speed, 0.05)
	record[k] = from.x
	record[k + 1] = from.y
	record[k + 2] = from.z
	record[k + YAW0] = yaw
	record[k + 4] = to.x
	record[k + 5] = to.y
	record[k + 6] = to.z
	record[k + YAW1] = yaw + angle_difference(yaw, atan2(-dx, -dz)) if way > 0.05 else yaw
	record[k + T0] = now
	record[k + SPAN] = span
	play(i, clip, speed / (clip_way[clip] * stride[i]))
	_move_cell(i, cell_at(to.x, to.z))
	return span


## Stay here and turn to `yaw`. rate: rounds per second of the clip, 0 for its own pace.
func stay(i: int, yaw: float, clip: int, pace := 1.0) -> void:
	var k := i * REC
	var at := where(i)
	var old := yaw_of(i)
	record[k] = at.x
	record[k + 1] = at.y
	record[k + 2] = at.z
	record[k + YAW0] = old
	record[k + 4] = at.x
	record[k + 5] = at.y
	record[k + 6] = at.z
	record[k + YAW1] = old + angle_difference(old, yaw)
	record[k + T0] = now
	record[k + SPAN] = 0.5
	play(i, clip, pace / clip_seconds[clip])


## Change or keep the clip. Steps stay in step when one gait follows another.
func play(i: int, clip: int, rate: float) -> void:
	var k := i * REC
	var pair := int(record[k + CLIPS])
	var old := pair / CLIP_STRIDE
	var phase := record[k + OFF_B] + now * record[k + RATE_B]
	if clip != old:
		record[k + OFF_A] = record[k + OFF_B]
		record[k + RATE_A] = record[k + RATE_B]
		record[k + CLIPS] = old + clip * CLIP_STRIDE
		record[k + BLEND] = now
		if clip_way[clip] <= 0.0 or clip_way[old] <= 0.0:
			phase = start_phase(i, clip)
	phase = fposmod(phase, 1.0)
	record[k + OFF_B] = phase - now * rate
	record[k + RATE_B] = rate


## Where in a clip somebody starts, so that neighbours never move together.
func start_phase(i: int, clip: int) -> float:
	if clip_once[clip] == 1:
		return 0.0
	return fposmod(i * 0.618034 + clip * 0.37 + now * 0.013, 1.0) if clip_way[clip] <= 0.0 else fposmod(i * 0.618034, 1.0)


func clip_of(i: int) -> int:
	return int(record[i * REC + CLIPS]) / CLIP_STRIDE


func phase_of(i: int) -> float:
	var k := i * REC
	return fposmod(record[k + OFF_B] + now * record[k + RATE_B], 1.0)


# -- neighbours -----------------------------------------------------------------------------

func _move_cell(i: int, cell: int) -> void:
	var old := cell_of[i]
	if old == cell:
		return
	leave_map(i)
	var first := cell_head[cell]
	cell_of[i] = cell
	cell_next[i] = first
	cell_prev[i] = -1
	if first >= 0:
		cell_prev[first] = i
	cell_head[cell] = i
	@warning_ignore("integer_division")
	coarse_count[(cell / SIDE / COARSE) * COARSE_SIDE + (cell % SIDE) / COARSE] += 1


## Could somebody at this place be watched from close by?
func is_seen(at: Vector3, reach: float) -> bool:
	if eye == Vector3.INF:
		return false
	var to := at - eye
	var far := to.length()
	return far < 6.0 or far < reach and to.dot(gaze) > far * 0.3


## Take somebody out of the neighbour lists.
func leave_map(i: int) -> void:
	var cell := cell_of[i]
	if cell < 0:
		return
	var next := cell_next[i]
	var prev := cell_prev[i]
	if prev >= 0:
		cell_next[prev] = next
	else:
		cell_head[cell] = next
	if next >= 0:
		cell_prev[next] = prev
	cell_of[i] = -1
	@warning_ignore("integer_division")
	coarse_count[(cell / SIDE / COARSE) * COARSE_SIDE + (cell % SIDE) / COARSE] -= 1


## Cells that a circle touches.
static func cells_in(x: float, z: float, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var ax := clampi(int((x - radius - ORIGIN) / CELL), 0, SIDE - 1)
	var bx := clampi(int((x + radius - ORIGIN) / CELL), 0, SIDE - 1)
	var az := clampi(int((z - radius - ORIGIN) / CELL), 0, SIDE - 1)
	var bz := clampi(int((z + radius - ORIGIN) / CELL), 0, SIDE - 1)
	for cx in range(ax, bx + 1):
		for cz in range(az, bz + 1):
			out.append(cx * SIDE + cz)
	return out


## Everybody within a circle who is on the map (also those inside a house). Asked some hundred times a second, so
## it works out by itself what where() says.
func people_in(at: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var limit := radius * radius
	var rows := record
	var next := cell_next
	var x := at.x
	var z := at.z
	# Somebody on a long stretch is filed under its end, at most half a cell away from where they are.
	for cell in cells_in(x, z, radius + 14.0):
		var i := cell_head[cell]
		while i >= 0:
			var k := i * REC
			var f := clampf((now - rows[k + T0]) / rows[k + SPAN], 0.0, 1.0)
			var from_x := rows[k]
			var from_z := rows[k + 2]
			var dx := from_x + (rows[k + 4] - from_x) * f - x
			var dz := from_z + (rows[k + 6] - from_z) * f - z
			if dx * dx + dz * dz <= limit:
				out.append(i)
			i = next[i]
	return out
