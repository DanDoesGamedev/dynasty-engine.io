extends RefCounted
## Validates a loaded DataDB: required fields, field types, expression trees
## (op names, arity, arg kinds) and cross-references between definitions.
## Returns an array of error strings; warnings go to db.warnings.

const Expr = preload("res://engine/core/expr.gd")

const POOL_KINDS := ["all", "org_members", "children", "relatives", "house", "org_leaders",
	"rival_leaders", "office_holders", "unaffiliated", "territories", "owned", "adjacent"]
const SCOPE_ROOTS := ["actor", "target", "territory", "org", "it", "player"]
const SCOPE_NAV := ["spouse", "father", "mother", "org", "leader", "liege", "killer",
	"office_territory", "parent", "owner"]

## field -> kind.  "!" prefix = required.
const SCHEMA := {
	"stats": {"!name": "str", "desc": "str", "short": "str", "min": "num", "max": "num",
		"hidden": "bool", "color": "str"},
	"resources": {"!name": "str", "desc": "str", "scope": "str", "min": "num", "max": "num",
		"start": "num", "hidden": "bool", "short": "str", "decay": "value"},
	"traits": {"!name": "str", "desc": "str", "stats": "statdict", "opposites": "list:traits",
		"group": "str", "inherit_chance": "num", "random_weight": "num",
		"same_opinion": "num", "opposite_opinion": "num", "color": "str", "ai_mult": "dict",
		"hidden": "bool"},
	"genders": {"!name": "str", "pronouns": "dict", "lineage": "bool", "weight": "num"},
	"actions": {"!name": "str", "desc": "str", "category": "str", "target": "str",
		"available": "cond", "valid": "cond", "cost": "costdict", "accept": "value",
		"success": "value", "on_success": "effects", "on_failure": "effects",
		"on_decline": "effects", "ai_weight": "value", "cooldown": "num",
		"scheme": "ref:schemes", "ask_player": "bool", "log_success": "str",
		"log_failure": "str", "log_decline": "str", "hidden": "bool",
		"player_only": "bool", "ai_only": "bool", "order": "num", "ask_text": "str"},
	"events": {"!title": "str", "text": "str", "trigger": "str", "scope": "str",
		"condition": "cond", "chance": "value", "once": "bool", "cooldown": "num",
		"target": "picker", "territory": "picker", "immediate": "effects",
		"options": "options", "log": "bool", "kind": "str", "max_per_turn": "num",
		"always_ask": "bool"},
	"offices": {"!name": "str", "desc": "str", "slots": "num", "target": "str",
		"valid": "cond", "score": "value", "per_turn": "effects", "stats": "statdict",
		"on_appoint": "effects", "max_per_target": "num", "allowed_types": "list:territory_types",
		"order": "num"},
	"succession": {"!name": "str", "desc": "str", "pools": "array", "filter": "cond",
		"score": "value"},
	"opinion_rules": {"!value": "value", "when": "cond", "label": "str"},
	"schemes": {"!name": "str", "desc": "str", "progress": "value", "discovery": "value",
		"max_turns": "num", "on_success": "effects", "on_failure": "effects",
		"on_discovered": "effects", "valid": "cond", "ai_weight": "value"},
	"secrets": {"!name": "str", "desc": "str", "level": "str", "leverage": "num",
		"on_expose": "effects", "on_expose_false": "effects", "spread_chance": "value"},
	"templates": {"name": "str", "gender": "str", "age": "array", "stats": "dict",
		"traits": "list:traits", "random_traits": "num", "resources": "dict", "house": "str",
		"office": "ref:offices", "on_spawn": "effects"},
	"territory_types": {"!name": "str", "desc": "str", "per_turn": "effects", "color": "str",
		"size": "num"},
	"scenarios": {"!name": "str", "desc": "str", "houses": "array", "orgs": "array",
		"territories": "array", "characters": "array", "generate": "array",
		"secrets": "array", "player": "str", "playable": "array", "start_turn": "num",
		"on_start": "effects"},
}

