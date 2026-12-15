extends SceneTree
## Test runner: godot --headless --path game -s res://tests/run.gd
## Runs every test_* method in res://tests/test_*.gd (SHARD=i/n: a share of the tests; ONLY=a,b: only test files whose
## name contains a or b). Exit code 1 if anything fails. Tests slower than 5 s print their time.
## GDScript has no exceptions, so engine/script errors raised during a test count as failures.


class ErrorCounter extends Logger:
	var count := 0
	var _mutex := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		count += 1
		_mutex.unlock()


func _initialize() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	var skipped := 0
	await process_frame  # the root enters the tree on the first frame: before it, nothing a test adds is in the tree
	# SHARD=i/n runs every n-th test from the i-th (tools/test_parallel.sh starts the n shards).
	var shard := OS.get_environment("SHARD").split("/")
	var only := OS.get_environment("ONLY").split(",", false)
	var index := -1
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")) or file == "test_case.gd":
			continue
		if not only.is_empty() and not Array(only).any(func(o: String) -> bool: return o.strip_edges() in file):
			continue
		var before := errors.count
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate() or errors.count != before:
			failed += 1
			print("FAIL ", file, " (does not compile)")
			continue
		for method in script.get_script_method_list():
			var name: String = method.name
			if not name.begins_with("test_"):
				continue
			index += 1
			if shard.size() == 2 and index % int(shard[1]) != int(shard[0]):
				continue
			var suite: TestCase = script.new()
			before = errors.count
			var started := Time.get_ticks_msec()
			await suite.call(name)
			var secs := (Time.get_ticks_msec() - started) / 1000.0
			if errors.count - before != suite.expected_errors:
				suite.failures.append("%d engine/script error(s), expected %d; see log above"
						% [errors.count - before, suite.expected_errors])
			var label := "%s::%s" % [file, name]
			if not suite.failures.is_empty():
				failed += 1
				print("FAIL ", label)
				for f in suite.failures:
					print("     ", f)
			elif suite.skipped:
				skipped += 1
				print("SKIP ", label, " (", suite.skipped, ")")
			else:
				passed += 1
				print("ok   ", label, " (%.1f s)" % secs if secs > 5.0 else "")
	if DirAccess.dir_exists_absolute(TestCase.tmp_dir()):
		ImportJob.remove_dir_recursive(TestCase.tmp_dir())
	print("\n%d passed, %d failed, %d skipped" % [passed, failed, skipped])
	quit(1 if failed else 0)
