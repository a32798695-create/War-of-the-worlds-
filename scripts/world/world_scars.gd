class_name WorldScars
extends RefCounted
## Everything the invasion does to the ground: open holes, craters, footprints, burns.
##
## Craters are analytic (the same formula runs in world_common.gdshaderinc). Footprints
## and burns are painted into 64 m tiles of a small map that wraps around the focus; the
## tiles are kept for the whole session, so marks are still there when you come back.

signal ground_changed(position: Vector3, radius: float)

const MAX_SCARS := 12
const HOLES: Array[StringName] = [&"ground_hole_a", &"ground_hole_b", &"ground_hole_c", &"ground_hole_d"]
## Impact map: layers x TILE_PIXELS squared, half a metre per pixel.
const TILE := 64.0
const TILE_PIXELS := 128
const SIDE := 8
## How deep a full footprint sinks.
const PRESS := 0.45

class Scar:
	var id := 0
	var center := Vector2.ZERO
	var radius := 1.0
	var depth := 0.0
	var rim := 0.0
	var burn := 0.0
	var hole := -1

var materials: WorldMaterials
var scars: Array[Scar] = []
var impact_texture: Texture2DArray

var _next_id := 1
var _retired: Array = []
var _lock := Mutex.new()
var _marks: Dictionary[int, PackedByteArray] = {}
var _layer_key := PackedInt32Array()
var _layer_blank: Array[bool] = []
var _origin := Vector2i(1 << 20, 0)
var _dirty: Dictionary[int, bool] = {}
var _blank: Image


func setup(p_materials: WorldMaterials) -> void:
	materials = p_materials
	_blank = Image.create_empty(TILE_PIXELS, TILE_PIXELS, false, Image.FORMAT_RG8)
	var layers: Array[Image] = []
	for i in SIDE * SIDE:
		layers.append(_blank)
		_layer_key.append(-1)
		_layer_blank.append(true)
	impact_texture = Texture2DArray.new()
	impact_texture.create_from_images(layers)
	materials.broadcast(&"impact_map", impact_texture)
	for hole in HOLES:
		RenderingServer.global_shader_parameter_set(hole, Vector4.ZERO)
	_publish()


# --- Craters --------------------------------------------------------------------------------

## Height change at t radii from the centre of a crater.
static func profile(t: float, depth: float, rim: float) -> float:
	if t < 1.0:
		var k := t * t
		return lerpf(-depth, rim, k * k * (3.0 - 2.0 * k) * 0.6 + k * 0.4)
	var f := clampf((1.6 - t) / 0.6, 0.0, 1.0)
	return rim * f * f


func height(x: float, z: float) -> float:
	var y := 0.0
	for scar in scars:
		var dx := x - scar.center.x
		var dz := z - scar.center.y
		var reach := scar.radius * 1.6
		var d := dx * dx + dz * dz
		if d < reach * reach:
			y += profile(sqrt(d) / scar.radius, scar.depth, scar.rim)
	return y


func open_hole(center: Vector3, radius: float) -> int:
	var used := {}
	for scar in scars:
		if scar.hole >= 0:
			used[scar.hole] = true
	for slot in HOLES.size():
		if used.has(slot):
			continue
		var scar := Scar.new()
		scar.id = _next_id
		_next_id += 1
		scar.center = Vector2(center.x, center.z)
		scar.radius = maxf(radius, 0.5)
		scar.hole = slot
		_append(scar)
		_publish()
		ground_changed.emit(center, scar.radius * 1.6)
		return scar.id
	return -1


## The holes that are open now: x, z, radius.
func open_holes() -> PackedVector3Array:
	var out := PackedVector3Array()
	for scar in scars:
		if scar.hole >= 0:
			out.append(Vector3(scar.center.x, scar.center.y, scar.radius))
	return out


func shape_hole(id: int, depth: float, rim: float) -> void:
	for scar in scars:
		if scar.id == id:
			scar.depth = depth
			scar.rim = rim
			_publish()
			ground_changed.emit(Vector3(scar.center.x, 0, scar.center.y), scar.radius * 1.6)
			return


func close_hole(id: int) -> void:
	for scar in scars:
		if scar.id == id and scar.hole >= 0:
			RenderingServer.global_shader_parameter_set(HOLES[scar.hole], Vector4.ZERO)
			scar.hole = -1
			scar.burn = 1.0
			_publish()
			ground_changed.emit(Vector3(scar.center.x, 0, scar.center.y), scar.radius * 1.6)
			return


## A lasting crater without an opening phase.
func add_crater(center: Vector3, radius: float, depth: float, rim: float, burn: float) -> void:
	var scar := Scar.new()
	scar.id = _next_id
	_next_id += 1
	scar.center = Vector2(center.x, center.z)
	scar.radius = radius
	scar.depth = depth
	scar.rim = rim
	scar.burn = burn
	_append(scar)
	_publish()
	ground_changed.emit(center, radius * 1.6)


func _append(scar: Scar) -> void:
	# Workers may be reading the list, so it is replaced rather than changed.
	var next := scars.duplicate()
	if next.size() >= MAX_SCARS:
		# The smallest closed crater makes room.
		var weakest := -1
		for i in next.size():
			if next[i].hole < 0 and (weakest < 0 or next[i].radius < next[weakest].radius):
				weakest = i
		if weakest >= 0:
			next.remove_at(weakest)
	next.append(scar)
	_retired.append(scars)
	scars = next


