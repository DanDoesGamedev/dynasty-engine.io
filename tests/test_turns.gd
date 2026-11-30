extends "res://tests/test_base.gd"

const A = preload("res://engine/systems/actions.gd")

func test_action_check_and_perform() -> void:
	var g = mini_game()
	var w = g.world
	eq(g.check("gift", "cal"), "", "gift allowed")
	var r: Dictionary = g.perform("gift", "cal")
	eq(r["outcome"], "success", "gift success")
	eq(w.get_char("arn").ap, 1, "AP spent")
	eq(w.get_char("arn").resources["coin"], 45.0, "coin spent")
	check(w.get_char("cal").has_flag(w, "got_gift"), "on_action event fired")
	check(g.check("gift", "arn") != "", "cannot target self")
	g.perform("rest")
	check(g.check("rest").begins_with("Needs"), "out of AP: " + g.check("rest"))

func test_territory_action() -> void:
	var g = mini_game(5)
	var w = g.world
	eq(g.check("seize", "", "t3"), "Not possible", "not adjacent")
	eq(g.check("seize", "", "t2"), "", "adjacent unowned")
	var r: Dictionary = g.perform("seize", "", "t2")
	check(r["outcome"] in ["success", "failure"], "resolved")
	if r["outcome"] == "success":
		eq(w.get_territory("t2").owner_id, "o_a", "transferred")

func test_accept_decline() -> void:
	var g = mini_game()
	var w = g.world
	# Eve thinks little of Bo -> declines (accept = opinion + 5 must be > 0)
	var bo = w.get_char("bo")
	var eve = w.get_char("eve")
	load("res://engine/systems/opinion.gd").add_mod(w, eve, bo, -50, 10, "Dislike")
	bo.ap = 2
	var r: Dictionary = A.perform(w, bo, "propose", eve)
	eq(r["outcome"], "declined", "declined")
	load("res://engine/systems/opinion.gd").add_mod(w, eve, bo, 50, 10, "Dislike")
	r = A.perform(w, bo, "propose", eve)
	eq(r["outcome"], "success", "accepted")
	eq(bo.spouse_id, "eve", "married")

func test_death_and_succession() -> void:
	var g = mini_game()
	var w = g.world
	var L = load("res://engine/systems/lifecycle.gd")
	L.kill(w, w.get_char("cal"), "test")
	var o = w.get_org("o_b")
	eq(o.leader_id, "eve", "seniority law: eldest adult of house")
	check(not w.get_char("cal").alive, "dead")

func test_player_succession_and_game_over() -> void:
	var g = mini_game()
	var w = g.world
	var L = load("res://engine/systems/lifecycle.gd")
	L.kill(w, w.get_char("arn"), "test")
	eq(w.player_id, "bo", "player continues as eldest child")
	eq(w.get_org("o_a").leader_id, "bo", "bo leads")
	check(not w.game_over, "game continues")
	eq(w.get_char("dee").spouse_id, "", "widowed")
	L.kill(w, w.get_char("bo"), "test")
	# Dee is same house (Ash) and adult -> eldest of house
	eq(w.player_id, "dee", "falls to house")
	L.kill(w, w.get_char("dee"), "test")
	check(w.game_over, "no heir of the bloodline -> game over")

func test_births_happen() -> void:
	var g = mini_game(11)
	var w = g.world
	w.db.tunables["fertility_pct"] = 100
	w.db.tunables["death_young_pct_per_year"] = 0
	w.db.tunables["death_base_pct_per_year"] = 0
	w.db.tunables["death_pct_per_year_over"] = 0
	var before: int = w.characters.size()
	g.end_turn()
	check(w.characters.size() > before, "a child was born")
	var dee = w.get_char("dee")
	var kid = w.get_char(dee.children[-1])
	eq(kid.house_id, "h_a", "lineage via gender flag")
	eq(kid.org_id, "o_a", "child joins org")
	eq(kid.age(w), 0, "newborn")

func test_turn_resets_ap_and_blocks_on_pending() -> void:
	var g = mini_game()
	var w = g.world
	g.perform("rest")
	w.pending_events.append({"event_id": "windfall", "title": "t", "text": "", "options": [{"index": 0, "text": "a"}], "scopes": {"actor": "arn", "scopes": {}}})
	check(not g.end_turn(), "blocked by pending event")
	check(g.choose(0, 0), "choose")
	eq(w.get_char("arn").resources["coin"], 60.0, "option effect applied")
	check(g.end_turn(), "turn ends")
	eq(w.turn, 1, "turn advanced")
	eq(w.get_char("arn").ap, 2, "AP reset")

func test_child_parents_follow_gender_lineage() -> void:
	var g = mini_game()
	var w = g.world
	var F = load("res://engine/factories/character_factory.gd")
	var kid = F.spawn_child(w, w.get_char("dee"), w.get_char("arn"))
	eq(kid.father_id, "arn", "father is the lineage-gender parent")
	eq(kid.mother_id, "dee", "mother is the other parent")
	eq(kid.house_id, "h_a", "house")
