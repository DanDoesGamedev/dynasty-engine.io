extends RefCounted
## Offices: org positions (council seats) and territory jobs. One office per character.
## Office defs: slots (per org), target none|territory, max_per_target, valid, score,
## per_turn effects (actor = holder, org = holder's org, territory = job target).

const Expr = preload("res://engine/core/expr.gd")
const Sys = preload("res://engine/sys.gd")

static func holders(world, org_id: String, office_id: String) -> Array:
	return world.office_holders(org_id, office_id)

static func slots(world, office_id: String) -> int:
	var od = world.db.get_def("offices", office_id)
	return int(od.get("slots", 1)) if od != null else 0

## Returns "" if allowed, otherwise a human-readable reason.
static func can_appoint(world, c, office_id: String, territory = null) -> String:
	var od = world.db.get_def("offices", office_id)
	if od == null:
		return "Unknown office"
	if c == null or not c.alive:
		return "Not available"
	var org = world.org_of(c)
	if org == null:
		return "Not in an organisation"
	if org.leader_id == c.id:
		return "The leader cannot hold an office"
	var target_kind := str(od.get("target", "none"))
	if target_kind == "territory":
		if territory == null or territory.owner_id != org.id:
			return "Needs a territory you hold"
		var allowed: Array = od.get("allowed_types", [])
		if not allowed.is_empty() and not allowed.has(territory.type):
			return "Not possible in this kind of territory"
		var per := int(od.get("max_per_target", 1))
		var here := 0
		for h in holders(world, org.id, office_id):
			if h.office_target == territory.id and h.id != c.id:
				here += 1
		if here >= per:
			return "Already staffed"
	var used := 0
	for h in holders(world, org.id, office_id):
		if h.id != c.id:
			used += 1
	if used >= slots(world, office_id):
		return "No free slots"
	if od.has("valid"):
		var ctx: Dictionary = Expr.make_ctx(world, c, world.leader_of(org), {"org": org, "territory": territory})
		if not Expr.cond(od["valid"], ctx):
			return "Not suitable"
	return ""

static func appoint(world, c, office_id: String, territory = null, force: bool = false) -> String:
	if c == null or not c.alive:
		return "Not available"
	var why := "" if force else can_appoint(world, c, office_id, territory)
	if why != "":
		return why
	var od = world.db.get_def("offices", office_id)
	if od == null or c == null:
		return "Unknown office"
	vacate(world, c)
	c.office_id = office_id
	c.office_target = territory.id if territory != null else ""
	if od.has("on_appoint"):
		var org = world.org_of(c)
		Expr.run(od["on_appoint"], Expr.make_ctx(world, c, world.leader_of(org), {"org": org, "territory": territory}))
	world.count("appointments")
	return ""

static func vacate(world, c) -> void:
	if c == null:
		return
	c.office_id = ""
	c.office_target = ""

static func change_org(world, c, org_id: String) -> void:
	if c.org_id == org_id or not c.alive:
		return
	if org_id != "":
		var dest = world.orgs.get(org_id)
		if dest == null or not dest.alive:
			return
	var old = world.orgs.get(c.org_id)
	vacate(world, c)
	c.org_id = org_id
	if old != null and old.leader_id == c.id:
		Sys.succession().on_leader_lost(world, old, c)

static func on_territory_lost(world, t, from_org_id: String) -> void:
	for c in world.members(from_org_id):
		if c.office_target == t.id:
			vacate(world, c)

static func tick(world) -> void:
	for org in world.alive_orgs():
		var leader = world.leader_of(org)
		for c in world.members(org.id):
			if c.office_id == "":
				continue
			var od = world.db.get_def("offices", c.office_id)
			if od == null or not od.has("per_turn"):
				continue
			var t = world.territories.get(c.office_target)
			Expr.run(od["per_turn"], Expr.make_ctx(world, c, leader, {"org": org, "territory": t}))

## AI: fill empty slots with the best-scoring free member. Skips the player's org
## unless autoplay is on.
static func ai_fill(world, org) -> void:
	var leader = world.leader_of(org)
	if leader == null or world.is_player(leader):
		return
	for od in world.db.all("offices"):
		var oid: String = od["id"]
		var free := slots(world, oid) - holders(world, org.id, oid).size()
		var guard := 0
		while free > 0 and guard < slots(world, oid):
			guard += 1
			var targets: Array = [null]
			if str(od.get("target", "none")) == "territory":
				targets = world.territories_of(org.id)
			var best = null
			var best_t = null
			var best_s := -INF
			for c in world.members(org.id):
				if c.office_id != "" or c.id == org.leader_id or not c.is_adult(world):
					continue
				for t in targets:
					if can_appoint(world, c, oid, t) != "":
						continue
					var s := 0.0
					if od.has("score"):
						s = Expr.num(od["score"], Expr.make_ctx(world, c, leader, {"org": org, "territory": t}))
					if s > best_s:
						best_s = s
						best = c
						best_t = t
			if best == null:
				break
			appoint(world, best, oid, best_t)
			free -= 1
