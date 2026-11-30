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

func _copy_dir(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	for d in DirAccess.get_directories_at(src):
		_copy_dir(src.path_join(d), dst.path_join(d))

func _rm_dir(p: String) -> void:
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p.path_join(f))
	for d in DirAccess.get_directories_at(p):
		_rm_dir(p.path_join(d))
	DirAccess.remove_absolute(p)

func test_user_theme_folder_is_discovered() -> void:
	var dst := "user://themes/usermod_test"
	_copy_dir(MINI, dst)
	var meta := '{"id": "usermod_test", "name": "User Mod", "playable": true}'
	var f := FileAccess.open(dst.path_join("theme.json"), FileAccess.WRITE)
	f.store_string(meta)
	f.close()
	var found := false
	for t in DataDB.list_themes():
		if t["id"] == "usermod_test":
			found = true
	check(found, "user:// theme listed in menu")
	var db = DataDB.new()
	check(db.load_theme("usermod_test"), "user theme loads: %s" % str(db.errors))
	eq(db.validate().size(), 0, "user theme validates")
	_rm_dir(dst)