const LIFECYCLE_SCHEMA := {"death_chance": "value", "fertility": "cond",
	"fertility_chance": "value", "lineage": "str", "on_adult": "effects",
	"ap_formula": "value", "ai_actor": "cond", "stat_variance": "num",
	"random_traits": "num", "player_follows": "str", "default_succession": "ref:succession",
	"max_children": "num"}

static func validate(db) -> Array:
	var errs: Array = db.errors.duplicate()
	for cat in SCHEMA:
		for def in db.all(cat):
			_check_def(db, cat, def, SCHEMA[cat], errs)
	var lc: Dictionary = db.single("lifecycle")
	_check_def(db, "lifecycle", lc.merged({"id": "lifecycle"}), LIFECYCLE_SCHEMA, errs)
	for k in db.single("names"):
		if typeof(db.single("names")[k]) != TYPE_ARRAY:
			errs.append("names.%s: must be an array of strings" % k)
	for k in db.single("terms"):
		if typeof(db.single("terms")[k]) != TYPE_STRING:
			errs.append("terms.%s: must be a string" % k)
	for t in db.all("traits"):
		for o in t.get("opposites", []):
			var od = db.get_def("traits", str(o))
			if od != null and not od.get("opposites", []).has(t["id"]):
				db.warnings.append("traits.%s: opposite '%s' does not list it back" % [t["id"], o])
	for s in db.all("scenarios"):
		_check_scenario(db, s, errs)
	_check_semantics(db, errs)
	if db.ids("genders").is_empty():
		errs.append("theme defines no genders (genders.json)")
	if db.ids("scenarios").is_empty():
		errs.append("theme defines no scenarios")
	return errs

const EVENT_TRIGGERS := ["on_turn", "on_death", "on_birth", "on_adult", "on_marriage",
	"on_succession", "manual"]
## prefix -> definition category the suffix must name
const EVENT_TRIGGER_REFS := {"on_action:": "actions", "on_action_failed:": "actions",
	"on_scheme:": "schemes", "on_scheme_discovered:": "schemes"}
const EVENT_SCOPES := ["player", "characters", "org_leaders", "none"]
const PLAYER_FOLLOWS := ["house", "org", "any"]

## Rules that the per-field schema cannot express: data that loads and
## type-checks but would error, or silently never work, at runtime.
static func _check_semantics(db, errs: Array) -> void:
	for a in db.all("actions"):
		if a.has("scheme") and str(a.get("target", "none")) != "character":
			errs.append("actions.%s: a scheme action needs target \"character\"" % a["id"])
	for sd in db.all("succession"):
		for p in sd.get("pools", []):
			if not POOL_KINDS.has(str(p)):
				errs.append("succession.%s: unknown pool '%s'" % [sd["id"], p])
	for e in db.all("events"):
		var trig := str(e.get("trigger", "manual"))
		var ok: bool = EVENT_TRIGGERS.has(trig)
		for prefix in EVENT_TRIGGER_REFS:
			if trig.begins_with(prefix):
				ok = true
				var ref := trig.substr(prefix.length())
				if not db.has_def(EVENT_TRIGGER_REFS[prefix], ref):
					errs.append("events.%s: trigger '%s' names unknown %s '%s'" % [e["id"], trig,
						str(EVENT_TRIGGER_REFS[prefix]).trim_suffix("s"), ref])
		if not ok:
			errs.append("events.%s: unknown trigger '%s'" % [e["id"], trig])
		if e.has("scope") and not EVENT_SCOPES.has(str(e["scope"])):
			errs.append("events.%s: unknown scope '%s'" % [e["id"], e["scope"]])
	var lc: Dictionary = db.single("lifecycle")
	if lc.has("player_follows") and not PLAYER_FOLLOWS.has(str(lc["player_follows"])):
		errs.append("lifecycle.player_follows: must be one of %s" % str(PLAYER_FOLLOWS))

