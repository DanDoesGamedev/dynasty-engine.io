extends RefCounted
## Expression engine. All game logic in data is written as JSON arrays
## (S-expressions):  ["op", arg1, arg2, ...]
##
##   values      ["+", ["stat", "actor", "cunning"], 5]
##   conditions  ["and", ["is_adult", "target"], [">=", ["res", "actor", "money"], 100]]
##   effects     [["add_res", "actor", "money", -100], ["add_opinion", "target", "actor", 20, 12]]
##
## Scopes are strings: actor, target, territory, org, it, player, scope:<saved>,
## #<id> (any character/org/territory by id), chained with dots:
## actor.spouse, actor.org.leader, territory.owner.leader ...
##
## OP tables below are the single source of truth for both evaluation and
## validation (arg kinds are checked by validator.gd).

const Sys = preload("res://engine/sys.gd")
const Character = preload("res://engine/model/character.gd")
const Org = preload("res://engine/model/org.gd")
const Territory = preload("res://engine/model/territory.gd")

## Arg kinds: value cond effects scope pool str num stat res trait event office
## template secret scheme tunable gender ttype action;  "?" prefix = optional,
## "*" suffix = any number (incl. zero).
const VALUE_OPS := {
	"+": ["value*"], "-": ["value", "value*"], "*": ["value*"], "/": ["value", "value"],
	"min": ["value", "value*"], "max": ["value", "value*"], "clamp": ["value", "value", "value"],
	"round": ["value"], "floor": ["value"], "abs": ["value"],
	"if": ["cond", "value", "value"],
	"tun": ["tunable"], "turn": [], "rand": ["value", "value"],
	"stat": ["scope", "stat"], "res": ["scope", "res"], "opinion": ["scope", "scope"],
	"age": ["scope"], "var": ["scope", "str", "?value"],
	"count": ["pool", "?cond"], "hook_strength": ["scope", "scope"],
	"trait_count": ["scope"], "members": ["scope"], "territories": ["scope"],
	"secret_count": ["scope", "scope"], "children": ["scope"],
}

const COND_OPS := {
	"and": ["cond*"], "or": ["cond*"], "not": ["cond"], "true": [], "false": [],
	">=": ["value", "value"], "<=": ["value", "value"], ">": ["value", "value"],
	"<": ["value", "value"], "==": ["value", "value"], "!=": ["value", "value"],
	"has_trait": ["scope", "trait"], "is_alive": ["scope"], "is_adult": ["scope"],
	"is_player": ["scope"], "is_leader": ["scope"], "has_org": ["scope"],
	"same_org": ["scope", "scope"], "same_house": ["scope", "scope"],
	"is_relative": ["scope", "scope"], "is_spouse": ["scope", "scope"],
	"is_married": ["scope"], "has_flag": ["scope", "str"],
	"has_office": ["scope", "str"], "exists": ["scope"], "is": ["scope", "scope"],
	"owns": ["scope", "scope"], "adjacent_to_owned": ["scope", "scope"],
	"knows_secret": ["scope", "scope", "str"], "has_secret": ["scope", "str"],
	"has_hook": ["scope", "scope"], "in_scheme": ["scope", "str"],
	"scheme_against": ["scope", "scope", "str"],
	"gender": ["scope", "gender"], "chance": ["value"], "org_kind": ["scope", "str"],
	"ttype": ["scope", "ttype"], "has_var": ["scope", "str"],
	"is_child_of": ["scope", "scope"], "same_gender": ["scope", "scope"],
}

