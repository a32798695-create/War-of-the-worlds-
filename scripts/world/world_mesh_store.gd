class_name WorldMeshStore
extends Resource
## Meshes of map tiles that stay packed until they are needed: a few kilobytes here, and
## memory of the graphics chip only while the tile is near. Written by tools/world/pack.gd.

## Tile number -> packed surface, and its size unpacked.
@export var blobs: Dictionary = {}
@export var sizes: Dictionary = {}


func has(key: int) -> bool:
	return blobs.has(key)


## A new mesh for the caller to free. Safe in any thread.
func open(key: int) -> RID:
	var bytes := (blobs[key] as PackedByteArray).decompress(sizes[key], FileAccess.COMPRESSION_ZSTD)
	return RenderingServer.mesh_create_from_surfaces([bytes_to_var(bytes)])


func put(key: int, mesh: ArrayMesh) -> void:
	var bytes := var_to_bytes(RenderingServer.mesh_get_surface(mesh.get_rid(), 0))
	blobs[key] = bytes.compress(FileAccess.COMPRESSION_ZSTD)
	sizes[key] = bytes.size()