static func _where(cat: String, def: Dictionary) -> String:
	return "%s.%s" % [cat, def.get("id", "?")]

static func _check_def(db, cat: String, def: Dictionary, schema: Dictionary, errs: Array) -> void:
	var w := _where(cat, def)
	var known := {"id": true, "_src": true, "_patch": true, "_delete": true, "_comment": true}
	for raw in schema:
		var f: String = raw.trim_prefix("!")
		known[f] = true
		if raw.begins_with("!") and not def.has(f):
			errs.append("%s: missing required field '%s'" % [w, f])
			continue
		if def.has(f):
			_check_field(db, "%s.%s" % [w, f], def[f], schema[raw], errs)
	for k in def:
		if not known.has(k) and not str(k).begins_with("_"):
			db.warnings.append("%s: unknown field '%s'" % [w, k])

static func _check_field(db, w: String, v, kind: String, errs: Array) -> void:
	match kind:
		"str":
			if typeof(v) != TYPE_STRING:
				errs.append("%s: expected string" % w)
		"num":
			if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
				errs.append("%s: expected number" % w)
		"bool":
			if typeof(v) != TYPE_BOOL:
				errs.append("%s: expected true/false" % w)
		"array":
			if typeof(v) != TYPE_ARRAY:
				errs.append("%s: expected array" % w)
		"dict":
			if typeof(v) != TYPE_DICTIONARY:
				errs.append("%s: expected object" % w)
		"value":
			check_expr(db, w, v, "value", errs)
		"cond":
			check_expr(db, w, v, "cond", errs)
		"effects":
			check_expr(db, w, v, "effects", errs)
		"statdict":
			if typeof(v) != TYPE_DICTIONARY:
				errs.append("%s: expected object of stat -> number" % w)
				return
			for s in v:
				if not db.has_def("stats", s):
					errs.append("%s: unknown stat '%s'" % [w, s])
		"costdict":
			if typeof(v) != TYPE_DICTIONARY:
				errs.append("%s: expected object of resource -> value" % w)
				return
			for r in v:
				if r != "ap" and not db.has_def("resources", r):
					errs.append("%s: unknown resource '%s'" % [w, r])
				check_expr(db, "%s.%s" % [w, r], v[r], "value", errs)
		"picker":
			if typeof(v) != TYPE_DICTIONARY:
				errs.append("%s: expected {pool, filter, score}" % w)
				return
			if not v.has("pool"):
				errs.append("%s: picker needs 'pool'" % w)
			else:
				_check_arg(db, w + ".pool", v["pool"], "pool", errs)
			if v.has("filter"):
				check_expr(db, w + ".filter", v["filter"], "cond", errs)
			if v.has("score"):
				check_expr(db, w + ".score", v["score"], "value", errs)
		"options":
			if typeof(v) != TYPE_ARRAY:
				errs.append("%s: expected array of options" % w)
				return
			for i in v.size():
				var o = v[i]
				var ow := "%s[%d]" % [w, i]
				if typeof(o) != TYPE_DICTIONARY or not o.has("text"):
					errs.append("%s: option needs 'text'" % ow)
					continue
				if o.has("condition"):
					check_expr(db, ow + ".condition", o["condition"], "cond", errs)
				if o.has("effects"):
					check_expr(db, ow + ".effects", o["effects"], "effects", errs)
				if o.has("ai_weight"):
					check_expr(db, ow + ".ai_weight", o["ai_weight"], "value", errs)
		_:
			if kind.begins_with("ref:"):
				var cat := kind.substr(4)
				if typeof(v) != TYPE_STRING or not db.has_def(cat, v):
					errs.append("%s: unknown %s '%s'" % [w, cat, str(v)])
			elif kind.begins_with("list:"):
				var cat2 := kind.substr(5)
				if typeof(v) != TYPE_ARRAY:
					errs.append("%s: expected array" % w)
					return
				for x in v:
					if not db.has_def(cat2, str(x)):
						errs.append("%s: unknown %s '%s'" % [w, cat2, str(x)])

