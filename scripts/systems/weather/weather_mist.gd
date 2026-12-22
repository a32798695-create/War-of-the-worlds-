class_name WeatherMist
extends Node3D
## Mist in the hollows. It needs still air: it gathers at dawn, after rain and in
## the silence at the end of the wait, and wind tears it away.
##
## Phones draw it as drifting banks. The higher presets lay a sheet over the whole
## picture that reads its depth.

const THICKNESS := Vector2(13.0, 34.0)
## The shader places this many banks, six to a row.
const BANKS := 36
## Ground heights remembered to find the valley floor around the player.
const SAMPLES := 48
const SEARCH := 900.0

@export var sheet: MeshInstance3D
@export var banks: MultiMeshInstance3D

var amount := 0.0

var _drawn: GeometryInstance3D
var _heights := PackedFloat32Array()
var _next := 0
var _floor := 0.0
var _found := false


func _ready() -> void:
	banks.multimesh.instance_count = BANKS
	for i in BANKS:
		banks.multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	apply_settings()


func apply_settings() -> void:
	_drawn = sheet if Settings.may_read_picture() else banks
	(banks if _drawn == sheet else sheet).visible = false


## `wanted` is the mist of the current look, 0..1.
func update(delta: float, wanted: float, storm: WeatherStorm, light: WeatherLighting, wind: float, hours: float, drift: Vector2, eye: Vector3) -> void:
	_find_floor(eye, delta)
	var still := 1.0 - smoothstep(0.22, 0.65, wind)
	var dawn := smoothstep(3.0, 5.6, hours) * (1.0 - smoothstep(7.6, 10.0, hours))
	var evening := 0.4 * smoothstep(18.6, 21.0, hours)
	var goal := clampf(wanted + (0.34 * dawn + evening * 0.34) * still + 0.45 * storm.hush * still, 0.0, 1.0)
	amount = goal if not _found else lerpf(amount, goal, 1.0 - exp(-delta * 0.5))
	_drawn.visible = amount > 0.01
	if not _drawn.visible:
		return
	var material := _drawn.material_override as ShaderMaterial
	material.set_shader_parameter(&"density", 0.017 * amount * amount + 0.0016 * amount)
	material.set_shader_parameter(&"thickness", lerpf(THICKNESS.x, THICKNESS.y, amount))
	material.set_shader_parameter(&"floor_height", _floor)
	material.set_shader_parameter(&"drift", drift * 0.35)
	var air := light.air_light * 0.95 + light.ambient_low * 0.3
	material.set_shader_parameter(&"light", Vector3(air.r, air.g, air.b))
	material.set_shader_parameter(&"beam", Vector3(light.beam.r, light.beam.g, light.beam.b))
	material.set_shader_parameter(&"beam_direction", light.beam_direction)


## One height per frame around the eye; the mist rests on the lowest quarter.
func _find_floor(eye: Vector3, delta: float) -> void:
	var count := 1 if _heights.size() >= SAMPLES else SAMPLES
	for i in count:
		var spread := sqrt(float(_next % SAMPLES) / SAMPLES) * SEARCH
		var at := Vector2(eye.x, eye.z) + Vector2.from_angle(_next * 2.39996) * spread
		var height := Game.world.get_height(at.x, at.y)
		var water := Game.world.get_water_height(at.x, at.y)
		height = maxf(height, water)
		if _heights.size() < SAMPLES:
			_heights.append(height)
		else:
			_heights[_next % SAMPLES] = height
		_next += 1
	if _next % 12 != 0 and _found:
		return
	var sorted := _heights.duplicate()
	sorted.sort()
	var low := sorted[SAMPLES / 4]
	_floor = lerpf(_floor, low, minf(delta * 12.0 * 0.25, 1.0)) if _found else low
	_found = true
