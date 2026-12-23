class_name HarrowModel
extends Node3D
## The visible machine: meshes, level of detail, shadows and material state.
##
## The model file holds one flat skeleton (every bone without a parent) and four
## levels of detail for the body and for each leg. Parts pick their level
## separately, so only the leg beside the player pays for full detail.

const LEVELS := 4
const PARTS: PackedStringArray = ["Leg0", "Leg1", "Leg2", "Body"]
## Bone whose position stands for the part when choosing its detail level.
const PART_BONES: PackedStringArray = ["shin_0", "shin_1", "shin_2", "bell"]

@export var hull_material: ShaderMaterial
## Distances where each part drops to levels 1, 2 and 3. The nearest level is
## the only one with a texture atlas; its relief fades out before 70 m.
@export var lod_distances := PackedFloat32Array([70.0, 250.0, 700.0])
## Finest level that casts shadows: a phone pays for every shadow pass.
@export var shadow_level := 2

var skeleton: Skeleton3D
var material: ShaderMaterial
## Its shadow where the shadow maps do not reach.
var shade: MachineShade
## The dark below its feet.
var footing: MachineFooting

var _parts: Array[Array] = []
var _shadows: Array[Array] = []
var _level := PackedInt32Array([-1, -1, -1, -1])
var _shadow := PackedInt32Array([-1, -1, -1, -1])
var _anchor := PackedInt32Array([-1, -1, -1, -1])
var _soil := 0.0


func _ready() -> void:
	setup()


## Find the meshes and give them this machine's own material. Safe to repeat.
func setup() -> void:
	if skeleton:
		return
	skeleton = find_children("*", "Skeleton3D", true, false)[0]
	material = hull_material.duplicate() as ShaderMaterial
	for p in PARTS.size():
		var levels: Array[MeshInstance3D] = []
		var casters: Array[MeshInstance3D] = []
		for l in LEVELS:
			var mesh := skeleton.get_node_or_null("%s_L%d" % [PARTS[p], l]) as MeshInstance3D
			levels.append(mesh)
			if mesh == null:
				casters.append(null)
				continue
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.layers = 1 << 3
			mesh.visible = false
			mesh.set_instance_shader_parameter(&"part", Vector4(p * 13.7, p * 4.1, 0.0, 1.0 if p == 3 else 0.0))
			var caster := MeshInstance3D.new()
			caster.name = "%s_S%d" % [PARTS[p], l]
			caster.mesh = mesh.mesh
			caster.skin = mesh.skin
			caster.material_override = material
			caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			caster.visible = false
			skeleton.add_child(caster)
			caster.skeleton = caster.get_path_to(skeleton)
			casters.append(caster)
		_parts.append(levels)
		_shadows.append(casters)
		_anchor[p] = skeleton.find_bone(PART_BONES[p])
	var simplest: Array[MeshInstance3D] = []
	for p in PARTS.size():
		simplest.append(_parts[p][LEVELS - 1])
	shade = MachineShade.new()
	shade.setup(skeleton, simplest)
	footing = MachineFooting.new()
	add_child(footing)
	set_uniform_level(0)


## Brightness of the eight furnace slits, 0 cold .. 1 working .. 2 flaring.
func set_slits(levels: PackedFloat32Array) -> void:
	material.set_shader_parameter(&"slit_a", Vector4(levels[0], levels[1], levels[2], levels[3]))
	material.set_shader_parameter(&"slit_b", Vector4(levels[4], levels[5], levels[6], levels[7]))


## x emitter core, y resonator rings, z lamp a, w lamp b.
func set_heat(heat: Vector4) -> void:
	material.set_shader_parameter(&"heat", heat)


## 0 clean .. 1 buried under fresh earth.
func set_soil(amount: float) -> void:
	_soil = amount
	material.set_shader_parameter(&"soil_cover", amount)


## Walking shakes the earth off little by little.
func shed_soil(amount: float) -> void:
	if _soil > 0.0:
		set_soil(maxf(_soil - amount, 0.0))


## Pick levels from the viewer position. detail > 1 keeps detail for longer.
func update_lod(eye: Vector3, detail := 1.0) -> void:
	var local := skeleton.global_transform.affine_inverse() * eye
	for p in PARTS.size():
		var distance := 0.0
		if _anchor[p] >= 0:
			var at := skeleton.get_bone_global_pose(_anchor[p]).origin
			# Legs are long: measure to the nearest point of the shin's height.
			if p < 3:
				at.y = clampf(local.y, 0.0, at.y)
			distance = local.distance_to(at)
		_set_level(p, _pick(distance / detail, _level[p]))


func set_uniform_level(level: int) -> void:
	for p in PARTS.size():
		_set_level(p, level)


func _pick(distance: float, current: int) -> int:
	for l in lod_distances.size():
		# Ten per cent of hysteresis stops parts from flickering at a border.
		var limit := lod_distances[l] * (1.1 if current == l else 1.0)
		if distance < limit:
			return l
	return LEVELS - 1


func _set_level(p: int, level: int) -> void:
	if _level[p] == level:
		return
	_level[p] = level
	for l in LEVELS:
		var mesh: MeshInstance3D = _parts[p][l]
		if mesh:
			mesh.visible = l == level
	# Shadows never need more than the simplified levels.
	var caster := clampi(level + 1, shadow_level, LEVELS - 1)
	if _shadow[p] != caster:
		_shadow[p] = caster
		for l in LEVELS:
			var mesh: MeshInstance3D = _shadows[p][l]
			if mesh:
				mesh.visible = l == caster
