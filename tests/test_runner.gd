extends SceneTree
## Headless test runner (no third-party framework).
##
##   godot --headless --path . --fixed-fps 60 -s res://tests/test_runner.gd
##   godot --headless --path . --fixed-fps 60 -s res://tests/test_runner.gd -- --filter=dash
##
## --fixed-fps makes every frame advance exactly 1/60 s and run as fast as possible,
## so simulated minutes take seconds and results are deterministic.
## Exit code is 0 when every test passes. Engine/script errors are caught by
## tools/run_checks.sh, which also scans the log.

const SUITE_DIR := "res://tests/suites"

var _passed: int = 0
var _failed: int = 0
var _failed_names: PackedStringArray = []


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.trim_prefix("--filter=")
	var files: Array[String] = []
	for file in DirAccess.get_files_at(SUITE_DIR):
		if file.ends_with(".gd"):
			files.append(file)
	files.sort()

	var started := Time.get_ticks_msec()
	for file in files:
		var script := load(SUITE_DIR.path_join(file)) as GDScript
		if script == null or not script.can_instantiate():
			_record(file, "<load>", PackedStringArray(["suite failed to load or compile"]))
			continue
		print("%s" % file)
		for method in script.get_script_method_list():
			var test_name: String = method["name"]
			if not test_name.begins_with("test_"):
				continue
			if filter != "" and not ("%s:%s" % [file, test_name]).contains(filter):
				continue
			var suite: TestSuite = script.new()
			suite.tree = self
			await suite.before_each()
			await suite.call(test_name)
			await suite.cleanup()
			var problems := suite.failures
			if suite.checks == 0 and problems.is_empty():
				problems = PackedStringArray(["no checks ran (test aborted early?)"])
			_record(file, test_name, problems)

	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	print("")
	print("Tests: %d passed, %d failed (%.1fs wall time)" % [_passed, _failed, seconds])
	for name in _failed_names:
		print("  FAILED: %s" % name)
	quit(1 if _failed > 0 else 0)


func _record(file: String, test_name: String, problems: PackedStringArray) -> void:
	if problems.is_empty():
		_passed += 1
		print("  PASS  %s" % test_name)
	else:
		_failed += 1
		_failed_names.append("%s :: %s" % [file, test_name])
		print("  FAIL  %s" % test_name)
		for problem in problems:
			print("        - %s" % problem)
