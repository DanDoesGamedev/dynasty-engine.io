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
