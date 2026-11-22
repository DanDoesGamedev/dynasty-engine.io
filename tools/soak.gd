extends SceneTree
## Soak test: autoplay a theme, check invariants every turn, report telemetry.
##   ./godot.sh --headless --path . -s res://tools/soak.gd -- <theme> [turns] [seed]
## Exit 1 on any engine error or invariant violation.

const Game = preload("res://engine/game.gd")
const Inv = preload("res://engine/debug/invariants.gd")

class ErrorCounter extends Logger:
	var errors: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s %s" % [file, line, code, rationale])

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var theme := args[0] if args.size() > 0 else "underkings"
	var turns := int(args[1]) if args.size() > 1 else 300
	var seed_value := int(args[2]) if args.size() > 2 else 1
	var logger := ErrorCounter.new()
	OS.add_logger(logger)
	var g = Game.new()
	if not g.new_game(theme, "", seed_value):
		print("FAILED to start: ", g.errors)
		quit(1)
		return
	var t0 := Time.get_ticks_msec()
	var violations: Array = []
	g.world.autoplay = true
	var played := 0
	for i in turns:
		if g.world.game_over:
			break
		g.end_turn()
		played += 1
		var bad: Array = Inv.check(g.world)
		if not bad.is_empty():
			violations.append("turn %d: %s" % [g.world.turn, str(bad.slice(0, 5))])
			if violations.size() > 10:
				break
	var ms := Time.get_ticks_msec() - t0
	var w = g.world
	print("theme=%s seed=%d turns=%d (%.1f ms/turn) game_over=%s %s" % [theme, seed_value, played, float(ms) / max(1, played), w.game_over, w.game_over_reason])
	print("alive=%d total=%d orgs_alive=%d player=%s" % [w.alive_chars().size(), w.characters.size(), w.alive_orgs().size(), w.player_id])
	var keys: Array = w.counters.keys()
	keys.sort()
	var line := ""
	for k in keys:
		line += "%s=%s  " % [k, w.counters[k]]
	print(line)
	for v in violations:
		print("INVARIANT ", v)
	for e in logger.errors.slice(0, 20):
		print("ERROR ", e)
	quit(1 if (not violations.is_empty() or not logger.errors.is_empty()) else 0)
