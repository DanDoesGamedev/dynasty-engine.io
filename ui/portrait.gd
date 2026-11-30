extends Control
## Procedural geometric portrait: no art assets. Background = house colour, figure shape
## and proportions from a hash of the character id, rim dots = traits, grey = age, dim = dead.

const Style = preload("res://ui/style.gd")

var world
var char_id := ""

func setup(w, id: String) -> void:
	world = w
	char_id = id
	var s := float(Style.n("portrait_size"))
	custom_minimum_size = Vector2(s, s)
	queue_redraw()

func _draw() -> void:
	if world == null:
		return
	var c = world.get_char(char_id)
	if c == null:
		return
	var s: float = min(size.x, size.y)
	var ctr := Vector2(s / 2.0, s / 2.0)
	var h := hash(c.id)
	var house = world.houses.get(c.house_id)
	var bg := Color.from_string(str(house.get("color", "#555555")) if house != null else "#555555", Color.GRAY)
	var dim: float = 1.0 if c.alive else float(Style.t("portrait_dead_dim"))
	draw_circle(ctr, s / 2.0, bg.darkened(0.45) * Color(dim, dim, dim))
	# Shoulders: wide trapezoid for some genders/lineages, rounder for others (purely stylistic).
	var g = world.db.get_def("genders", c.gender)
	var broad: bool = g != null and g.get("lineage", false)
	var sw := s * (0.62 if broad else 0.5)
	var body := PackedVector2Array([Vector2(ctr.x - sw / 2.0, s * 0.98), Vector2(ctr.x + sw / 2.0, s * 0.98),
		Vector2(ctr.x + sw * 0.32, s * 0.68), Vector2(ctr.x - sw * 0.32, s * 0.68)])
	var tone := Color.from_hsv(float((h >> 8) % 40) / 360.0 + 0.04, 0.35, 0.55 + float(h % 30) / 100.0)
	draw_colored_polygon(body, bg.lightened(0.1) * Color(dim, dim, dim))
	var head_r := s * (0.17 + float((h >> 4) % 4) / 100.0)
	draw_circle(Vector2(ctr.x, s * 0.45), head_r, tone * Color(dim, dim, dim))
	# Hair cap greys with age.
	var age: int = c.age(world)
	var hair := Color.from_hsv(float((h >> 12) % 50) / 360.0, 0.5, 0.25 + float((h >> 16) % 20) / 100.0)
	if age >= int(Style.t("portrait_grey_age")):
		hair = hair.lerp(Color(0.8, 0.8, 0.8), clamp(float(age - int(Style.t("portrait_grey_age"))) / 25.0, 0.0, 1.0))
	draw_arc(Vector2(ctr.x, s * 0.45), head_r, PI, TAU, 16, hair * Color(dim, dim, dim), head_r * 0.6, true)
	# Traits as dots around the rim.
	var n: int = c.traits.size()
	for i in n:
		var td = world.db.get_def("traits", c.traits[i])
		var col := Color.from_string(str(td.get("color", "")) if td != null else "", Color.from_hsv(float(hash(c.traits[i]) % 360) / 360.0, 0.6, 0.9))
		var ang := -PI / 2.0 + TAU * float(i) / float(max(1, n)) + PI / 6.0
		draw_circle(ctr + Vector2(cos(ang), sin(ang)) * s * 0.44, s * 0.05, col)
	if world.is_leader(c):
		draw_arc(ctr, s / 2.0 - 1.0, 0, TAU, 32, Style.c("accent"), 2.0, true)
