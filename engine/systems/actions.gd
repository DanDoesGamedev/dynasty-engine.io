extends RefCounted
## Actions (character interactions and decisions). Lifecycle of a perform():
##   check (alive, AP, cost, cooldown, available, valid) -> pay -> scheme? ->
##   accept roll (character targets) -> success roll -> effects -> on_action events.

const Expr = preload("res://engine/core/expr.gd")
const Text = preload("res://engine/core/text.gd")
const Sys = preload("res://engine/sys.gd")
const Character = preload("res://engine/model/character.gd")
const Territory = preload("res://engine/model/territory.gd")

static func ctx_for(world, actor, act: Dictionary, target, territory) -> Dictionary:
	var kind := str(act.get("target", "none"))
	var t = target
	if kind == "territory" and territory != null and t == null:
		t = world.leader_of(world.orgs.get(territory.owner_id))
	return Expr.make_ctx(world, actor, t, {"territory": territory, "action": act["id"]})

static func ap_cost(world, act: Dictionary, ctx: Dictionary) -> int:
	return int(Expr.num(act.get("cost", {}).get("ap", 0), ctx))

static func res_costs(world, act: Dictionary, ctx: Dictionary) -> Dictionary:
	var out := {}
	var cost: Dictionary = act.get("cost", {})
	for k in cost:
		if k != "ap":
			out[k] = Expr.num(cost[k], ctx)
	return out

## Which actions this actor could ever see, for a target kind.
static func list_for(world, actor, kind: String) -> Array:
	var out: Array = []
	var is_p: bool = world.is_player(actor)
	for a in world.db.all("actions"):
		if a.get("hidden", false) or str(a.get("target", "none")) != kind:
			continue
		if is_p and a.get("ai_only", false):
			continue
		if not is_p and a.get("player_only", false):
			continue
		out.append(a)
	out.sort_custom(func(x, y): return float(x.get("order", 0)) < float(y.get("order", 0)))
	return out

## "" if allowed; otherwise why not (shown in the UI tooltip).
static func check(world, actor, act_id: String, target = null, territory = null) -> String:
	var act = world.db.get_def("actions", act_id)
	if act == null:
		return "Unknown action"
	if world.game_over:
		return "The game is over"
	if actor == null or not actor.alive:
		return "Not alive"
	var kind := str(act.get("target", "none"))
	if kind == "character" and (target == null or not (target is Character)):
		return "Needs a character"
	if kind == "territory" and (territory == null or not (territory is Territory)):
		return "Needs a territory"
	if kind == "character" and target == actor:
		return "Cannot target yourself"
	var ctx := ctx_for(world, actor, act, target, territory)
	if act.has("scheme") and not (ctx.get("target") is Character):
		return "Needs a character"
	if act.get("ask_player", false) and ctx.get("target") != null and _already_asked(world, actor, act_id, ctx["target"]):
		return "Already asked"
	if int(actor.cooldowns.get(act_id, 0)) > world.turn:
		return "Available in %d turns" % (int(actor.cooldowns[act_id]) - world.turn)
	if act.has("available") and not Expr.cond(act["available"], ctx):
		return "Not available"
	var need := ap_cost(world, act, ctx)
	if actor.ap < need:
		return "Needs %d %s" % [need, world.db.term("ap")]
	var costs := res_costs(world, act, ctx)
	for r in costs:
		if Expr.get_res(world, actor, r) < costs[r]:
			var rd = world.db.get_def("resources", r)
			return "Needs %d %s" % [int(costs[r]), rd.get("name", r) if rd != null else r]
	if act.has("valid") and not Expr.cond(act["valid"], ctx):
		return "Not possible"
	return ""

## True if this actor already has an unanswered request of this kind queued for the player.
static func _already_asked(world, actor, act_id: String, target) -> bool:
	if not world.is_player(target):
		return false
	for p in world.pending_events:
		if str(p.get("event_id", "")) == "_ask" and str(p.get("action", "")) == act_id \
				and str(p.get("scopes", {}).get("actor", "")) == actor.id:
			return true
	return false

static func acceptance(world, actor, act: Dictionary, target, territory) -> float:
	if not act.has("accept"):
		return 1.0
	return Expr.num(act["accept"], ctx_for(world, actor, act, target, territory))

static func success_chance(world, actor, act: Dictionary, target, territory) -> float:
	if not act.has("success"):
		return 100.0
	return clamp(Expr.num(act["success"], ctx_for(world, actor, act, target, territory)), 0.0, 100.0)

