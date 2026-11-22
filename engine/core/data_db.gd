extends RefCounted
## DataDB: loads a theme (plus the core pack and any required packs) from JSON.
##
## Layout of a pack directory (every file optional):
##   theme.json                  - metadata (themes only)
##   tunables.json               - numeric constants, merged over earlier packs
##   <category>.json             - array of defs with "id", or dict id -> def
##   <category>/*.json           - same format, any number of files (merged)
##   lifecycle.json, names.json, terms.json - single merged dictionaries
##
## Later packs override earlier ones by id. A def with "_delete": true removes
## the id; a def with "_patch": true merges its keys into the existing def.

const CORE_PACK := "res://data/core"
const PACK_DIRS := ["res://data/themes", "res://data/packs", "user://themes", "user://packs"]

const ID_CATEGORIES := [
	"stats", "resources", "traits", "genders", "actions", "events", "offices",
	"succession", "opinion_rules", "schemes", "secrets", "templates",
	"territory_types", "scenarios",
]
const SINGLE_CATEGORIES := ["lifecycle", "names", "terms"]

var theme_id := ""
var theme := {}
var defs := {}        # category -> {id: def}
var singles := {}     # category -> merged dict
var tunables := {}
var errors: Array = []
var warnings: Array = []
var packs_loaded: Array = []

func _init() -> void:
	_clear()

func _clear() -> void:
	theme = {}
	defs = {}
	singles = {}
	tunables = {}
	errors = []
	warnings = []
	packs_loaded = []
	for c in ID_CATEGORIES:
		defs[c] = {}
	for c in SINGLE_CATEGORIES:
		singles[c] = {}

# ---------------------------------------------------------------- discovery

static func list_themes() -> Array:
	var out: Array = []
	var seen := {}
	for base in PACK_DIRS:
		if not DirAccess.dir_exists_absolute(base):
			continue
		for d in DirAccess.get_directories_at(base):
			var p: String = base.path_join(d)
			var tj := p.path_join("theme.json")
			if not FileAccess.file_exists(tj):
				continue
			var meta = _read_json_static(tj)
			if typeof(meta) != TYPE_DICTIONARY:
				continue
			if meta.get("playable", true) == false:
				continue
			var tid: String = str(meta.get("id", d))
			if seen.has(tid):
				continue
			seen[tid] = true
			out.append({"id": tid, "name": str(meta.get("name", tid)),
				"description": str(meta.get("description", "")), "path": p})
	return out

static func find_pack(pack_id: String) -> String:
	if pack_id.begins_with("res://") or pack_id.begins_with("user://") or pack_id.begins_with("/"):
		return pack_id if DirAccess.dir_exists_absolute(pack_id) else ""
	for base in PACK_DIRS:
		var p: String = base.path_join(pack_id)
		if DirAccess.dir_exists_absolute(p):
			return p
	return ""

# ---------------------------------------------------------------- loading

func load_theme(id: String) -> bool:
	_clear()
	theme_id = id
	var path := find_pack(id)
	if path == "":
		errors.append("theme '%s' not found in %s" % [id, str(PACK_DIRS)])
		return false
	var meta = _read_json(path.path_join("theme.json"))
	if typeof(meta) != TYPE_DICTIONARY:
		errors.append("%s: theme.json missing or invalid" % path)
		return false
	if meta.get("use_core", true):
		load_pack(CORE_PACK)
	for req in meta.get("requires", []):
		var rp := find_pack(str(req))
		if rp == "":
			errors.append("%s: required pack '%s' not found" % [id, req])
		else:
			load_pack(rp)
	load_pack(path)
	return errors.is_empty()

## Reload the same theme (hot reload). World keeps working because it stores ids.
func reload() -> bool:
	return load_theme(theme_id)

