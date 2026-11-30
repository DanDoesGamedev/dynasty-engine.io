extends Control
## Main game screen, built entirely in code.
##  top bar | left: you + your org | centre: map over log | right: selection / people / orgs
## Event modal overlays when the player has pending events.

const Style = preload("res://ui/style.gd")
const MapView = preload("res://ui/map_view.gd")
const Sys = preload("res://engine/sys.gd")
const Expr = preload("res://engine/core/expr.gd")
const Text = preload("res://engine/core/text.gd")
const Portrait = preload("res://ui/portrait.gd")

signal back_to_menu

var game
var selected_char := ""
var selected_terr := ""
var people_filter := "org"
var people_query := ""
var spectate := false
var help_open := false
var _spectate_accum := 0.0

var top: HBoxContainer
var left_box: VBoxContainer
var right_tabs: TabContainer
var sel_box: VBoxContainer
var people_box: VBoxContainer
var orgs_box: VBoxContainer
var tree_box: VBoxContainer
var map_view
var log_view: RichTextLabel
var modal: PanelContainer
var modal_layer: Control
var toast: Label
var _log_shown := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := Style.vbox()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	top = Style.hbox()
	var top_panel := PanelContainer.new()
	top_panel.add_child(top)
	root.add_child(top_panel)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	# Left
	var lp := PanelContainer.new()
	lp.custom_minimum_size.x = Style.n("left_width")
	left_box = Style.vbox()
	lp.add_child(Style.scroll(left_box))
	body.add_child(lp)
	# Centre + right
	var body2 := HSplitContainer.new()
	body2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(body2)
	var centre := VSplitContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body2.add_child(centre)
	map_view = MapView.new()
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.tooltip_text = " "
	map_view.territory_selected.connect(_on_territory)
	centre.add_child(map_view)
	var lgp := PanelContainer.new()
	lgp.custom_minimum_size.y = Style.n("log_height")
	log_view = RichTextLabel.new()
	log_view.bbcode_enabled = true
	log_view.scroll_following = true
	log_view.selection_enabled = true
	log_view.meta_clicked.connect(_on_meta)
	log_view.meta_underlined = false
	lgp.add_child(log_view)
	centre.add_child(lgp)
	right_tabs = TabContainer.new()
	right_tabs.custom_minimum_size.x = Style.n("right_width")
	body2.add_child(right_tabs)
	sel_box = Style.vbox()
	var s1 := Style.scroll(sel_box)
	s1.name = "Selected"
	right_tabs.add_child(s1)
	people_box = Style.vbox()
	var s2 := Style.scroll(people_box)
	s2.name = "People"
	right_tabs.add_child(s2)
	orgs_box = Style.vbox()
	var s3 := Style.scroll(orgs_box)
	s3.name = "Factions"
	right_tabs.add_child(s3)
	tree_box = Style.vbox()
	var s4 := Style.scroll(tree_box)
	s4.name = "Dynasty"
	right_tabs.add_child(s4)
	# Modal layer
	modal_layer = Control.new()
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(cc)
	modal = PanelContainer.new()
	modal.custom_minimum_size.x = Style.n("modal_width")
	cc.add_child(modal)
	add_child(modal_layer)
	toast = Style.label("", "accent")
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	add_child(toast)
	if game != null:
		_take_control()
		map_view.set_world(game.world)
		selected_char = game.world.player_id
	refresh()

## A save made while spectating carries autoplay=true; the player must always get
## their character back when a game is opened or loaded.
func _take_control() -> void:
	spectate = false
	game.world.autoplay = false

func _process(delta: float) -> void:
	if not spectate or game == null or game.world.game_over:
		return
	_spectate_accum += delta
	if _spectate_accum >= float(Style.t("autoplay_turn_seconds")):
		_spectate_accum = 0.0
		game.autoplay(1)
		refresh()

# ================================================================ refresh

func refresh() -> void:
	if game == null:
		return
	var w = game.world
	if not w.characters.has(selected_char) or not w.characters[selected_char].alive:
		selected_char = w.player_id
	# Tooltips evaluate data expressions that may roll dice (chance/rand). Showing
	# them must not advance the simulation's random stream.
	var rng_state: int = w.rng.state
	_build_top()
	_build_left()
	_build_selected()
	_build_people()
	_build_orgs()
	_build_tree()
	_build_log()
	map_view.world = w
	map_view.queue_redraw()
	_build_modal()
	w.rng.state = rng_state

