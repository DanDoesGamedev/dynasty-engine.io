extends RefCounted
## World: all mutable game state. Serialises to a plain dictionary.
## Definitions live in `db` (DataDB) and are referenced by id only.

const Character = preload("res://engine/model/character.gd")
const Org = preload("res://engine/model/org.gd")
const Territory = preload("res://engine/model/territory.gd")

const SAVE_VERSION := 1

var db                      # DataDB (not serialised; theme_id is)
var theme_id := ""
var scenario_id := ""
var turn := 0
var world_seed := 0
var rng := RandomNumberGenerator.new()
var characters := {}        # id -> Character
var houses := {}            # id -> {id, name, founder_id, color}
var orgs := {}              # id -> Org
var territories := {}       # id -> Territory
var secrets := {}           # id -> {id, type, subject, known_by, truth, exposed, created}
var hooks: Array = []       # {holder, target, strength, expires, reason}
var schemes := {}           # id -> scheme state dict
var player_id := ""
var logbook: Array = []         # {turn, text, kind, who}
var pending_events: Array = []   # player choices waiting for UI
var event_history := {}     # key -> last turn fired
var next_uid := 1
var game_over := false
var game_over_reason := ""
var autoplay := false       # AI also drives the player (soak tests, spectating)
var counters := {}          # telemetry for tests / balance
var event_depth := 0        # transient (not saved): nesting of Events.fire

# ------------------------------------------------------------ ids & lookup

func uid(prefix: String) -> String:
	## Skips ids already taken by scenario-authored entities (e.g. a scenario
	## character called "c7"), so generated ids can never overwrite them.
	var s := "%s%d" % [prefix, next_uid]
	next_uid += 1
	while _id_taken(s):
		s = "%s%d" % [prefix, next_uid]
		next_uid += 1
	return s

func _id_taken(id: String) -> bool:
	return characters.has(id) or orgs.has(id) or territories.has(id) or houses.has(id) \
		or schemes.has(id) or secrets.has(id)

func get_char(id: String):
	return characters.get(id)

func get_org(id: String):
	return orgs.get(id)

func get_territory(id: String):
	return territories.get(id)

func player():
	return characters.get(player_id)

func is_player(c) -> bool:
	return c != null and c.id == player_id and not autoplay

func alive_chars() -> Array:
	var out: Array = []
	for c in characters.values():
		if c.alive:
			out.append(c)
	return out

func members(org_id: String) -> Array:
	var out: Array = []
	if org_id == "":
		return out
	for c in characters.values():
		if c.alive and c.org_id == org_id:
			out.append(c)
	return out

func org_of(c):
	if c == null:
		return null
	return orgs.get(c.org_id)

func leader_of(org):
	if org == null:
		return null
	return characters.get(org.leader_id)

func territories_of(org_id: String) -> Array:
	var out: Array = []
	for t in territories.values():
		if t.owner_id == org_id and org_id != "":
			out.append(t)
	return out

func alive_orgs() -> Array:
	var out: Array = []
	for o in orgs.values():
		if o.alive:
			out.append(o)
	return out

func office_holders(org_id: String, office_id: String, target: String = "") -> Array:
	var out: Array = []
	for c in members(org_id):
		if c.office_id == office_id and (target == "" or c.office_target == target):
			out.append(c)
	return out

func is_leader(c) -> bool:
	var o = org_of(c)
	return o != null and o.leader_id == c.id

func relatives(c) -> Array:
	## Parents, children, siblings, spouse (alive only).
	var out: Array = []
	var ids := {}
	for i in [c.father_id, c.mother_id, c.spouse_id]:
		if i != "":
			ids[i] = true
	for i in c.children:
		ids[i] = true
	for pid in [c.father_id, c.mother_id]:
		var p = characters.get(pid)
		if p != null:
			for s in p.children:
				if s != c.id:
					ids[s] = true
	for i in ids:
		var r = characters.get(i)
		if r != null and r.alive:
			out.append(r)
	return out

func is_relative(a, b) -> bool:
	for r in relatives(a):
		if r.id == b.id:
			return true
	return false

# ------------------------------------------------------------ log & counters

func add_log(text: String, who: Array = [], kind: String = "info") -> void:
	logbook.append({"turn": turn, "text": text, "kind": kind, "who": who})
	var cap := 500
	if db != null and db.tunables.has("log_max_entries"):
		cap = db.tuni("log_max_entries")
	while logbook.size() > cap:
		logbook.pop_front()

func count(key: String, n: int = 1) -> void:
	counters[key] = int(counters.get(key, 0)) + n

func involves_player(who: Array) -> bool:
	return who.has(player_id)

# ------------------------------------------------------------ rng helpers

