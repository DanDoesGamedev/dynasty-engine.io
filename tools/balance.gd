extends SceneTree
## Balance report: autoplay several seeds and print markdown telemetry.
##   ./godot.sh --headless --path . -s res://tools/balance.gd -- <theme> [turns] [seeds] [every]
## Curves: mean over seeds at checkpoints of alive characters, living orgs, and the mean of every
## character-scoped resource across org leaders and every org-scoped resource across orgs.
## Counters: mean per seed of actions/events/deaths etc. Use it before/after tuning data.

const Game = preload("res://engine/game.gd")
const Expr = preload("res://engine/core/expr.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var theme := a[0] if a.size() > 0 else "underkings"
	var turns := int(a[1]) if a.size() > 1 else 200
	var seeds := int(a[2]) if a.size() > 2 else 4
	var every := int(a[3]) if a.size() > 3 else 25
	var curves := {}     # checkpoint -> metric -> sum
	var counters := {}
	var survived := 0
	var res_defs: Array = []
	for s in range(1, seeds + 1):
		var g = Game.new()
		if not g.new_game(theme, "", s):
			print("start failed: ", g.errors)
			quit(1)
			return
		res_defs = g.db.all("resources")
		g.world.autoplay = true
		for t in range(1, turns + 1):
			if g.world.game_over:
				break
			g.end_turn()
			if t % every == 0:
				var row: Dictionary = curves.get(t, {})
				var w = g.world
				row["alive"] = row.get("alive", 0.0) + w.alive_chars().size()
				row["orgs"] = row.get("orgs", 0.0) + w.alive_orgs().size()
				var leaders: Array = Expr.pool(["org_leaders"], Expr.make_ctx(w))
				for r in res_defs:
					var tot := 0.0
					var n := 0
					if str(r.get("scope", "character")) == "org":
						for o in w.alive_orgs():
							tot += float(o.resources.get(r["id"], 0)); n += 1
					else:
						for l in leaders:
							tot += float(l.resources.get(r["id"], 0)); n += 1
					row[r["id"]] = row.get(r["id"], 0.0) + (tot / max(1, n))
				row["_n"] = row.get("_n", 0) + 1
				curves[t] = row
		if not g.world.game_over:
			survived += 1
		for k in g.world.counters:
			counters[k] = counters.get(k, 0.0) + float(g.world.counters[k])
	print("# Balance report: %s, %d turns × %d seeds\n" % [theme, turns, seeds])
	print("Player line survived to the end in %d/%d seeds.\n" % [survived, seeds])
	var cols: Array = ["alive", "orgs"]
	for r in res_defs:
		cols.append(r["id"])
	print("| turn | " + " | ".join(cols) + " |")
	print("|---" .repeat(cols.size() + 1) + "|")
	var ks: Array = curves.keys()
	ks.sort()
	for t in ks:
		var row: Dictionary = curves[t]
		var cells: Array = [str(t)]
		for c in cols:
			cells.append("%.1f" % (float(row.get(c, 0.0)) / float(row["_n"])))
		print("| " + " | ".join(cells) + " |")
	print("\n| counter | mean per seed |\n|---|---|")
	var names: Array = counters.keys()
	names.sort()
	for k in names:
		print("| %s | %.1f |" % [k, counters[k] / float(seeds)])
	quit()
