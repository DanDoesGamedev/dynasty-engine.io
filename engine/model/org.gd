extends RefCounted
## An organisation: realm / crime family / crew / company. Holds territories
## (by Territory.owner_id) and members (by Character.org_id).

const FIELDS := ["id", "name", "leader_id", "parent_id", "color", "kind",
	"succession", "resources", "flags", "vars", "alive", "founded_turn"]

var id := ""
var name := ""
var leader_id := ""
var parent_id := ""
var color := "#888888"
var kind := ""
var succession := ""
var resources := {}
var flags := {}
var vars := {}
var alive := true
var founded_turn := 0

func has_flag(world, f: String) -> bool:
	if not flags.has(f):
		return false
	var e := int(flags[f])
	return e < 0 or e > world.turn

func set_flag(world, f: String, turns: int = -1) -> void:
	flags[f] = -1 if turns < 0 else world.turn + turns

func to_dict() -> Dictionary:
	var d := {}
	for f in FIELDS:
		d[f] = get(f)
	return d

func from_dict(d: Dictionary) -> void:
	for f in FIELDS:
		if d.has(f):
			set(f, int(d[f]) if f == "founded_turn" else d[f])
	for k in flags:
		flags[k] = int(flags[k])
