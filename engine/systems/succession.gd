extends RefCounted
## Succession: who leads an org when its leader dies or leaves, and what happens to
## the player. Laws are data: pools (in order), filter, score (highest wins).

const Expr = preload("res://engine/core/expr.gd")
const Sys = preload("res://engine/sys.gd")

static func law_for(world, org) -> Dictionary:
	var lid: String = org.succession if org != null and org.succession != "" else \
		str(world.db.single("lifecycle").get("default_succession", ""))
	var law = world.db.get_def("succession", lid)
	if law == null:
		var all: Array = world.db.all("succession")
		return all[0] if not all.is_empty() else {}
	return law

static func find_heir(world, org, deceased):
	var law := law_for(world, org)
	var ctx: Dictionary = Expr.make_ctx(world, deceased, null, {"org": org})
	for pool_kind in law.get("pools", ["children", "house", "org_members"]):
		var cands: Array = []
		var src = deceased
		var pool_spec: Array = [str(pool_kind), "actor"]
		if str(pool_kind) == "org_members":
			pool_spec = ["org_members", "org"]
		for c in Expr.pool(pool_spec, ctx):
			if c == deceased or not c.alive:
				continue
			var cctx: Dictionary = Expr.make_ctx(world, c, deceased, {"org": org})
			if law.has("filter") and not Expr.cond(law["filter"], cctx):
				continue
			cands.append(c)
		if cands.is_empty():
			continue
		var best = null
		var best_s := -INF
		for c in cands:
			var s := Expr.num(law.get("score", 0), Expr.make_ctx(world, c, deceased, {"org": org}))
			if s > best_s or (s == best_s and best != null and c.id < best.id):
				best_s = s
				best = c
		return best
	return null

## Called when an org's leader dies or leaves it.
static func on_leader_lost(world, org, old_leader) -> void:
	var heir = find_heir(world, org, old_leader)
	# Only a dead player is replaced. A living leader who merely walks away (or is
	# promoted elsewhere) stays the player's character.
	var was_player: bool = old_leader.id == world.player_id and not old_leader.alive
	if heir == null:
		dissolve(world, org)
		if was_player:
			player_lost(world, old_leader, null)
		return
	install_leader(world, org, heir)
	world.add_log("%s now leads %s." % [heir.full_name(world), org.name], [heir.id, old_leader.id], "succession")
	Sys.events().fire_trigger(world, "on_succession", Expr.make_ctx(world, heir, old_leader, {"org": org}))
	if was_player:
		player_lost(world, old_leader, heir)

static func install_leader(world, org, c) -> void:
	if c == null or not c.alive or org == null or not org.alive:
		return
	Sys.offices().vacate(world, c)
	if c.org_id != org.id:
		var prev = world.orgs.get(c.org_id)
		c.org_id = org.id
		if prev != null and prev.leader_id == c.id:
			prev.leader_id = ""
			on_leader_lost(world, prev, c)
	org.leader_id = c.id

static func dissolve(world, org) -> void:
	org.alive = false
	org.leader_id = ""
	for t in world.territories_of(org.id):
		t.owner_id = ""
	for c in world.members(org.id):
		Sys.offices().vacate(world, c)
		c.org_id = ""
	world.count("orgs_dissolved")
	world.add_log("%s has collapsed." % org.name, [], "succession")

## The player's character is gone. Continue as the heir if the theme allows it.
static func player_lost(world, old, heir) -> void:
	if world.game_over:
		return
	if heir == null:
		var org = world.org_of(old)
		heir = find_heir(world, org, old) if org != null else null
		if heir == null:
			# Not a leader: fall back to closest family.
			for c in world.relatives(old):
				if c.alive and c.is_adult(world):
					heir = c
					break
	var rule := str(world.db.single("lifecycle").get("player_follows", "house"))
	if not _follows(rule, old, heir):
		# The first-choice heir is outside what the theme allows the player to
		# follow (e.g. another house). Look for anyone else who qualifies.
		heir = _eligible_player_heir(world, old, rule)
	if heir != null:
		world.player_id = heir.id
		# Choices queued for the character we just lost can no longer be made.
		var keep: Array = []
		for pe in world.pending_events:
			if str(pe.get("scopes", {}).get("actor", "")) != old.id:
				keep.append(pe)
		world.pending_events = keep
		world.add_log("You continue as %s." % heir.full_name(world), [heir.id], "player")
		world.count("player_successions")
	else:
		Sys.turn().end_game(world, "%s died and no heir of the bloodline remains." % old.full_name(world), false)

static func _follows(rule: String, old, heir) -> bool:
	if heir == null or not heir.alive or heir == old:
		return false
	if rule == "house":
		return old.house_id != "" and heir.house_id == old.house_id
	if rule == "org":
		return heir.org_id != "" and heir.org_id == old.org_id
	return true

## Eldest living adult among family, house and organisation who satisfies the rule.
static func _eligible_player_heir(world, old, rule: String):
	var cands := {}
	for c in world.relatives(old):
		cands[c.id] = c
	for c in world.alive_chars():
		if c.id == old.id:
			continue
		if (old.house_id != "" and c.house_id == old.house_id) or (old.org_id != "" and c.org_id == old.org_id):
			cands[c.id] = c
	var best = null
	for c in cands.values():
		if not c.is_adult(world) or not _follows(rule, old, c):
			continue
		if best == null or c.age(world) > best.age(world) or (c.age(world) == best.age(world) and c.id < best.id):
			best = c
	return best
