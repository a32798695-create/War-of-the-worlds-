class_name UiScanMarks
extends Control
## What the machine felt with its scan: a mark over every group of people it found, with their number,
## for as long as the scan is known. They fade with distance and as the memory of them grows old.

const LASTS := 12.0
const GROUPS := 24
const RISES := 3.0

var _clock := INF
var _groups: Array[Dictionary] = []
var _strength := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	Events.machine_scanned.connect(_on_scanned)


func _on_scanned(machine: Node3D, at: Vector3, radius: float, _found: int) -> void:
	var player := Game.player as MachinePlayer
	if player == null or player.get_machine() != machine:
		return
	_clock = 0.0
	_groups.clear()
	for group in Game.population.get_hotspots(GROUPS):
		var place: Vector3 = group.position
		if Vector2(place.x - at.x, place.z - at.z).length() <= radius:
			_groups.append(group)


func update(delta: float) -> void:
	if _clock > LASTS:
		visible = false
		return
	visible = true
	_clock += delta
	_strength = smoothstep(0.0, 0.6, _clock) * (1.0 - smoothstep(LASTS - 3.0, LASTS, _clock))
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var glass := size / Vector2(get_viewport().get_visible_rect().size)
	for group in _groups:
		var place: Vector3 = group.position
		var count: int = group.count
		var above := place + Vector3.UP * RISES
		if camera.is_position_behind(above):
			continue
		var at := camera.unproject_position(above) * glass
		var far := camera.global_position.distance_to(place)
		var tint := UiStyle.color(&"cold", _strength * lerpf(1.0, 0.45, clampf(far / 400.0, 0.0, 1.0)))
		var half := lerpf(17.0, 9.0, clampf(far / 400.0, 0.0, 1.0))
		draw_polyline(PackedVector2Array([at + Vector2(-half, -half), at, at + Vector2(half, -half)]), UiStyle.color(&"ink", tint.a * 0.5), 8.0, true)
		draw_polyline(PackedVector2Array([at + Vector2(-half, -half), at, at + Vector2(half, -half)]), tint, 4.0, true)
		if count > 1:
			UiStyle.draw_text(self, &"small", at + Vector2(-60, -half - 22.0), str(count), tint, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
