extends RefCounted
## WorldFactory: builds a World from a scenario definition.

const World = preload("res://engine/model/world.gd")
const Org = preload("res://engine/model/org.gd")
const Territory = preload("res://engine/model/territory.gd")
const Expr = preload("res://engine/core/expr.gd")
const Sys = preload("res://engine/sys.gd")

static func build(db, scenario_id: String, seed_value: int, player_override: String = ""):
	var w = World.new()
	w.db = db
	w.theme_id = db.theme_id
	var sc = db.get_def("scenarios", scenario_id) if scenario_id != "" else null
	if sc == null:
		var all: Array = db.all("scenarios")
		if all.is_empty():
			push_error("theme has no scenarios")
			return null
		sc = all[0]
	w.scenario_id = sc["id"]
	w.world_seed = seed_value
	w.rng.seed = seed_value
	w.turn = int(sc.get("start_turn", 0))
	# Houses
	for h in sc.get("houses", []):
		w.houses[str(h["id"])] = {"id": str(h["id"]), "name": str(h.get("name", h["id"])),
			"color": str(h.get("color", "#888888")), "founder_id": str(h.get("founder", ""))}
	# Organisations
	for od in sc.get("orgs", []):
		var o = Org.new()
		o.id = str(od["id"])
		o.name = str(od["name"])
		o.leader_id = str(od.get("leader", ""))
		o.parent_id = str(od.get("parent", ""))
		o.color = str(od.get("color", "#888888"))
		o.kind = str(od.get("kind", ""))
		o.succession = str(od.get("succession", ""))
		o.founded_turn = w.turn
		for r in db.all("resources"):
			if str(r.get("scope", "character")) == "org":
				o.resources[r["id"]] = float(r.get("start", 0))
		for r in od.get("resources", {}):
			o.resources[r] = float(od["resources"][r])
		o.vars = od.get("vars", {}).duplicate(true)
		w.orgs[o.id] = o
	# Territories (adjacency mirrored)
	for td in sc.get("territories", []):
		var t = Territory.new()
		t.id = str(td["id"])
		t.name = str(td.get("name", t.id))
		t.type = str(td.get("type", ""))
		t.owner_id = str(td.get("owner", ""))
		t.pos = td.get("pos", [0, 0])
		t.adj = []
		for a in td.get("adj", []):
			t.adj.append(str(a))
		t.vars = td.get("vars", {}).duplicate(true)
		w.territories[t.id] = t
	for t in w.territories.values():
		for a in t.adj:
			var other = w.territories.get(a)
			if other != null and not other.adj.has(t.id):
				other.adj.append(t.id)
	# Characters
	for cd in sc.get("characters", []):
		var spec: Dictionary = cd.duplicate(true)
		if spec.has("template"):
			var tc = Sys.chars().spawn_from_template(w, str(spec["template"]),
				{"house": "none", "name": spec.get("name", "")} if spec.has("name") else {"house": "none"},
				Expr.make_ctx(w))
			# Re-key to the scenario id and apply explicit overrides.
			w.characters.erase(tc.id)
			tc.id = str(cd["id"])
			w.characters[tc.id] = tc
			for k in ["house", "org", "gender"]:
				if cd.has(k):
					tc.set({"house": "house_id", "org": "org_id", "gender": "gender"}[k], str(cd[k]))
			if cd.has("age"):
				tc.birth_turn = w.turn - int(cd["age"]) * max(1, db.tuni("turns_per_year"))
			for s in cd.get("stats", {}):
				tc.stats[s] = float(cd["stats"][s])
			for t2 in cd.get("traits", []):
				Sys.chars().add_trait(w, tc, str(t2))
			for r2 in cd.get("resources", {}):
				tc.resources[r2] = float(cd["resources"][r2])
		else:
			Sys.chars().create(w, spec)
	for cd in sc.get("characters", []):
		var c = w.characters[str(cd["id"])]
		if cd.has("spouse"):
			var s2 = w.characters.get(str(cd["spouse"]))
			if s2 != null:
				c.spouse_id = s2.id
				s2.spouse_id = c.id
		for rel in ["father", "mother"]:
			if cd.has(rel):
				var p = w.characters.get(str(cd[rel]))
				if p != null:
					c.set(rel + "_id", p.id)
					if not p.children.has(c.id):
						p.children.append(c.id)
		c.vars = cd.get("vars", {}).duplicate(true)
		for f in cd.get("flags", []):
			c.flags[str(f)] = -1
	# Offices from scenario
	for cd in sc.get("characters", []):
		if cd.has("office"):
			var c3 = w.characters[str(cd["id"])]
			var terr = w.territories.get(str(cd.get("office_target", "")))
			Sys.offices().appoint(w, c3, str(cd["office"]), terr, true)
	# Generated characters
	for g in sc.get("generate", []):
		var opts := {}
		if g.has("org"):
			opts["org"] = "#" + str(g["org"])
		if g.has("house"):
			opts["house"] = str(g["house"]) if str(g["house"]) in ["new", "none"] else "#" + str(g["house"])
		for i in int(g.get("count", 1)):
			Sys.chars().spawn_from_template(w, str(g["template"]), opts, Expr.make_ctx(w))
	# Secrets
	for s3 in sc.get("secrets", []):
		var subj = w.characters.get(str(s3["subject"]))
		if subj == null:
			continue
		var sec: Dictionary = Sys.knowledge().create(w, subj, str(s3["type"]), bool(s3.get("true", true)), null)
		for k2 in s3.get("known_by", []):
			Sys.knowledge().teach(w, sec, w.characters.get(str(k2)))
	# Player
	w.player_id = player_override if player_override != "" else str(sc.get("player", ""))
	if not w.characters.has(w.player_id):
		var leaders: Array = Expr.pool(["org_leaders"], Expr.make_ctx(w))
		w.player_id = leaders[0].id if not leaders.is_empty() else ""
	if sc.has("on_start"):
		Expr.run(sc["on_start"], Expr.make_ctx(w, w.player(), null))
	return w
