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

## Same neighbourhood without the random extras (no RNG use; safe for the UI).
static func neighbourhood_plain(world, c) -> Array:
	var seen := {}
	var out: Array = []
	for x in world.members(c.org_id) + world.relatives(c) + Expr.pool(["rival_leaders", "actor"], Expr.make_ctx(world, c, null)):
		if x != null and x.alive and x != c and not seen.has(x.id):
			seen[x.id] = true
			out.append(x)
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
	Sys.opinion().memo_begin()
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
				if terrs.is_empty():
					# Landless: nothing is "adjacent", so consider every territory; the
					# action's own `valid` decides what's reachable (review/sonnet-2 #1).
					terrs = world.territories.values()
				cands = sample(world, terrs, max_t)
			# Target-independent gates once per action (after sampling, so RNG use is unchanged).
			if not _gate(world, A, c, act):
				continue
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
	Sys.opinion().memo_end()
	var pick = world.pick_weighted(choices, weights)
	if pick == null:
		return false
	var r: Dictionary = A.perform(world, c, pick[0], pick[1], pick[2])
	return r.get("ok", false)

## Cheap pre-check of an action's parts that can't depend on the target: cooldown,
## `available`, AP and resource costs. Parts whose JSON mentions target/territory are left to
## the full per-target check, so this can only skip work, never change a decision.
static func _gate(world, A, c, act: Dictionary) -> bool:
	if int(c.cooldowns.get(act["id"], 0)) > world.turn:
		return false
	var ctx: Dictionary = A.ctx_for(world, c, act, null, null)
	if act.has("available") and not _mentions_target(act["available"]):
		if not Expr.cond(act["available"], ctx):
			return false
	var cost: Dictionary = act.get("cost", {})
	for k in cost:
		if _mentions_target(cost[k]):
			continue
		var need := Expr.num(cost[k], ctx)
		if k == "ap":
			if c.ap < int(need):
				return false
		elif Expr.get_res(world, c, k) < need:
			return false
	return true

static var _mention_cache := {}

static func _mentions_target(x) -> bool:
	if typeof(x) != TYPE_ARRAY:
		return false
	var key := str(x)
	if not _mention_cache.has(key):
		_mention_cache[key] = key.find("target") >= 0 or key.find("territory") >= 0 or key.find("\"it") >= 0
	return _mention_cache[key]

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