const EFFECT_OPS := {
	"add_res": ["scope", "res", "value"], "set_res": ["scope", "res", "value"],
	"add_stat": ["scope", "stat", "value"],
	"add_trait": ["scope", "trait"], "remove_trait": ["scope", "trait"],
	"add_opinion": ["scope", "scope", "value", "?value", "?str"],
	"kill": ["scope", "?str", "?scope"],
	"set_flag": ["scope", "str", "?value"], "clear_flag": ["scope", "str"],
	"set_var": ["scope", "str", "value"], "add_var": ["scope", "str", "value"],
	"log": ["str", "?str"], "notify": ["str"],
	"trigger_event": ["event", "?scope", "?scope"],
	"if": ["cond", "effects", "?effects"], "chance": ["value", "effects", "?effects"],
	"random": ["weighted"],
	"marry": ["scope", "scope"], "divorce": ["scope"],
	"transfer_territory": ["scope", "scope"],
	"join_org": ["scope", "scope"], "leave_org": ["scope"],
	"set_leader": ["scope", "scope"],
	"spawn": ["template", "?dict"],
	"set_office": ["scope", "office", "?scope"], "clear_office": ["scope"],
	"add_secret": ["scope", "secret", "?value", "?scope"],
	"learn_secret": ["scope", "scope", "str"], "expose_secret": ["scope", "str"],
	"add_hook": ["scope", "scope", "?value", "?value"], "use_hook": ["scope", "scope"],
	"start_scheme": ["scheme", "scope", "scope"],
	"save_scope": ["str", "scope"],
	"pick": ["str", "pool", "?cond", "?value"],
	"for_each": ["pool", "cond", "effects"],
	"add_ap": ["scope", "value"],
	"game_over": ["str"], "victory": ["str"],
}

# ======================================================================= ctx

static func make_ctx(world, actor = null, target = null, extra: Dictionary = {}) -> Dictionary:
	var c := {"world": world, "actor": actor, "target": target, "scopes": {}}
	for k in extra:
		c[k] = extra[k]
	return c

static func child_ctx(ctx: Dictionary, overrides: Dictionary) -> Dictionary:
	var c := ctx.duplicate()
	for k in overrides:
		c[k] = overrides[k]
	return c

# ===================================================================== scopes

static func resolve(spec, ctx: Dictionary):
	if typeof(spec) != TYPE_STRING:
		return spec if spec is Object else null
	var s: String = spec
	if s == "":
		return null
	var parts := s.split(".")
	var cur = _root(parts[0], ctx)
	for i in range(1, parts.size()):
		if cur == null:
			return null
		cur = _nav(cur, parts[i], ctx["world"])
	return cur

static func _root(key: String, ctx: Dictionary):
	var world = ctx["world"]
	if key.begins_with("scope:"):
		return ctx.get("scopes", {}).get(key.substr(6))
	if key.begins_with("#"):
		var id := key.substr(1)
		if world.characters.has(id):
			return world.characters[id]
		if world.orgs.has(id):
			return world.orgs[id]
		return world.territories.get(id)
	match key:
		"actor", "target", "territory", "it":
			return ctx.get(key)
		"org":
			if ctx.get("org") != null:
				return ctx["org"]
			return world.org_of(ctx.get("actor"))
		"player":
			return world.characters.get(world.player_id)
	return null

static func _nav(obj, key: String, world):
	if obj is Character:
		match key:
			"spouse": return world.characters.get(obj.spouse_id)
			"father": return world.characters.get(obj.father_id)
			"mother": return world.characters.get(obj.mother_id)
			"org": return world.orgs.get(obj.org_id)
			"leader": return world.leader_of(world.orgs.get(obj.org_id))
			"liege":
				var o = world.orgs.get(obj.org_id)
				if o == null:
					return null
				return world.leader_of(world.orgs.get(o.parent_id))
			"killer": return world.characters.get(obj.killer_id)
			"office_territory": return world.territories.get(obj.office_target)
	elif obj is Org:
		match key:
			"leader": return world.characters.get(obj.leader_id)
			"parent": return world.orgs.get(obj.parent_id)
	elif obj is Territory:
		match key:
			"owner": return world.orgs.get(obj.owner_id)
			"leader": return world.leader_of(world.orgs.get(obj.owner_id))
	return null

static func as_char(obj, world):
	if obj is Character:
		return obj
	if obj is Org:
		return world.characters.get(obj.leader_id)
	if obj is Territory:
		return world.leader_of(world.orgs.get(obj.owner_id))
	return null

static func as_org(obj, world):
	if obj is Org:
		return obj
	if obj is Character:
		return world.orgs.get(obj.org_id)
	if obj is Territory:
		return world.orgs.get(obj.owner_id)
	return null

# ======================================================================= pools

