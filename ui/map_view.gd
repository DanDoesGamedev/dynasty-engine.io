extends Control
## Abstract node-graph map. Territories are circles coloured by owner, edges are
## adjacency. Positions come from scenario data and are fitted to the rect.

const Style = preload("res://ui/style.gd")

signal territory_selected(territory_id: String)

var world
var selected_id := ""
var _screen := {}   # territory id -> Vector2 (screen space)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)

func set_world(w) -> void:
	world = w
	queue_redraw()

func _layout() -> void:
	_screen.clear()
	if world == null or world.territories.is_empty():
		return
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for t in world.territories.values():
		var p := Vector2(float(t.pos[0]), float(t.pos[1]))
		minp = minp.min(p)
		maxp = maxp.max(p)
	var pad := float(Style.n("map_padding"))
	var span := (maxp - minp)
	span.x = max(span.x, 1.0)
	span.y = max(span.y, 1.0)
	var avail := size - Vector2(pad, pad) * 2.0
	var sc: float = min(avail.x / span.x, avail.y / span.y)
	var used := span * sc
	var offset := Vector2(pad, pad) + (avail - used) / 2.0
	for t in world.territories.values():
		var p2 := Vector2(float(t.pos[0]), float(t.pos[1]))
		_screen[t.id] = offset + (p2 - minp) * sc

func owner_color(t) -> Color:
	var o = world.orgs.get(t.owner_id)
	if o == null or not o.alive:
		return Style.c("unowned")
	return Color.from_string(o.color, Style.c("unowned"))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.c("bg"))
	if world == null:
		return
	_layout()
	var font := get_theme_default_font()
	var fs := Style.n("small_font_size")
	var r := float(Style.n("map_node_radius"))
	var ew := float(Style.n("map_edge_width"))
	for t in world.territories.values():
		for a in t.adj:
			if _screen.has(a) and t.id < str(a):
				draw_line(_screen[t.id], _screen[a], Style.c("border"), ew, true)
	var p = world.player()
	var porg: String = p.org_id if p != null else ""
	for t in world.territories.values():
		var pos: Vector2 = _screen[t.id]
		draw_circle(pos, r, owner_color(t))
		var td = world.db.get_def("territory_types", t.type)
		if td != null and td.has("color"):
			draw_circle(pos, r * 0.4, Color.from_string(str(td["color"]), Color.WHITE))
		if t.owner_id == porg and porg != "":
			draw_arc(pos, r + float(Style.n("ring_width")), 0, TAU, 32, Style.c("player_ring"), float(Style.n("ring_width")), true)
		if t.id == selected_id:
			draw_arc(pos, r + float(Style.n("ring_width")) * 3.0, 0, TAU, 32, Style.c("selected_ring"), float(Style.n("ring_width")), true)
		var label: String = t.name
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(font, pos + Vector2(-w / 2.0, float(Style.n("map_label_offset"))), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Style.c("text"))
	_draw_legend(font, fs)

func _draw_legend(font: Font, fs: int) -> void:
	## Faction colour key, top-left.
	var pad := float(Style.n("margin"))
	var y := pad + fs
	for o in world.alive_orgs():
		var n: int = world.territories_of(o.id).size()
		var label := "%s (%d)" % [o.name, n]
		draw_rect(Rect2(Vector2(pad, y - fs), Vector2(fs, fs)), Color.from_string(o.color, Color.GRAY))
		draw_string(font, Vector2(pad + fs * 1.6, y - 2.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Style.c("muted"))
		y += fs * 1.6

func territory_at(local: Vector2) -> String:
	var r := float(Style.n("map_node_radius"))
	for id in _screen:
		if (_screen[id] as Vector2).distance_to(local) <= r * 1.3:
			return id
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := territory_at(event.position)
		if id != "":
			selected_id = id
			queue_redraw()
			territory_selected.emit(id)

func _get_tooltip(at_position: Vector2) -> String:
	if world == null:
		return ""
	var id := territory_at(at_position)
	var t = world.territories.get(id)
	if t == null:
		return ""
	var o = world.orgs.get(t.owner_id)
	var td = world.db.get_def("territory_types", t.type)
	return "%s\n%s\n%s" % [t.name, td.get("name", t.type) if td != null else t.type,
		o.name if o != null else world.db.term("unclaimed")]
