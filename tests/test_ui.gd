extends "res://tests/test_base.gd"
## UI smoke tests: build screens in the live tree and drive them like a player.

var tree: SceneTree

func _buttons(n: Node, out: Array) -> Array:
	if n is Button:
		out.append(n)
	for c in n.get_children():
		_buttons(c, out)
	return out

func _find(n: Node, text_prefix: String) -> Button:
	for b in _buttons(n, []):
		if b.text.begins_with(text_prefix):
			return b
	return null

func _screen(seed_value: int = 1):
	var g = mini_game(seed_value)
	var gs = load("res://ui/game_screen.gd").new()
	gs.game = g
	tree.root.add_child(gs)
	return gs

func test_game_screen_drives_a_turn() -> void:
	var gs = _screen()
	var g = gs.game
	check(gs.map_view != null, "built")
	gs._select_char("cal")
	var gift := _find(gs.sel_box, "Gift")
	check(gift != null and not gift.disabled, "gift button enabled for a rival")
	if gift != null:
		gift.pressed.emit()
		eq(g.world.player().ap, 1, "button spent AP")
	gs._on_territory("t2")
	var seize := _find(gs.sel_box, "Seize")
	check(seize != null, "territory action shown")
	var end := _find(gs.top, "End Turn")
	check(end != null and not end.disabled, "end turn enabled")
	end.pressed.emit()
	eq(g.world.turn, 1, "turn advanced via button")
	gs.queue_free()

func test_event_modal() -> void:
	var gs = _screen()
	var g = gs.game
	load("res://engine/systems/events.gd").fire(g.world, "windfall", Expr.make_ctx(g.world, g.player(), null))
	gs.refresh()
	check(gs.modal_layer.visible, "modal shown")
	check(_find(gs.top, "End Turn").disabled, "end turn blocked while event pending")
	var keep := _find(gs.modal, "Keep it")
	check(keep != null, "option button")
	keep.pressed.emit()
	check(not gs.modal_layer.visible, "modal closed")
	eq(g.world.pending_events.size(), 0, "resolved")
	gs.queue_free()

func test_people_orgs_spectate_save_load() -> void:
	var gs = _screen(4)
	var g = gs.game
	for f in ["org", "family", "leaders", "all"]:
		gs._set_filter(f)
	check(gs.people_box.get_child_count() > 1, "people listed")
	check(gs.orgs_box.get_child_count() >= 2, "factions listed")
	gs._on_spectate()
	g.autoplay(3)
	gs._on_spectate()
	gs.refresh()
	check(not g.world.autoplay, "spectate off restores control")
	gs._on_save()
	var turn: int = g.world.turn
	g.autoplay(2)
	g.world.autoplay = false
	gs._on_load()
	eq(gs.game.world.turn, turn, "load restores")
	DirAccess.remove_absolute(gs.save_path())
	gs._on_reload()
	gs.queue_free()

func test_game_over_modal() -> void:
	var gs = _screen()
	load("res://engine/systems/turn.gd").end_game(gs.game.world, "test end", false)
	gs.refresh()
	check(gs.modal_layer.visible, "game over shown")
	check(_find(gs.modal, "Menu") != null, "menu button")
	gs.queue_free()

func test_menu_builds() -> void:
	var m = load("res://ui/menu.gd").new()
	tree.root.add_child(m)
	check(m.theme_list != null, "menu built")
	m.queue_free()

func test_help_modal() -> void:
	var gs = _screen()
	_find(gs.top, "Help").pressed.emit()
	check(gs.modal_layer.visible, "help shown")
	_find(gs.modal, "Close").pressed.emit()
	check(not gs.modal_layer.visible, "help closed")
	gs.queue_free()

func test_end_turn_autosaves() -> void:
	var gs = _screen()
	_find(gs.top, "End Turn").pressed.emit()
	check(FileAccess.file_exists(gs.autosave_path()), "autosave written")
	DirAccess.remove_absolute(gs.autosave_path())
	gs.queue_free()

func test_log_line_click_selects_character() -> void:
	var gs = _screen()
	gs._on_meta("cal")
	eq(gs.selected_char, "cal", "log link selects")
	gs.queue_free()

func test_people_search() -> void:
	var gs = _screen()
	gs._set_filter("all")
	var before: int = gs.people_box.get_child_count()
	gs.people_query = "cal"
	gs.refresh()
	var after: int = gs.people_box.get_child_count()
	check(after < before and after >= 3, "search narrows the list (%d -> %d)" % [before, after])
	gs.queue_free()

func test_dynasty_tab() -> void:
	var gs = _screen()
	check(gs.tree_box.get_child_count() >= 4, "house tree lists Arn, Dee, Bo and title (%d)" % gs.tree_box.get_child_count())
	gs.queue_free()