static func pool(spec, ctx: Dictionary) -> Array:
	var world = ctx["world"]
	if typeof(spec) == TYPE_STRING:
		spec = [spec]
	if typeof(spec) != TYPE_ARRAY or spec.is_empty():
		return []
	var kind := str(spec[0])
	var s = resolve(spec[1], ctx) if spec.size() > 1 else null
	match kind:
		"all":
			return world.alive_chars()
		"org_members":
			var o = as_org(s, world)
			return world.members(o.id) if o != null else []
		"children":
			var out: Array = []
			if s is Character:
				for i in s.children:
					var ch = world.characters.get(i)
					if ch != null and ch.alive:
						out.append(ch)
			return out
		"relatives":
			return world.relatives(s) if s is Character else []
		"house":
			var out2: Array = []
			if s is Character and s.house_id != "":
				for c in world.alive_chars():
					if c.house_id == s.house_id and c.id != s.id:
						out2.append(c)
			return out2
		"org_leaders":
			var out3: Array = []
			for o in world.alive_orgs():
				var l = world.leader_of(o)
				if l != null and l.alive:
					out3.append(l)
			return out3
		"rival_leaders":
			var mine = as_org(s, world)
			var out4: Array = []
			for o in world.alive_orgs():
				if mine != null and o.id == mine.id:
					continue
				var l2 = world.leader_of(o)
				if l2 != null and l2.alive:
					out4.append(l2)
			return out4
		"office_holders":
			var o2 = as_org(s, world)
			if o2 == null or spec.size() < 3:
				return []
			return world.office_holders(o2.id, str(spec[2]))
		"unaffiliated":
			var out5: Array = []
			for c in world.alive_chars():
				if c.org_id == "":
					out5.append(c)
			return out5
		"territories":
			return world.territories.values()
		"owned":
			var o3 = as_org(s, world)
			return world.territories_of(o3.id) if o3 != null else []
		"adjacent":
			## Territories adjacent to the scope's org holdings, not owned by it.
			var o4 = as_org(s, world)
			if o4 == null:
				return []
			var seen := {}
			var out6: Array = []
			for t in world.territories_of(o4.id):
				for a in t.adj:
					var at = world.territories.get(a)
					if at != null and at.owner_id != o4.id and not seen.has(a):
						seen[a] = true
						out6.append(at)
			return out6
	push_error("unknown pool '%s'" % kind)
	return []

static func filtered_pool(spec, cond_expr, ctx: Dictionary) -> Array:
	var out: Array = []
	for it in pool(spec, ctx):
		if cond_expr == null or cond(cond_expr, child_ctx(ctx, {"it": it})):
			out.append(it)
	return out

# ====================================================================== values

static func value(x, ctx: Dictionary):
	match typeof(x):
		TYPE_INT, TYPE_FLOAT:
			return float(x)
		TYPE_BOOL, TYPE_STRING:
			return x
		TYPE_NIL:
			return 0.0
		TYPE_ARRAY:
			if x.is_empty():
				return 0.0
			var op = x[0]
			if typeof(op) != TYPE_STRING:
				push_error("expression must start with an op string: %s" % str(x))
				return 0.0
			if COND_OPS.has(op):
				return 1.0 if cond(x, ctx) else 0.0
			return _value_op(op, x, ctx)
	push_error("bad value expression: %s" % str(x))
	return 0.0

static func num(x, ctx: Dictionary) -> float:
	var v = value(x, ctx)
	match typeof(v):
		TYPE_FLOAT, TYPE_INT:
			return float(v)
		TYPE_BOOL:
			return 1.0 if v else 0.0
	return 0.0

