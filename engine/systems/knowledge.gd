extends RefCounted
## Knowledge: secrets about characters (which may be FALSE — beliefs, not facts),
## who knows them, how they spread, exposure, and hooks (leverage).
## Secret instance: {id, type, subject, known_by: [ids], truth, exposed, created}

const Expr = preload("res://engine/core/expr.gd")

static func create(world, subject, type: String, truth: bool = true, knower = null) -> Dictionary:
	var sid: String = world.uid("s")
	var s := {"id": sid, "type": type, "subject": subject.id, "known_by": [],
		"truth": truth, "exposed": false, "created": world.turn}
	world.secrets[sid] = s
	# A true secret is always known to its subject; a false one (rumour) is not.
	if truth:
		teach(world, s, subject)
	if knower != null:
		teach(world, s, knower)
	world.count("secrets_created")
	return s

static func teach(world, s: Dictionary, c) -> void:
	if c == null or not c.alive:
		return
	if not s["known_by"].has(c.id):
		s["known_by"].append(c.id)
	if not c.known_secrets.has(s["id"]):
		c.known_secrets.append(s["id"])

static func secrets_about(world, subject, type: String = "any") -> Array:
	var out: Array = []
	for s in world.secrets.values():
		if s["subject"] == subject.id and not s["exposed"] and (type == "any" or s["type"] == type):
			out.append(s)
	return out

static func has_secret(world, subject, type: String) -> bool:
	for s in secrets_about(world, subject, type):
		if s["truth"]:
			return true
	return false

static func known_about(world, knower, subject, type: String = "any") -> Array:
	var out: Array = []
	for s in secrets_about(world, subject, type):
		if s["known_by"].has(knower.id) and knower.id != subject.id:
			out.append(s)
	return out

static func knows_about(world, knower, subject, type: String) -> bool:
	return not known_about(world, knower, subject, type).is_empty()

## Knower discovers one secret about subject they didn't know (type or "any").
static func learn_about(world, knower, subject, type: String) -> bool:
	var unknown: Array = []
	for s in secrets_about(world, subject, type):
		if not s["known_by"].has(knower.id):
			unknown.append(s)
	if unknown.is_empty():
		return false
	var s = world.pick(unknown)
	teach(world, s, knower)
	world.count("secrets_learned")
	return true

static func expose(world, subject, type: String, ctx: Dictionary) -> void:
	for s in secrets_about(world, subject, type):
		s["exposed"] = true
		for c in world.alive_chars():
			if not c.known_secrets.has(s["id"]):
				c.known_secrets.append(s["id"])
		var sd = world.db.get_def("secrets", s["type"])
		var key := "on_expose" if s["truth"] else "on_expose_false"
		if sd != null and sd.has(key):
			Expr.run(sd[key], Expr.child_ctx(ctx, {"actor": subject}))
		var label: String = str(sd.get("name", s["type"])) if sd != null else str(s["type"])
		world.add_log("%s's secret is out: %s%s." % [subject.name, label,
			"" if s["truth"] else " (a lie)"], [subject.id], "secret")
		world.count("secrets_exposed")
		# Hooks built on an exposed secret lose their teeth.
		var keep: Array = []
		for h in world.hooks:
			if not (h["target"] == subject.id and h.get("secret", "") == s["id"]):
				keep.append(h)
		world.hooks = keep
		return

## Spread: each knower may pass a non-secret-level secret to someone close.
static func tick(world) -> void:
	for s in world.secrets.values():
		if s["exposed"]:
			continue
		var sd = world.db.get_def("secrets", s["type"])
		var level := str(sd.get("level", "restricted")) if sd != null else "restricted"
		var pct: float = world.db.tunf("secret_spread_" + level) if world.db.tunables.has("secret_spread_" + level) else 0.0
		if sd != null and sd.has("spread_chance"):
			var subj = world.characters.get(s["subject"])
			pct = Expr.num(sd["spread_chance"], Expr.make_ctx(world, subj, null))
		if pct <= 0.0:
			continue
		for kid in s["known_by"].duplicate():
			var k = world.characters.get(kid)
			if k == null or not k.alive or not world.roll_pct(pct):
				continue
			var near: Array = world.relatives(k)
			near.append_array(world.members(k.org_id))
			var to = world.pick(near)
			if to != null and to.id != s["subject"]:
				teach(world, s, to)
				world.count("secrets_spread")

# ---------------------------------------------------------------- hooks

static func hook_strength(world, holder, target) -> int:
	var best := 0
	for h in world.hooks:
		if h["holder"] == holder.id and h["target"] == target.id:
			var e := int(h["expires"])
			if e < 0 or e > world.turn:
				best = max(best, int(h["strength"]))
	return best

static func add_hook(world, holder, target, strength: int, turns: int, secret_id: String = "") -> void:
	if holder == null or target == null or holder == target:
		return
	for h in world.hooks:
		if h["holder"] == holder.id and h["target"] == target.id:
			h["strength"] = max(int(h["strength"]), strength)
			h["expires"] = -1 if turns < 0 else max(int(h["expires"]), world.turn + turns)
			return
	world.hooks.append({"holder": holder.id, "target": target.id, "strength": strength,
		"expires": -1 if turns < 0 else world.turn + turns, "secret": secret_id})
	world.count("hooks_created")

## Weak hooks (strength 1) are spent on use; strong ones persist.
static func use_hook(world, holder, target) -> void:
	for i in range(world.hooks.size() - 1, -1, -1):
		var h = world.hooks[i]
		if h["holder"] == holder.id and h["target"] == target.id:
			if int(h["strength"]) <= 1:
				world.hooks.remove_at(i)
			world.count("hooks_used")
			return

static func expire(world) -> void:
	# Secrets about the dead stop mattering; drop them so spread/tick cost stays bounded.
	for sid in world.secrets.keys():
		var subj = world.characters.get(world.secrets[sid]["subject"])
		if subj == null or not subj.alive:
			for kid in world.secrets[sid]["known_by"]:
				var k = world.characters.get(kid)
				if k != null:
					k.known_secrets.erase(sid)
			world.secrets.erase(sid)
	var keep: Array = []
	for h in world.hooks:
		var e := int(h["expires"])
		var a = world.characters.get(h["holder"])
		var b = world.characters.get(h["target"])
		if (e < 0 or e > world.turn) and a != null and a.alive and b != null and b.alive:
			keep.append(h)
	world.hooks = keep
