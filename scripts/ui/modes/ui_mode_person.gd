class_name UiModePerson
extends Node3D
## Somebody in the street on the card of the human mode: one of the valley's own people, made
## from CivCast without the crowd around them. Stands between the feet, looks to -Z.

## Seconds to pass from one movement to the next.
const BLEND := 0.8
## A hand that hangs loosely, see CivAvatar.HANDS.
const LOOSE := Vector4(0.0, 0.0, 0.0, 0.06)

@export var cast: CivCast
@export var body_material: ShaderMaterial
@export var head_material: ShaderMaterial
@export var hair_material: ShaderMaterial
@export var outfit: StringName = &"wax_jacket"
@export var head: StringName = &"tom"
## Colours of the zones of CrowdLooks: as painted, top, under, legs, shoes, skin, hair, hat, accent.
@export var colors := PackedColorArray()
## What they do, one after the other.
@export var clips: Array[StringName] = [&"look_up", &"idle", &"look_up", &"look_around"]

var _motion := AnimationPlayer.new()
var _next := 0
var _left := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var skeleton := cast.make_skeleton()
	skeleton.name = "Skeleton3D"
	add_child(skeleton)
	var skin := cast.make_skin()
	var body := maxi(cast.body_names.find(outfit), 0)
	var face := maxi(cast.head_names.find(head), 0)
	var row := Image.create_empty(CrowdLooks.ZONES, 1, false, Image.FORMAT_RGBA8)
	for i in CrowdLooks.ZONES:
		row.set_pixel(i, 0, colors[i] if i < colors.size() else CrowdLooks.NEUTRAL)
	var palette := ImageTexture.create_from_image(row)
	_dress(skeleton, skin, cast.body_meshes[body * CivCast.LEVELS], cast.body_shades[body], body_material, palette)
	_dress(skeleton, skin, cast.head_meshes[face * CivCast.LEVELS], cast.head_shades[face], head_material, palette)
	_dress(skeleton, skin, cast.hair_meshes[face * CivCast.LEVELS], null, hair_material, palette)
	add_child(_motion)
	_motion.add_animation_library(&"", cast.library)
	_go_on()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_go_on()


## A part, and the plain shape that throws its shadow.
func _dress(skeleton: Skeleton3D, skin: Skin, mesh: Mesh, shade: Mesh, material: ShaderMaterial, palette: Texture2D) -> void:
	for which: Mesh in [mesh, shade]:
		if which == null or which.get_surface_count() == 0:
			continue
		var part := MeshInstance3D.new()
		part.mesh = which
		part.skin = skin
		skeleton.add_child(part)
		part.skeleton = NodePath("..")
		if which == shade:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			continue
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_override = material.duplicate() as ShaderMaterial
		(part.material_override as ShaderMaterial).set_shader_parameter(&"people_palette", palette)
		part.set_instance_shader_parameter(&"civ_face", LOOSE)


func _go_on() -> void:
	_motion.play(clips[_next], BLEND)
	_left = _motion.get_animation(clips[_next]).length
	_next = (_next + 1) % clips.size()