# ---------------------------------------------------------------- expressions

static func check_expr(db, w: String, x, kind: String, errs: Array) -> void:
	match kind:
		"effects":
			if typeof(x) != TYPE_ARRAY:
				errs.append("%s: effects must be an array" % w)
				return
			if x.is_empty():
				return
			if typeof(x[0]) == TYPE_STRING:
				_check_op(db, w, x, Expr.EFFECT_OPS, "effect", errs)
				return
			for i in x.size():
				if typeof(x[i]) != TYPE_ARRAY or x[i].is_empty() or typeof(x[i][0]) != TYPE_STRING:
					errs.append("%s[%d]: each effect must be [\"op\", ...]" % [w, i])
					continue
				_check_op(db, "%s[%d]" % [w, i], x[i], Expr.EFFECT_OPS, "effect", errs)
		"value", "cond":
			match typeof(x):
				TYPE_FLOAT, TYPE_INT, TYPE_BOOL, TYPE_NIL:
					return
				TYPE_STRING:
					if kind == "cond":
						errs.append("%s: a bare string is not a condition: '%s'" % [w, x])
					return
				TYPE_ARRAY:
					if x.is_empty():
						return
					var op = x[0]
					if typeof(op) != TYPE_STRING:
						errs.append("%s: expression must start with an op name" % w)
						return
					if Expr.COND_OPS.has(op):
						_check_op(db, w, x, Expr.COND_OPS, "condition", errs)
					elif Expr.VALUE_OPS.has(op):
						_check_op(db, w, x, Expr.VALUE_OPS, "value", errs)
					else:
						errs.append("%s: unknown %s op '%s'" % [w, kind, op])
				_:
					errs.append("%s: invalid %s" % [w, kind])

static func _check_op(db, w: String, x: Array, table: Dictionary, what: String, errs: Array) -> void:
	var op := str(x[0])
	if not table.has(op):
		errs.append("%s: unknown %s op '%s'" % [w, what, op])
		return
	var kinds: Array = table[op]
	var args := x.slice(1)
	var i := 0
	for k in kinds:
		var ks: String = k
		var optional := ks.begins_with("?")
		var many := ks.ends_with("*")
		ks = ks.trim_prefix("?").trim_suffix("*")
		if many:
			while i < args.size():
				_check_arg(db, "%s(%s)[%d]" % [w, op, i + 1], args[i], ks, errs)
				i += 1
			break
		if i >= args.size():
			if not optional:
				errs.append("%s: '%s' needs %d+ args, got %d" % [w, op, _min_args(kinds), args.size()])
			break
		_check_arg(db, "%s(%s)[%d]" % [w, op, i + 1], args[i], ks, errs)
		i += 1
	if i < args.size():
		errs.append("%s: '%s' takes at most %d args, got %d" % [w, op, kinds.size(), args.size()])

static func _min_args(kinds: Array) -> int:
	var n := 0
	for k in kinds:
		if not str(k).begins_with("?") and not str(k).ends_with("*"):
			n += 1
	return n