static func _value_op(op: String, x: Array, ctx: Dictionary):
	var world = ctx["world"]
	match op:
		"+":
			var s := 0.0
			for i in range(1, x.size()):
				s += num(x[i], ctx)
			return s
		"-":
			if x.size() < 2:
				return 0.0
			if x.size() == 2:
				return -num(x[1], ctx)
			var d := num(x[1], ctx)
			for i in range(2, x.size()):
				d -= num(x[i], ctx)
			return d
		"*":
			var p := 1.0
			for i in range(1, x.size()):
				p *= num(x[i], ctx)
			return p
		"/":
			var b := num(x[2], ctx)
			return 0.0 if b == 0.0 else num(x[1], ctx) / b
		"min":
			if x.size() < 2:
				return 0.0
			var m := INF
			for i in range(1, x.size()):
				m = min(m, num(x[i], ctx))
			return m
		"max":
			if x.size() < 2:
				return 0.0
			var mx := -INF
			for i in range(1, x.size()):
				mx = max(mx, num(x[i], ctx))
			return mx
		"clamp":
			return clamp(num(x[1], ctx), num(x[2], ctx), num(x[3], ctx))
		"round":
			return round(num(x[1], ctx))
		"floor":
			return floor(num(x[1], ctx))
		"abs":
			return abs(num(x[1], ctx))
		"if":
			return value(x[2], ctx) if cond(x[1], ctx) else value(x[3], ctx)
		"tun":
			return world.db.tunf(str(x[1]))
		"turn":
			return float(world.turn)
		"rand":
			return world.rng.randf_range(num(x[1], ctx), num(x[2], ctx))
		"stat":
			var c = as_char(resolve(x[1], ctx), world)
			return c.get_stat(world, str(x[2])) if c != null else 0.0
		"res":
			return get_res(world, resolve(x[1], ctx), str(x[2]))
		"opinion":
			var a = as_char(resolve(x[1], ctx), world)
			var b2 = as_char(resolve(x[2], ctx), world)
			if a == null or b2 == null:
				return 0.0
			return float(Sys.opinion().get_opinion(world, a, b2))
		"age":
			var c2 = as_char(resolve(x[1], ctx), world)
			return float(c2.age(world)) if c2 != null else 0.0
		"var":
			var o = resolve(x[1], ctx)
			var dflt = num(x[3], ctx) if x.size() > 3 else 0.0
			if o == null:
				return dflt
			return o.vars.get(str(x[2]), dflt)
		"count":
			var cnd = x[2] if x.size() > 2 else null
			return float(filtered_pool(x[1], cnd, ctx).size())
		"hook_strength":
			var h = as_char(resolve(x[1], ctx), world)
			var t = as_char(resolve(x[2], ctx), world)
			if h == null or t == null:
				return 0.0
			return float(Sys.knowledge().hook_strength(world, h, t))
		"trait_count":
			var c3 = as_char(resolve(x[1], ctx), world)
			return float(c3.traits.size()) if c3 != null else 0.0
		"members":
			var o2 = as_org(resolve(x[1], ctx), world)
			return float(world.members(o2.id).size()) if o2 != null else 0.0
		"territories":
			var o3 = as_org(resolve(x[1], ctx), world)
			return float(world.territories_of(o3.id).size()) if o3 != null else 0.0
		"secret_count":
			var k = as_char(resolve(x[1], ctx), world)
			var sub = as_char(resolve(x[2], ctx), world)
			if k == null or sub == null:
				return 0.0
			return float(Sys.knowledge().known_about(world, k, sub).size())
		"children":
			var c4 = as_char(resolve(x[1], ctx), world)
			if c4 == null:
				return 0.0
			var n := 0
			for cid in c4.children:
				var ch = world.characters.get(cid)
				if ch != null and ch.alive:
					n += 1
			return float(n)
	push_error("unknown value op '%s'" % op)
	return 0.0

# ================================================================== resources

static func res_owner(world, obj, rid: String):
	## Characters hold character-scoped resources, orgs hold org-scoped ones.
	var rd = world.db.get_def("resources", rid)
	var scope := "character"
	if rd != null:
		scope = str(rd.get("scope", "character"))
	if scope == "org":
		return as_org(obj, world)
	return as_char(obj, world)

static func get_res(world, obj, rid: String) -> float:
	var o = res_owner(world, obj, rid)
	if o == null:
		return 0.0
	return float(o.resources.get(rid, 0.0))

static func set_res(world, obj, rid: String, amount: float) -> void:
	var o = res_owner(world, obj, rid)
	if o == null:
		return
	var rd = world.db.get_def("resources", rid)
	if rd != null:
		if rd.has("min"):
			amount = max(amount, float(rd["min"]))
		if rd.has("max"):
			amount = min(amount, float(rd["max"]))
	o.resources[rid] = amount

static func add_res(world, obj, rid: String, delta: float) -> void:
	set_res(world, obj, rid, get_res(world, obj, rid) + delta)

# ================================================================= conditions

static func cond(x, ctx: Dictionary) -> bool:
	match typeof(x):
		TYPE_BOOL:
			return x
		TYPE_NIL:
			return true
		TYPE_INT, TYPE_FLOAT:
			return float(x) != 0.0
		TYPE_ARRAY:
			if x.is_empty():
				return true
			var op = x[0]
			if typeof(op) != TYPE_STRING:
				push_error("condition must start with an op string: %s" % str(x))
				return false
			if not COND_OPS.has(op):
				if VALUE_OPS.has(op):
					return num(x, ctx) != 0.0
				push_error("unknown condition op '%s'" % op)
				return false
			return _cond_op(op, x, ctx)
	push_error("bad condition: %s" % str(x))
	return false

