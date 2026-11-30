extends RefCounted
## Lifecycle: death, birth, coming of age, marriage. Rules are expressions in
## lifecycle.json (core defaults, theme overrides).

const Expr = preload("res://engine/core/expr.gd")
const Sys = preload("res://engine/sys.gd")

static func tick(world) -> void:
	var lc: Dictionary = world.db.single("lifecycle")
	var adult_age: int = world.db.tuni("adult_age")
	var tpy: int = max(1, world.db.tuni("turns_per_year"))
	for c in world.alive_chars():
		if world.game_over:
			return
		var ctx: Dictionary = Expr.make_ctx(world, c, null)
		if lc.has("death_chance") and world.roll_pct(Expr.num(lc["death_chance"], ctx)):
			kill(world, c, "natural")
			continue
		# Coming of age fires on the turn the character crosses adult_age.
		var age_turns: int = world.turn - c.birth_turn
		if age_turns == adult_age * tpy:
			Sys.events().fire_trigger(world, "on_adult", Expr.make_ctx(world, c, null))
	# Births: evaluated once per couple.
	for c in world.alive_chars():
		# Events fired by an earlier birth may have killed someone in this snapshot.
		if not c.alive or c.spouse_id == "" or c.id > c.spouse_id:
			continue
		var s = world.characters.get(c.spouse_id)
		if s == null or not s.alive:
			continue
		var ctx2: Dictionary = Expr.make_ctx(world, c, s)
		if lc.has("fertility") and not Expr.cond(lc["fertility"], ctx2):
			continue
		var pct := Expr.num(lc.get("fertility_chance", 0), ctx2)
		if world.roll_pct(pct):
			var child = Sys.chars().spawn_child(world, c, s)
			world.add_log("%s and %s welcome a child, %s." % [c.name, s.name, child.name], [c.id, s.id, child.id], "birth")
			Sys.events().fire_trigger(world, "on_birth", Expr.make_ctx(world, child, c))

static func kill(world, c, cause: String, killer = null) -> void:
	if c == null or not c.alive:
		return
	c.alive = false
	c.death_turn = world.turn
	c.death_cause = cause
	c.killer_id = killer.id if killer != null else ""
	c.ap = 0
	var org = world.org_of(c)
	var was_leader: bool = org != null and org.leader_id == c.id
	Sys.offices().vacate(world, c)
	var spouse = world.characters.get(c.spouse_id)
	if spouse != null:
		spouse.vars["late_spouse"] = c.id
		spouse.spouse_id = ""
	Sys.schemes().on_death(world, c)
	world.count("deaths")
	world.count("deaths_" + cause)
	var who: Array = [c.id]
	if killer != null:
		who.append(killer.id)
	world.add_log("%s has died (%s), aged %d." % [c.full_name(world), cause, c.age(world)], who, "death")
	Sys.events().fire_trigger(world, "on_death", Expr.make_ctx(world, c, killer))
	if was_leader:
		Sys.succession().on_leader_lost(world, org, c)
	elif c.id == world.player_id:
		Sys.succession().player_lost(world, c, null)

static func marry(world, a, b) -> void:
	if a == null or b == null or a == b or not a.alive or not b.alive:
		return
	if a.spouse_id != "":
		divorce(world, a)
	if b.spouse_id != "":
		divorce(world, b)
	a.spouse_id = b.id
	b.spouse_id = a.id
	# Someone with no organisation joins the spouse's.
	if b.org_id == "" and a.org_id != "":
		Sys.offices().change_org(world, b, a.org_id)
	elif a.org_id == "" and b.org_id != "":
		Sys.offices().change_org(world, a, b.org_id)
	world.count("marriages")
	Sys.events().fire_trigger(world, "on_marriage", Expr.make_ctx(world, a, b))

static func divorce(world, a) -> void:
	var b = world.characters.get(a.spouse_id)
	a.spouse_id = ""
	if b != null and b.spouse_id == a.id:
		b.spouse_id = ""
