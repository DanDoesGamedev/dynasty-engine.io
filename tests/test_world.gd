extends "res://tests/test_base.gd"

func test_scenario_builds() -> void:
	var g = mini_game()
	var w = g.world
	eq(w.player_id, "arn", "player")
	var arn = w.get_char("arn")
	eq(arn.spouse_id, "dee", "spouse")
	eq(w.get_char("dee").spouse_id, "arn", "spouse mirrored")
	check(arn.children.has("bo"), "father gets child")
	check(w.get_char("dee").children.has("bo"), "mother gets child")
	eq(arn.age(w), 40, "age")
	eq(w.members("o_b").size(), 4, "generated followers join org")
	eq(w.get_char("dee").office_id, "steward", "scenario office")
	check(w.get_territory("t2").adj.has("t1"), "adjacency")
	eq(w.get_org("o_a").resources.get("alarm", -1.0), 0.0, "org resource initialised")
	eq(arn.resources["coin"], 50.0, "resource override")
	eq(arn.resources["fame"], 0.0, "resource default")
	eq(arn.ap, 2, "AP from theme tunable")
	check(w.get_char("eve").known_secrets.size() == 1, "secret known_by")
	check(w.get_char("cal").known_secrets.size() == 1, "subject knows own true secret")

func test_opinion() -> void:
	var g = mini_game()
	var w = g.world
	var O = load("res://engine/systems/opinion.gd")
	var arn = w.get_char("arn")
	var dee = w.get_char("dee")
	var cal = w.get_char("cal")
	# spouse 20 + same org 5 + same house 5
	eq(O.get_opinion(w, arn, dee), 30, "spouse/org/house rules")
	# brave vs craven -10
	eq(O.get_opinion(w, arn, cal), -10, "opposite traits")
	O.add_mod(w, cal, arn, 25, 3, "Gift")
	O.add_mod(w, cal, arn, 25, 3, "Gift")
	eq(O.get_opinion(w, cal, arn), 15, "labelled mod refreshes, not stacks")
	w.turn += 3
	O.expire(w)
	eq(O.get_opinion(w, cal, arn), -10, "mod expires")

func test_save_load_roundtrip() -> void:
	var g = mini_game(42)
	g.autoplay(20)
	var d1: Dictionary = g.save_dict()
	var json1 := JSON.stringify(d1, "", true, true)
	var g2 = load("res://engine/game.gd").new()
	check(g2.load_dict(bytes_to_var(var_to_bytes(d1))), "load ok")
	var json2 := JSON.stringify(g2.save_dict(), "", true, true)
	eq(json2, json1, "save -> load -> save is identical")
	# Determinism after load: both continue identically.
	g.autoplay(10)
	g2.autoplay(10)
	eq(JSON.stringify(g2.save_dict()), JSON.stringify(g.save_dict()), "continuation is deterministic")

func test_save_file() -> void:
	var g = mini_game(3)
	var path := "user://test_save.json"
	check(g.save_to(path), "save file")
	var g2 = load("res://engine/game.gd").new()
	check(g2.load_from(path), "load file")
	eq(g2.world.player_id, "arn", "player restored")
	DirAccess.remove_absolute(path)

func test_same_seed_same_game() -> void:
	var a = mini_game(99)
	var b = mini_game(99)
	a.autoplay(30)
	b.autoplay(30)
	eq(JSON.stringify(a.save_dict()), JSON.stringify(b.save_dict()), "seeded runs match")

func test_save_file_preserves_full_float_precision() -> void:
	var g = mini_game(3)
	g.world.player().resources["coin"] = 42.83333333333334
	var path := "user://test_precision.json"
	g.save_to(path)
	var g2 = load("res://engine/game.gd").new()
	g2.load_from(path)
	check(g2.world.player().resources["coin"] == 42.83333333333334, "float survives save file bit-exact: %s" % str(g2.world.player().resources["coin"]))
	DirAccess.remove_absolute(path)
