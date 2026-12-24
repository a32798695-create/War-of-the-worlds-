class_name SavedSession
extends RefCounted
## The interrupted session of each mode. A phone may close a game in the background at any
## moment, so GameSession keeps this up to date while playing.

const VERSION := 1

## Where the one of Game.Mode.HUMAN is stored; the other lies next to it. Tests point it
## somewhere else.
static var path := "user://session.dat"


static func path_of(mode: int) -> String:
	return path if mode == 0 else path.get_basename() + "_tripod." + path.get_extension()


static func exists(mode := 0) -> bool:
	return not read(mode).is_empty()


static func write(state: Dictionary, mode := 0) -> Error:
	return store(path_of(mode), state)


## The stored state, or an empty dictionary when there is none that can be used.
static func read(mode := 0) -> Dictionary:
	return fetch(path_of(mode))


## Write next to the old file and swap, so that being closed in the middle leaves
## the old one intact.
static func store(at: String, state: Dictionary) -> Error:
	var fresh := at + ".new"
	var file := FileAccess.open(fresh, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var({"version": VERSION, "state": state})
	var failed := file.get_error()
	file.close()
	if failed != OK:
		return failed
	return DirAccess.rename_absolute(fresh, at)


static func fetch(at: String) -> Dictionary:
	if not FileAccess.file_exists(at):
		return {}
	var file := FileAccess.open(at, FileAccess.READ)
	if file == null or file.get_length() < 8:
		return {}
	# The first four bytes say how long the value is; do not trust a damaged file.
	if file.get_32() + 4 > file.get_length():
		return {}
	file.seek(0)
	var stored: Variant = file.get_var()
	if not stored is Dictionary or (stored as Dictionary).get("version") != VERSION:
		return {}
	var state: Variant = (stored as Dictionary).get("state")
	return state if state is Dictionary else {}


static func clear(mode := 0) -> void:
	if FileAccess.file_exists(path_of(mode)):
		DirAccess.remove_absolute(path_of(mode))