static func _check_arg(db, w: String, a, kind: String, errs: Array) -> void:
	match kind:
		"value", "cond", "effects":
			check_expr(db, w, a, kind, errs)
		"scope":
			if typeof(a) != TYPE_STRING:
				errs.append("%s: scope must be a string" % w)
				return
			var parts: PackedStringArray = str(a).split(".")
			var root := parts[0]
			if not (SCOPE_ROOTS.has(root) or root.begins_with("scope:") or root.begins_with("#")):
				errs.append("%s: unknown scope root '%s'" % [w, root])
			for i in range(1, parts.size()):
				if not SCOPE_NAV.has(parts[i]):
					errs.append("%s: unknown scope step '%s'" % [w, parts[i]])
		"pool":
			var p = a
			if typeof(p) == TYPE_STRING:
				p = [p]
			if typeof(p) != TYPE_ARRAY or p.is_empty() or not POOL_KINDS.has(str(p[0])):
				errs.append("%s: unknown pool %s (use one of %s)" % [w, str(a), str(POOL_KINDS)])
			elif p.size() > 1:
				_check_arg(db, w, p[1], "scope", errs)
		"str", "num", "dict":
			var want: int = {"str": TYPE_STRING, "num": TYPE_FLOAT, "dict": TYPE_DICTIONARY}[kind]
			if typeof(a) != want and not (kind == "num" and typeof(a) == TYPE_INT):
				errs.append("%s: expected %s" % [w, kind])
		"weighted":
			if typeof(a) != TYPE_ARRAY:
				errs.append("%s: expected [[weight, effects], ...]" % w)
				return
			for j in a.size():
				var pair = a[j]
				if typeof(pair) != TYPE_ARRAY or pair.size() != 2:
					errs.append("%s[%d]: expected [weight, effects]" % [w, j])
					continue
				check_expr(db, "%s[%d].weight" % [w, j], pair[0], "value", errs)
				check_expr(db, "%s[%d].effects" % [w, j], pair[1], "effects", errs)
		"tunable":
			if not db.tunables.has(str(a)):
				errs.append("%s: unknown tunable '%s'" % [w, a])
		_:
			var cat: String = {"stat": "stats", "res": "resources", "trait": "traits",
				"event": "events", "office": "offices", "template": "templates",
				"secret": "secrets", "scheme": "schemes", "gender": "genders",
				"ttype": "territory_types", "action": "actions"}.get(kind, "")
			if cat == "":
				errs.append("%s: validator has no rule for arg kind '%s'" % [w, kind])
			elif not db.has_def(cat, str(a)):
				errs.append("%s: unknown %s '%s'" % [w, cat.trim_suffix("s"), a])

# ---------------------------------------------------------------- scenarios

