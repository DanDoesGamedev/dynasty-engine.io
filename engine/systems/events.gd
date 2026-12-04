extends RefCounted
## Events: data-authored story beats.
##   trigger: on_turn (pulse) | on_death | on_birth | on_adult | on_marriage |
##            on_succession | on_action:<id> | on_scheme:<id> | manual ...
##   scope (on_turn only): player | characters | org_leaders | none
## Player events with options are queued in world.pending_events for the UI;
## AI characters pick by option ai_weight.

const Expr = preload("res://engine/core/expr.gd")
const Text = preload("res://engine/core/text.gd")

static func with_trigger(world, trig: String) -> Array:
	var out: Array = []
	for e in world.db.all("events"):
		if str(e.get("trigger", "manual")) == trig:
			out.append(e)
	return out

static func fire_trigger(world, trig: String, ctx: Dictionary) -> void:
	for e in with_trigger(world, trig):
		if world.game_over:
			return
		var ch: float = Expr.num(e.get("chance", 100), ctx)
		if world.roll_pct(ch):
			fire(world, e["id"], ctx)

static func pulse(world) -> void:
	for e in with_trigger(world, "on_turn"):
		if world.game_over:
			return
		var scope := str(e.get("scope", "player"))
		var cands: Array = []
		match scope:
			"player":
				var p = world.player()
				if p != null and p.alive:
					cands = [p]
			"characters":
				cands = world.alive_chars()
			"org_leaders":
				cands = Expr.pool(["org_leaders"], Expr.make_ctx(world))
			"none":
				cands = [null]
		var cap := int(e.get("max_per_turn", world.db.tuni("event_max_fires_per_turn") if scope == "characters" else -1))
		var fired := 0
		for c in cands:
			if cap >= 0 and fired >= cap:
				break
			var ctx: Dictionary = Expr.make_ctx(world, c, null)
			# Cheap gates first: cooldown, then chance, then the condition.
			if not _off_cooldown(world, e, c):
				continue
			if not world.roll_pct(Expr.num(e.get("chance", 100), ctx)):
				continue
			if fire(world, e["id"], ctx):
				fired += 1

static func _key(e: Dictionary, actor) -> String:
	return "%s:%s" % [e["id"], actor.id if actor != null else "-"]

static func _off_cooldown(world, e: Dictionary, actor) -> bool:
	var k := _key(e, actor)
	if not world.event_history.has(k):
		return true
	if e.get("once", false):
		return false
	var cd := int(e.get("cooldown", 0))
	return world.turn - int(world.event_history[k]) >= cd

static func fire(world, event_id: String, ctx: Dictionary) -> bool:
	## Events can trigger events (trigger_event, marry -> on_marriage ...). Data
	## cycles are cut at event_max_depth instead of overflowing the stack.
	if world.event_depth >= world.db.tuni("event_max_depth"):
		world.count("event_depth_capped")
		return false
	world.event_depth += 1
	var fired: bool = _fire(world, event_id, ctx)
	world.event_depth -= 1
	return fired

