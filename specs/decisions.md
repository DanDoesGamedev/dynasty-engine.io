# Decisions log (append-only)

## 2026-11-22 — v0.1 foundation
- **Godot 4.5 + GDScript** over a web/TS stack: matches existing tooling (gpf, TEngine) and the
  long-term goal of building the game in Godot. Runs headless for tests.
- **Turn-based with action points** (Star Dynasties) instead of CK real-time-with-pause:
  deterministic, unit-testable, and agent-iterable.
- **JSON S-expressions** for all rules, mirroring CK3 script's trigger/effect/on_action split.
  One op table drives evaluation and validation, so a new op can't be half-added.
- **Late-bound systems** (`engine/sys.gd` uses `load()` at call time) to avoid preload cycles
  between Expr and the systems it calls.
- **Tests fail on any logged engine error** via a Godot 4.5 `Logger`, so silent script errors
  can't pass.
- **Core pack** (`data/core`) holds generic defaults (tunables, lifecycle, succession, opinion
  rules) every theme inherits; themes override by id or key.
- Resources declare `scope: character|org`; expressions route automatically, so data never
  needs to know where a resource is stored.

## 2026-11-22 — v0.2 simulation core
- **Merged planned v0.2–v0.4 into one milestone.** Turn loop, lifecycle, succession, events,
  AI and offices call each other on every turn; splitting them into separately-green commits
  would have meant stubs written only to be deleted. Versions re-planned in `plan.md`.
- **Saves store entity collections as arrays.** Godot's `JSON.stringify` sorts keys; with
  dictionaries, load changed iteration order, which changed RNG consumption and broke
  determinism after load. Test `test_save_load_roundtrip` guards this.
- **Player continuity rule is data** (`lifecycle.player_follows`: `house` | `org` | `any`).
- **AI samples targets from a social neighbourhood** (org, relatives, rival leaders + a few
  random) instead of scanning everyone — keeps turn cost roughly linear in AI actors.
- **Player-targeted requests** (`ask_player: true`) become a synthetic `_ask` pending event,
  so the UI only has one modal path.

## 2026-11-30 — v0.4 UI
- **UI fully code-built** (`ui/*.gd`), look-and-feel numbers in `ui/ui_tunables.json` (hot-reloadable).
- Wrapping labels only inside vertical containers (`Style.para`); in HBoxes they collapse to
  one character wide. Plain `Style.label` never wraps.
- Test runner awaits the first frame so UI nodes added by tests get `_ready` immediately;
  UI tests drive real buttons via `pressed.emit()`.
- Screenshots: `xvfb-run ... --rendering-driver opengl3 -s res://tools/screenshot.gd`.

## 2026-11-30 — user guide
- Added `docs/guide.md` → `docs/guide.pdf` (`tools/build_guide.py`, reportlab). User-facing
  product doc like the README, not a status doc; it's regenerated, not hand-edited as PDF.