static func _check_scenario(db, s: Dictionary, errs: Array) -> void:
	var w := _where("scenarios", s)
	var houses := {}
	for h in s.get("houses", []):
		if typeof(h) != TYPE_DICTIONARY or not h.has("id"):
			errs.append("%s.houses: each house needs an id" % w)
			continue
		houses[str(h["id"])] = true
	var orgs := {}
	for o in s.get("orgs", []):
		if typeof(o) != TYPE_DICTIONARY or not o.has("id") or not o.has("name"):
			errs.append("%s.orgs: each org needs id and name" % w)
			continue
		if orgs.has(str(o["id"])):
			errs.append("%s.orgs: duplicate id '%s'" % [w, o["id"]])
		orgs[str(o["id"])] = o
		if o.has("succession") and not db.has_def("succession", str(o["succession"])):
			errs.append("%s.orgs.%s: unknown succession '%s'" % [w, o["id"], o["succession"]])
	var chars := {}
	for c in s.get("characters", []):
		if typeof(c) != TYPE_DICTIONARY or not c.has("id"):
			errs.append("%s.characters: each character needs an id" % w)
			continue
		if chars.has(str(c["id"])):
			errs.append("%s.characters: duplicate id '%s'" % [w, c["id"]])
		chars[str(c["id"])] = c
	var terrs := {}
	for t in s.get("territories", []):
		if typeof(t) != TYPE_DICTIONARY or not t.has("id"):
			errs.append("%s.territories: each territory needs an id" % w)
			continue
		terrs[str(t["id"])] = t
	for o in orgs.values():
		if not o.has("leader"):
			errs.append("%s.orgs.%s: an organisation needs a leader" % [w, o["id"]])
		elif not chars.has(str(o["leader"])):
			errs.append("%s.orgs.%s: leader '%s' is not a scenario character" % [w, o["id"], o["leader"]])
		elif str(chars[str(o["leader"])].get("org", "")) != str(o["id"]):
			errs.append("%s.orgs.%s: leader '%s' must be a member of it (set the character's org)" % [w, o["id"], o["leader"]])
		if o.has("parent") and not orgs.has(str(o["parent"])):
			errs.append("%s.orgs.%s: unknown parent org '%s'" % [w, o["id"], o["parent"]])
	for c in chars.values():
		var cw := "%s.characters.%s" % [w, c["id"]]
		if c.has("house") and not houses.has(str(c["house"])):
			errs.append("%s: unknown house '%s'" % [cw, c["house"]])
		if c.has("org") and not orgs.has(str(c["org"])):
			errs.append("%s: unknown org '%s'" % [cw, c["org"]])
		if c.has("gender") and not db.has_def("genders", str(c["gender"])):
			errs.append("%s: unknown gender '%s'" % [cw, c["gender"]])
		for rel in ["spouse", "father", "mother"]:
			if c.has(rel) and not chars.has(str(c[rel])):
				errs.append("%s: %s '%s' is not a scenario character" % [cw, rel, c[rel]])
		for t in c.get("traits", []):
			if not db.has_def("traits", str(t)):
				errs.append("%s: unknown trait '%s'" % [cw, t])
		for st in c.get("stats", {}):
			if not db.has_def("stats", st):
				errs.append("%s: unknown stat '%s'" % [cw, st])
		for r in c.get("resources", {}):
			if not db.has_def("resources", r):
				errs.append("%s: unknown resource '%s'" % [cw, r])
		if c.has("office") and not db.has_def("offices", str(c["office"])):
			errs.append("%s: unknown office '%s'" % [cw, c["office"]])
		if c.has("template") and not db.has_def("templates", str(c["template"])):
			errs.append("%s: unknown template '%s'" % [cw, c["template"]])
	for t in terrs.values():
		var tw := "%s.territories.%s" % [w, t["id"]]
		if t.has("pos") and (typeof(t["pos"]) != TYPE_ARRAY or t["pos"].size() < 2):
			errs.append("%s: pos must be [x, y]" % tw)
		if not db.has_def("territory_types", str(t.get("type", ""))):
			errs.append("%s: unknown territory type '%s'" % [tw, t.get("type", "")])
		if t.has("owner") and str(t["owner"]) != "" and not orgs.has(str(t["owner"])):
			errs.append("%s: unknown owner org '%s'" % [tw, t["owner"]])
		for a in t.get("adj", []):
			if not terrs.has(str(a)):
				errs.append("%s: unknown adjacent territory '%s'" % [tw, a])
			elif not terrs[str(a)].get("adj", []).has(t["id"]):
				db.warnings.append("%s: adjacency to '%s' is one-way (auto-mirrored)" % [tw, a])
	for g in s.get("generate", []):
		if typeof(g) != TYPE_DICTIONARY or not db.has_def("templates", str(g.get("template", ""))):
			errs.append("%s.generate: unknown template '%s'" % [w, str(g.get("template", "")) if typeof(g) == TYPE_DICTIONARY else "?"])
		elif g.has("org") and not orgs.has(str(g["org"])):
			errs.append("%s.generate: unknown org '%s'" % [w, g["org"]])
	for sc in s.get("secrets", []):
		if typeof(sc) != TYPE_DICTIONARY or not db.has_def("secrets", str(sc.get("type", ""))):
			errs.append("%s.secrets: unknown secret type" % w)
		elif not chars.has(str(sc.get("subject", ""))):
			errs.append("%s.secrets: unknown subject '%s'" % [w, sc.get("subject", "")])
	var p := str(s.get("player", ""))
	if p != "" and not chars.has(p):
		errs.append("%s: player '%s' is not a scenario character" % [w, p])
	for pc in s.get("playable", []):
		if not chars.has(str(pc)):
			errs.append("%s: playable '%s' is not a scenario character" % [w, pc])
	if s.has("on_start"):
		check_expr(db, w + ".on_start", s["on_start"], "effects", errs)