func term(k: String) -> String:
	return game.db.term(k)

func _build_top() -> void:
	Style.clear(top)
	var w = game.world
	var p = game.player()
	top.add_child(Style.label(w.date_string(), "accent"))
	if p != null:
		top.add_child(Style.label(p.full_name(w)))
		for r in game.db.all("resources"):
			if r.get("hidden", false):
				continue
			var v := Expr.get_res(w, p, r["id"])
			var l := Style.label("%s %d" % [r.get("short", r["name"]), int(round(v))], "text")
			l.tooltip_text = "%s%s\n%s" % [r["name"], " (%s)" % term("org") if str(r.get("scope", "")) == "org" else "", r.get("desc", "")]
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			top.add_child(l)
		top.add_child(Style.label("%s %d" % [term("ap"), p.ap], "good" if p.ap > 0 else "muted"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var end := Style.button(term("end_turn"), _on_end_turn, "Space")
	end.disabled = w.game_over or not w.pending_events.is_empty()
	top.add_child(end)
	top.add_child(Style.button("Spectate" if not spectate else "Stop", _on_spectate, "Let the AI play your character"))
	top.add_child(Style.button("Save", _on_save))
	top.add_child(Style.button("Load", _on_load))
	top.add_child(Style.button("Help", func(): help_open = true; refresh(), "How this game works"))
	top.add_child(Style.button("Reload data", _on_reload, "Re-read all JSON for this theme (hot reload)"))
	top.add_child(Style.button("Menu", func(): back_to_menu.emit()))

func _build_left() -> void:
	Style.clear(left_box)
	var w = game.world
	var p = game.player()
	if p == null:
		return
	left_box.add_child(Style.title(term("you")))
	_char_sheet(left_box, p)
	var org = w.org_of(p)
	if org != null:
		left_box.add_child(HSeparator.new())
		left_box.add_child(Style.title(org.name))
		var info := "%s: %s   %s: %d   %s: %d" % [term("leader"), w.leader_of(org).name if w.leader_of(org) != null else "-",
			term("members"), w.members(org.id).size(), term("territories"), w.territories_of(org.id).size()]
		left_box.add_child(Style.para(info, "muted", "small_font_size"))
		for r in game.db.all("resources"):
			if str(r.get("scope", "")) == "org" and not r.get("hidden", false):
				left_box.add_child(Style.label("%s: %d" % [r["name"], int(Expr.get_res(w, org, r["id"]))], "text", "small_font_size"))
		_offices_panel(left_box, org, w.is_leader(p))
	_intel_panel(left_box, p)
	var mine: Array = Sys.schemes().of_char(w, p)
	var against: Array = Sys.schemes().against_char(w, p)
	if not mine.is_empty() or not against.is_empty():
		left_box.add_child(HSeparator.new())
		left_box.add_child(Style.title(term("schemes")))
		for s in mine:
			var sd = game.db.get_def("schemes", s["type"])
			var t = w.get_char(s["target"])
			left_box.add_child(Style.label("%s → %s: %d%%%s" % [sd.get("name", s["type"]), t.name if t else "?",
				int(s["progress"]), " (discovered!)" if s["discovered"] else ""], "text", "small_font_size"))
		for s in against:
			var sd2 = game.db.get_def("schemes", s["type"])
			var o = w.get_char(s["owner"])
			left_box.add_child(Style.label("⚠ %s plots %s against you" % [o.name if o else "?", sd2.get("name", s["type"])], "bad", "small_font_size"))

func _intel_panel(box: VBoxContainer, p) -> void:
	## What the player knows (which may be false) and who has leverage over whom.
	var w = game.world
	var rows: Array = []
	for sid in p.known_secrets:
		var s = w.secrets.get(sid)
		if s == null or s["subject"] == p.id or s["exposed"]:
			continue
		var subj = w.get_char(s["subject"])
		var sd = game.db.get_def("secrets", s["type"])
		if subj != null and subj.alive:
			rows.append(["◆ %s: %s" % [subj.name, sd.get("name", s["type"]) if sd != null else s["type"]], subj.id])
	for h in w.hooks:
		if h["holder"] == p.id:
			var t = w.get_char(h["target"])
			if t != null:
				rows.append(["» %s %s (%d)" % [term("hook_on"), t.name, int(h["strength"])], t.id])
		elif h["target"] == p.id:
			var o = w.get_char(h["holder"])
			if o != null:
				rows.append(["⚠ %s %s" % [o.name, term("hook_over_you")], o.id])
	if rows.is_empty():
		return
	var seen := {}
	var unique: Array = []
	for r in rows:
		if not seen.has(r[0]):
			seen[r[0]] = true
			unique.append(r)
	rows = unique
	box.add_child(HSeparator.new())
	box.add_child(Style.title(term("intel")))
	for r in rows:
		var b := _char_link(r[0], r[1])
		box.add_child(b)

func _offices_panel(box: VBoxContainer, org, is_leader: bool) -> void:
	var w = game.world
	box.add_child(Style.label(term("offices"), "accent"))
	for od in game.db.all("offices"):
		var holders: Array = w.office_holders(org.id, od["id"])
		var row := Style.hbox()
		var names: Array = []
		for h in holders:
			var tt = w.get_territory(h.office_target)
			names.append(h.name + (" @ " + tt.name if tt != null else ""))
		var l := Style.para("%s (%d/%d): %s" % [od["name"], holders.size(), int(od.get("slots", 1)),
			", ".join(names) if not names.is_empty() else "—"], "text", "small_font_size")
		l.tooltip_text = str(od.get("desc", ""))
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		box.add_child(row)

func _char_sheet(box: VBoxContainer, c) -> void:
	var w = game.world
	var head := "%s, %d" % [c.full_name(w), c.age(w)]
	if not c.alive:
		head += " (dead: %s)" % c.death_cause
	var top_row := Style.hbox()
	var pic = Portrait.new()
	pic.setup(w, c.id)
	top_row.add_child(pic)
	var name_col := Style.vbox()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_child(Style.para(head, "text"))
	top_row.add_child(name_col)
	box.add_child(top_row)
	var org = w.org_of(c)
	var od = game.db.get_def("offices", c.office_id)
	var role := ""
	if w.is_leader(c):
		role = term("leader")
	elif od != null:
		role = str(od["name"])
	box.add_child(Style.label("%s%s" % [org.name if org != null else term("unaffiliated"), " — " + role if role != "" else ""], "muted", "small_font_size"))
	var stats := ""
	for s in game.db.all("stats"):
		if s.get("hidden", false):
			continue
		stats += "%s %d   " % [s.get("short", s["name"]), int(round(c.get_stat(w, s["id"])))]
	box.add_child(Style.para(stats, "text", "small_font_size"))
	var tr := Style.hbox()
	tr.add_child(Style.label(term("traits") + ":", "muted", "small_font_size"))
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in c.traits:
		var td = game.db.get_def("traits", t)
		if td == null or td.get("hidden", false):
			continue
		var tl := Style.label(str(td["name"]), "accent", "small_font_size")
		var mods := ""
		for s2 in td.get("stats", {}):
			mods += "%s %+d  " % [s2, int(td["stats"][s2])]
		tl.tooltip_text = "%s\n%s" % [td.get("desc", ""), mods]
		tl.mouse_filter = Control.MOUSE_FILTER_PASS
		flow.add_child(tl)
	tr.add_child(flow)
	box.add_child(tr)
	var res := ""
	for r in game.db.all("resources"):
		if str(r.get("scope", "character")) == "character" and not r.get("hidden", false):
			res += "%s %d   " % [r.get("short", r["name"]), int(Expr.get_res(w, c, r["id"]))]
	box.add_child(Style.para(res, "muted", "small_font_size"))
	# Family links
	var fam := HFlowContainer.new()
	for pair in [["spouse", c.spouse_id], ["father", c.father_id], ["mother", c.mother_id]]:
		var r2 = w.get_char(pair[1])
		if r2 != null:
			fam.add_child(_char_link("%s: %s" % [term(pair[0]), r2.name], r2.id))
	for kid in c.children:
		var k = w.get_char(kid)
		if k != null and k.alive:
			fam.add_child(_char_link("%s: %s (%d)" % [term("child"), k.name, k.age(w)], k.id))
	if fam.get_child_count() > 0:
		box.add_child(fam)

func _char_link(text: String, id: String) -> Button:
	var b := Style.button(text, _select_char.bind(id))
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", Style.n("small_font_size"))
	return b

# ---------------------------------------------------------------- selection

func _build_selected() -> void:
	Style.clear(sel_box)
	var w = game.world
	var p = game.player()
	var t = w.get_territory(selected_terr)
	if t != null:
		_territory_panel(t)
		sel_box.add_child(HSeparator.new())
	var c = w.get_char(selected_char)
	if c == null:
		return
	sel_box.add_child(Style.title(c.name if c != p else term("you")))
	_char_sheet(sel_box, c)
	if c != p and p != null:
		var op: int = Sys.opinion().get_opinion(w, c, p)
		var l := Style.label("%s: %+d" % [term("opinion_of_you"), op], "good" if op >= 0 else "bad")
		var tip := ""
		for part in Sys.opinion().breakdown(w, c, p):
			tip += "%s: %+d\n" % [part[0], int(part[1])]
		l.tooltip_text = tip if tip != "" else "—"
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		sel_box.add_child(l)
		_relations(sel_box, c)
		var known: Array = Sys.knowledge().known_about(w, p, c)
		for s in known:
			var sd = game.db.get_def("secrets", s["type"])
			sel_box.add_child(Style.label("◆ %s: %s" % [term("you_know"), sd.get("name", s["type"]) if sd != null else s["type"]], "accent", "small_font_size"))
		var hs: int = Sys.knowledge().hook_strength(w, p, c)
		if hs > 0:
			sel_box.add_child(Style.label("%s (%d)" % [term("hook"), hs], "accent", "small_font_size"))
		_actions_panel(sel_box, "character", c, null)
	elif c == p:
		_actions_panel(sel_box, "none", null, null)
	if p != null and c != p and c.alive and c.org_id == p.org_id and w.is_leader(p):
		_appoint_panel(sel_box, c)

## Closest friends and worst enemies of `c` among the people around them.
func _relations(box: VBoxContainer, c) -> void:
	var w = game.world
	var pool: Array = Sys.ai().neighbourhood_plain(w, c)
	var scored: Array = []
	for o in pool:
		scored.append([Sys.opinion().get_opinion(w, c, o), o])
	if scored.is_empty():
		return
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var n: int = Style.n("relations_shown")
	var flow := HFlowContainer.new()
	for r in scored.slice(0, n):
		if r[0] > 0:
			flow.add_child(_char_link("♥ %s %+d" % [r[1].name, r[0]], r[1].id))
	var worst: Array = scored.slice(max(0, scored.size() - n))
	worst.reverse()
	for r in worst:
		if r[0] < 0:
			flow.add_child(_char_link("✕ %s %+d" % [r[1].name, r[0]], r[1].id))
	if flow.get_child_count() > 0:
		box.add_child(Style.label(term("relations"), "muted", "small_font_size"))
		box.add_child(flow)

func _territory_panel(t) -> void:
	var w = game.world
	var td = game.db.get_def("territory_types", t.type)
	var o = w.get_org(t.owner_id)
	sel_box.add_child(Style.title(t.name))
	sel_box.add_child(Style.label("%s — %s" % [td.get("name", t.type) if td != null else t.type,
		o.name if o != null else term("unclaimed")], "muted"))
	if td != null and td.has("desc"):
		sel_box.add_child(Style.para(str(td["desc"]), "text", "small_font_size"))
	var workers: Array = []
	for c in w.alive_chars():
		if c.office_target == t.id:
			var od = game.db.get_def("offices", c.office_id)
			workers.append("%s (%s)" % [c.name, od.get("name", c.office_id) if od != null else c.office_id])
	if not workers.is_empty():
		sel_box.add_child(Style.para(", ".join(workers), "text", "small_font_size"))
	if o != null and w.leader_of(o) != null:
		sel_box.add_child(_char_link("%s: %s" % [term("leader"), w.leader_of(o).name], w.leader_of(o).id))
	_actions_panel(sel_box, "territory", null, t)

func _actions_panel(box: VBoxContainer, kind: String, target, territory) -> void:
	var w = game.world
	var p = game.player()
	if p == null or w.game_over:
		return
	var acts: Array = Sys.actions().list_for(w, p, kind)
	if acts.is_empty():
		return
	box.add_child(Style.label(term("actions"), "accent"))
	var grid := GridContainer.new()
	grid.columns = 2
	for a in acts:
		var why: String = Sys.actions().check(w, p, a["id"], target, territory)
		# Hide actions that can never apply to this target (keeps the list short).
		if why == "Not possible" or why == "Not available":
			continue
		var ctx: Dictionary = Sys.actions().ctx_for(w, p, a, target, territory)
		var cost_txt := _cost_text(a, ctx)
		var tip := str(a.get("desc", ""))
		if a.has("success"):
			tip += "\nChance: %d%%" % int(Sys.actions().success_chance(w, p, a, target, territory))
		if a.has("accept") and ctx.get("target") != null:
			var acc: float = Sys.actions().acceptance(w, p, a, target, territory)
			tip += "\nThey will %s (%+d)" % ["accept" if acc > game.db.tunf("accept_threshold") else "refuse", int(acc)]
		if why != "":
			tip += "\n✗ " + why
		var b := Style.button("%s%s" % [a["name"], cost_txt], _do_action.bind(a["id"], target, territory), Text.render(tip, ctx))
		b.disabled = why != ""
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	box.add_child(grid)

func _cost_text(a: Dictionary, ctx: Dictionary) -> String:
	var parts: Array = []
	for k in a.get("cost", {}):
		var v := int(Expr.num(a["cost"][k], ctx))
		if v == 0:
			continue
		var rd = game.db.get_def("resources", k)
		parts.append("%d %s" % [v, term("ap") if k == "ap" else (rd.get("short", rd["name"]) if rd != null else k)])
	return " (%s)" % ", ".join(parts) if not parts.is_empty() else ""

func _appoint_panel(box: VBoxContainer, c) -> void:
	var w = game.world
	box.add_child(Style.label(term("appoint"), "accent"))
	var flow := HFlowContainer.new()
	for od in game.db.all("offices"):
		var targets: Array = [null]
		if str(od.get("target", "none")) == "territory":
			targets = w.territories_of(c.org_id)
		for t in targets:
			var why: String = Sys.offices().can_appoint(w, c, od["id"], t)
			if why == "Not suitable":
				continue
			var label: String = od["name"] + (" @ " + t.name if t != null else "")
			var b := Style.button(label, _do_appoint.bind(c.id, od["id"], t.id if t != null else ""), str(od.get("desc", "")) + ("\n✗ " + why if why != "" else ""))
			b.disabled = why != "" or c.office_id == od["id"] and (t == null or c.office_target == t.id)
			flow.add_child(b)
	if c.office_id != "":
		flow.add_child(Style.button(term("dismiss"), func(): game.dismiss(c.id); refresh()))
	box.add_child(flow)

func _build_people() -> void:
	Style.clear(people_box)
	var w = game.world
	var p = game.player()
	var bar := Style.hbox()
	for f in [["org", term("org")], ["family", term("family")], ["leaders", term("leaders")], ["all", term("everyone")]]:
		var b := Style.button(f[1], _set_filter.bind(f[0]))
		b.toggle_mode = true
		b.button_pressed = people_filter == f[0]
		bar.add_child(b)
	people_box.add_child(bar)
	var search := LineEdit.new()
	search.placeholder_text = term("search")
	search.text = people_query
	search.clear_button_enabled = true
	search.text_submitted.connect(func(q): people_query = q; refresh())
	search.text_changed.connect(func(q): if q == "": people_query = ""; refresh())
	people_box.add_child(search)
	var list: Array = []
	match people_filter:
		"org":
			list = w.members(p.org_id) if p != null else []
		"family":
			list = w.relatives(p) if p != null else []
			if p != null and p.house_id != "":
				for c in w.alive_chars():
					if c.house_id == p.house_id and c != p and not list.has(c):
						list.append(c)
		"leaders":
			list = Expr.pool(["org_leaders"], Expr.make_ctx(w))
		_:
			list = w.alive_chars()
	var q := people_query.to_lower()
	for c in list:
		if c == p:
			continue
		if q != "" and c.full_name(w).to_lower().find(q) < 0:
			continue
		var op := ""
		if p != null:
			op = " %+d" % Sys.opinion().get_opinion(w, c, p)
		var org = w.org_of(c)
		var b := Style.button("%s, %d — %s%s" % [c.full_name(w), c.age(w), org.name if org != null else "-", op], _select_char.bind(c.id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		people_box.add_child(b)

func _build_orgs() -> void:
	Style.clear(orgs_box)
	var w = game.world
	for o in w.alive_orgs():
		var l = w.leader_of(o)
		var row := Style.hbox()
		var sw := ColorRect.new()
		sw.color = Color.from_string(o.color, Color.GRAY)
		sw.custom_minimum_size = Vector2(Style.n("margin") * 2, Style.n("margin") * 2)
		row.add_child(sw)
		var b := Style.button("%s — %s (%d %s, %d %s)" % [o.name, l.name if l != null else "-",
			w.members(o.id).size(), term("members"), w.territories_of(o.id).size(), term("territories")],
			_select_char.bind(l.id if l != null else ""))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		orgs_box.add_child(row)

## The player's house as an indented family tree (roots = members whose parents aren't in it).
func _build_tree() -> void:
	Style.clear(tree_box)
	var w = game.world
	var p = game.player()
	if p == null or p.house_id == "":
		return
	var h = w.houses.get(p.house_id, {})
	tree_box.add_child(Style.title("%s %s" % [str(h.get("name", "")), term("house")]))
	var members: Array = []
	for c in w.characters.values():
		if c.house_id == p.house_id:
			members.append(c)
	var in_house := {}
	for c in members:
		in_house[c.id] = true
	var shown := {}
	for c in members:
		if not in_house.has(c.father_id) and not in_house.has(c.mother_id):
			_tree_node(c, 0, shown)

func _tree_node(c, depth: int, shown: Dictionary) -> void:
	if shown.has(c.id) or depth > Style.n("tree_max_depth"):
		return
	shown[c.id] = true
	var w = game.world
	var mark := "" if c.alive else " †"
	var role := ""
	if c.alive and w.is_leader(c):
		role = " — " + term("leader")
	if c.id == w.player_id:
		role += " (" + term("you") + ")"
	var b := _char_link("%s%s, %d%s%s" % ["    ".repeat(depth), c.name, c.age(w), mark, role], c.id)
	if not c.alive:
		b.modulate = Style.c("muted")
	tree_box.add_child(b)
	for kid in c.children:
		var k = w.get_char(kid)
		if k != null and k.house_id == c.house_id:
			_tree_node(k, depth + 1, shown)

func _build_log() -> void:
	var w = game.world
	if w.logbook.size() < _log_shown:
		_log_shown = 0
		log_view.clear()
	var start: int = max(_log_shown, 0)
	for i in range(start, w.logbook.size()):
		var e: Dictionary = w.logbook[i]
		var col := "#8b919c"
		if e.get("who", []).has(w.player_id):
			col = "#e6e6e6"
		match str(e.get("kind", "")):
			"death": col = "#d0584b" if e.get("who", []).has(w.player_id) else "#a06a64"
			"gameover": col = "#d0584b"
			"player", "succession": col = "#d4a64a"
		var who: Array = e.get("who", [])
		var body := str(e["text"]).replace("[", "[lb]")
		if not who.is_empty():
			# Click a line to select the first character it involves.
			body = "[url=%s]%s[/url]" % [str(who[0]), body]
		log_view.append_text("[color=%s]T%d  %s[/color]\n" % [col, int(e["turn"]), body])
	_log_shown = w.logbook.size()

func _build_modal() -> void:
	var w = game.world
	Style.clear(modal)
	if w.game_over:
		var v := Style.vbox()
		v.add_child(Style.title(term("game_over")))
		v.add_child(Style.para(w.game_over_reason))
		v.add_child(Style.button("Menu", func(): back_to_menu.emit()))
		modal.add_child(v)
		modal_layer.visible = true
		return
	if help_open:
		var hv := Style.vbox()
		hv.add_child(Style.title(str(game.db.theme.get("name", "Help"))))
		var lines: Array = game.db.theme.get("help", [])
		if lines.is_empty():
			lines = [str(game.db.theme.get("description", ""))]
		for ln in lines:
			hv.add_child(Style.para(str(ln), "text", "small_font_size"))
		hv.add_child(Style.button(term("close"), func(): help_open = false; refresh()))
		modal.add_child(hv)
		modal_layer.visible = true
		return
	if w.pending_events.is_empty():
		modal_layer.visible = false
		return
	var e: Dictionary = w.pending_events[0]
	var v2 := Style.vbox()
	v2.add_child(Style.title(str(e["title"])))
	var faces := Style.hbox()
	for k in ["actor", "target"]:
		var cid := str(e.get("scopes", {}).get(k, ""))
		if cid != "" and w.characters.has(cid):
			var pic = Portrait.new()
			pic.setup(w, cid)
			faces.add_child(pic)
			faces.add_child(Style.label(w.characters[cid].name, "muted", "small_font_size"))
	if faces.get_child_count() > 0:
		v2.add_child(faces)
	if str(e.get("text", "")) != "":
		v2.add_child(Style.para(str(e["text"])))
	for o in e["options"]:
		var b := Style.button(str(o["text"]), _choose.bind(int(o["index"])), str(o.get("tooltip", "")))
		v2.add_child(b)
	modal.add_child(v2)
	modal_layer.visible = true

# ================================================================ handlers

func _select_char(id: String) -> void:
	if id == "":
		return
	selected_char = id
	right_tabs.current_tab = 0
	refresh()

func _set_filter(f: String) -> void:
	people_filter = f
	refresh()

func _on_territory(id: String) -> void:
	selected_terr = id
	right_tabs.current_tab = 0
	refresh()

func _on_meta(meta) -> void:
	_select_char(str(meta))

func _do_action(act_id: String, target, territory) -> void:
	var w = game.world
	var r: Dictionary = Sys.actions().perform(w, game.player(), act_id, target, territory)
	if not r.get("ok", false):
		flash(str(r.get("reason", "")))
	else:
		var a = game.db.get_def("actions", act_id)
		flash("%s: %s" % [a.get("name", act_id), str(r.get("outcome", "")).replace("_", " ")])
	refresh()

func _do_appoint(cid: String, oid: String, tid: String) -> void:
	var why: String = game.appoint(cid, oid, tid)
	if why != "":
		flash(why)
	refresh()

func _choose(option_index: int) -> void:
	game.choose(0, option_index)
	refresh()

func _on_end_turn() -> void:
	if not game.end_turn():
		flash(term("resolve_events_first"))
	else:
		game.save_to(autosave_path())
	refresh()

func autosave_path() -> String:
	DirAccess.make_dir_recursive_absolute("user://saves")
	return "user://saves/%s_auto.sav" % str(game.db.theme_id).get_file()

func _on_spectate() -> void:
	spectate = not spectate
	if not spectate:
		game.world.autoplay = false
	refresh()

func save_path() -> String:
	DirAccess.make_dir_recursive_absolute("user://saves")
	return "user://saves/%s.sav" % str(game.db.theme_id).get_file()

func _on_save() -> void:
	flash("Saved" if game.save_to(save_path()) else "Save failed: %s" % str(game.errors))

func _on_load() -> void:
	if game.load_from(save_path()):
		_take_control()
		_log_shown = 0
		log_view.clear()
		flash("Loaded")
	else:
		flash(str(game.errors))
	refresh()

func _on_reload() -> void:
	Style.reload()
	var errs: Array = game.reload_data()
	flash("Data reloaded" if errs.is_empty() else "Reload failed: %s" % str(errs.slice(0, 3)))
	refresh()

func flash(msg: String) -> void:
	toast.text = msg
	var tw := create_tween()
	toast.modulate.a = 1.0
	tw.tween_interval(1.5)
	tw.tween_property(toast, "modulate:a", 0.0, 0.5)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		if game != null and not game.world.game_over:
			_on_end_turn()
