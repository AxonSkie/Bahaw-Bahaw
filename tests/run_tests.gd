extends SceneTree
## Headless test runner. Runs every res://tests/test_*.gd file in name order
## (except the shared base, test_case.gd) and prints PASS or FAIL per check.
##
## Run from the project folder:
##   godot --headless --fixed-fps 60 --path . --script res://tests/run_tests.gd
## --fixed-fps 60 runs physics in 60 Hz steps as fast as the machine allows.
## Exit code: 0 when every check passes, 1 otherwise.

const TEST_DIR := "res://tests/"
const BASE_SCRIPT := "test_case.gd"
## A script error inside a test stops it without returning, so a watchdog
## ends the run instead of letting it hang.
const TIMEOUT_SECONDS := 300.0


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	var files := _test_files()
	if files.is_empty():
		printerr("No test files found in ", TEST_DIR)
		quit(1)
		return
	create_timer(TIMEOUT_SECONDS).timeout.connect(_on_timeout)

	var total_passed := 0
	var total_failed := 0
	for file_name in files:
		print("\n== ", file_name, " ==")
		var script := load(TEST_DIR + file_name) as GDScript
		if script == null or not script.can_instantiate():
			print("  FAIL  could not load ", file_name)
			total_failed += 1
			continue
		var test = script.new()
		root.add_child(test)
		await test.run()
		total_passed += test.passed
		total_failed += test.failed
		test.queue_free()
		await process_frame

	print("\n%d passed, %d failed" % [total_passed, total_failed])
	print("RESULT: ", "PASS" if total_failed == 0 else "FAIL")
	quit(0 if total_failed == 0 else 1)


func _test_files() -> PackedStringArray:
	var result := PackedStringArray()
	for file_name in DirAccess.get_files_at(TEST_DIR):
		if file_name.begins_with("test_") and file_name.ends_with(".gd") and file_name != BASE_SCRIPT:
			result.append(file_name)
	result.sort()
	return result


func _on_timeout() -> void:
	printerr("TIMEOUT: tests did not finish within %d s. A test may have hit a script error." % TIMEOUT_SECONDS)
	quit(1)