func load_pack(path: String) -> void:
	if packs_loaded.has(path):
		return
	packs_loaded.append(path)
	var tj := path.path_join("theme.json")
	if FileAccess.file_exists(tj):
		var meta = _read_json(tj)
		if typeof(meta) == TYPE_DICTIONARY:
			for k in meta:
				theme[k] = meta[k]
	var tun := path.path_join("tunables.json")
	if FileAccess.file_exists(tun):
		var t = _read_json(tun)
		if typeof(t) == TYPE_DICTIONARY:
			for k in t:
				tunables[k] = t[k]
		else:
			errors.append("%s: must be an object" % tun)
	for c in ID_CATEGORIES:
		for f in _category_files(path, c):
			_merge_id_file(c, f)
	for c in SINGLE_CATEGORIES:
		for f in _category_files(path, c):
			var d = _read_json(f)
			if typeof(d) != TYPE_DICTIONARY:
				errors.append("%s: must be an object" % f)
				continue
			_deep_merge(singles[c], d)

func _category_files(path: String, cat: String) -> Array:
	var out: Array = []
	var single := path.path_join(cat + ".json")
	if FileAccess.file_exists(single):
		out.append(single)
	var dir := path.path_join(cat)
	if DirAccess.dir_exists_absolute(dir):
		var files := Array(DirAccess.get_files_at(dir))
		files.sort()
		for f in files:
			if str(f).ends_with(".json"):
				out.append(dir.path_join(f))
	return out

func _merge_id_file(cat: String, file: String) -> void:
	var data = _read_json(file)
	var items: Array = []
	if typeof(data) == TYPE_ARRAY:
		items = data
	elif typeof(data) == TYPE_DICTIONARY:
		for k in data:
			var v = data[k]
			if typeof(v) == TYPE_DICTIONARY:
				if not v.has("id"):
					v["id"] = k
				items.append(v)
			else:
				errors.append("%s: entry '%s' must be an object" % [file, k])
	else:
		if data != null:
			errors.append("%s: must be an array or object" % file)
		return
	for item in items:
		if typeof(item) != TYPE_DICTIONARY or not item.has("id"):
			errors.append("%s: every %s entry needs an 'id'" % [file, cat])
			continue
		var id := str(item["id"])
		item["id"] = id
		item["_src"] = file
		if item.get("_delete", false):
			defs[cat].erase(id)
		elif item.get("_patch", false) and defs[cat].has(id):
			for k in item:
				if k != "_patch":
					defs[cat][id][k] = item[k]
		else:
			defs[cat][id] = item

func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var j := JSON.new()
	var err := j.parse(text)
	if err != OK:
		errors.append("%s:%d: JSON error: %s" % [path, j.get_error_line(), j.get_error_message()])
		return null
	return j.data

static func _read_json_static(path: String):
	var text := FileAccess.get_file_as_string(path)
	return JSON.parse_string(text)

static func _deep_merge(into: Dictionary, src: Dictionary) -> void:
	for k in src:
		if typeof(src[k]) == TYPE_DICTIONARY and typeof(into.get(k)) == TYPE_DICTIONARY:
			_deep_merge(into[k], src[k])
		else:
			into[k] = src[k]

# ---------------------------------------------------------------- access

func get_def(cat: String, id: String):
	var c = defs.get(cat)
	if c == null:
		return null
	return c.get(id)

func has_def(cat: String, id: String) -> bool:
	return defs.has(cat) and defs[cat].has(id)

func all(cat: String) -> Array:
	return defs.get(cat, {}).values()

func ids(cat: String) -> Array:
	return defs.get(cat, {}).keys()

func single(cat: String) -> Dictionary:
	return singles.get(cat, {})

func tun(key: String):
	if not tunables.has(key):
		push_error("missing tunable '%s'" % key)
		return 0
	return tunables[key]

func tunf(key: String) -> float:
	return float(tun(key))

func tuni(key: String) -> int:
	return int(tun(key))

func term(key: String) -> String:
	var t := single("terms")
	return str(t.get(key, key.capitalize()))

func setting(key: String, default = null):
	return theme.get(key, default)

func validate() -> Array:
	var V = load("res://engine/core/validator.gd")
	return V.validate(self)