## Valid targets for UI lists (characters or territories).
static func targets(world, actor, act: Dictionary, pool: Array = []) -> Array:
	var kind := str(act.get("target", "none"))
	var cands: Array = pool
	if cands.is_empty():
		cands = world.alive_chars() if kind == "character" else world.territories.values()
	var out: Array = []
	for c in cands:
		var why := check(world, actor, act["id"], c if kind == "character" else null, c if kind == "territory" else null)
		if why == "":
			out.append(c)
	return out

static func perform(world, actor, act_id: String, target = null, territory = null) -> Dictionary:
	var why := check(world, actor, act_id, target, territory)
	if why != "":
		return {"ok": false, "outcome": "invalid", "reason": why}
	var act = world.db.get_def("actions", act_id)
	var ctx := ctx_for(world, actor, act, target, territory)
	# Pay
	actor.ap -= ap_cost(world, act, ctx)
	var costs := res_costs(world, act, ctx)
	for r in costs:
		Expr.add_res(world, actor, r, -costs[r])
	if act.has("cooldown"):
		actor.cooldowns[act_id] = world.turn + int(act["cooldown"])
	world.count("actions")
	world.count("action:" + act_id)
	# Schemes start instead of resolving now.
	if act.has("scheme"):
		var tgt = ctx.get("target")
		Sys.schemes().start(world, str(act["scheme"]), actor, tgt)
		_log(world, act, "log_success", "%s begins: %s." % [actor.name, act.get("name", act_id)], ctx)
		return {"ok": true, "outcome": "scheme_started"}
	# Acceptance
	var tchar = ctx.get("target")
	if act.has("accept") and tchar != null:
		if world.is_player(tchar) and act.get("ask_player", false):
			world.pending_events.append({"event_id": "_ask", "action": act_id,
				"title": Text.render(str(act.get("name", act_id)), ctx),
				"text": Text.render(str(act.get("ask_text", "{actor.name} asks you: %s" % act.get("name", act_id))), ctx),
				"options": [{"index": 0, "text": world.db.term("accept")}, {"index": 1, "text": world.db.term("decline")}],
				"scopes": Sys.events()._scope_ids(ctx), "turn": world.turn})
			return {"ok": true, "outcome": "asked"}
		if Expr.num(act["accept"], ctx) <= world.db.tunf("accept_threshold"):
			Expr.run(act.get("on_decline", []), ctx)
			_log(world, act, "log_decline", "%s declined %s's %s." % [tchar.name, actor.name, act.get("name", act_id)], ctx)
			world.count("declined:" + act_id)
			return {"ok": true, "outcome": "declined"}
	return _resolve(world, act, ctx)

static func _resolve(world, act: Dictionary, ctx: Dictionary) -> Dictionary:
	var pct := 100.0
	if act.has("success"):
		pct = clamp(Expr.num(act["success"], ctx), 0.0, 100.0)
	var actor = ctx["actor"]
	if world.roll_pct(pct):
		Expr.run(act.get("on_success", []), ctx)
		_log(world, act, "log_success", "", ctx)
		Sys.events().fire_trigger(world, "on_action:" + act["id"], ctx)
		return {"ok": true, "outcome": "success"}
	Expr.run(act.get("on_failure", []), ctx)
	_log(world, act, "log_failure", "%s failed: %s." % [actor.name, act.get("name", act["id"])], ctx)
	Sys.events().fire_trigger(world, "on_action_failed:" + act["id"], ctx)
	world.count("failed:" + act["id"])
	return {"ok": true, "outcome": "failure"}

## Player answered an AI's request.
static func resolve_ask(world, p: Dictionary, accepted: bool) -> void:
	var act = world.db.get_def("actions", str(p.get("action", "")))
	if act == null:
		return
	var ctx: Dictionary = Sys.events().ctx_from_ids(world, p["scopes"])
	ctx["action"] = act["id"]
	if ctx.get("actor") == null or not ctx["actor"].alive:
		return
	if accepted:
		_resolve(world, act, ctx)
	else:
		Expr.run(act.get("on_decline", []), ctx)
		_log(world, act, "log_decline", "You declined %s." % act.get("name", act["id"]), ctx)

static func _log(world, act: Dictionary, key: String, fallback: String, ctx: Dictionary) -> void:
	var involved: Array = Expr._involved(ctx)
	if act.has(key):
		world.add_log(Text.render(str(act[key]), ctx), involved, "action")
	elif fallback != "" and involved.has(world.player_id):
		world.add_log(fallback, involved, "action")
