extends RefCounted
## UI tunables + Theme construction. All look-and-feel numbers come from ui_tunables.json.

const PATH := "res://ui/ui_tunables.json"
static var _t: Dictionary = {}

static func reload() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_t = d if typeof(d) == TYPE_DICTIONARY else {}

static func t(key: String):
	if _t.is_empty():
		reload()
	return _t.get(key, 0)

static func n(key: String) -> int:
	return int(t(key))

static func c(key: String) -> Color:
	return Color.from_string(str(t(key)), Color.MAGENTA)

static func box(bg: String, border: String = "border") -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c(bg)
	sb.border_color = c(border)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(n("corner_radius"))
	sb.set_content_margin_all(n("margin"))
	return sb

static func build() -> Theme:
	reload()
	var th := Theme.new()
	th.default_font_size = n("font_size")
	th.set_stylebox("panel", "PanelContainer", box("panel"))
	th.set_stylebox("panel", "Panel", box("bg"))
	th.set_color("font_color", "Label", c("text"))
	th.set_color("default_color", "RichTextLabel", c("text"))
	th.set_stylebox("normal", "Button", box("panel_alt"))
	th.set_stylebox("hover", "Button", box("border", "accent"))
	th.set_stylebox("pressed", "Button", box("accent"))
	th.set_stylebox("disabled", "Button", box("panel"))
	th.set_stylebox("focus", "Button", box("panel_alt", "accent"))
	th.set_color("font_color", "Button", c("text"))
	th.set_color("font_disabled_color", "Button", c("muted"))
	th.set_color("font_hover_color", "Button", c("accent"))
	th.set_color("font_pressed_color", "Button", c("bg"))
	th.set_stylebox("panel", "TabContainer", box("panel"))
	th.set_stylebox("panel", "ItemList", box("panel_alt"))
	return th

static func label(text: String, color_key: String = "text", size_key: String = "font_size") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", c(color_key))
	l.add_theme_font_size_override("font_size", n(size_key))
	return l

## Wrapping paragraph. Only use inside vertical containers (wraps to parent width).
static func para(text: String, color_key: String = "text", size_key: String = "font_size") -> Label:
	var l := label(text, color_key, size_key)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func title(text: String) -> Label:
	return label(text, "accent", "title_font_size")

static func button(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b

static func vbox() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", n("margin") / 2)
	return v

static func hbox() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", n("margin"))
	return h

static func scroll(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s

static func clear(node: Node) -> void:
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()
