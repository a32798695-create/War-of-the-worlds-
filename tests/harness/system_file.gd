class_name SystemFile
extends RefCounted
## Reads the files Linux keeps about a running program. Their length reads as zero, so
## FileAccess.get_file_as_string() finds nothing in them.


static func text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var lines := PackedStringArray()
	while not file.eof_reached():
		lines.append(file.get_line())
	return "\n".join(lines)
