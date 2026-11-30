extends Control
## Main menu: choose theme, scenario, character and seed; or load a save.

const Style = preload("res://ui/style.gd")
const DataDB = preload("res://engine/core/data_db.gd")

signal start_game(theme_id: String, scenario_id: String, seed_value: int, player_id: String)
signal load_game(path: String)

var themes: Array = []
var theme_list: ItemList
var desc: Label
var scenario_opt: OptionButton
var char_opt: OptionButton
var seed_edit: LineEdit
var err: Label
var _db

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = Style.n("menu_width")
	cc.add_child(panel)
	var v := Style.vbox()
	panel.add_child(v)
	v.add_child(Style.title("Dynasty Engine"))
	v.add_child(Style.label("Choose a game", "muted"))
	theme_list = ItemList.new()
	theme_list.custom_minimum_size.y = Style.n("list_height") / 2
	theme_list.item_selected.connect(_on_theme)
	v.add_child(theme_list)
	desc = Style.para("", "text", "small_font_size")
	v.add_child(desc)
	var row := Style.hbox()
	row.add_child(Style.label("Scenario"))
	scenario_opt = OptionButton.new()
	scenario_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scenario_opt.item_selected.connect(func(_i): _fill_chars())
	row.add_child(scenario_opt)
	v.add_child(row)
	var row2 := Style.hbox()
	row2.add_child(Style.label("Play as"))
	char_opt = OptionButton.new()
	char_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(char_opt)
	v.add_child(row2)
	var row3 := Style.hbox()
	row3.add_child(Style.label("Seed (blank = random)"))
	seed_edit = LineEdit.new()
	seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row3.add_child(seed_edit)
	v.add_child(row3)
	var btns := Style.hbox()
	btns.add_child(Style.button("New Game", _on_new))
	btns.add_child(Style.button("Continue (load save)", _on_load))
	btns.add_child(Style.button("Quit", func(): get_tree().quit()))
	v.add_child(btns)
	err = Style.para("", "bad", "small_font_size")
	v.add_child(err)
	themes = DataDB.list_themes()
	for t in themes:
		theme_list.add_item(t["name"])
	if not themes.is_empty():
		theme_list.select(0)
		_on_theme(0)

func current_theme() -> String:
	var sel := theme_list.get_selected_items()
	return themes[sel[0]]["id"] if sel.size() > 0 else ""

func _on_theme(i: int) -> void:
	desc.text = themes[i]["description"]
	_db = DataDB.new()
	_db.load_theme(themes[i]["id"])
	scenario_opt.clear()
	for s in _db.all("scenarios"):
		scenario_opt.add_item(s["name"])
		scenario_opt.set_item_metadata(scenario_opt.item_count - 1, s["id"])
	_fill_chars()
	var errs: Array = _db.validate()
	err.text = "" if errs.is_empty() else "Data errors:\n" + "\n".join(errs.slice(0, 8))

func _fill_chars() -> void:
	char_opt.clear()
	if scenario_opt.item_count == 0:
		return
	var sc = _db.get_def("scenarios", str(scenario_opt.get_item_metadata(scenario_opt.selected)))
	var chars := {}
	for c in sc.get("characters", []):
		chars[str(c["id"])] = c
	var ids: Array = sc.get("playable", [])
	if ids.is_empty() and sc.has("player"):
		ids = [sc["player"]]
	for id in ids:
		var c = chars.get(str(id), {})
		char_opt.add_item("%s (%s)" % [c.get("name", id), _org_name(sc, str(c.get("org", "")))])
		char_opt.set_item_metadata(char_opt.item_count - 1, str(id))

func _org_name(sc: Dictionary, oid: String) -> String:
	for o in sc.get("orgs", []):
		if str(o["id"]) == oid:
			return str(o["name"])
	return "-"

func _on_new() -> void:
	var t := current_theme()
	if t == "" or scenario_opt.item_count == 0:
		err.text = "No theme selected"
		return
	var seed_value := int(seed_edit.text) if seed_edit.text.is_valid_int() else 0
	var pid := str(char_opt.get_item_metadata(char_opt.selected)) if char_opt.item_count > 0 else ""
	start_game.emit(t, str(scenario_opt.get_item_metadata(scenario_opt.selected)), seed_value, pid)

func _on_load() -> void:
	## Continue from the newest of the manual save and the per-turn autosave.
	var t := current_theme().get_file()
	var best := ""
	var best_time := -1
	for p in ["user://saves/%s.json" % t, "user://saves/%s_auto.json" % t]:
		if FileAccess.file_exists(p):
			var m := FileAccess.get_modified_time(p)
			if m > best_time:
				best_time = m
				best = p
	if best == "":
		show_error("No save for this game yet.")
		return
	load_game.emit(best)

func show_error(msg: String) -> void:
	err.text = msg
