extends "res://tests/test_base.gd"

func test_mini_loads_clean() -> void:
	var db = mini_db()
	var errs: Array = db.validate()
	eq(errs.size(), 0, "validation errors: %s" % str(errs))
	check(db.has_def("traits", "brave"), "trait loaded")
	check(db.has_def("succession", "eldest_child"), "core pack loaded first")
	eq(db.tuni("ap_per_turn"), 2, "theme tunable overrides core")
	eq(db.tuni("adult_age"), 16, "core tunable kept")
	eq(db.term("org"), "Clan", "terms")

func test_override_patch_delete() -> void:
	var db = DataDB.new()
	check(db.load_theme("res://tests/fixtures/override"), "loads: %s" % str(db.errors))
	check(not db.has_def("traits", "greedy"), "_delete removes")
	eq(db.get_def("traits", "brave")["name"], "Valiant", "_patch renames")
	eq(db.get_def("traits", "brave")["stats"]["might"], 2.0, "_patch keeps other fields")
	check(db.has_def("traits", "lucky"), "dict-keyed file adds id from key")

func test_broken_data_reports_every_problem() -> void:
	var db = DataDB.new()
	db.load_theme("res://tests/fixtures/broken")
	var errs: Array = db.validate()
	var joined := "\n".join(errs)
	check(joined.find("unknown effect op 'explode'") >= 0, "bad op: " + joined)
	check(joined.find("unknown trait 'no_such_trait'") >= 0, "bad ref")
	check(joined.find("unknown scope root 'nobody'") >= 0, "bad scope")
	check(joined.find("needs 2+ args") >= 0, "bad arity")
	check(joined.find("actions.bad5: missing required field 'name'") >= 0, "required field")

func test_missing_theme() -> void:
	var db = DataDB.new()
	check(not db.load_theme("does_not_exist"), "missing theme fails")
	check(db.errors.size() > 0, "error reported")
