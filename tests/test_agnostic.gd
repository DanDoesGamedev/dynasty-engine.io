extends "res://tests/test_base.gd"
## Guard: engine code must not mention theme content ids.

func _scan(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(d), out)

func test_engine_has_no_theme_ids() -> void:
	var files: Array = []
	_scan("res://engine", files)
	var source := ""
	for f in files:
		# Comments may show example data; only code counts.
		for line in FileAccess.get_file_as_string(f).split("\n"):
			if not line.strip_edges().begins_with("#"):
				source += line + "\n"
	var themes: Array = [MINI]
	for t in DataDB.list_themes():
		themes.append(t["id"])
	var generic := ["id", "name", "any", "none", "all", "org", "territory", "character", "player", "target", "actor", "leader", "spouse", "children", "house", "debt", "kind", "type", "level"]
	for th in themes:
		var db = DataDB.new()
		db.load_theme(str(th))
		for cat in ["stats", "resources", "traits", "actions", "events", "offices", "schemes", "secrets", "territory_types", "templates"]:
			for id in db.ids(cat):
				if generic.has(id) or str(id).length() < 4:
					continue
				var hit: bool = source.find("\"%s\"" % id) >= 0
				check(not hit, "engine mentions %s id '%s' from theme %s" % [cat, id, th])

func test_all_shipped_themes_validate() -> void:
	for t in DataDB.list_themes():
		var db = DataDB.new()
		db.load_theme(t["id"])
		var errs: Array = db.validate()
		check(errs.is_empty(), "%s: %s" % [t["id"], str(errs.slice(0, 10))])
