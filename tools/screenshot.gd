extends SceneTree
## Render a UI screenshot (needs a display; use xvfb-run on servers).
##   xvfb-run -a ./godot.sh --path . --rendering-driver opengl3 -s res://tools/screenshot.gd -- <theme> <out.png> [menu|game|event|turns:N] [seed]

const Style = preload("res://ui/style.gd")
const Game = preload("res://engine/game.gd")
const GameScreen = preload("res://ui/game_screen.gd")
const Menu = preload("res://ui/menu.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var theme_id := a[0] if a.size() > 0 else "underkings"
	var out := a[1] if a.size() > 1 else "/tmp/shot.png"
	var mode := a[2] if a.size() > 2 else "game"
	var seed_value := int(a[3]) if a.size() > 3 else 7
	var holder := Control.new()
	holder.theme = Style.build()
	root.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if mode == "menu":
		var m = Menu.new()
		holder.add_child(m)
	else:
		var g = Game.new()
		if not g.new_game(theme_id, "", seed_value):
			print("start failed: ", g.errors)
			quit(1)
			return
		if mode.begins_with("turns:"):
			g.autoplay(int(mode.substr(6).split("+")[0]))
			g.world.autoplay = false
		var gs = GameScreen.new()
		gs.game = g
		holder.add_child(gs)
		await process_frame
		if mode == "event":
			var ev: Array = g.db.all("events")
			for e in ev:
				if e.has("options"):
					load("res://engine/systems/events.gd").fire(g.world, e["id"], load("res://engine/core/expr.gd").make_ctx(g.world, g.player(), null))
					if not g.world.pending_events.is_empty():
						break
			gs.refresh()
		var others: Array = g.world.alive_chars()
		for c in others:
			if c.org_id != g.player().org_id:
				gs._select_char(c.id)
				break
		if mode.ends_with("+tree"):
			gs.right_tabs.current_tab = 3
		var terrs: Array = g.world.territories.values()
		if not terrs.is_empty():
			gs._on_territory(terrs[0].id)
			gs.map_view.selected_id = terrs[0].id
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	quit(0)
