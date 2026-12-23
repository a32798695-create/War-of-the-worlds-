class_name CivCast
extends Resource
## Everybody who can live in the valley: heads and outfits that share one skeleton, the crowd's
## shared figures, and the motion table. Made by tools/humans/build_resources.gd, never by hand.

## Detail levels of `body_meshes`, `head_meshes` and `hair_meshes`: two in a row per person part.
const LEVELS := 2

@export var bone_names := PackedStringArray()
@export var bone_parents := PackedInt32Array()
## Place of every joint relative to its parent; rest turns are all zero.
@export var bone_offsets := PackedVector3Array()
@export var eye := Vector3(0.0, 1.61, -0.14)

@export var body_names := PackedStringArray()
@export var body_meshes: Array[ArrayMesh] = []
@export var body_shades: Array[ArrayMesh] = []
## Who can wear an outfit or a head: 1 women, 2 men, 3 both.
@export var body_fits := PackedInt32Array()
## Where an outfit belongs ("" anywhere, "works", "farm", "shop").
@export var body_work := PackedStringArray()
@export var body_share := PackedFloat32Array()
## Colours to choose from: per outfit a dictionary zone name -> PackedColorArray.
@export var body_colors: Array[Dictionary] = []

@export var head_names := PackedStringArray()
@export var head_meshes: Array[ArrayMesh] = []
@export var hair_meshes: Array[ArrayMesh] = []
@export var head_shades: Array[ArrayMesh] = []
@export var head_fits := PackedInt32Array()
## Heads that belong to a kind of work, like those with a hard hat.
@export var head_work := PackedStringArray()
@export var head_ages := PackedFloat32Array()
@export var head_races := PackedStringArray()
@export var head_colors: Array[Dictionary] = []

## The crowd's figures: point meshes of three detail levels, and the picture that places their points.
@export var figures: Array[ArrayMesh] = []
@export var shapes: Image
## Bone matrices of all clips, one row per frame, three texels per bone.
@export var motion: Image
@export var clip_names := PackedStringArray()
## First row, frames, seconds, metres per round (0: stands).
@export var clip_table := PackedVector4Array()
## Shape of the hands in each clip: 0 at rest, 1 closed, 2 pointing, 3 flat.
@export var clip_hands := PackedByteArray()
## 1 for clips that repeat.
@export var clip_loops := PackedByteArray()
@export var library: AnimationLibrary


func clip(clip_name: StringName) -> int:
	return clip_names.find(clip_name)


func fits(sex: int, table: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in table.size():
		if table[i] & sex:
			out.append(i)
	return out


## A fresh skeleton in rest pose.
func make_skeleton() -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	for i in bone_names.size():
		skeleton.add_bone(bone_names[i])
		if bone_parents[i] >= 0:
			skeleton.set_bone_parent(i, bone_parents[i])
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, bone_offsets[i]))
	skeleton.reset_bone_poses()
	return skeleton


## Binds shared by all meshes: bones do not turn in rest, so only the place counts.
func make_skin() -> Skin:
	var skin := Skin.new()
	var places := PackedVector3Array()
	places.resize(bone_offsets.size())
	for i in bone_offsets.size():
		places[i] = bone_offsets[i] + (places[bone_parents[i]] if bone_parents[i] >= 0 else Vector3.ZERO)
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -places[i]))
	return skin
