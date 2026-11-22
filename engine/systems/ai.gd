extends RefCounted
## NPC decision making. Utility AI: for each AI actor, score (action, target)
## pairs with the action's ai_weight expression times trait ai_mult, then pick
## weighted-randomly among scores above ai_min_weight. Targets are sampled from
## the actor's social neighbourhood to keep turns fast.

const Expr = preload("res://engine/core/expr.gd")
const Sys = preload("res://engine/sys.gd")

static func run(world) -> void:
	for org in world.alive_orgs():
		Sys.offices().ai_fill(world, org)
	var lc: Dictionary = world.db.single("lifecycle")
	var max_actions: int = world.db.tuni("ai_max_actions")
	var actors: Array = []
	for c in world.alive_chars():
		if world.is_player(c):
			continue
		if lc.has("ai_actor") and not Expr.cond(lc["ai_actor"], Expr.make_ctx(world, c, null)):
			continue
		actors.append(c)
	# Shuffle so no org always moves first.
	for i in range(actors.size() - 1, 0, -1):
		var j: int = world.rng.randi_range(0, i)
		var tmp = actors[i]
		actors[i] = actors[j]
		actors[j] = tmp
	for c in actors:
		var n := 0
		while n < max_actions and c.alive and c.ap > 0 and not world.game_over:
			if not act_once(world, c):
				break
			n += 1

static func neighbourhood(world, c) -> Array:
	var seen := {}
	var out: Array = []
	var add := func(x):
		if x != null and x.alive and x != c and not seen.has(x.id):
			seen[x.id] = true
			out.append(x)
	for m in world.members(c.org_id):
		add.call(m)
	for r in world.relatives(c):
		add.call(r)
	for l in Expr.pool(["rival_leaders", "actor"], Expr.make_ctx(world, c, null)):
		add.call(l)
	var all: Array = world.alive_chars()
	for i in world.db.tuni("ai_max_targets"):
		add.call(world.pick(all))
	return out

static func sample(world, arr: Array, n: int) -> Array:
	if arr.size() <= n:
		return arr
	var copy := arr.duplicate()
	var out: Array = []
	for i in n:
		var k: int = world.rng.randi_range(0, copy.size() - 1)
		out.append(copy[k])
		copy.remove_at(k)
	return out

static func trait_mult(world, c, act_id: String) -> float:
	var m := 1.0
	for t in c.traits:
		var td = world.db.get_def("traits", t)
		if td != null and td.has("ai_mult"):
			m *= float(td["ai_mult"].get(act_id, 1.0))
	return m

## Returns true if an action was taken.
static func act_once(world, c) -> bool:
	var A = Sys.actions()
	var max_t: int = world.db.tuni("ai_max_targets")
	var min_w: float = world.db.tunf("ai_min_weight")
	var near: Array = []
	var choices: Array = []
	var weights: Array = []
	for kind in ["none", "character", "territory"]:
		for act in A.list_for(world, c, kind):
			if not act.has("ai_weight"):
				continue
			var mult := trait_mult(world, c, act["id"])
			if mult <= 0.0:
				continue
			var cands: Array = [null]
			if kind == "character":
				if near.is_empty():
					near = neighbourhood(world, c)
				cands = sample(world, near, max_t)
			elif kind == "territory":
				var terrs: Array = Expr.pool(["adjacent", "actor"], Expr.make_ctx(world, c, null))
				terrs.append_array(world.territories_of(c.org_id))
				cands = sample(world, terrs, max_t)
			for t in cands:
				var tc = t if kind == "character" else null
				var tt = t if kind == "territory" else null
				if A.check(world, c, act["id"], tc, tt) != "":
					continue
				var ctx: Dictionary = A.ctx_for(world, c, act, tc, tt)
				var w := Expr.num(act["ai_weight"], ctx) * mult
				# Don't bother asking people who will refuse.
				if act.has("accept") and ctx.get("target") != null and not world.is_player(ctx["target"]):
					if Expr.num(act["accept"], ctx) <= world.db.tunf("accept_threshold"):
						continue
				if w >= min_w:
					choices.append([act["id"], tc, tt])
					weights.append(w)
	var pick = world.pick_weighted(choices, weights)
	if pick == null:
		return false
	var r: Dictionary = A.perform(world, c, pick[0], pick[1], pick[2])
	return r.get("ok", false)

## Autoplay: resolve player events by AI weights (used in soak tests / spectate).
static func resolve_pending(world) -> void:
	while not world.pending_events.is_empty() and not world.game_over:
		var p: Dictionary = world.pending_events[0]
		var opts: Array = p["options"]
		if opts.is_empty():
			world.pending_events.remove_at(0)
			continue
		var e = world.db.get_def("events", str(p["event_id"]))
		var weights: Array = []
		for o in opts:
			var w := 1.0
			if e != null:
				var od: Dictionary = e["options"][int(o["index"])]
				w = Expr.num(od.get("ai_weight", 1), Sys.events().ctx_from_ids(world, p["scopes"]))
			weights.append(w)
		var choice = world.pick_weighted(opts, weights)
		if choice == null:
			choice = opts[0]
		Sys.events().choose(world, 0, int(choice["index"]))
