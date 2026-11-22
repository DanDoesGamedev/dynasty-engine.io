extends RefCounted
## A person in the world. Pure state + derived getters; no game rules here.

const INT_FIELDS := ["birth_turn", "death_turn", "ap"]
const FIELDS := [
	"id", "name", "house_id", "gender", "birth_turn", "alive", "death_turn",
	"death_cause", "father_id", "mother_id", "spouse_id", "children", "org_id",
	"office_id", "office_target", "stats", "traits", "resources", "flags", "vars",
	"opinion_mods", "ap", "known_secrets", "template", "cooldowns", "killer_id",
]

var id := ""
var name := ""
var house_id := ""
var gender := ""
var birth_turn := 0
var alive := true
var death_turn := -1
var death_cause := ""
var killer_id := ""
var father_id := ""
var mother_id := ""
var spouse_id := ""
var children: Array = []
var org_id := ""
var office_id := ""
var office_target := ""
var stats := {}
var traits: Array = []
var resources := {}
var flags := {}          # name -> expiry turn (-1 = permanent)
var vars := {}
var opinion_mods: Array = []   # {of, value, label, expires}
var ap := 0
var known_secrets: Array = []
var template := ""
var cooldowns := {}      # action id -> first turn it can be used again

func age(world) -> int:
	var tpy: float = max(1.0, world.db.tunf("turns_per_year"))
	var end_turn: int = world.turn if alive else death_turn
	return int(floor(float(end_turn - birth_turn) / tpy))

func is_adult(world) -> bool:
	return age(world) >= world.db.tuni("adult_age")

func has_trait(t: String) -> bool:
	return traits.has(t)

func get_stat(world, sid: String) -> float:
	var v := float(stats.get(sid, 0))
	for t in traits:
		var td = world.db.get_def("traits", t)
		if td != null:
			v += float(td.get("stats", {}).get(sid, 0))
	if office_id != "":
		var od = world.db.get_def("offices", office_id)
		if od != null:
			v += float(od.get("stats", {}).get(sid, 0))
	var sd = world.db.get_def("stats", sid)
	if sd != null:
		if sd.has("min"):
			v = max(v, float(sd["min"]))
		if sd.has("max"):
			v = min(v, float(sd["max"]))
	return v

func has_flag(world, f: String) -> bool:
	if not flags.has(f):
		return false
	var e := int(flags[f])
	return e < 0 or e > world.turn

func set_flag(world, f: String, turns: int = -1) -> void:
	flags[f] = -1 if turns < 0 else world.turn + turns

func full_name(world) -> String:
	var h = world.houses.get(house_id)
	if h == null or str(h.get("name", "")) == "":
		return name
	return "%s %s" % [name, h["name"]]

func to_dict() -> Dictionary:
	var d := {}
	for f in FIELDS:
		d[f] = get(f)
	return d

func from_dict(d: Dictionary) -> void:
	for f in FIELDS:
		if not d.has(f):
			continue
		var v = d[f]
		if INT_FIELDS.has(f):
			v = int(v)
		set(f, v)
	# JSON turns ints into floats; normalise nested expiry values.
	for k in flags:
		flags[k] = int(flags[k])
	for k in cooldowns:
		cooldowns[k] = int(cooldowns[k])
	for m in opinion_mods:
		m["expires"] = int(m.get("expires", -1))
