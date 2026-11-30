extends RefCounted
## CharacterFactory: every character enters the world through here.
##   spawn_from_template(world, template_id, opts, ctx)   -- data templates
##   spawn_child(world, parent_a, parent_b)              -- births
##   create(world, spec)                                  -- scenario characters

const Character = preload("res://engine/model/character.gd")
const Expr = preload("res://engine/core/expr.gd")

static func create(world, spec: Dictionary):
	var c = Character.new()
	c.id = str(spec["id"]) if spec.has("id") else world.uid("c")
	c.gender = str(spec.get("gender", random_gender(world)))
	c.name = str(spec.get("name", random_name(world, c.gender)))
	c.house_id = str(spec.get("house", ""))
	c.org_id = str(spec.get("org", ""))
	var tpy: int = max(1, world.db.tuni("turns_per_year"))
	if spec.has("birth_turn"):
		c.birth_turn = int(spec["birth_turn"])
	else:
		var age_years := int(spec.get("age", world.db.tuni("spawn_default_age_min")))
		# Spread birthdays across the year so ageing isn't synchronised.
		c.birth_turn = world.turn - age_years * tpy - world.rng.randi_range(0, tpy - 1)
	for r in world.db.all("resources"):
		if str(r.get("scope", "character")) == "character":
			c.resources[r["id"]] = float(r.get("start", 0))
	for s in world.db.all("stats"):
		c.stats[s["id"]] = float(spec.get("stats", {}).get(s["id"], world.db.tunf("spawn_default_stat_min")))
	for r in spec.get("resources", {}):
		c.resources[r] = float(spec["resources"][r])
	for t in spec.get("traits", []):
		add_trait(world, c, str(t))
	c.template = str(spec.get("template", ""))
	world.characters[c.id] = c
	return c

static func add_trait(world, c, tid: String) -> void:
	if c.traits.has(tid) or not world.db.has_def("traits", tid):
		return
	var td = world.db.get_def("traits", tid)
	for o in td.get("opposites", []):
		c.traits.erase(str(o))
	c.traits.append(tid)

static func random_gender(world) -> String:
	var gs: Array = world.db.all("genders")
	if gs.is_empty():
		return ""
	var w: Array = []
	for g in gs:
		w.append(float(g.get("weight", 1)))
	return str(world.pick_weighted(gs, w)["id"])

static func random_name(world, gender: String) -> String:
	var names: Dictionary = world.db.single("names")
	var pool: Array = names.get(gender, names.get("any", []))
	if pool.is_empty():
		return "#%d" % world.next_uid
	# Prefer a name no living character already uses (fewer "two Matildas").
	var used := {}
	for c in world.alive_chars():
		used[c.name] = true
	var fresh: Array = []
	for n in pool:
		if not used.has(str(n)):
			fresh.append(n)
	return str(world.pick(fresh if not fresh.is_empty() else pool))

static func random_surname(world) -> String:
	var pool: Array = world.db.single("names").get("surnames", [])
	if pool.is_empty():
		return ""
	return str(world.pick(pool))

static func new_house(world, name: String = "", founder_id: String = "") -> String:
	var hid: String = world.uid("h")
	if name == "":
		name = random_surname(world)
	world.houses[hid] = {"id": hid, "name": name, "founder_id": founder_id,
		"color": "#%06x" % (world.rng.randi() & 0xFFFFFF)}
	return hid

static func give_random_traits(world, c, n: int) -> void:
	for i in n:
		var cands: Array = []
		var weights: Array = []
		for t in world.db.all("traits"):
			var w := float(t.get("random_weight", 0))
			if w <= 0.0 or c.traits.has(t["id"]):
				continue
			var clash := false
			for o in t.get("opposites", []):
				if c.traits.has(str(o)):
					clash = true
			if clash:
				continue
			cands.append(t["id"])
			weights.append(w)
		var pick = world.pick_weighted(cands, weights)
		if pick != null:
			add_trait(world, c, str(pick))

