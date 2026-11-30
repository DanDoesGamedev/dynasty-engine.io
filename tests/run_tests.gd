extends SceneTree
## Headless test runner.
##   ./godot.sh --headless --path . -s res://tests/run_tests.gd [-- filter]
## Any engine error logged during a test (push_error, script error) fails it.

class ErrorCounter extends Logger:
	var errors: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors.append("%s:%d %s %s" % [file, line, code, rationale])

func _initialize() -> void:
	# Let the tree start so nodes added by UI tests get _ready immediately.
	await process_frame
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var logger := ErrorCounter.new()
	OS.add_logger(logger)
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	var total := 0
	var failed := 0
	var checks := 0
	var t0 := Time.get_ticks_msec()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_base.gd":
			continue
		var script = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL  %s (could not load — parse error? run tools/check.sh)" % f)
			failed += 1
			continue
		var probe = script.new()
		for m in probe.get_method_list():
			var mn: String = m["name"]
			if not mn.begins_with("test_"):
				continue
			if filter != "" and (f + ":" + mn).find(filter) < 0:
				continue
			total += 1
			var inst = script.new()
			if "tree" in inst:
				inst.tree = self
			logger.errors.clear()
			var start := Time.get_ticks_msec()
			inst.call(mn)
			var ms := Time.get_ticks_msec() - start
			checks += inst.checks
			var problems: Array = inst.failures.duplicate()
			for e in logger.errors:
				problems.append("engine error: " + e)
			if problems.is_empty():
				print("ok    %s:%s (%d ms)" % [f, mn, ms])
			else:
				failed += 1
				print("FAIL  %s:%s" % [f, mn])
				for p in problems.slice(0, 12):
					print("        - " + str(p))
	print("\n%d tests, %d checks, %d failed (%.1fs)" % [total, checks, failed, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failed > 0 else 0)
