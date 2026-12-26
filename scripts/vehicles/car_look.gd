class_name CarLook
extends RefCounted
## The meshes and materials of one kind of car, shared by all cars of that kind that move.

var kind: CarKind
## The whole car, and the same with a quarter of the corners for a look from some way off.
var body: ArrayMesh
var middle: ArrayMesh
var shadow: ArrayMesh
## In one piece with dark windows, like a parked car: from farther away, and from far away.
var still: ArrayMesh
var speck: ArrayMesh
## Paint, inside and glass, in the order of the surfaces of `body`.
var materials: Array[ShaderMaterial] = []
var shade: ShaderMaterial


## bases: the materials for paint, inside, glass and shadow. finishes: the material that parked
## cars wear, with the pictures of the world, or null.
func _init(of: CarKind, meshes: WorldMeshLibrary, bases: Array[ShaderMaterial], finishes: ShaderMaterial) -> void:
	kind = of
	body = meshes.mesh(&"car")
	middle = meshes.mesh(&"middle")
	shadow = meshes.mesh(&"shadow")
	still = meshes.mesh(&"still")
	speck = meshes.mesh(&"speck")
	for i in 4:
		var material := bases[i].duplicate() as ShaderMaterial
		_tell_shape(material)
		if i < 3:
			materials.append(material)
		else:
			shade = material
	if finishes:
		_share(finishes, materials[0])


## Hands the pictures of the world to the paint: the same steel, dirt and number plates.
func _share(from: ShaderMaterial, to: ShaderMaterial) -> void:
	var own: Dictionary[StringName, bool] = {}
	for uniform: Dictionary in to.shader.get_shader_uniform_list():
		own[StringName(str(uniform["name"]))] = true
	for uniform: Dictionary in from.shader.get_shader_uniform_list():
		var key := StringName(str(uniform["name"]))
		var value: Variant = from.get_shader_parameter(key)
		if own.has(key) and value != null:
			to.set_shader_parameter(key, value)


func _tell_shape(material: ShaderMaterial) -> void:
	var s := kind.shape
	material.set_shader_parameter(&"hub", PackedVector3Array([s.hub(0), s.hub(1), s.hub(2), s.hub(3)]))
	material.set_shader_parameter(&"hinge_low", s.hinge_low)
	material.set_shader_parameter(&"hinge_top", s.hinge_top)
	material.set_shader_parameter(&"rim_at", s.rim)
	material.set_shader_parameter(&"rim_axis", s.rim_axis)
	material.set_shader_parameter(&"speed_at", s.speed_dial)
	material.set_shader_parameter(&"revs_at", s.revs_dial)
	material.set_shader_parameter(&"dial_axis", s.dial_axis)
	material.set_shader_parameter(&"pedal_at", s.pedals)
	material.set_shader_parameter(&"lever_at", s.lever)
	material.set_shader_parameter(&"wiper_at", s.wipers)
	material.set_shader_parameter(&"screen_axis", s.screen_axis)
