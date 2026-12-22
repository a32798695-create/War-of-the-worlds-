class_name SettlementInfo
extends RefCounted
## A populated place. Produced by the world, consumed by crowd, machines, UI.

enum Kind { TOWN, VILLAGE, HAMLET, FARM, INDUSTRIAL, ABANDONED }

var index: int = -1
var name: String = ""
var kind: Kind = Kind.VILLAGE
var center: Vector3 = Vector3.ZERO
var radius: float = 100.0
## How many people live here at the start of the game.
var population: int = 0
## Open space people gather in (square, green, yard). Falls back to center.
var plaza: Vector3 = Vector3.ZERO
