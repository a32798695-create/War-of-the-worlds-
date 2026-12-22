class_name WorldMeshLibrary
extends Resource
## A set of generated meshes by name (or tile number), written by tools/world/pack.gd.

@export var meshes: Dictionary = {}


func mesh(key: Variant) -> ArrayMesh:
	return meshes.get(key) as ArrayMesh
