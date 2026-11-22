extends RefCounted
## Base for test files. Each test_* method runs on a fresh instance state.
## Failures are collected, not raised, so one bad test never hides others.

const DataDB = preload("res://engine/core/data_db.gd")
const Expr = preload("res://engine/core/expr.gd")

const MINI := "res://tests/fixtures/mini"

var failures: Array = []
var checks := 0

func check(ok: bool, msg: String = "check failed") -> bool:
	checks += 1
	if not ok:
		failures.append(msg)
	return ok

func eq(a, b, msg: String = "") -> bool:
	var ok: bool = (a == b)
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		ok = is_equal_approx(float(a), float(b))
	if ok:
		return check(true)
	var sa := str(a)
	var sb := str(b)
	if sa.length() > 200 or sb.length() > 200:
		var i := 0
		while i < min(sa.length(), sb.length()) and sa[i] == sb[i]:
			i += 1
		return check(false, "%s differs at char %d: expected ...%s... got ...%s..." % [msg, i, sb.substr(max(0, i - 80), 160), sa.substr(max(0, i - 80), 160)])
	return check(false, "%s expected %s got %s" % [msg, sb, sa])

func mini_db():
	var db = DataDB.new()
	var ok: bool = db.load_theme(MINI)
	check(ok, "mini theme failed to load: %s" % str(db.errors))
	return db

## New game on the mini fixture with a fixed seed.
func mini_game(seed_value: int = 1):
	var g = load("res://engine/game.gd").new()
	var ok: bool = g.new_game(MINI, "", seed_value)
	check(ok, "mini new_game failed: %s" % str(g.errors))
	return g