static func spawn_from_template(world, template_id: String, opts: Dictionary, ctx: Dictionary):
	var tp = world.db.get_def("templates", template_id)
	if tp == null:
		push_error("unknown template '%s'" % template_id)
		return null
	var gender := str(tp.get("gender", "random"))
	if gender == "random":
		gender = random_gender(world)
	var age_rng: Array = tp.get("age", [world.db.tuni("spawn_default_age_min"), world.db.tuni("spawn_default_age_max")])
	var spec := {"gender": gender, "age": world.rng.randi_range(int(age_rng[0]), int(age_rng[-1])),
		"template": template_id}
	if opts.has("name"):
		spec["name"] = opts["name"]
	var stats := {}
	for s in world.db.all("stats"):
		var r = tp.get("stats", {}).get(s["id"], [world.db.tuni("spawn_default_stat_min"), world.db.tuni("spawn_default_stat_max")])
		if typeof(r) == TYPE_ARRAY:
			stats[s["id"]] = world.rng.randi_range(int(r[0]), int(r[-1]))
		else:
			stats[s["id"]] = float(r)
	spec["stats"] = stats
	spec["resources"] = tp.get("resources", {})
	spec["traits"] = tp.get("traits", [])
	var c = create(world, spec)
	give_random_traits(world, c, int(tp.get("random_traits", 0)))
	# House
	var house_mode := str(opts.get("house", tp.get("house", "new")))
	if house_mode == "new":
		c.house_id = new_house(world, "", c.id)
	elif house_mode != "none":
		var hs = Expr.as_char(Expr.resolve(house_mode, ctx), world) if ctx.size() > 0 else null
		if hs != null:
			c.house_id = hs.house_id
	# Organisation
	if opts.has("org"):
		var o = Expr.as_org(Expr.resolve(str(opts["org"]), ctx), world)
		if o != null:
			c.org_id = o.id
	if tp.has("office") and c.org_id != "":
		load("res://engine/systems/offices.gd").appoint(world, c, str(tp["office"]), null, true)
	if tp.has("on_spawn"):
		var nctx: Dictionary = Expr.make_ctx(world, c, ctx.get("actor") if ctx.size() > 0 else null)
		Expr.run(tp["on_spawn"], nctx)
	world.count("spawned")
	return c

static func spawn_child(world, a, b):
	# father_id = the parent whose gender carries lineage (if exactly one does), else `a`.
	var pa = world.db.get_def("genders", a.gender)
	var pb = world.db.get_def("genders", b.gender)
	var a_lin: bool = pa != null and pa.get("lineage", false)
	var b_lin: bool = pb != null and pb.get("lineage", false)
	if b_lin and not a_lin:
		var tmp = a
		a = b
		b = tmp
	var lc: Dictionary = world.db.single("lifecycle")
	var gender := random_gender(world)
	var spec := {"gender": gender, "age": 0, "birth_turn": world.turn}
	# Stats: weighted parent average plus variance.
	var wgt: float = world.db.tunf("stat_inherit_weight")
	var var_amt: int = world.db.tuni("stat_variance")
	var stats := {}
	for s in world.db.all("stats"):
		var avg := (float(a.stats.get(s["id"], 0)) + float(b.stats.get(s["id"], 0))) / 2.0
		var base: float = world.db.tunf("spawn_default_stat_min")
		stats[s["id"]] = round(base + (avg - base) * wgt + world.rng.randi_range(-var_amt, var_amt))
	spec["stats"] = stats
	var c = create(world, spec)
	c.father_id = a.id
	c.mother_id = b.id
	# Lineage: house comes from the parent whose gender carries lineage.
	var lineage := str(lc.get("lineage", "gender"))
	var house_parent = a
	if lineage == "gender":
		var ga = world.db.get_def("genders", a.gender)
		var gb = world.db.get_def("genders", b.gender)
		if (ga == null or not ga.get("lineage", false)) and gb != null and gb.get("lineage", false):
			house_parent = b
	elif lineage == "second":
		house_parent = b
	c.house_id = house_parent.house_id
	c.org_id = house_parent.org_id if house_parent.org_id != "" else a.org_id
	a.children.append(c.id)
	b.children.append(c.id)
	# Traits: inheritable ones from parents, then random personality.
	for p in [a, b]:
		for t in p.traits:
			var td = world.db.get_def("traits", t)
			if td != null and float(td.get("inherit_chance", 0)) > 0 and world.roll_pct(float(td["inherit_chance"])):
				add_trait(world, c, t)
	give_random_traits(world, c, world.db.tuni("random_traits"))
	world.count("births")
	return c
