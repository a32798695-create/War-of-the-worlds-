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


## A line of /proc/self/status in megabytes: "VmRSS" is what this program holds now, "VmHWM" the most
## it ever held.
static func memory(what: String) -> float:
	for line in text("/proc/self/status").split("\n"):
		if line.begins_with(what):
			return line.get_slice(":", 1).to_float() / 1024.0
	return 0.0
