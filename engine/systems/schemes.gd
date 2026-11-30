extends RefCounted
## Schemes: multi-turn plots. Each turn: progress += progress expr; discovery roll;
## success at scheme_progress_target; failure after max_turns or if `valid` stops holding.
## Scheme state: {id, type, owner, target, progress, turns, discovered}

const Expr = preload("res://engine/core/expr.gd")
const Sys = preload("res://engine/sys.gd")

static func start(world, type: String, owner, target) -> Dictionary:
	if world.db.get_def("schemes", type) == null:
		push_error("unknown scheme '%s'" % type)
		return {}
	if owner == null or target == null or owner == target:
		return {}
	for s in world.schemes.values():
		if s["owner"] == owner.id and s["target"] == target.id and s["type"] == type:
			return s
	var sid: String = world.uid("p")
	var s := {"id": sid, "type": type, "owner": owner.id, "target": target.id,
		"progress": 0.0, "turns": 0, "discovered": false}
	world.schemes[sid] = s
	world.count("schemes_started")
	return s

static func in_scheme(world, c, type: String) -> bool:
	for s in world.schemes.values():
		if s["owner"] == c.id and (type == "any" or s["type"] == type):
			return true
	return false

static func scheme_against(world, owner, target, type: String) -> bool:
	for s in world.schemes.values():
		if s["owner"] == owner.id and s["target"] == target.id and (type == "any" or s["type"] == type):
			return true
	return false

static func of_char(world, c) -> Array:
	var out: Array = []
	for s in world.schemes.values():
		if s["owner"] == c.id:
			out.append(s)
	return out

static func against_char(world, c, only_discovered: bool = true) -> Array:
	var out: Array = []
	for s in world.schemes.values():
		if s["target"] == c.id and (s["discovered"] or not only_discovered):
			out.append(s)
	return out

static func cancel(world, sid: String) -> void:
	world.schemes.erase(sid)

static func on_death(world, c) -> void:
	for sid in world.schemes.keys():
		var s = world.schemes[sid]
		if s["owner"] == c.id or s["target"] == c.id:
			world.schemes.erase(sid)

static func tick(world) -> void:
	var target_pts: float = world.db.tunf("scheme_progress_target")
	for sid in world.schemes.keys():
		if world.game_over:
			return
		if not world.schemes.has(sid):
			continue
		var s = world.schemes[sid]
		var def = world.db.get_def("schemes", s["type"])
		var owner = world.characters.get(s["owner"])
		var target = world.characters.get(s["target"])
		if def == null or owner == null or target == null or not owner.alive or not target.alive:
			world.schemes.erase(sid)
			continue
		var ctx: Dictionary = Expr.make_ctx(world, owner, target, {"scheme": s})
		if def.has("valid") and not Expr.cond(def["valid"], ctx):
			world.schemes.erase(sid)
			continue
		s["turns"] = int(s["turns"]) + 1
		s["progress"] = float(s["progress"]) + max(0.0, Expr.num(def.get("progress", 0), ctx))
		if not s["discovered"] and world.roll_pct(Expr.num(def.get("discovery", 0), ctx)):
			s["discovered"] = true
			world.count("schemes_discovered")
			Expr.run(def.get("on_discovered", []), ctx)
			Sys.events().fire_trigger(world, "on_scheme_discovered:" + s["type"], ctx)
			if not world.schemes.has(sid):
				continue
		if float(s["progress"]) >= target_pts:
			world.schemes.erase(sid)
			world.count("schemes_succeeded")
			Expr.run(def.get("on_success", []), ctx)
			Sys.events().fire_trigger(world, "on_scheme:" + s["type"], ctx)
		elif s["turns"] >= int(def.get("max_turns", world.db.tuni("scheme_default_max_turns"))):
			world.schemes.erase(sid)
			world.count("schemes_failed")
			Expr.run(def.get("on_failure", []), ctx)
