extends SceneTree
## Scaffold a new playable theme from the mini fixture.
##   ./godot.sh --headless --path . -s res://tools/new_theme.gd -- <id> ["Display Name"]
## Creates data/themes/<id>/ (refuses to overwrite) and validates it.

const DataDB = preload("res://engine/core/data_db.gd")
const SRC := "res://tests/fixtures/mini"

func _copy(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	for d in DirAccess.get_directories_at(src):
		_copy(src.path_join(d), dst.path_join(d))

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty() or not a[0].is_valid_identifier():
		print("usage: new_theme.gd -- <id> [\"Display Name\"]   (id: letters, digits, underscore)")
		quit(1)
		return
	var id: String = a[0]
	var dst := "res://data/themes/" + id
	if DirAccess.dir_exists_absolute(dst):
		print("refusing: %s already exists" % dst)
		quit(1)
		return
	_copy(SRC, dst)
	var meta := {"id": id, "name": a[1] if a.size() > 1 else id.capitalize(), "version": "0.1.0",
		"description": "New theme scaffolded from the engine's test fixture. Edit every file.",
		"turn_names": ["Spring", "Summer", "Autumn", "Winter"],
		"help": ["Describe how to play here (shown by the in-game Help button)."]}
	var f := FileAccess.open(dst.path_join("theme.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "\t"))
	f.close()
	var db = DataDB.new()
	db.load_theme(id)
	var errs: Array = db.validate()
	print("created %s — %s" % [ProjectSettings.globalize_path(dst), "valid" if errs.is_empty() else "ERRORS: " + str(errs)])
	quit(0 if errs.is_empty() else 1)
