extends "res://tests/test_base.gd"

const Ev = preload("res://engine/systems/events.gd")
const Off = preload("res://engine/systems/offices.gd")
const Sch = preload("res://engine/systems/schemes.gd")
const Kn = preload("res://engine/systems/knowledge.gd")
const AI = preload("res://engine/systems/ai.gd")
const A = preload("res://engine/systems/actions.gd")
const Inv = preload("res://engine/debug/invariants.gd")

func test_events_player_queue_and_ai_choice() -> void:
	var g = mini_game()
	var w = g.world
	check(Ev.fire(w, "windfall", Expr.make_ctx(w, w.player(), null)), "fires for player")
	eq(w.pending_events.size(), 1, "queued for player")
	eq(w.pending_events[0]["text"], "Arn finds a purse.", "text rendered")
	var cal = w.get_char("cal")
	var before: float = cal.resources["coin"] + cal.resources["fame"]
	check(Ev.fire(w, "windfall", Expr.make_ctx(w, cal, null)), "fires for AI")
	check(cal.resources["coin"] + cal.resources["fame"] > before, "AI picked an option")
	eq(w.pending_events.size(), 1, "AI events not queued")

func test_event_condition_cooldown() -> void:
	var g = mini_game()
	var w = g.world
	var ctx := Expr.make_ctx(w, w.player(), null)
	check(not Ev.fire(w, "alarm_raised", ctx), "condition false")
	w.get_org("o_a").resources["alarm"] = 30.0
	check(Ev.fire(w, "alarm_raised", ctx), "condition true")
	eq(w.get_org("o_a").resources["alarm"], 20.0, "immediate effect")
	check(not Ev.fire(w, "alarm_raised", ctx), "cooldown blocks")
	w.turn += 4
	check(Ev.fire(w, "alarm_raised", ctx), "cooldown over")

func test_offices() -> void:
	var g = mini_game()
	var w = g.world
	var bo = w.get_char("bo")
	eq(Off.can_appoint(w, bo, "steward"), "No free slots", "slot taken by dee")
	eq(Off.can_appoint(w, w.get_char("arn"), "reeve", w.get_territory("t1")), "The leader cannot hold an office", "leader")
	eq(Off.can_appoint(w, bo, "reeve", w.get_territory("t3")), "Needs a territory you hold", "foreign territory")
	eq(g.appoint("bo", "reeve", "t1"), "", "appoint via game")
	eq(bo.office_target, "t1", "job target")
	var coin0: float = w.player().resources["coin"]
	Off.tick(w)
	# steward adds wits (7+3 clever=10), reeve adds 1
	eq(w.player().resources["coin"], coin0 + 11.0, "per_turn office yields")
	Expr.run(["transfer_territory", "#t1", "#o_b"], Expr.make_ctx(w))
	eq(bo.office_id, "", "losing the territory vacates the job")
	check(Inv.check(w).is_empty(), "invariants: %s" % str(Inv.check(w)))

func test_ai_fill_offices() -> void:
	var g = mini_game()
	var w = g.world
	var holders: Array = w.office_holders("o_b", "steward")
	eq(holders.size(), 1, "AI org filled steward at start")
	eq(w.office_holders("o_a", "reeve").size(), 0, "player org untouched")

func test_scheme_lifecycle() -> void:
	var g = mini_game()
	var w = g.world
	var r: Dictionary = g.perform("plot_murder", "cal")
	eq(r["outcome"], "scheme_started", "scheme from action")
	check(Sch.in_scheme(w, w.player(), "murder"), "in scheme")
	w.db.single("lifecycle").erase("death_chance")
	var sc = w.schemes.values()[0]
	for i in 10:
		Sch.tick(w)
		if w.schemes.is_empty():
			break
	check(w.schemes.is_empty(), "scheme resolved")
	if not w.get_char("cal").alive:
		eq(w.get_char("cal").death_cause, "murdered", "murdered")
		eq(w.get_char("cal").killer_id, "arn", "killer recorded")
		eq(w.get_org("o_b").leader_id, "eve", "succession after murder")
	check(Inv.check(w).is_empty(), "invariants: %s" % str(Inv.check(w)))

