class_name WorldDamage
extends RefCounted
## What has been knocked over, crushed or burnt, by 128 m cell. Survives streaming.
## The main thread writes, workers read copies.

class CellDamage:
	## Object row -> where it lies now.
	var toppled: Dictionary[int, Transform3D] = {}
	## Building row -> burnt 0..1.
	var burnt: Dictionary[int, float] = {}
	## Rows of buildings that have come down after burning through.
	var fallen: Dictionary[int, bool] = {}
	## Rows that no longer stand here at all: somebody has driven off with them (WorldObjects).
	var gone: Dictionary[int, bool] = {}
	## Fence piece row -> crushed 0..1.
	var crushed: Dictionary[int, float] = {}
	## Tree number in its cell -> fall direction (x, z) and burn (y).
	var trees: Dictionary[int, Vector3] = {}

var _cells: Dictionary[int, CellDamage] = {}
## Where nothing has happened.
var _whole := CellDamage.new()
var _lock := Mutex.new()


## A private copy for a worker; empty when nothing happened there.
func cell(key: int) -> CellDamage:
	var out := CellDamage.new()
	_lock.lock()
	if _cells.has(key):
		var c := _cells[key]
		out.toppled = c.toppled.duplicate()
		out.burnt = c.burnt.duplicate()
		out.fallen = c.fallen.duplicate()
		out.gone = c.gone.duplicate()
		out.crushed = c.crushed.duplicate()
		out.trees = c.trees.duplicate()
	_lock.unlock()
	return out


func write(key: int, change: Callable) -> void:
	_lock.lock()
	if not _cells.has(key):
		_cells[key] = CellDamage.new()
	change.call(_cells[key])
	_lock.unlock()


func is_empty() -> bool:
	return _cells.is_empty()


## What has happened to one object: {burnt: 0..1, fallen: bool, toppled: Transform3D or null}.
## Main thread: nothing is copied.
func of(key: int, row: int) -> Dictionary:
	if not _cells.has(key):
		return {"burnt": 0.0, "fallen": false, "toppled": null}
	var c := _cells[key]
	return {"burnt": c.burnt.get(row, 0.0), "fallen": c.fallen.has(row), "toppled": c.toppled.get(row)}


## Main thread, only for reading: nothing is copied.
func crushed_of(key: int) -> Dictionary[int, float]:
	return _cells[key].crushed if _cells.has(key) else _whole.crushed


func toppled_in(key: int) -> Dictionary[int, Transform3D]:
	return _cells[key].toppled if _cells.has(key) else _whole.toppled


## Where a toppled object lies now, or null. Main thread.
func toppled_of(key: int, row: int) -> Variant:
	return _cells[key].toppled.get(row) if _cells.has(key) else null
