class_name CivMoves
extends Resource
## Movements only a single figure makes: crouching, jumping, swimming, sitting at a wheel. The crowd
## never sees them. Made by tools/humans/build_moves.gd, never by hand.

@export var library: AnimationLibrary
@export var clip_names := PackedStringArray()
## Seconds and metres per round (0: stands).
@export var clip_table := PackedVector2Array()
## Shape of the hands in each clip, as in CivCast.
@export var clip_hands := PackedByteArray()
## 1 for clips that repeat.
@export var clip_loops := PackedByteArray()
