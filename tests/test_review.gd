extends "res://tests/test_base.gd"
## Regression tests from the independent review (review/fable-1).

const L = preload("res://engine/systems/lifecycle.gd")
const Ev = preload("res://engine/systems/events.gd")
const Succ = preload("res://engine/systems/succession.gd")
const CF = preload("res://engine/factories/character_factory.gd")
const Inv = preload("res://engine/debug/invariants.gd")
const V = preload("res://engine/core/validator.gd")
const A = preload("res://engine/systems/actions.gd")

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

func test_scheme_action_without_character_target_is_safe() -> void:
	var g = mini_game()
	var w = g.world
	w.db.defs["actions"]["bad_scheme"] = {"id": "bad_scheme", "name": "Bad", "target": "none",
		"scheme": "murder", "cost": {"ap": 1}}
	var r: Dictionary = g.perform("bad_scheme")
	check(not r.get("ok", false) or r.get("outcome", "") != "scheme_started", "no scheme without a target")
	check(w.schemes.is_empty(), "no scheme record created")

func test_validator_rejects_scheme_action_without_character_target() -> void:
	var db = mini_db()
	db.defs["actions"]["bad_scheme"] = {"id": "bad_scheme", "name": "Bad", "target": "none", "scheme": "murder"}
	var errs: Array = db.validate()
	var found := false
	for e in errs:
		if str(e).find("bad_scheme") >= 0:
			found = true
	check(found, "validator flags it: %s" % str(errs))

# ---------------------------------------------------------------------- events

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

func test_set_leader_rejects_dead_character() -> void:
	var g = mini_game()
	var w = g.world
	var cal = w.get_char("cal")
	L.kill(w, w.get_char("bo"), "test")
	Expr.run([["set_leader", "#o_a", "#bo"]], Expr.make_ctx(w))
	eq(w.get_org("o_a").leader_id, "arn", "dead character cannot be installed")
	check(Inv.check(w).is_empty(), "invariants: %s" % str(Inv.check(w)))
	check(cal.alive, "sanity")

func test_cannot_join_or_own_via_dissolved_org() -> void:
	var g = mini_game()
	var w = g.world
	Succ.dissolve(w, w.get_org("o_b"))
	Expr.run([["join_org", "#bo", "#o_b"], ["transfer_territory", "#t1", "#o_b"]], Expr.make_ctx(w))
	eq(w.get_char("bo").org_id, "o_a", "cannot join a dissolved org")
	eq(w.get_territory("t1").owner_id, "o_a", "cannot give land to a dissolved org")
	check(Inv.check(w).is_empty(), "invariants: %s" % str(Inv.check(w)))

func test_living_player_leaving_leadership_keeps_control() -> void:
	var g = mini_game()
	var w = g.world
	Expr.run([["leave_org", "#arn"]], Expr.make_ctx(w))
	eq(w.player_id, "arn", "player is alive and stays the player")
	eq(w.get_org("o_a").leader_id, "bo", "heir leads the org")
	check(not w.game_over, "game continues")

# ------------------------------------------------------------------ validator

func test_validator_checks_succession_pools_and_event_triggers() -> void:
	var db = mini_db()
	db.defs["succession"]["bad"] = {"id": "bad", "name": "Bad", "pools": ["not_a_pool"]}
	db.defs["events"]["typo"] = {"id": "typo", "title": "T", "trigger": "on_trun"}
	db.defs["events"]["ghost"] = {"id": "ghost", "title": "T", "trigger": "on_action:no_such_action"}
	var errs := "\n".join(db.validate())
	check(errs.find("not_a_pool") >= 0, "bad pool flagged")
	check(errs.find("on_trun") >= 0, "bad trigger flagged")
	check(errs.find("no_such_action") >= 0, "bad trigger ref flagged")

func test_validator_checks_scenario_org_leader_membership() -> void:
	var db = mini_db()
	var sc = db.get_def("scenarios", "vale")
	for c in sc["characters"]:
		if c["id"] == "cal":
			c["org"] = "o_a"   # leader of o_b now belongs to o_a
	var errs := "\n".join(db.validate())
	check(errs.find("o_b") >= 0 and errs.find("member") >= 0, "leader outside own org flagged: %s" % errs)

