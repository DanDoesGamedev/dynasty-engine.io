# Dynasty Engine

A theme-agnostic, data-driven character-dynasty strategy engine for Godot 4.5 — think
Crusader Kings / Star Dynasties, where the whole game (stats, traits, resources, actions,
events, offices, map, text) is JSON you can add to over time.

First game: **Underkings** — run a crime family across generations.

## Run
- Play: open in Godot 4.5 and press Play, or `./godot.sh --path .`
- Tests: `./godot.sh --headless --path . -s res://tests/run_tests.gd`
- Validate a theme: `./godot.sh --headless --path . -s res://tools/validate.gd -- underkings`

## Make or extend a game
Copy a folder in `data/themes/`, change `theme.json`'s id, and edit the JSON. Any category
can be a single file (`traits.json`) or a folder of files (`traits/*.json`) — drop new files
in to add content. Themes in `user://themes/` are picked up too.

The data format reference is in `specs/plan.md`.