static func _cmp(a, b) -> int:
	if typeof(a) == TYPE_STRING or typeof(b) == TYPE_STRING:
		var sa := str(a)
		var sb := str(b)
		return 0 if sa == sb else (-1 if sa < sb else 1)
	var fa := float(a) if typeof(a) != TYPE_BOOL else (1.0 if a else 0.0)
	var fb := float(b) if typeof(b) != TYPE_BOOL else (1.0 if b else 0.0)
	if is_equal_approx(fa, fb):
		return 0
	return -1 if fa < fb else 1

static func _cond_op(op: String, x: Array, ctx: Dictionary) -> bool:
	var world = ctx["world"]
	match op:
		"and":
			for i in range(1, x.size()):
				if not cond(x[i], ctx):
					return false
			return true
		"or":
			for i in range(1, x.size()):
				if cond(x[i], ctx):
					return true
			return false
		"not":
			return not cond(x[1], ctx)
		"true":
			return true
		"false":
			return false
		">=": return _cmp(value(x[1], ctx), value(x[2], ctx)) >= 0
		"<=": return _cmp(value(x[1], ctx), value(x[2], ctx)) <= 0
		">": return _cmp(value(x[1], ctx), value(x[2], ctx)) > 0
		"<": return _cmp(value(x[1], ctx), value(x[2], ctx)) < 0
		"==": return _cmp(value(x[1], ctx), value(x[2], ctx)) == 0
		"!=": return _cmp(value(x[1], ctx), value(x[2], ctx)) != 0
		"exists":
			return resolve(x[1], ctx) != null
		"is":
			var a = resolve(x[1], ctx)
			var b = resolve(x[2], ctx)
			return a != null and b != null and a == b
		"chance":
			return world.roll_pct(num(x[1], ctx))
	# --- character predicates (null scope -> false)
	var s = resolve(x[1], ctx) if x.size() > 1 else null
	match op:
		"has_var":
			return s != null and s.vars.has(str(x[2]))
		"has_flag":
			return s != null and s.has_flag(world, str(x[2]))
		"org_kind":
			var o = as_org(s, world)
			return o != null and o.kind == str(x[2])
		"ttype":
			return s is Territory and s.type == str(x[2])
		"owns":
			var o2 = as_org(s, world)
			var t = resolve(x[2], ctx)
			return o2 != null and t is Territory and t.owner_id == o2.id
		"adjacent_to_owned":
			var t2 = resolve(x[1], ctx)
			var o3 = as_org(resolve(x[2], ctx), world)
			if not (t2 is Territory) or o3 == null:
				return false
			for a in t2.adj:
				var at = world.territories.get(a)
				if at != null and at.owner_id == o3.id:
					return true
			return false
	var c = as_char(s, world) if not (s is Character) else s
	if c == null:
		return false
	match op:
		"has_trait": return c.has_trait(str(x[2]))
		"is_alive": return c.alive
		"is_adult": return c.is_adult(world)
		"is_player": return c.id == world.player_id
		"is_leader": return world.is_leader(c)
		"has_org": return c.org_id != "" and world.orgs.has(c.org_id)
		"is_married": return c.spouse_id != ""
		"gender": return c.gender == str(x[2])
		"has_office":
			var want := str(x[2])
			return c.office_id != "" and (want == "any" or c.office_id == want)
		"has_secret":
			return Sys.knowledge().has_secret(world, c, str(x[2]))
		"in_scheme":
			return Sys.schemes().in_scheme(world, c, str(x[2]))
	var c2 = as_char(resolve(x[2], ctx), world) if x.size() > 2 else null
	if c2 == null:
		return false
	match op:
		"same_org": return c.org_id != "" and c.org_id == c2.org_id
		"same_house": return c.house_id != "" and c.house_id == c2.house_id
		"is_relative": return world.is_relative(c, c2)
		"is_spouse": return c.spouse_id == c2.id
		"is_child_of": return c.father_id == c2.id or c.mother_id == c2.id
		"same_gender": return c.gender == c2.gender
		"knows_secret":
			return Sys.knowledge().knows_about(world, c, c2, str(x[3]))
		"has_hook":
			return Sys.knowledge().hook_strength(world, c, c2) > 0
		"scheme_against":
			return Sys.schemes().scheme_against(world, c, c2, str(x[3]))
	push_error("unhandled condition op '%s'" % op)
	return false

