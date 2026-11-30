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
	check(b.load_dict(bytes_to_var(var_to_bytes(a.save_dict()))), "load")
	a.autoplay(6)
	b.autoplay(6)
	eq(JSON.stringify(b.save_dict(), "", true, true).md5_text(), JSON.stringify(a.save_dict(), "", true, true).md5_text(), "identical continuation")

func test_boss_of_bosses_victory() -> void:
	var g = load("res://engine/game.gd").new()
	g.new_game("underkings", "", 6)
	var w = g.world
	for t in w.territories.values():
		t.owner_id = "o_vitale"
	load("res://engine/systems/events.gd").pulse(w)
	var found := -1
	for i in w.pending_events.size():
		if w.pending_events[i]["event_id"] == "boss_of_bosses":
			found = i
	check(found >= 0, "victory offered at 11+ turfs")
	if found >= 0:
		g.choose(found, 0)
		check(w.game_over, "game over")
		check(w.game_over_reason.begins_with("Victory"), "as a victory: %s" % w.game_over_reason)

func test_ai_marriage_offer_asks_player() -> void:
	var g = load("res://engine/game.gd").new()
	g.new_game("underkings", "", 6)
	var w = g.world
	var sean = w.get_char("sean")
	var connie = w.get_char("connie")
	load("res://engine/systems/opinion.gd").add_mod(w, connie, sean, 100, 10, "Test")
	sean.ap = 3
	var r: Dictionary = load("res://engine/systems/actions.gd").perform(w, sean, "sit_down", w.player())
	eq(r.get("outcome", r.get("reason", "")), "asked", "sit-down asks the player")

func test_save_file_load_continue_is_deterministic() -> void:
	var a = load("res://engine/game.gd").new()
	a.new_game("underkings", "", 21)
	a.autoplay(10)
	var path := "user://test_det.sav"
	check(a.save_to(path), "saved")
	var b = load("res://engine/game.gd").new()
	check(b.load_from(path), "loaded")
	a.autoplay(8)
	b.autoplay(8)
	eq(JSON.stringify(b.save_dict(), "", true, true).md5_text(), JSON.stringify(a.save_dict(), "", true, true).md5_text(), "file save -> load -> continue identical")
	DirAccess.remove_absolute(path)