func test_scheme_discovery() -> void:
	var g = mini_game(3)
	var w = g.world
	w.db.get_def("schemes", "murder")["discovery"] = 100
	w.db.get_def("schemes", "murder")["progress"] = 1
	g.perform("plot_murder", "cal")
	Sch.tick(w)
	check(w.schemes.values()[0]["discovered"], "discovered")
	check(load("res://engine/systems/opinion.gd").get_opinion(w, w.get_char("cal"), w.player()) <= -50, "on_discovered effect")

func test_secrets_truth_and_spread() -> void:
	var g = mini_game()
	var w = g.world
	var arn = w.player()
	var dee = w.get_char("dee")
	var lie: Dictionary = Kn.create(w, dee, "affair", false, arn)
	check(not lie["known_by"].has("dee"), "subject doesn't 'know' a false rumour")
	check(Kn.knows_about(w, arn, dee, "affair"), "knower believes it")
	check(not Kn.has_secret(w, dee, "affair"), "has_secret only counts true secrets")
	var cal = w.get_char("cal")
	check(not Kn.knows_about(w, arn, cal, "any"), "arn doesn't know cal's debt")
	check(Kn.learn_about(w, arn, cal, "any"), "learn")
	check(Kn.knows_about(w, arn, cal, "debt"), "now knows")
	var fame0 := Expr.get_res(w, cal, "fame")
	Kn.expose(w, cal, "debt", Expr.make_ctx(w))
	eq(Expr.get_res(w, cal, "fame"), fame0 - 3.0, "on_expose effect")
	check(w.get_char("bo").known_secrets.size() > 0, "exposed = everyone knows")
	var fame1 := Expr.get_res(w, dee, "fame")
	Kn.expose(w, dee, "affair", Expr.make_ctx(w))
	eq(Expr.get_res(w, dee, "fame"), fame1 + 1.0, "false secret uses on_expose_false")

func test_hooks() -> void:
	var g = mini_game()
	var w = g.world
	var arn = w.player()
	var cal = w.get_char("cal")
	Kn.add_hook(w, arn, cal, 1, 5)
	eq(Kn.hook_strength(w, arn, cal), 1, "weak hook")
	check(Expr.cond(["has_hook", "actor", "target"], Expr.make_ctx(w, arn, cal)), "has_hook cond")
	Kn.use_hook(w, arn, cal)
	eq(Kn.hook_strength(w, arn, cal), 0, "weak hook spent")
	Kn.add_hook(w, arn, cal, 2, -1)
	Kn.use_hook(w, arn, cal)
	eq(Kn.hook_strength(w, arn, cal), 2, "strong hook persists")
	Kn.add_hook(w, cal, arn, 1, 2)
	w.turn += 2
	Kn.expire(w)
	eq(Kn.hook_strength(w, cal, arn), 0, "hook expired")

func test_ai_takes_actions_but_not_for_player() -> void:
	var g = mini_game(8)
	var w = g.world
	var p_ap: int = w.player().ap
	AI.run(w)
	eq(w.player().ap, p_ap, "AI never spends the player's AP")
	check(int(w.counters.get("actions", 0)) > 0, "NPCs acted")

func test_ask_player() -> void:
	var g = mini_game()
	var w = g.world
	w.db.get_def("actions", "gift")["accept"] = 1
	w.db.get_def("actions", "gift")["ask_player"] = true
	var cal = w.get_char("cal")
	var r: Dictionary = A.perform(w, cal, "gift", w.player())
	eq(r["outcome"], "asked", "player is asked")
	eq(w.pending_events[0]["event_id"], "_ask", "synthetic event")
	check(g.choose(0, 0), "accept")
	check(w.player().has_flag(w, "got_gift"), "accepted action resolved")

func test_long_run_invariants() -> void:
	var g = mini_game(21)
	for i in 150:
		g.autoplay(1)
		var bad: Array = Inv.check(g.world)
		if not bad.is_empty():
			check(false, "turn %d: %s" % [g.world.turn, str(bad)])
			return
		if g.world.game_over:
			break
	check(true)

