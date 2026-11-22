extends "res://tests/test_base.gd"

const World = preload("res://engine/model/world.gd")
const Character = preload("res://engine/model/character.gd")
const Org = preload("res://engine/model/org.gd")
const Text = preload("res://engine/core/text.gd")

var w

func _world():
	w = World.new()
	w.db = mini_db()
	w.rng.seed = 7
	w.turn = 100
	var o = Org.new()
	o.id = "o1"; o.name = "Clan One"; o.leader_id = "a"
	w.orgs["o1"] = o
	for d in [["a", "Al", 40, ["brave"]], ["b", "Bea", 30, ["craven"]]]:
		var c = Character.new()
		c.id = d[0]; c.name = d[1]; c.birth_turn = w.turn - d[2] * 4; c.traits = d[3]
		c.gender = "m"; c.org_id = "o1"
		c.stats = {"might": 5.0, "wits": 3.0}
		c.resources = {"coin": 20.0}
		w.characters[c.id] = c
	w.characters["b"].spouse_id = "a"
	w.characters["a"].spouse_id = "b"
	return Expr.make_ctx(w, w.characters["a"], w.characters["b"])

func test_values() -> void:
	var ctx = _world()
	eq(Expr.num(["+", 1, 2, 3], ctx), 6.0, "+")
	eq(Expr.num(["-", 10, 3, 2], ctx), 5.0, "-")
	eq(Expr.num(["-", 4], ctx), -4.0, "unary -")
	eq(Expr.num(["/", 1, 0], ctx), 0.0, "div by zero is 0")
	eq(Expr.num(["clamp", 150, 0, 100], ctx), 100.0, "clamp")
	eq(Expr.num(["stat", "actor", "might"], ctx), 7.0, "stat incl trait bonus")
	eq(Expr.num(["stat", "target", "might"], ctx), 3.0, "stat incl trait malus")
	eq(Expr.num(["age", "actor"], ctx), 40.0, "age")
	eq(Expr.num(["res", "actor", "coin"], ctx), 20.0, "res")
	eq(Expr.num(["if", ["has_trait", "actor", "brave"], 1, 2], ctx), 1.0, "if")
	eq(Expr.num(["tun", "adult_age"], ctx), 16.0, "tunable")
	eq(Expr.num(["count", ["org_members", "actor"], ["has_trait", "it", "craven"]], ctx), 1.0, "count+it")

func test_conditions() -> void:
	var ctx = _world()
	check(Expr.cond(["and", ["is_alive", "actor"], ["is_adult", "target"]], ctx), "and")
	check(not Expr.cond(["or", ["false"], ["has_trait", "actor", "craven"]], ctx), "or")
	check(Expr.cond(["is_spouse", "actor", "target"], ctx), "spouse")
	check(Expr.cond(["is", "actor.spouse", "target"], ctx), "scope nav")
	check(Expr.cond(["is", "actor.org.leader", "actor"], ctx), "chained nav")
	check(Expr.cond(["is_leader", "actor"], ctx), "leader")
	check(not Expr.cond(["is_leader", "target"], ctx), "not leader")
	check(not Expr.cond(["is_alive", "nobody_here"], ctx), "null scope is false")
	check(Expr.cond(["==", "abc", "abc"], ctx), "string eq")
	check(Expr.cond(null, ctx), "null cond passes")

func test_effects() -> void:
	var ctx = _world()
	Expr.run([["add_res", "actor", "coin", -30], ["add_trait", "target", "clever"],
		["set_flag", "actor", "marked", 2], ["set_var", "target", "x", 5]], ctx)
	eq(w.characters["a"].resources["coin"], 0.0, "resource min clamps at 0")
	check(w.characters["b"].has_trait("clever"), "trait added")
	check(w.characters["a"].has_flag(w, "marked"), "flag set")
	w.turn += 2
	check(not w.characters["a"].has_flag(w, "marked"), "flag expired")
	eq(w.characters["b"].vars["x"], 5.0, "var")
	Expr.run(["add_res", "actor", "alarm", 500], ctx)
	eq(w.orgs["o1"].resources["alarm"], 100.0, "org-scoped resource routes to org and clamps")
	Expr.run([["if", ["has_trait", "actor", "brave"], [["add_res", "actor", "fame", 1]], [["add_res", "actor", "fame", -1]]]], ctx)
	eq(Expr.get_res(w, w.characters["a"], "fame"), 1.0, "if effect")
	Expr.run([["pick", "best", ["org_members", "actor"], ["true"], ["stat", "it", "wits"]],
		["add_res", "scope:best", "coin", 7]], ctx)
	check(w.characters["b"].resources["coin"] >= 7.0 or w.characters["a"].resources["coin"] >= 7.0, "pick+saved scope")

func test_text() -> void:
	var ctx = _world()
	eq(Text.render("{actor.name} loves {target.name}", ctx), "Al loves Bea", "names")
	eq(Text.render("{actor.spouse.name}/{actor.org.name}/{term.org}", ctx), "Bea/Clan One/Clan", "nav + terms")
	eq(Text.render("{actor.res.coin} {actor.stat.might}", ctx), "20 7", "res/stat")
	eq(Text.render("{nope.name}", ctx), "{nope.name}", "unknown stays visible")
