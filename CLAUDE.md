# Dynasty Engine — agent guide

Theme-agnostic, data-driven character/dynasty strategy engine (CK2/CK3/Star Dynasties family)
in **Godot 4.5 / GDScript**. Games are **theme packs** of JSON under `data/themes/<id>/`.
First game: **Underkings** (crime-family dynasty sim, `data/themes/underkings`).

Read `specs/plan.md` (scope, versions, data format) and the tail of `specs/decisions.md`
before changing anything.

## Invariants (non-negotiable)
- **Engine code contains no theme content.** No stat/resource/trait/action ids in `engine/`.
  `tests/test_agnostic.gd` enforces this.
- **No numeric literals for game feel in code.** Constants live in `tunables.json`
  (core pack defaults, theme overrides). 0/1/-1 for identity, indexing and "permanent" are fine.
- **Content as data.** Rules are JSON S-expressions evaluated by `engine/core/expr.gd`.
  New mechanics = new ops in Expr's op tables (+ validator kinds), not theme-specific code.
- **Factories** create entities: `CharacterFactory.spawn_from_template / spawn_child / create`,
  `WorldFactory.build`.
- **UI is built in code.** The only `.tscn` is `ui/main.tscn` (one node). Don't add scenes.
- **Determinism.** All randomness through `world.rng` (seeded, state saved).
- **Three artifacts only:** this file, `specs/plan.md`, `specs/decisions.md` (append-only).
  Plus the user-facing `README.md`. No status docs or generated summaries.

## Layout
```
engine/core      data_db (loader/merge), validator, expr (values/conditions/effects), text
engine/model     world, character, org, territory   (state only, serialisable)
engine/systems   opinion actions events lifecycle succession offices schemes knowledge ai turn
engine/factories character_factory, world_factory
engine/game.gd   facade used by UI and tests
engine/sys.gd    late-bound registry (systems call each other via Sys.x())
ui/              code-built Control UI
data/core        engine-default pack (tunables, lifecycle, succession, opinion rules)
data/themes      playable theme packs
tests/           headless tests + fixtures (mini theme)
tools/           check.sh (parse), test.sh, validate.gd, soak.gd, screenshot.gd
```

## Commands
```
./godot.sh --headless --path . -s res://tests/run_tests.gd        # all tests
./godot.sh --headless --path . -s res://tests/run_tests.gd -- expr # filter
tools/check.sh                                                     # parse-check all .gd
./godot.sh --headless --path . -s res://tools/validate.gd -- <theme>
./godot.sh --headless --path . -s res://tools/soak.gd -- <theme> <turns> <seed>
./godot.sh --path .                                                # play
```
`godot.sh` uses `$GODOT` if set.

## GDScript gotchas seen in this repo
- `var x := world.foo()` fails to compile when `world` is untyped (Variant). Use `var x: int = ...`.
- JSON numbers load as float. Ids are always strings. 64-bit ints (rng state) are saved as strings.
- Don't name vars `log`/`seed` (shadow built-ins).

## Git
Feature branch per version (`feat/vX.Y-name`), merge `--no-ff` to `main`, tag `vX.Y.Z`.
Tests must be green before merge.