# ==================================================================== effects

static func run(effects, ctx: Dictionary) -> void:
	if typeof(effects) != TYPE_ARRAY or effects.is_empty():
		return
	if typeof(effects[0]) == TYPE_STRING:
		_effect(effects, ctx)
		return
	for e in effects:
		if typeof(e) == TYPE_ARRAY and not e.is_empty():
			_effect(e, ctx)
		if ctx["world"].game_over:
			return

static func _effect(x: Array, ctx: Dictionary) -> void:
	var world = ctx["world"]
	var op := str(x[0])
	match op:
		"if":
			if cond(x[1], ctx):
				run(x[2], ctx)
			elif x.size() > 3:
				run(x[3], ctx)
			return
		"chance":
			if world.roll_pct(num(x[1], ctx)):
				run(x[2], ctx)
			elif x.size() > 3:
				run(x[3], ctx)
			return
		"random":
			var opts: Array = x[1]
			var weights: Array = []
			for o in opts:
				weights.append(num(o[0], ctx))
			var chosen = world.pick_weighted(opts, weights)
			if chosen != null:
				run(chosen[1], ctx)
			return
		"log":
			var kind := str(x[2]) if x.size() > 2 else "info"
			var txt: String = Sys.text().render(str(x[1]), ctx)
			world.add_log(txt, _involved(ctx), kind)
			return
		"notify":
			# Second-person message for the acting player only.
			var na = ctx.get("actor")
			if na is Character and na.id == world.player_id and not world.autoplay:
				world.add_log(Sys.text().render(str(x[1]), ctx), _involved(ctx), "notify")
			return
		"trigger_event":
			var a = resolve(x[2], ctx) if x.size() > 2 else ctx.get("actor")
			var t = resolve(x[3], ctx) if x.size() > 3 else ctx.get("target")
			var nctx := child_ctx(ctx, {"actor": a, "target": t})
			Sys.events().fire(world, str(x[1]), nctx)
			return
		"save_scope":
			ctx["scopes"][str(x[1])] = resolve(x[2], ctx)
			return
		"pick":
			var items := filtered_pool(x[2], x[3] if x.size() > 3 else null, ctx)
			var chosen2 = null
			if x.size() > 4 and not items.is_empty():
				var best := -INF
				for it in items:
					var sc := num(x[4], child_ctx(ctx, {"it": it}))
					if sc > best:
						best = sc
						chosen2 = it
			else:
				chosen2 = world.pick(items)
			ctx["scopes"][str(x[1])] = chosen2
			return
		"for_each":
			for it2 in filtered_pool(x[1], x[2], ctx):
				run(x[3], child_ctx(ctx, {"it": it2}))
			return
		"spawn":
			var opts2: Dictionary = x[2] if x.size() > 2 and typeof(x[2]) == TYPE_DICTIONARY else {}
			var c = Sys.chars().spawn_from_template(world, str(x[1]), opts2, ctx)
			if c != null:
				ctx["scopes"][str(opts2.get("save_as", "spawned"))] = c
			return
		"game_over":
			Sys.turn().end_game(world, Sys.text().render(str(x[1]), ctx), false)
			return
		"victory":
			Sys.turn().end_game(world, Sys.text().render(str(x[1]), ctx), true)
			return
		"start_scheme":
			var o = as_char(resolve(x[2], ctx), world)
			var tg = as_char(resolve(x[3], ctx), world)
			if o != null and tg != null:
				Sys.schemes().start(world, str(x[1]), o, tg)
			return
	var s = resolve(x[1], ctx)
	if s == null:
		return
	match op:
		"add_res":
			add_res(world, s, str(x[2]), num(x[3], ctx))
		"set_res":
			set_res(world, s, str(x[2]), num(x[3], ctx))
		"set_flag":
			var turns := int(num(x[3], ctx)) if x.size() > 3 else -1
			s.set_flag(world, str(x[2]), turns)
		"clear_flag":
			s.flags.erase(str(x[2]))
		"set_var":
			s.vars[str(x[2])] = value(x[3], ctx)
		"add_var":
			s.vars[str(x[2])] = float(s.vars.get(str(x[2]), 0.0)) + num(x[3], ctx)
		"transfer_territory":
			var to = as_org(resolve(x[2], ctx), world)
			if to != null and not to.alive:
				return   # a dissolved org cannot hold land
			if s is Territory:
				var from: String = s.owner_id
				s.owner_id = to.id if to != null else ""
				Sys.offices().on_territory_lost(world, s, from)
				world.count("territory_transfers")
		"set_leader":
			var o2 = as_org(s, world)
			var l = as_char(resolve(x[2], ctx), world)
			if o2 != null and l != null:
				Sys.succession().install_leader(world, o2, l)
		"expose_secret":
			var sc2 = as_char(s, world)
			if sc2 != null:
				Sys.knowledge().expose(world, sc2, str(x[2]), ctx)
		_:
			_char_effect(op, x, as_char(s, world), ctx)

