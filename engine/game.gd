extends RefCounted
## Game facade: the only API the UI and tools need.

const DataDB = preload("res://engine/core/data_db.gd")
const WorldFactory = preload("res://engine/factories/world_factory.gd")
const World = preload("res://engine/model/world.gd")
const Sys = preload("res://engine/sys.gd")

var db
var world
var errors: Array = []

func new_game(theme_id: String, scenario_id: String = "", seed_value: int = 0, player_id: String = "") -> bool:
	errors = []
	db = DataDB.new()
	if not db.load_theme(theme_id):
		errors = db.errors
		return false
	var verr: Array = db.validate()
	if not verr.is_empty():
		errors = verr
		return false
	if seed_value == 0:
		seed_value = int(Time.get_unix_time_from_system()) ^ Time.get_ticks_usec()
	world = WorldFactory.build(db, scenario_id, seed_value, player_id)
	if world == null:
		errors = ["could not build world"]
		return false
	Sys.turn().start_turn(world)
	for org in world.alive_orgs():
		Sys.offices().ai_fill(world, org)
	world.add_log("%s — %s" % [db.get_def("scenarios", world.scenario_id).get("name", ""), world.date_string()], [], "start")
	return true

# ------------------------------------------------------------ player API

func player():
	return world.player() if world != null else null

func perform(action_id: String, target_id: String = "", territory_id: String = "") -> Dictionary:
	return Sys.actions().perform(world, player(), action_id,
		world.characters.get(target_id), world.territories.get(territory_id))

func check(action_id: String, target_id: String = "", territory_id: String = "") -> String:
	return Sys.actions().check(world, player(), action_id,
		world.characters.get(target_id), world.territories.get(territory_id))

func appoint(char_id: String, office_id: String, territory_id: String = "") -> String:
	var c = world.characters.get(char_id)
	var p = player()
	if c == null or p == null or not world.is_leader(p) or c.org_id != p.org_id:
		return "Only your organisation's leader can appoint its members"
	var cost: int = db.tuni("appoint_ap_cost")
	if p.ap < cost:
		return "Needs %d %s" % [cost, db.term("ap")]
	var why: String = Sys.offices().appoint(world, c, office_id, world.territories.get(territory_id))
	if why == "":
		p.ap -= cost
	return why

func dismiss(char_id: String) -> void:
	var c = world.characters.get(char_id)
	var p = player()
	if c != null and p != null and world.is_leader(p) and c.org_id == p.org_id:
		Sys.offices().vacate(world, c)

func choose(pending_index: int, option_index: int) -> bool:
	return Sys.events().choose(world, pending_index, option_index)

func end_turn() -> bool:
	return Sys.turn().end_turn(world)

func autoplay(turns: int) -> int:
	world.autoplay = true
	var n := 0
	while n < turns and not world.game_over:
		Sys.turn().end_turn(world)
		n += 1
	return n

# ------------------------------------------------------------ persistence

func save_dict() -> Dictionary:
	return world.to_dict()

func load_dict(d: Dictionary) -> bool:
	errors = []
	# Build on the side and swap on success: a failed load must not leave the
	# game holding a half-initialised db next to the old world.
	var fresh_db = DataDB.new()
	if not fresh_db.load_theme(str(d.get("theme_id", ""))):
		errors = fresh_db.errors
		return false
	var fresh_world = World.new()
	fresh_world.db = fresh_db
	fresh_world.from_dict(d)
	db = fresh_db
	world = fresh_world
	return true

func save_to(path: String) -> bool:
	## Binary Variant format: bit-exact floats and int/float types. Godot's JSON parser does
	## not read long float strings back exactly, which broke determinism after load.
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		errors = ["cannot write %s" % path]
		return false
	f.store_var(save_dict())
	return true

func load_from(path: String) -> bool:
	if not FileAccess.file_exists(path):
		errors = ["no save at %s" % path]
		return false
	var d = null
	var f := FileAccess.open(path, FileAccess.READ)
	if f.get_length() > 0 and char(f.get_8()) == "{":
		d = JSON.parse_string(FileAccess.get_file_as_string(path))  # legacy JSON save
	else:
		f.seek(0)
		d = f.get_var()
	if typeof(d) != TYPE_DICTIONARY:
		errors = ["corrupt save %s" % path]
		return false
	return load_dict(d)

## Human-readable export for debugging (not used for loading; may lose float precision).
func export_json(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(save_dict(), "\t", true, true))
	return true

## Hot-reload all JSON for the current theme. Returns validation errors (empty = ok).
func reload_data() -> Array:
	var fresh = DataDB.new()
	if not fresh.load_theme(db.theme_id):
		return fresh.errors
	var verr: Array = fresh.validate()
	if not verr.is_empty():
		return verr
	db = fresh
	world.db = fresh
	return []
