class_name MachineBeats
extends Resource
## When and where the slabs of an emergence fall into the shaft. Written by
## tools/tripod/make_emergence.py together with the mesh, so that dust, sound and
## shaking belong to what one sees.

const STRIDE := 4
## Per slab: seconds into the rise, x and z in the frame of the site, thickness.
@export var falls := PackedFloat32Array()