static func _char_effect(op: String, x: Array, c, ctx: Dictionary) -> void:
	if c == null:
		return
	var world = ctx["world"]
	match op:
		"add_stat":
			var sid := str(x[2])
			c.stats[sid] = float(c.stats.get(sid, 0.0)) + num(x[3], ctx)
		"add_trait":
			Sys.chars().add_trait(world, c, str(x[2]))
		"remove_trait":
			c.traits.erase(str(x[2]))
		"add_opinion":
			var of = as_char(resolve(x[2], ctx), world)
			if of != null:
				var turns: int = int(num(x[4], ctx)) if x.size() > 4 else int(world.db.tuni("opinion_mod_default_turns"))
				var label := str(x[5]) if x.size() > 5 else ""
				Sys.opinion().add_mod(world, c, of, num(x[3], ctx), turns, label)
		"kill":
			if c.alive:
				var cause := str(x[2]) if x.size() > 2 else "killed"
				var killer = as_char(resolve(x[3], ctx), world) if x.size() > 3 else null
				Sys.lifecycle().kill(world, c, cause, killer)
		"marry":
			var b = as_char(resolve(x[2], ctx), world)
			if b != null:
				Sys.lifecycle().marry(world, c, b)
		"divorce":
			Sys.lifecycle().divorce(world, c)
		"join_org":
			var o = as_org(resolve(x[2], ctx), world)
			if o != null:
				Sys.offices().change_org(world, c, o.id)
		"leave_org":
			Sys.offices().change_org(world, c, "")
		"set_office":
			var terr = resolve(x[3], ctx) if x.size() > 3 else null
			Sys.offices().appoint(world, c, str(x[2]), terr, true)
		"clear_office":
			Sys.offices().vacate(world, c)
		"add_secret":
			var truth := cond(x[3], ctx) if x.size() > 3 else true
			var knower = as_char(resolve(x[4], ctx), world) if x.size() > 4 else null
			Sys.knowledge().create(world, c, str(x[2]), truth, knower)
		"learn_secret":
			var sub = as_char(resolve(x[2], ctx), world)
			if sub != null:
				Sys.knowledge().learn_about(world, c, sub, str(x[3]))
		"add_hook":
			var tg = as_char(resolve(x[2], ctx), world)
			if tg != null:
				var strength := int(num(x[3], ctx)) if x.size() > 3 else 1
				var turns2: int = int(num(x[4], ctx)) if x.size() > 4 else int(world.db.tuni("hook_default_turns"))
				Sys.knowledge().add_hook(world, c, tg, strength, turns2)
		"use_hook":
			var tg2 = as_char(resolve(x[2], ctx), world)
			if tg2 != null:
				Sys.knowledge().use_hook(world, c, tg2)
		"add_ap":
			c.ap = max(0, c.ap + int(num(x[2], ctx)))
		_:
			push_error("unknown effect op '%s'" % op)

static func _involved(ctx: Dictionary) -> Array:
	var out: Array = []
	for k in ["actor", "target"]:
		var o = ctx.get(k)
		if o is Character:
			out.append(o.id)
	var t = ctx.get("territory")
	if t is Territory:
		var w = ctx["world"]
		var l = w.leader_of(w.orgs.get(t.owner_id))
		if l != null:
			out.append(l.id)
	return out
