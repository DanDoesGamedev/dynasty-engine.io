extends RefCounted
## Opinion: what `holder` thinks of `other`, from
##   tunable base + data opinion_rules + trait affinity + timed modifiers.

const Expr = preload("res://engine/core/expr.gd")

## Optional memo, enabled only while the AI scores options (a pure phase: no effects run
## between scoring and acting), so cached values can't go stale. See AI.act_once.
static var memo_on := false
static var _memo := {}

static func memo_begin() -> void:
	memo_on = true
	_memo.clear()

static func memo_end() -> void:
	memo_on = false
	_memo.clear()

static func get_opinion(world, holder, other) -> int:
	if memo_on and holder != null and other != null:
		var key: String = holder.id + ">" + other.id
		if _memo.has(key):
			return _memo[key]
		var v := _compute(world, holder, other)
		_memo[key] = v
		return v
	return _compute(world, holder, other)

static func _compute(world, holder, other) -> int:
	var total := 0.0
	for part in breakdown(world, holder, other):
		total += float(part[1])
	return int(round(clamp(total, world.db.tunf("opinion_min"), world.db.tunf("opinion_max"))))

## [[label, value], ...] — used by the UI tooltip and by get_opinion.
static func breakdown(world, holder, other) -> Array:
	var out: Array = []
	if holder == null or other == null or holder == other:
		return out
	var base: float = world.db.tunf("opinion_base")
	if base != 0.0:
		out.append(["Base", base])
	var ctx: Dictionary = Expr.make_ctx(world, holder, other)
	for r in world.db.all("opinion_rules"):
		if r.has("when") and not Expr.cond(r["when"], ctx):
			continue
		var v := Expr.num(r["value"], ctx)
		if v != 0.0:
			out.append([str(r.get("label", r["id"])), v])
	for t in holder.traits:
		var td = world.db.get_def("traits", t)
		if td == null:
			continue
		if other.traits.has(t):
			var sv := float(td.get("same_opinion", world.db.tunf("opinion_same_trait")))
			if sv != 0.0:
				out.append(["Both %s" % td.get("name", t), sv])
		for o in td.get("opposites", []):
			if other.traits.has(str(o)):
				var od = world.db.get_def("traits", str(o))
				var ov := float(td.get("opposite_opinion", world.db.tunf("opinion_opposite_trait")))
				out.append(["%s vs %s" % [td.get("name", t), od.get("name", o) if od != null else o], ov])
	for m in holder.opinion_mods:
		if m["of"] == other.id and (int(m["expires"]) < 0 or int(m["expires"]) > world.turn):
			out.append([str(m.get("label", "")) if str(m.get("label", "")) != "" else "Recent", float(m["value"])])
	return out

static func add_mod(world, holder, of, value: float, turns: int, label: String = "") -> void:
	if holder == null or of == null or holder == of:
		return
	# Same label from the same person refreshes instead of stacking forever.
	if label != "":
		for m in holder.opinion_mods:
			if m["of"] == of.id and m.get("label", "") == label:
				m["value"] = value
				m["expires"] = -1 if turns < 0 else world.turn + turns
				return
	holder.opinion_mods.append({"of": of.id, "value": value, "label": label,
		"expires": -1 if turns < 0 else world.turn + turns})

static func expire(world) -> void:
	for c in world.characters.values():
		if not c.alive:
			c.opinion_mods.clear()
			continue
		var keep: Array = []
		for m in c.opinion_mods:
			var e := int(m["expires"])
			var target = world.characters.get(m["of"])
			if (e < 0 or e > world.turn) and target != null and target.alive:
				keep.append(m)
		c.opinion_mods = keep
