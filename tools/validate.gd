extends SceneTree
## Validate a theme's data and print every problem.
##   ./godot.sh --headless --path . -s res://tools/validate.gd -- <theme-or-path>

const DataDB = preload("res://engine/core/data_db.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var ids: Array = []
	if args.is_empty():
		for t in DataDB.list_themes():
			ids.append(t["id"])
	else:
		ids = Array(args)
	var bad := 0
	for id in ids:
		var db = DataDB.new()
		db.load_theme(str(id))
		var errs: Array = db.validate()
		var counts := []
		for c in DataDB.ID_CATEGORIES:
			if db.ids(c).size() > 0:
				counts.append("%s:%d" % [c, db.ids(c).size()])
		print("== %s  (%s)" % [id, ", ".join(counts)])
		for e in errs:
			print("  ERROR   ", e)
		for w in db.warnings:
			print("  warning ", w)
		if errs.is_empty():
			print("  OK")
		bad += errs.size()
	quit(1 if bad > 0 else 0)
