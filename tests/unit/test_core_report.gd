extends TestCase
## The text a tester sends from a phone. It has to be right about the run that died.

const FILE := "user://test_report.dat"
const LOGS := "user://test_logs"

var _made: Array[PlayReport] = []


func after_each() -> void:
	for report in _made:
		report.free()
	_made.clear()
	for file: String in [FILE, LOGS + "/godot.log", LOGS + "/godot2026-12-22T18.00.00.log"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(LOGS)


func _report() -> PlayReport:
	var report := PlayReport.new()
	report.path = FILE
	report.log_folder = LOGS
	report.open()
	_made.append(report)
	return report


func _write_log(file: String, lines: Array[String]) -> void:
	DirAccess.make_dir_recursive_absolute(LOGS)
	FileAccess.open(LOGS.path_join(file), FileAccess.WRITE).store_string("\n".join(lines))


func test_frames_are_counted_per_part() -> void:
	var report := _report()
	for i in 90:
		report.observe("Storm", 0.02 if i % 10 else 0.2, 1.0 / 60.0, 12.0, 4.0)
	report.observe("Menu", 1.0 / 60.0, 1.0 / 60.0, 5.0, 1.0)
	var row := ""
	for line in report.text().split("\n"):
		if line.begins_with("Storm"):
			row = line
	var words := row.split(" ", false)
	check_eq(words[2], "26.3", "81 frames of 20 ms and 9 of 200 ms")
	check_eq(words[3], "10%", "late")
	check_eq(words[4], "9", "hitches")
	check_eq(words[5], "200", "worst")
	check_eq(words[7], "12.0", "graphics chip")
	check(report.text().contains("\nMenu "), "every part has its row")


func test_a_run_that_was_closed_is_no_failure() -> void:
	_report().keep(true)
	check(not _report().ended_badly, "closed")


func test_the_first_start_is_no_failure() -> void:
	check(not _report().ended_badly, "nothing came before")


func test_a_run_that_died_is_told_with_its_last_words() -> void:
	var first := _report()
	first.observe("Emergence", 0.02, 1.0 / 60.0, 12.0, 4.0)
	first.keep(false)
	_write_log("godot2026-12-22T18.00.00.log", ["Godot Engine", "ERROR: No memory left", "   at: allocate (memory.cpp:12)",
		"ERROR: No memory left", "   at: allocate (memory.cpp:12)", "the very last line"])
	_write_log("godot.log", ["Godot Engine", "all is well"])
	var second := _report()
	check(second.ended_badly, "noticed")
	var text := second.text()
	check(text.contains("The run before") and text.contains("Emergence"), "says where it was")
	check(text.contains("2 x ERROR: No memory left at: allocate (memory.cpp:12)"), "errors once, with their number")
	check(text.contains("the very last line"), "the last lines")
	check(text.contains("No errors."), "this run is not blamed for it")


## The likeliest case on a phone nobody has tried: no numbers yet, but the name of the part and the last lines.
func test_a_run_that_died_at_once_is_told_too() -> void:
	_report().enter("Loading")
	_write_log("godot2026-12-22T18.00.00.log", ["Godot Engine", "Vulkan 1.1 - Forward Mobile"])
	_write_log("godot.log", ["Godot Engine"])
	var text := _report().text()
	check(text.contains("The run before"), "it is not passed over")
	check(text.contains("Part of the game: Loading"), "where it was")
	check(text.contains("Vulkan 1.1 - Forward Mobile"), "its last lines")


func test_the_page_shows_it_and_lets_go() -> void:
	var page := LastRunPage.new()
	Game.report.eased = true
	add_child(page)
	Game.report.eased = false
	var shown := PackedStringArray()
	for label: Label in page.find_children("*", "Label", true, false):
		shown.append(label.text)
	check("\n".join(shown).contains(String(ProjectSettings.get_setting("application/config/version"))), "the report is on it")
	check("\n".join(shown).contains("one step lower"), "it says that the graphics changed")
	var buttons := page.find_children("*", "Button", true, false)
	check_eq(buttons.size(), 2, "copy and go on")
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := get_viewport().get_visible_rect().size
	check(page.size.is_equal_approx(screen), "fills the screen, %s of %s" % [page.size, screen])
	var pages := page.find_children("*", "ScrollContainer", true, false)[0] as Control
	check(pages.size.y > screen.y * 0.35, "there is room to read it, %d" % int(pages.size.y))
	check(page.get_global_rect().encloses((buttons[1] as Button).get_global_rect()), "the buttons are on the screen")
	var left := [false]
	page.finished.connect(func() -> void: left[0] = true)
	(buttons[1] as Button).pressed.emit()
	check(left[0], "goes on")
	page.free()


## An unknown phone that gives up must not give up at every start.
func test_a_phone_that_gave_up_gets_an_easier_picture() -> void:
	var before := Settings.path
	var graphics := (Settings.get(&"_values")[&"graphics"] as Dictionary).duplicate(true)
	Settings.path = "user://test_settings.cfg"
	Settings.set_quality(Settings.Quality.MEDIUM)
	_report().keep(false)
	var second := _report()
	check(second.ended_badly, "noticed")
	second.ease_off()
	check(second.eased and Settings.level() == Settings.Quality.LOW, "one step lower")
	check(FileAccess.get_file_as_string(Settings.path).contains("quality=0"), "and kept")
	second.ease_off()
	check(not second.eased and Settings.level() == Settings.Quality.LOW, "not below the lowest")
	DirAccess.remove_absolute(Settings.path)
	Settings.path = before
	(Settings.get(&"_values")[&"graphics"] as Dictionary).assign(graphics)
	Settings.apply(&"graphics")