func _publish() -> void:
	var shape := PackedVector4Array()
	var info := PackedVector4Array()
	for i in MAX_SCARS:
		if i < scars.size():
			var s := scars[i]
			shape.append(Vector4(s.center.x, s.center.y, s.radius, s.depth))
			info.append(Vector4(s.rim, s.burn, 0, 0))
			if s.hole >= 0:
				RenderingServer.global_shader_parameter_set(HOLES[s.hole], Vector4(s.center.x, s.center.y, s.radius, s.depth))
		else:
			shape.append(Vector4.ZERO)
			info.append(Vector4.ZERO)
	materials.broadcast(&"scar_shape", shape)
	materials.broadcast(&"scar_info", info)
	materials.broadcast(&"scar_count", scars.size())


# --- Footprints and burns ----------------------------------------------------------------------

## Paints a soft round mark. burn blackens, press sinks the ground; both 0..1.
func stamp(position: Vector3, radius: float, burn: float, press: float) -> void:
	if _marks.is_empty():
		materials.broadcast(&"impact_used", true)
	var pixel := TILE / TILE_PIXELS
	var x0 := floori((position.x - radius) / pixel)
	var x1 := floori((position.x + radius) / pixel)
	var z0 := floori((position.z - radius) / pixel)
	var z1 := floori((position.z + radius) / pixel)
	for tz in range(floori(z0 / float(TILE_PIXELS)), floori(z1 / float(TILE_PIXELS)) + 1):
		for tx in range(floori(x0 / float(TILE_PIXELS)), floori(x1 / float(TILE_PIXELS)) + 1):
			var key := _key(tx, tz)
			var data: PackedByteArray = _marks.get(key, PackedByteArray())
			if data.is_empty():
				data.resize(TILE_PIXELS * TILE_PIXELS * 2)
			var ox := tx * TILE_PIXELS
			var oz := tz * TILE_PIXELS
			for r in range(maxi(z0 - oz, 0), mini(z1 - oz, TILE_PIXELS - 1) + 1):
				var dz := ((r + oz) + 0.5) * pixel - position.z
				for c in range(maxi(x0 - ox, 0), mini(x1 - ox, TILE_PIXELS - 1) + 1):
					var dx := ((c + ox) + 0.5) * pixel - position.x
					var t := sqrt(dx * dx + dz * dz) / radius
					if t >= 1.0:
						continue
					var i := (r * TILE_PIXELS + c) * 2
					var soft := smoothstep(1.0, 0.35, t)
					if burn > 0.0:
						data[i] = maxi(data[i], int(255.0 * minf(burn * soft, 1.0)))
					if press > 0.0:
						data[i + 1] = maxi(data[i + 1], int(255.0 * minf(press * smoothstep(1.0, 0.82, t), 1.0)))
			_lock.lock()
			_marks[key] = data
			_lock.unlock()
			_dirty[key] = true
	if press > 0.0:
		ground_changed.emit(position, radius)


## How far the ground is pressed down at a point, in metres.
func press_at(x: float, z: float) -> float:
	return _mark(x, z, 1) * PRESS


## How badly a point is burnt, 0..1.
func burn_at(x: float, z: float) -> float:
	return _mark(x, z, 0)


func _mark(x: float, z: float, channel: int) -> float:
	if _marks.is_empty():
		return 0.0
	var tx := floori(x / TILE)
	var tz := floori(z / TILE)
	_lock.lock()
	var data: PackedByteArray = _marks.get(_key(tx, tz), PackedByteArray())
	_lock.unlock()
	if data.is_empty():
		return 0.0
	var c := clampi(int((x - tx * TILE) * TILE_PIXELS / TILE), 0, TILE_PIXELS - 1)
	var r := clampi(int((z - tz * TILE) * TILE_PIXELS / TILE), 0, TILE_PIXELS - 1)
	return data[(r * TILE_PIXELS + c) * 2 + channel] / 255.0


## Keeps the map centred on the focus. Uploads at most a few small layers per call.
func follow(focus: Vector3) -> void:
	var origin := Vector2i(roundi(focus.x / TILE) - SIDE / 2, roundi(focus.z / TILE) - SIDE / 2)
	if origin == _origin and _dirty.is_empty():
		return
	var budget := 3
	var complete := true
	for r in SIDE:
		for c in SIDE:
			var tx := origin.x + c
			var tz := origin.y + r
			var layer := posmod(tz, SIDE) * SIDE + posmod(tx, SIDE)
			var key := _key(tx, tz)
			if _layer_key[layer] == key and not _dirty.has(key):
				continue
			if _marks.has(key):
				if budget == 0:
					complete = false
					continue
				budget -= 1
				impact_texture.update_layer(Image.create_from_data(TILE_PIXELS, TILE_PIXELS, false, Image.FORMAT_RG8, _marks[key]), layer)
				_layer_blank[layer] = false
			elif not _layer_blank[layer]:
				impact_texture.update_layer(_blank, layer)
				_layer_blank[layer] = true
			_layer_key[layer] = key
			_dirty.erase(key)
	if complete:
		_origin = origin
		_dirty.clear()


func _key(tx: int, tz: int) -> int:
	return (tz + 4096) << 16 | (tx + 4096)
