extends "res://tools/humans/build_resources.gd"
## Makes the movements of single figures from tools/humans/_cache/moves.bin (see build_people.py moves):
##   tools/common/heavy.sh "$GODOT" --headless --path . -s tools/humans/build_moves.gd

const MOVES_SOURCE := "res://tools/humans/_cache/moves.bin"
const MOVES_TARGET := "res://animations/humans/moves.res"


func _initialize() -> void:
	if not _open(MOVES_SOURCE):
		push_error("run build_people.py moves first")
		quit(1)
		return
	var out := CivMoves.new()
	for clip: Dictionary in _info.clips:
		out.clip_names.append(clip.name)
		out.clip_table.append(Vector2(clip.seconds, clip.way))
		out.clip_hands.append(int(clip.hands))
		out.clip_loops.append(0 if clip.kind == "once" else 1)
	out.library = _make_library()
	var code := ResourceSaver.save(out, MOVES_TARGET, ResourceSaver.FLAG_COMPRESS)
	print("moves.res %d KB, %d movements" % [FileAccess.get_file_as_bytes(MOVES_TARGET).size() / 1024, out.clip_names.size()])
	quit(code)
