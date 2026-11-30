extends Control
## Entry point: swaps between the menu and the game screen.
## Command line (after --): --theme <id> [--seed N] [--scenario id] starts directly.

const Style = preload("res://ui/style.gd")
const Menu = preload("res://ui/menu.gd")
const GameScreen = preload("res://ui/game_screen.gd")
const Game = preload("res://engine/game.gd")

var current: Control

func _ready() -> void:
	theme = Style.build()
	var args := OS.get_cmdline_user_args()
	var i := args.find("--theme")
	if i >= 0 and i + 1 < args.size():
		var s := args.find("--seed")
		var sc := args.find("--scenario")
		var scenario: String = args[sc + 1] if sc >= 0 and sc + 1 < args.size() else ""
		var seed_value: int = int(args[s + 1]) if s >= 0 and s + 1 < args.size() else 0
		_on_start(args[i + 1], scenario, seed_value, "")
	else:
		show_menu()

func show_menu() -> void:
	var m = Menu.new()
	_swap(m)
	m.start_game.connect(_on_start)
	m.load_game.connect(_on_load)

func _on_start(theme_id: String, scenario_id: String, seed_value: int, player_id: String) -> void:
	var g = Game.new()
	if not g.new_game(theme_id, scenario_id, seed_value, player_id):
		show_menu()
		current.show_error("\n".join(g.errors.slice(0, 10)))
		return
	show_game(g)

func _on_load(path: String) -> void:
	var g = Game.new()
	if not g.load_from(path):
		current.show_error("\n".join(g.errors))
		return
	show_game(g)

func show_game(g) -> void:
	var gs = GameScreen.new()
	gs.game = g
	gs.back_to_menu.connect(show_menu)
	_swap(gs)

func _swap(n: Control) -> void:
	if current != null:
		current.queue_free()
	current = n
	add_child(n)
	n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
