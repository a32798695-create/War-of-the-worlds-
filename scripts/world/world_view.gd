class_name WorldView
extends RefCounted
## Where the picture is taken from: a snapshot that worker threads read while they gather
## what to draw. The sides are opened wider than the camera's, so that the gathered set is
## still good when the camera has turned on by the time it appears.

var eye := Vector3.ZERO
## Outward normals of the four sides of the view.
var _right := Vector3.ZERO
var _left := Vector3.ZERO
var _up := Vector3.ZERO
var _down := Vector3.ZERO


## margin in degrees on every side.
func aim(camera: Camera3D, at: Vector3, margin: float) -> void:
	eye = at
	if camera == null or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		_right = Vector3.ZERO
		_left = Vector3.ZERO
		_up = Vector3.ZERO
		_down = Vector3.ZERO
		return
	var size := camera.get_viewport().get_visible_rect().size
	var ratio := size.x / maxf(size.y, 1.0)
	var half := deg_to_rad(camera.fov * 0.5)
	var across := half if camera.keep_aspect == Camera3D.KEEP_WIDTH else atan(tan(half) * ratio)
	var tall := atan(tan(half) / ratio) if camera.keep_aspect == Camera3D.KEEP_WIDTH else half
	across = minf(across + deg_to_rad(margin), 1.55)
	tall = minf(tall + deg_to_rad(margin), 1.55)
	var turn := camera.global_basis.orthonormalized()
	var ahead := -turn.z
	_right = turn.x * cos(across) - ahead * sin(across)
	_left = -turn.x * cos(across) - ahead * sin(across)
	_up = turn.y * cos(tall) - ahead * sin(tall)
	_down = -turn.y * cos(tall) - ahead * sin(tall)


## Whether any of a ball may be in the picture.
func sees(center: Vector3, radius: float) -> bool:
	var d := center - eye
	return d.dot(_right) < radius and d.dot(_left) < radius and d.dot(_down) < radius and d.dot(_up) < radius
