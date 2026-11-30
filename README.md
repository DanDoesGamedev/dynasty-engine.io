# Dynasty Engine

A theme-agnostic, data-driven character-dynasty strategy engine for **Godot 4.5**: Crusader Kings /
Star Dynasties style. The whole game (stats, traits, resources, actions, events, offices, succession,
map, text) is JSON you can keep adding to; the engine code contains no game content.

![Underkings](docs/img/underkings.png)

## Games included
| Theme | What it is |
|---|---|
| **Underkings** | Empire City, 1931. Run a crime family across generations: rackets, turf, heat vs notoriety, rats (true or rumoured), blackmail, hits, heists, marriages. |
| **Crowns** | Small medieval sample built with zero engine changes; stress and tax laws are pure data. |

## Run
- **Play:** open the folder in Godot 4.5 and press Play, or `./godot.sh --path .`
  (`./godot.sh --path . -- --theme underkings --seed 7` skips the menu).
- **Tests:** `./godot.sh --headless --path . -s res://tests/run_tests.gd`
- **Validate a theme:** `./godot.sh --headless --path . -s res://tools/validate.gd -- underkings`
- **Soak (AI plays everyone):** `./godot.sh --headless --path . -s res://tools/soak.gd -- underkings 300 1`

`godot.sh` runs `$GODOT` if set; otherwise edit the path inside it.

## Make or extend a game
Copy a folder in `data/themes/`, change `theme.json`'s id, edit the JSON. Any category can be one file
(`traits.json`) or a folder of files (`traits/*.json`): drop new files in to add content, press
**Reload data** in game. Themes in `user://themes/` are picked up too.

**Full guide (how to play, the rule language, how to work on the engine):** `docs/guide.pdf`
(source `docs/guide.md`, rebuild with `python3 tools/build_guide.py`).
Spec and data-format reference: `specs/plan.md`. Why things are the way they are: `specs/decisions.md`.
