extends RefCounted
## Text templating for data-authored strings.
##
##   {actor.name} {target.full_name} {actor.spouse.name} {territory.name}
##   {org.name} {actor.age} {actor.office} {actor.house} {actor.res.money}
##   {actor.stat.cunning} {term.org} {date}
## Unknown placeholders are left visible ({like_this}) so typos are obvious.

const Expr = preload("res://engine/core/expr.gd")
const Character = preload("res://engine/model/character.gd")
const Org = preload("res://engine/model/org.gd")
const Territory = preload("res://engine/model/territory.gd")

static var _re: RegEx

static func render(template: String, ctx: Dictionary) -> String:
	if template.find("{") < 0:
		return template
	if _re == null:
		_re = RegEx.new()
		_re.compile("\\{([^{}]+)\\}")
	var out := ""
	var last := 0
	for m in _re.search_all(template):
		out += template.substr(last, m.get_start() - last)
		out += _placeholder(m.get_string(1), ctx, m.get_string(0))
		last = m.get_end()
	out += template.substr(last)
	return out

static func _placeholder(key: String, ctx: Dictionary, raw: String) -> String:
	var world = ctx["world"]
	if key == "date":
		return world.date_string()
	var parts := key.split(".")
	if parts[0] == "term" and parts.size() == 2:
		return world.db.term(parts[1])
	# Longest scope prefix, then a property tail.
	for cut in range(parts.size(), 0, -1):
		var scope_str := ".".join(parts.slice(0, cut))
		var obj = Expr.resolve(scope_str, ctx)
		if obj == null:
			continue
		var tail := parts.slice(cut)
		var r = prop(obj, tail, world)
		if r != null:
			return str(r)
	return raw

static func prop(obj, tail: Array, world):
	if tail.is_empty():
		return _display_name(obj, world)
	var p := str(tail[0])
	if obj is Character:
		match p:
			"name": return obj.name
			"full_name": return obj.full_name(world)
			"age": return obj.age(world)
			"house":
				var h = world.houses.get(obj.house_id)
				return h["name"] if h != null else ""
			"office":
				var od = world.db.get_def("offices", obj.office_id)
				return od.get("name", obj.office_id) if od != null else world.db.term("no_office")
			"gender":
				var gd = world.db.get_def("genders", obj.gender)
				return gd.get("name", obj.gender) if gd != null else obj.gender
			"stat":
				if tail.size() > 1:
					return int(round(obj.get_stat(world, str(tail[1]))))
			"res":
				if tail.size() > 1:
					return int(round(Expr.get_res(world, obj, str(tail[1]))))
			"he", "him", "his":
				var gd2 = world.db.get_def("genders", obj.gender)
				if gd2 != null and gd2.has("pronouns"):
					return gd2["pronouns"].get(p, p)
				return p
	elif obj is Org or obj is Territory:
		match p:
			"name": return obj.name
			"res":
				if tail.size() > 1:
					return int(round(Expr.get_res(world, obj, str(tail[1]))))
	return null

static func _display_name(obj, world) -> String:
	if obj is Character:
		return obj.name
	if obj is Org or obj is Territory:
		return obj.name
	return str(obj)
