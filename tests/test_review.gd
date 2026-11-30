extends "res://tests/test_base.gd"
## Regression tests from the independent review (review/fable-1).

const L = preload("res://engine/systems/lifecycle.gd")
const Ev = preload("res://engine/systems/events.gd")
const Succ = preload("res://engine/systems/succession.gd")
const CF = preload("res://engine/factories/character_factory.gd")
const Inv = preload("res://engine/debug/invariants.gd")
const V = preload("res://engine/core/validator.gd")

var tree: SceneTree

# ------------------------------------------------------------------ save/load

func test_save_dict_is_an_independent_snapshot() -> void:
	var g = mini_game(7)
	var d: Dictionary = g.save_dict()
	var before := JSON.stringify(d)
	g.autoplay(15)
	eq(JSON.stringify(d), before, "snapshot unaffected by later play")
	# and loading from the dict must not alias the live world
	var g2 = load("res://engine/game.gd").new()
	check(g2.load_dict(d), "load from in-memory dict")
	g2.world.get_char("arn").resources["coin"] = 12345.0
	eq(JSON.stringify(d), before, "loaded world does not write through to the dict")

func test_failed_load_leaves_game_intact() -> void:
	var g = mini_game()
	var db_before = g.db
	var world_before = g.world
	check(not g.load_dict({"theme_id": "no_such_theme"}), "load fails")
	check(g.db == db_before, "db kept")
	check(g.world == world_before, "world kept")
	check(g.world.db == g.db, "world and game share one db")

# ----------------------------------------------------------------- id handling

func test_uid_never_collides_with_scenario_ids() -> void:
	var g = mini_game()
	var w = g.world
	w.next_uid = 1
	var u0: int = w.next_uid
	CF.create(w, {"id": "c3", "gender": "m"})
	eq(w.next_uid, u0, "creating with an explicit id does not burn a uid")
	var n: int = w.characters.size()
	for i in 4:
		CF.create(w, {"gender": "m"})
	eq(w.characters.size(), n + 4, "generated ids did not overwrite the scenario's c3")

# --------------------------------------------------------------------- actions

func test_event_trigger_recursion_is_bounded() -> void:
	var g = mini_game()
	var w = g.world
	w.db.defs["events"]["ping"] = {"id": "ping", "title": "Ping", "trigger": "manual",
		"immediate": [["trigger_event", "pong"]]}
	w.db.defs["events"]["pong"] = {"id": "pong", "title": "Pong", "trigger": "manual",
		"immediate": [["trigger_event", "ping"]]}
	Ev.fire(w, "ping", Expr.make_ctx(w, w.get_char("cal"), null))
	check(true, "returned without overflowing the stack")

# ------------------------------------------------------------ org / leadership

func test_core_tunables_cover_every_engine_lookup() -> void:
	var rx := RegEx.new()
	rx.compile("tun[fi]?\\(\"([a-z_]+)\"\\)")
	var core: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/core/tunables.json"))
	var missing: Array = []
	for dir in ["res://engine/systems", "res://engine/core", "res://engine/factories", "res://engine/model", "res://engine"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			for m in rx.search_all(FileAccess.get_file_as_string(dir.path_join(f))):
				if not core.has(m.get_string(1)):
					missing.append("%s:%s" % [f, m.get_string(1)])
	check(missing.is_empty(), "tunables used but not in core: %s" % str(missing))

# -------------------------------------------------------------------------- UI

func test_ui_family_filter_ignores_houseless_players() -> void:
	var g = mini_game(4)
	var w = g.world
	var p = w.player()
	var rel_ids := {}
	for r in w.relatives(p):
		rel_ids[r.id] = true
	for c in w.alive_chars():
		if not rel_ids.has(c.id):
			c.house_id = ""     # strangers without a house
	p.house_id = ""
	var gs = load("res://ui/game_screen.gd").new()
	gs.game = g
	tree.root.add_child(gs)
	gs._set_filter("family")
	var shown := 0
	for b in gs.people_box.get_children():
		if b is Button:
			shown += 1
	# only real relatives (dee, bo) -- not every houseless stranger
	var rel: int = w.relatives(w.player()).size()
	var houseless := 0
	for c in w.alive_chars():
		if c.house_id == "" and c != w.player():
			houseless += 1
	check(houseless > 0 and shown <= rel, "houseless strangers are not family (shown %d rel %d)" % [shown, rel])
	gs.queue_free()