func test_notify_only_for_acting_player() -> void:
	var g = mini_game()
	var w = g.world
	var n0: int = w.logbook.size()
	Expr.run(["notify", "x"], Expr.make_ctx(w, w.get_char("cal"), w.player()))
	eq(w.logbook.size(), n0, "rival's notify not shown to player")
	Expr.run(["notify", "y"], Expr.make_ctx(w, w.player(), w.get_char("cal")))
	eq(w.logbook.size(), n0 + 1, "player's own notify shown")
	eq(w.date_string(), "Spring Year 1", "date has single spaces")

func test_secrets_about_dead_are_pruned() -> void:
	var g = mini_game()
	var w = g.world
	eq(w.secrets.size(), 1, "cal's debt")
	load("res://engine/systems/lifecycle.gd").kill(w, w.get_char("cal"), "test")
	Kn.expire(w)
	eq(w.secrets.size(), 0, "pruned")
	eq(w.get_char("eve").known_secrets.size(), 0, "knower's list cleaned")

func test_names_prefer_unused() -> void:
	var g = mini_game()
	var w = g.world
	var F = load("res://engine/factories/character_factory.gd")
	w.db.singles["names"]["f"] = ["Dee", "Eve", "Zed"]
	for i in 10:
		eq(F.random_name(w, "f"), "Zed", "only unused name is chosen")
	w.db.singles["names"]["f"] = ["Dee"]
	eq(F.random_name(w, "f"), "Dee", "falls back when every name is taken")

func test_textless_events_dont_spam_log() -> void:
	var g = mini_game()
	var w = g.world
	var n0: int = w.logbook.size()
	Ev.fire(w, "on_gift", Expr.make_ctx(w, w.get_char("cal"), w.player()))
	eq(w.logbook.size(), n0, "no-text event involving the player stays silent")

func test_opinion_memo_is_scoped() -> void:
	var g = mini_game()
	var w = g.world
	var O = load("res://engine/systems/opinion.gd")
	var a = w.get_char("cal")
	var b = w.player()
	O.memo_begin()
	var v1: int = O.get_opinion(w, a, b)
	O.add_mod(w, a, b, 40, 5, "X")
	eq(O.get_opinion(w, a, b), v1, "memo holds during scoring")
	O.memo_end()
	eq(O.get_opinion(w, a, b), v1 + 40, "memo cleared after scoring")
	check(not O.memo_on, "memo off")

func test_landless_ai_still_considers_territories() -> void:
	var g = mini_game(4)
	var w = g.world
	for t in w.territories.values():
		if t.owner_id == "o_b":
			t.owner_id = ""
	var cal = w.get_char("cal")
	# Make seize valid anywhere for this test, then check the AI can pick a territory action.
	w.db.get_def("actions", "seize")["valid"] = ["not", ["owns", "actor", "territory"]]
	w.db.get_def("actions", "seize")["ai_weight"] = 100
	cal.ap = 2
	check(load("res://engine/systems/ai.gd").act_once(w, cal), "acted")
	check(int(w.counters.get("action:seize", 0)) == 1, "landless AI chose a territory action")

func test_resource_decay_field() -> void:
	var g = mini_game()
	var w = g.world
	w.db.get_def("resources", "fame")["decay"] = ["-", ["/", ["res", "actor", "fame"], 2]]
	w.db.get_def("resources", "alarm")["decay"] = -3
	w.player().resources["fame"] = 10.0
	w.get_org("o_a").resources["alarm"] = 10.0
	load("res://engine/systems/turn.gd").resources_tick(w)
	eq(w.player().resources["fame"], 5.0, "character resource decays by expression")
	eq(w.get_org("o_a").resources["alarm"], 7.0, "org resource decays")

func test_single_option_player_event_autoresolves() -> void:
	var g = mini_game()
	var w = g.world
	var e = w.db.get_def("events", "windfall")
	e["options"][1]["condition"] = ["false"]
	var coin0: float = w.player().resources["coin"]
	Ev.fire(w, "windfall", Expr.make_ctx(w, w.player(), null))
	eq(w.pending_events.size(), 0, "not queued")
	eq(w.player().resources["coin"], coin0 + 10.0, "only option applied")
	e["always_ask"] = true
	w.event_history.clear()
	Ev.fire(w, "windfall", Expr.make_ctx(w, w.player(), null))
	eq(w.pending_events.size(), 1, "always_ask still asks")
