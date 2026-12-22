extends Node
## Headless test runner. Use through tools/common/test.sh [filter].


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var filter := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--filter="):
			filter = argument.get_slice("=", 1)
	var passed := 0
	var failed := 0
	var files := Array(DirAccess.get_files_at("res://tests/unit"))
	files.sort()
	for file: String in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var script := load("res://tests/unit/" + file) as GDScript
		if script == null or not script.can_instantiate():
			print("FAIL  %s does not compile" % file)
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method.name
			if not method_name.begins_with("test_"):
				continue
			if not filter.is_empty() and not (file + ":" + method_name).contains(filter):
				continue
			var case := script.new() as TestCase
			add_child(case)
			var started := Time.get_ticks_msec()
			@warning_ignore("redundant_await")
			await case.before_each()
			@warning_ignore("redundant_await")
			await case.call(method_name)
			@warning_ignore("redundant_await")
			await case.after_each()
			var ms := Time.get_ticks_msec() - started
			if case.failures.is_empty() and case.checks > 0:
				passed += 1
				print("pass  %s:%s  (%d checks, %d ms)" % [file, method_name, case.checks, ms])
			else:
				failed += 1
				print("FAIL  %s:%s" % [file, method_name])
				if case.checks == 0:
					print("        made no checks")
				for message: String in case.failures.slice(0, 12):
					print("        " + message)
			case.queue_free()
			await get_tree().process_frame
	print("TESTS %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
