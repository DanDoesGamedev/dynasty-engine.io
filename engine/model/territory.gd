extends RefCounted
## A node on the abstract map (province / turf / planet).

const FIELDS := ["id", "name", "type", "owner_id", "adj", "pos", "vars", "flags"]

var id := ""
var name := ""
var type := ""
var owner_id := ""
var adj: Array = []
var pos: Array = [0, 0]
var vars := {}
var flags := {}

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
			set(f, d[f])
	for k in flags:
		flags[k] = int(flags[k])
