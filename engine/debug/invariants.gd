extends RefCounted
## World consistency checks. Used by tests and the soak tool.
## Returns a list of violations (empty = consistent).

const Expr = preload("res://engine/core/expr.gd")

static func check(world) -> Array:
	var bad: Array = []
	for c in world.characters.values():
		if not c.alive:
			if c.office_id != "":
				bad.append("dead %s holds office %s" % [c.id, c.office_id])
			continue
		if c.org_id != "" and not world.orgs.has(c.org_id):
			bad.append("%s in missing org %s" % [c.id, c.org_id])
		if c.org_id != "" and world.orgs.has(c.org_id) and not world.orgs[c.org_id].alive:
			bad.append("%s in dissolved org %s" % [c.id, c.org_id])
		if c.spouse_id != "":
			var s = world.characters.get(c.spouse_id)
			if s == null or not s.alive or s.spouse_id != c.id:
				bad.append("%s spouse link broken (%s)" % [c.id, c.spouse_id])
		if c.office_id != "":
			if not world.db.has_def("offices", c.office_id):
				bad.append("%s holds unknown office %s" % [c.id, c.office_id])
			if c.org_id == "":
				bad.append("%s holds office without org" % c.id)
			if world.is_leader(c):
				bad.append("leader %s also holds office %s" % [c.id, c.office_id])
			if c.office_target != "":
				var t = world.territories.get(c.office_target)
				if t == null or t.owner_id != c.org_id:
					bad.append("%s works %s which the org doesn't hold" % [c.id, c.office_target])
		for t in c.traits:
			if not world.db.has_def("traits", t):
				bad.append("%s has unknown trait %s" % [c.id, t])
		for r in c.resources:
			var rd = world.db.get_def("resources", r)
			if rd == null:
				continue
			var v := float(c.resources[r])
			if rd.has("min") and v < float(rd["min"]) - 0.001:
				bad.append("%s.%s below min" % [c.id, r])
			if rd.has("max") and v > float(rd["max"]) + 0.001:
				bad.append("%s.%s above max" % [c.id, r])
		if c.ap < 0:
			bad.append("%s negative AP" % c.id)
	for o in world.orgs.values():
		if not o.alive:
			continue
		var l = world.characters.get(o.leader_id)
		if l == null or not l.alive:
			bad.append("org %s has no living leader" % o.id)
		elif l.org_id != o.id:
			bad.append("org %s leader %s is not a member" % [o.id, l.id])
		for od in world.db.all("offices"):
			var n: int = world.office_holders(o.id, od["id"]).size()
			if n > int(od.get("slots", 1)):
				bad.append("org %s office %s over slots (%d)" % [o.id, od["id"], n])
	for t in world.territories.values():
		if t.owner_id != "":
			var o2 = world.orgs.get(t.owner_id)
			if o2 == null or not o2.alive:
				bad.append("territory %s owned by dead/missing org %s" % [t.id, t.owner_id])
	if not world.game_over:
		var p = world.player()
		if p == null or not p.alive:
			bad.append("player missing or dead while game continues")
	for s in world.schemes.values():
		var a = world.characters.get(s["owner"])
		var b = world.characters.get(s["target"])
		if a == null or b == null or not a.alive or not b.alive:
			bad.append("scheme %s has dead party" % s["id"])
	return bad