func roll_pct(pct: float) -> bool:
	return rng.randf() * 100.0 < pct

func pick(arr: Array):
	if arr.is_empty():
		return null
	return arr[rng.randi_range(0, arr.size() - 1)]

func pick_weighted(items: Array, weights: Array):
	var total := 0.0
	for w in weights:
		total += max(0.0, float(w))
	if total <= 0.0:
		return null
	var r := rng.randf() * total
	for i in items.size():
		r -= max(0.0, float(weights[i]))
		if r <= 0.0:
			return items[i]
	return items[items.size() - 1]

# ------------------------------------------------------------ dates

func date_string() -> String:
	var tpy: int = max(1, db.tuni("turns_per_year"))
	var year: int = db.tuni("start_year") + int(turn / tpy)
	var names: Array = db.setting("turn_names", [])
	var sub := turn % tpy
	var sub_name := ""
	if sub < names.size():
		sub_name = str(names[sub]) + " "
	var parts: Array = []
	for p in [sub_name.strip_edges(), db.term("year"), str(year)]:
		if str(p) != "":
			parts.append(str(p))
	return " ".join(parts)

# ------------------------------------------------------------ serialisation

func to_dict() -> Dictionary:
	## Entity collections are saved as ARRAYS: JSON object key order is not
	## guaranteed (Godot sorts keys), and iteration order drives RNG use.
	var cs: Array = []
	for c in characters.values():
		cs.append(c.to_dict())
	var os: Array = []
	for o in orgs.values():
		os.append(o.to_dict())
	var ts: Array = []
	for t in territories.values():
		ts.append(t.to_dict())
	## Deep copy: the dict is a snapshot, never a window onto live state.
	return {
		"save_version": SAVE_VERSION,
		"theme_id": theme_id, "scenario_id": scenario_id,
		"turn": turn, "seed": str(world_seed), "rng_state": str(rng.state),
		"characters": cs, "houses": houses.values(), "orgs": os, "territories": ts,
		"secrets": secrets.values(), "hooks": hooks, "schemes": schemes.values(),
		"player_id": player_id, "log": logbook, "pending_events": pending_events,
		"event_history": event_history, "next_uid": next_uid,
		"game_over": game_over, "game_over_reason": game_over_reason,
		"autoplay": autoplay, "counters": counters,
	}.duplicate(true)

static func _as_list(v) -> Array:
	if typeof(v) == TYPE_ARRAY:
		return v
	if typeof(v) == TYPE_DICTIONARY:
		return v.values()
	return []

func from_dict(src: Dictionary) -> void:
	var d: Dictionary = src.duplicate(true)   # never alias the caller's dict
	theme_id = str(d.get("theme_id", ""))
	scenario_id = str(d.get("scenario_id", ""))
	turn = int(d.get("turn", 0))
	world_seed = int(str(d.get("seed", "0")))
	rng.seed = world_seed
	rng.state = int(str(d.get("rng_state", "0")))
	characters = {}
	for cd in _as_list(d.get("characters", [])):
		var c = Character.new()
		c.from_dict(cd)
		characters[c.id] = c
	houses = {}
	for h in _as_list(d.get("houses", [])):
		houses[str(h["id"])] = h
	orgs = {}
	for od in _as_list(d.get("orgs", [])):
		var o = Org.new()
		o.from_dict(od)
		orgs[o.id] = o
	territories = {}
	for td in _as_list(d.get("territories", [])):
		var t = Territory.new()
		t.from_dict(td)
		territories[t.id] = t
	secrets = {}
	for sd in _as_list(d.get("secrets", [])):
		sd["created"] = int(sd.get("created", 0))
		secrets[str(sd["id"])] = sd
	hooks = d.get("hooks", [])
	for h in hooks:
		h["expires"] = int(h.get("expires", -1))
		h["strength"] = int(h.get("strength", 1))
	schemes = {}
	for sc in _as_list(d.get("schemes", [])):
		sc["turns"] = int(sc.get("turns", 0))
		sc["progress"] = float(sc.get("progress", 0))
		schemes[str(sc["id"])] = sc
	player_id = str(d.get("player_id", ""))
	logbook = d.get("log", [])
	for e in logbook:
		e["turn"] = int(e.get("turn", 0))
	pending_events = d.get("pending_events", [])
	event_history = d.get("event_history", {})
	for k in event_history:
		event_history[k] = int(event_history[k])
	next_uid = int(d.get("next_uid", 1))
	game_over = bool(d.get("game_over", false))
	game_over_reason = str(d.get("game_over_reason", ""))
	autoplay = bool(d.get("autoplay", false))
	counters = d.get("counters", {})
	for k in counters:
		counters[k] = int(counters[k])
