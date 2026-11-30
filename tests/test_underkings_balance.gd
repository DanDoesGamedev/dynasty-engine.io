extends "res://tests/test_base.gd"
## Underkings balance locks: properties tuned in the review pass (turf snowball, heat teeth,
## Respect/Dread as spendable currencies). Deterministic: fixed seeds, loose bounds.

const Sys = preload("res://engine/sys.gd")

func _game(seed_value: int = 3):
	var g = load("res://engine/game.gd").new()
	check(g.new_game("underkings", "", seed_value), "starts: %s" % str(g.errors.slice(0, 3)))
	return g

func _act(g, id: String) -> Dictionary:
	return g.world.db.get_def("actions", id)

func test_new_actions_exist() -> void:
	var g = _game()
	for id in ["banquet", "pull_strings", "demand_tribute"]:
		check(_act(g, id) != null, "action %s present" % id)

func test_landless_family_can_strike_anywhere() -> void:
	var g = _game()
	var w = g.world
	for t in w.territories_of("o_vitale"):
		t.owner_id = ""
	eq(w.territories_of("o_vitale").size(), 0, "stripped")
	eq(g.check("take_turf", "", "t_navy_yard"), "", "landless Boss may strike a non-adjacent turf")
	# a Family that still holds land keeps the adjacency rule
	var g2 = _game()
	check(g2.check("take_turf", "", "t_navy_yard") != "", "adjacency still applies when you own turf")

func test_big_family_has_harder_time_taking_turf() -> void:
	var g = _game()
	var w = g.world
	var act: Dictionary = _act(g, "take_turf")
	var vito = w.get_char("vito")
	var tt = w.territories["t_tenth_ave"]
	var small: float = Sys.actions().success_chance(w, vito, act, null, tt)
	var ids: Array = []
	for t in w.territories.values():
		if t.owner_id == "" or t.owner_id == "o_vitale":
			continue
		if t.id != "t_tenth_ave" and ids.size() < 8:
			ids.append(t.id)
	for id in ids:
		w.territories[id].owner_id = "o_vitale"
	var big: float = Sys.actions().success_chance(w, vito, act, null, tt)
	check(big < small - 10.0, "hegemon penalty: %s -> %s" % [small, big])

func test_no_turf_monopoly_after_100_turns() -> void:
	for s in [1]:
		var g = _game(s)
		g.autoplay(100)
		var best := 0
		var landless := 0
		for o in g.world.alive_orgs():
			var n: int = g.world.territories_of(o.id).size()
			best = max(best, n)
			if n == 0:
				landless += 1
		check(best <= 11, "seed %d: no Family holds nearly the whole map (best %d)" % [s, best])
		check(landless <= 2, "seed %d: at most two landless Families (%d)" % [s, landless])
		check(g.world.alive_orgs().size() == 4, "seed %d: all four alive" % s)

func test_raid_pinches_a_member() -> void:
	var g = _game()
	var w = g.world
	var boss = w.get_char("vito")
	w.orgs["o_vitale"].resources["heat"] = 45.0
	var ctx: Dictionary = Expr.make_ctx(w, boss, null)
	check(Sys.events().fire(w, "raid", ctx), "raid fires")
	var inside := 0
	for m in w.members("o_vitale"):
		if m.has_flag(w, "inside"):
			inside += 1
	check(inside >= 1, "a member is inside after a raid")
	check(not boss.has_flag(w, "inside"), "never the Boss")

func test_respect_buys_cooling() -> void:
	var g = _game()
	var w = g.world
	var p = g.player()
	p.resources["respect"] = 100.0
	w.orgs["o_vitale"].resources["heat"] = 50.0
	p.ap = 3
	eq(g.check("pull_strings"), "", "available with respect and heat")
	g.perform("pull_strings")
	check(float(w.orgs["o_vitale"].resources["heat"]) <= 33.0, "heat cut")
	check(float(p.resources["respect"]) <= 75.0, "respect spent")
	p.resources["respect"] = 5.0
	p.cooldowns.clear()
	check(g.check("pull_strings") != "", "cannot afford with no respect")

func test_tribute_depends_on_respect_and_dread() -> void:
	var g = _game()
	var w = g.world
	var vito = w.get_char("vito")
	var stan = w.get_char("stan")
	var act: Dictionary = _act(g, "demand_tribute")
	vito.resources["respect"] = 0.0
	vito.resources["dread"] = 0.0
	check(Sys.actions().acceptance(w, vito, act, stan, null) <= 0.0, "nobody pays an unknown")
	vito.resources["respect"] = 120.0
	vito.resources["dread"] = 120.0
	check(Sys.actions().acceptance(w, vito, act, stan, null) > 0.0, "a respected, feared Boss gets paid")

func test_perception_stats_decay() -> void:
	var g = _game()
	var w = g.world
	var boss = w.get_char("vito")
	boss.resources["respect"] = 200.0
	boss.resources["dread"] = 200.0
	w.orgs["o_vitale"].resources["heat"] = 30.0
	Sys.events().fire(w, "city_forgets", Expr.make_ctx(w, boss, null))
	check(float(boss.resources["respect"]) < 200.0, "respect fades")
	check(float(boss.resources["dread"]) < 200.0, "dread fades")
	check(float(w.orgs["o_vitale"].resources["heat"]) < 30.0, "heat cools a little on its own")

func test_pressure_is_felt_in_a_soak() -> void:
	var g = _game(2)
	g.world.autoplay = true
	var warm := 0
	var samples := 0
	var max_noto := 0.0
	for i in 80:
		g.end_turn()
		for o in g.world.alive_orgs():
			samples += 1
			if float(o.resources.get("heat", 0)) >= 20.0:
				warm += 1
			var l = g.world.leader_of(o)
			if l != null:
				max_noto = max(max_noto, float(l.resources.get("notoriety", 0)))
	check(float(warm) / float(max(1, samples)) >= 0.25, "Families spend real time above 20 heat (%d/%d)" % [warm, samples])
	check(max_noto >= 50.0, "someone's notoriety gets into surveillance range (%s)" % max_noto)
	check(int(g.world.counters.get("event:raid", 0)) + int(g.world.counters.get("event:task_force", 0)) >= 1, "law events actually fire")