func test_variadic_minus_min_max_need_an_argument() -> void:
	var db = mini_db()
	db.defs["opinion_rules"]["bad"] = {"id": "bad", "value": ["-"]}
	var errs := "\n".join(db.validate())
	check(errs.find("'-'") >= 0, "empty minus flagged: %s" % errs)
	var w = mini_game().world
	var ctx := Expr.make_ctx(w)
	eq(Expr.num(["-"], ctx), 0.0, "empty minus is harmless at runtime")
	eq(Expr.num(["min"], ctx), 0.0, "empty min is finite")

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

func test_ui_load_after_spectate_save_does_not_stay_in_autoplay() -> void:
	var g = mini_game(4)
	var gs = load("res://ui/game_screen.gd").new()
	gs.game = g
	tree.root.add_child(gs)
	gs._on_spectate()
	g.autoplay(1)          # what the spectate timer does
	gs._on_save()
	gs._on_load()
	check(not gs.game.world.autoplay, "loaded game is not silently auto-played")
	check(not gs.spectate, "spectate toggle reset")
	DirAccess.remove_absolute(gs.save_path())
	gs.queue_free()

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

func test_ui_refresh_does_not_consume_game_rng() -> void:
	var g = mini_game(4)
	var w = g.world
	w.db.defs["actions"]["lucky"] = {"id": "lucky", "name": "Lucky", "target": "character",
		"valid": ["chance", 50], "success": ["rand", 10, 90], "cost": {"ap": 1}}
	var gs = load("res://ui/game_screen.gd").new()
	gs.game = g
	tree.root.add_child(gs)
	gs._select_char("cal")
	var st: int = w.rng.state
	for i in 3:
		gs.refresh()
	eq(str(w.rng.state), str(st), "refresh leaves the rng stream untouched")
	gs.queue_free()

func test_ai_does_not_queue_duplicate_requests_to_player() -> void:
	var g = mini_game()
	var w = g.world
	w.db.defs["actions"]["petition"] = {"id": "petition", "name": "Petition", "target": "character",
		"ask_player": true, "accept": 1, "cost": {"ap": 1}, "on_success": [], "ai_weight": 1}
	var cal = w.get_char("cal")
	cal.ap = 3
	var arn = w.player()
	var r1: Dictionary = A.perform(w, cal, "petition", arn)
	eq(r1["outcome"], "asked", "first request queued")
	var r2: Dictionary = A.perform(w, cal, "petition", arn)
	check(not r2.get("ok", false), "second identical request refused: %s" % str(r2))
	eq(w.pending_events.size(), 1, "only one pending request")
	eq(cal.ap, 2, "no AP burned on the refused duplicate")

func test_player_continues_via_house_when_first_choice_heir_is_outside_it() -> void:
	var g = mini_game()
	var w = g.world
	w.player_id = "dee"
	# Dee's only adult child belongs to another house, but her husband Arn is Ash.
	w.get_char("bo").house_id = "h_b"
	L.kill(w, w.get_char("dee"), "test")
	check(not w.game_over, "game continues: %s" % w.game_over_reason)
	eq(w.player_id, "arn", "falls through to a same-house adult")

func test_pending_events_of_a_dead_player_are_dropped_immediately() -> void:
	var g = mini_game()
	var w = g.world
	w.pending_events.append({"event_id": "windfall", "title": "t", "text": "", "turn": 0,
		"options": [{"index": 0, "text": "a"}], "scopes": {"actor": "arn", "scopes": {}}})
	L.kill(w, w.get_char("arn"), "test")
	eq(w.player_id, "bo", "bo continues")
	eq(w.pending_events.size(), 0, "stale choice for the dead character removed")
	check(g.end_turn(), "turn can end")

func test_pending_event_survives_save_and_load() -> void:
	var g = mini_game()
	var w = g.world
	Ev.fire(w, "windfall", Expr.make_ctx(w, w.player(), null))
	var g2 = load("res://engine/game.gd").new()
	check(g2.load_dict(JSON.parse_string(JSON.stringify(g.save_dict()))), "load")
	eq(g2.world.pending_events.size(), 1, "pending restored")
	var coin: float = g2.world.player().resources["coin"]
	check(g2.choose(0, 0), "choose after load")
	eq(g2.world.player().resources["coin"], coin + 10.0, "option effect ran")