static func _fire(world, event_id: String, ctx: Dictionary) -> bool:
	var e = world.db.get_def("events", event_id)
	if e == null:
		push_error("unknown event '%s'" % event_id)
		return false
	var actor = ctx.get("actor")
	if actor != null and "alive" in actor and not actor.alive and str(e.get("trigger", "")) != "on_death":
		return false
	if not _off_cooldown(world, e, actor):
		return false
	ctx = Expr.child_ctx(ctx, {"scopes": ctx.get("scopes", {}).duplicate()})
	if e.has("condition") and not Expr.cond(e["condition"], ctx):
		return false
	if e.has("target"):
		var t = _pick(world, e["target"], ctx)
		if t == null:
			return false
		ctx["target"] = t
	if e.has("territory"):
		var tt = _pick(world, e["territory"], ctx)
		if tt == null:
			return false
		ctx["territory"] = tt
	world.event_history[_key(e, actor)] = world.turn
	world.count("events_fired")
	world.count("event:" + event_id)
	Expr.run(e.get("immediate", []), ctx)
	if world.game_over:
		return true
	var title: String = Text.render(str(e.get("title", event_id)), ctx)
	var text: String = Text.render(str(e.get("text", "")), ctx)
	var opts: Array = e.get("options", [])
	var visible: Array = []
	for i in opts.size():
		if not opts[i].has("condition") or Expr.cond(opts[i]["condition"], ctx):
			visible.append(i)
	var involved: Array = Expr._involved(ctx)
	if visible.is_empty():
		# Silent bookkeeping events (no text) only log when asked to.
		if e.get("log", false) or (involved.has(world.player_id) and text != ""):
			world.add_log("%s — %s" % [title, text] if text != "" else title, involved, str(e.get("kind", "event")))
		return true
	# A player event with a single available choice resolves itself (no pointless click),
	# unless the event sets "always_ask".
	if actor != null and world.is_player(actor) and visible.size() == 1 and not e.get("always_ask", false):
		Expr.run(opts[visible[0]].get("effects", []), ctx)
		world.add_log("%s — %s → %s" % [title, text, Text.render(str(opts[visible[0]]["text"]), ctx)], involved, str(e.get("kind", "event")))
		world.count("events_autoresolved")
		return true
	if actor != null and world.is_player(actor):
		var shown: Array = []
		for i in visible:
			shown.append({"index": i, "text": Text.render(str(opts[i]["text"]), ctx),
				"tooltip": Text.render(str(opts[i].get("tooltip", "")), ctx)})
		world.pending_events.append({"event_id": event_id, "title": title, "text": text,
			"options": shown, "scopes": _scope_ids(ctx), "turn": world.turn})
		return true
	var weights: Array = []
	for i in visible:
		weights.append(Expr.num(opts[i].get("ai_weight", 1), ctx))
	var pick = world.pick_weighted(visible, weights)
	if pick == null:
		pick = visible[0]
	Expr.run(opts[pick].get("effects", []), ctx)
	if e.get("log", false) or involved.has(world.player_id):
		world.add_log("%s — %s → %s" % [title, text, Text.render(str(opts[pick]["text"]), ctx)], involved, str(e.get("kind", "event")))
	return true

static func _pick(world, spec: Dictionary, ctx: Dictionary):
	var items: Array = Expr.filtered_pool(spec["pool"], spec.get("filter"), ctx)
	if items.is_empty():
		return null
	if spec.has("score"):
		var best = null
		var best_s := -INF
		for it in items:
			var s := Expr.num(spec["score"], Expr.child_ctx(ctx, {"it": it}))
			if s > best_s:
				best_s = s
				best = it
		return best
	return world.pick(items)

static func _scope_ids(ctx: Dictionary) -> Dictionary:
	var out := {}
	for k in ["actor", "target", "territory", "org"]:
		var o = ctx.get(k)
		if o != null and "id" in o:
			out[k] = o.id
	var sc := {}
	for k in ctx.get("scopes", {}):
		var o2 = ctx["scopes"][k]
		if o2 != null and o2 is Object and "id" in o2:
			sc[k] = o2.id
	out["scopes"] = sc
	return out

static func ctx_from_ids(world, ids: Dictionary) -> Dictionary:
	var ctx: Dictionary = Expr.make_ctx(world, world.characters.get(ids.get("actor", "")),
		world.characters.get(ids.get("target", "")))
	ctx["territory"] = world.territories.get(ids.get("territory", ""))
	if ids.has("org"):
		ctx["org"] = world.orgs.get(ids["org"])
	for k in ids.get("scopes", {}):
		ctx["scopes"][k] = Expr.resolve("#" + str(ids["scopes"][k]), ctx)
	return ctx

## Player resolves a queued event. Returns false if indices are invalid.
static func choose(world, pending_index: int, option_index: int) -> bool:
	if pending_index < 0 or pending_index >= world.pending_events.size():
		return false
	var p: Dictionary = world.pending_events[pending_index]
	var ctx := ctx_from_ids(world, p["scopes"])
	if str(p["event_id"]) == "_ask":
		world.pending_events.remove_at(pending_index)
		load("res://engine/systems/actions.gd").resolve_ask(world, p, option_index == 0)
		return true
	var e = world.db.get_def("events", p["event_id"])
	if e == null:
		world.pending_events.remove_at(pending_index)
		return false
	var opts: Array = e.get("options", [])
	var valid := false
	for o in p["options"]:
		if int(o["index"]) == option_index:
			valid = true
	if not valid or option_index >= opts.size():
		return false
	world.pending_events.remove_at(pending_index)
	Expr.run(opts[option_index].get("effects", []), ctx)
	world.add_log("%s → %s" % [p["title"], Text.render(str(opts[option_index]["text"]), ctx)], [world.player_id], "choice")
	return true
