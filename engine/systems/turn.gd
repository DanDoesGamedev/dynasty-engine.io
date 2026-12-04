extends RefCounted
## Turn orchestration. Order matters and is part of the spec (see specs/plan.md).

const Expr = preload("res://engine/core/expr.gd")
const Sys = preload("res://engine/sys.gd")

static func ap_for(world, c) -> int:
	var lc: Dictionary = world.db.single("lifecycle")
	if not lc.has("ap_formula"):
		return world.db.tuni("ap_per_turn")
	return max(0, int(Expr.num(lc["ap_formula"], Expr.make_ctx(world, c, null))))

static func start_turn(world) -> void:
	for c in world.alive_chars():
		c.ap = ap_for(world, c)

## Returns false if the turn can't end yet (player has unresolved events).
static func end_turn(world) -> bool:
	if world.game_over:
		return false
	if not world.autoplay and not world.pending_events.is_empty():
		return false
	world.count("turns")
	world.event_depth = 0  # safety: a script error mid-event can't leave events disabled
	if world.autoplay:
		var p = world.player()
		if p != null and p.alive:
			var n := 0
			while n < world.db.tuni("ai_max_actions") and p.ap > 0 and not world.game_over:
				if not Sys.ai().act_once(world, p):
					break
				n += 1
	var phases := [
		func(): Sys.ai().run(world),
		func(): Sys.schemes().tick(world),
		func(): Sys.offices().tick(world),
		func(): territories_tick(world),
		func(): resources_tick(world),
		func(): Sys.lifecycle().tick(world),
		func(): Sys.events().pulse(world),
		func(): Sys.knowledge().tick(world),
	]
	for ph in phases:
		if world.game_over:
			break
		ph.call()
		if world.autoplay:
			Sys.ai().resolve_pending(world)
	expire(world)
	if world.game_over:
		return true
	world.turn += 1
	start_turn(world)
	return true

static func territories_tick(world) -> void:
	for t in world.territories.values():
		var td = world.db.get_def("territory_types", t.type)
		if td == null or not td.has("per_turn"):
			continue
		var org = world.orgs.get(t.owner_id)
		var leader = world.leader_of(org)
		Expr.run(td["per_turn"], Expr.make_ctx(world, leader, null, {"territory": t, "org": org}))

## Per-resource `decay` (value expression, added each turn; negative = decay).
## Character resources: actor = holder. Org resources: actor = leader, org = the org.
static func resources_tick(world) -> void:
	for r in world.db.all("resources"):
		if not r.has("decay"):
			continue
		var rid: String = r["id"]
		if str(r.get("scope", "character")) == "org":
			for o in world.alive_orgs():
				var d := Expr.num(r["decay"], Expr.make_ctx(world, world.leader_of(o), null, {"org": o}))
				if d != 0.0:
					Expr.add_res(world, o, rid, d)
		else:
			for c in world.alive_chars():
				if float(c.resources.get(rid, 0.0)) == 0.0:
					continue
				var d2 := Expr.num(r["decay"], Expr.make_ctx(world, c, null))
				if d2 != 0.0:
					Expr.add_res(world, c, rid, d2)

static func expire(world) -> void:
	Sys.opinion().expire(world)
	Sys.knowledge().expire(world)
	for coll in [world.characters.values(), world.orgs.values(), world.territories.values()]:
		for o in coll:
			for f in o.flags.keys():
				var e := int(o.flags[f])
				if e >= 0 and e <= world.turn:
					o.flags.erase(f)
	# Pending player events from dead actors make no sense; drop them.
	var keep: Array = []
	for p in world.pending_events:
		var a = world.characters.get(p.get("scopes", {}).get("actor", ""))
		if a == null or a.alive:
			keep.append(p)
	world.pending_events = keep

static func end_game(world, reason: String, victory: bool) -> void:
	if world.game_over:
		return
	world.game_over = true
	world.game_over_reason = ("Victory: " if victory else "") + reason
	world.counters["victory"] = 1 if victory else 0
	world.add_log(world.game_over_reason, [world.player_id], "gameover")
