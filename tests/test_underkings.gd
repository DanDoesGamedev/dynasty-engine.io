extends "res://tests/test_base.gd"
## Underkings theme: loads, starts, and survives a short autoplay with invariants intact.

const Inv = preload("res://engine/debug/invariants.gd")

func test_starts_and_is_playable() -> void:
	var g = load("res://engine/game.gd").new()
	check(g.new_game("underkings", "", 5), "starts: %s" % str(g.errors.slice(0, 5)))
	if g.world == null:
		return
	var w = g.world
	eq(w.player_id, "vito", "default player")
	eq(w.alive_orgs().size(), 4, "four families")
	check(w.members("o_vitale").size() >= 8, "family + generated soldiers")
	eq(w.get_char("sal").office_id, "underboss", "scenario office")
	check(g.check("recruit") == "", "boss can recruit: %s" % g.check("recruit"))
	check(g.check("take_turf", "", "t_midtown") == "", "adjacent unclaimed turf: %s" % g.check("take_turf", "", "t_midtown"))
	check(g.check("take_turf", "", "t_navy_yard") != "", "non-adjacent turf blocked")
	eq(g.check("blackmail", "sean"), "Not possible", "no secret known yet")

func test_short_autoplay_invariants() -> void:
	var g = load("res://engine/game.gd").new()
	g.new_game("underkings", "", 9)
	for i in 30:
		g.autoplay(1)
		var bad: Array = Inv.check(g.world)
		if not bad.is_empty():
			check(false, "turn %d: %s" % [g.world.turn, str(bad)])
			return
	check(g.world.turn >= 1, "played")

func test_player_follows_org() -> void:
	var g = load("res://engine/game.gd").new()
	g.new_game("underkings", "", 2)
	var w = g.world
	load("res://engine/systems/lifecycle.gd").kill(w, w.get_char("vito"), "test")
	check(not w.game_over, "continues")
	eq(w.player_id, "sal", "eldest adult child takes the chair")

func test_save_load_continue_is_deterministic() -> void:
	var a = load("res://engine/game.gd").new()
	a.new_game("underkings", "", 13)
	a.autoplay(8)
	var b = load("res://engine/game.gd").new()
	check(b.load_dict(JSON.parse_string(JSON.stringify(a.save_dict(), "", true, true))), "load")
	a.autoplay(6)
	b.autoplay(6)
	eq(JSON.stringify(b.save_dict(), "", true, true).md5_text(), JSON.stringify(a.save_dict(), "", true, true).md5_text(), "identical continuation")
