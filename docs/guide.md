# Dynasty Engine — How to use it, how to work on it

A theme-agnostic, data-driven character-dynasty strategy engine for **Godot 4.5**, in the
Crusader Kings / Star Dynasties family. The whole game (stats, traits, resources, actions,
events, offices, map, text) is **JSON in a theme folder**. The engine code holds no game content.
First game: **Underkings**, a crime-family dynasty sim.

Repo: `github.com/newwby/dynasty-engine`. Build this PDF with `python3 tools/build_guide.py`.

## 1. Quick start

| Do this | Command / action |
|---|---|
| Play | Open the folder in Godot 4.5 and press Play (F5), or `./godot.sh --path .` |
| Jump straight into a theme | `./godot.sh --path . -- --theme underkings --seed 7` |
| Run all tests | `./godot.sh --headless --path . -s res://tests/run_tests.gd` |
| Check a theme's data | `./godot.sh --headless --path . -s res://tools/validate.gd -- underkings` |
| Stress-test a theme | `./godot.sh --headless --path . -s res://tools/soak.gd -- underkings 300 1` (or `crowns`) |
| Parse-check every script | `tools/check.sh` |
| Start a new game (theme) | `./godot.sh --headless --path . -s res://tools/new_theme.gd -- my_game "My Game"` |
| Balance report (curves + counters) | `./godot.sh --headless --path . -s res://tools/balance.gd -- underkings 200 4 25` |
| Regenerate the op reference | `./godot.sh --headless --path . -s res://tools/ops_reference.gd` |
| Screenshot (servers) | `xvfb-run -a ./godot.sh --path . --rendering-driver opengl3 -s res://tools/screenshot.gd -- <theme> out.png game` |

`godot.sh` runs `$GODOT` if set; otherwise edit the path inside it to your Godot binary.

## 2. Playing

The menu lists every playable theme (`data/themes` and `user://themes`). Pick a game, a scenario,
who to play, and an optional seed (same seed = same game).

IMG:docs/img/menu.png|10


IMG:docs/img/underkings.png

- **Top bar:** date, your resources (hover for what they mean), remaining action points, then
  **End Turn** (Space; also autosaves), **Spectate** (the AI plays you), **Save / Load**,
  **Help** (the theme's own how-to-play text), **Reload data** (re-reads every JSON file
  without restarting), **Menu**. The menu's **Continue** loads the newest save or autosave.
- **Left:** your portrait and sheet, family links (click to select), your faction and its
  offices, **Intel** (secrets you believe, leverage you hold, leverage over you), and schemes.
  Portraits are generated from data: house colour, trait dots, greying with age, a gold ring
  for leaders.
- **Centre:** the map. Circles are territories coloured by owner; a white ring marks yours.
  Click one to see it and its actions. The log sits underneath.
- **Right:** **Selected** (the character/territory you clicked, their opinion of you with a
  hover breakdown, secrets you know, and every action you can take on them), **People**
  (filters: your faction / family / leaders / everyone, plus name search), **Factions**, and
  **Dynasty** (your house as a family tree, the dead marked †). The Selected view also lists
  that character's **Feelings**: their closest friends and worst enemies.
- **Log:** click any line to select the character it involves.
- **Action buttons** show their cost. Hover for the success chance, whether the target will
  accept, and why a greyed-out action is unavailable.
- **Events** pop up as a modal. You must choose before ending the turn.
- **Offices:** as leader, select one of your members to see **Appoint** buttons for council seats
  and territory jobs. AI factions fill their own offices.
- **Death:** when your character dies, you continue as the heir if the theme's rule allows
  (default: same house). Otherwise the game ends.

### Turn order (fixed)
You act -> AI factions act -> schemes progress -> offices pay out -> territories pay out ->
births/deaths/coming of age -> random events -> secrets spread -> timers expire -> next turn.

## 3. Underkings: how to play

**Goal:** keep your Family alive and on top across generations. There is no win screen; the game
ends when your Family has no one left to take the chair (you continue as whoever leads it next).

| Resource | Meaning |
|---|---|
| `$` Money | cash in hand: pays for envelopes, recruits, bribes, hits |
| Respect | raises everyone's opinion of you; helps marriages and sit-downs |
| Dread | rivals like you less but crack sooner; built by enforcers and violence |
| Notoriety | police attention on **you**: at 80 you can be arrested (lawyer or prison) |
| Heat | police attention on the **Family**: raids at 40, a task force at 60 |

**Money comes from** turfs (docks, speakeasies, card rooms...), Rackets (members working a turf),
your Bookkeeper, shakedowns, heists and hijackings. **Heat comes from** turfs, rackets, violence and
rats. **Cool it with** a Consigliere, paying off a captain, cops on the payroll, owning Uptown, lying low.

**Core moves:** Recruit soldiers and earners; put people to work (left panel: Posts and Rackets);
Take the Turf next to yours; Buy a Drink / Envelope to keep your own people loyal (disloyal
members can turn rat); Dig Dirt then Blackmail / Call In a Favour / Leak It; Order a Hit (multi-season,
can be discovered); Plan a Heist on a rival boss; Arrange a Marriage to tie Families together;
Call a Sit-down when a war is costing you.

**Secrets can be lies.** "Whisper He's a Rat" plants a false rumour that spreads like a real one.
What you "know" about someone is only what you believe.

## 4. Crowns (medieval sample)
A small second theme built with zero engine changes, to prove the engine is theme-agnostic.
Stress (acting against your traits builds it; at 80 you break) and tax laws are done entirely
in JSON.

IMG:docs/img/crowns.png|12

## 5. Making or extending a game (theme packs)

A theme is a folder in `data/themes/<id>/` (or `user://themes/<id>/` for mods). Every category
is either one file (`traits.json`) or a folder of files (`traits/*.json`), **so you add content
by dropping in new files.** Loading order: `data/core` (engine defaults) -> any `requires` packs ->
the theme. Later packs override earlier ones by `id`; `"_patch": true` merges fields;
`"_delete": true` removes an entry.

| File / folder | What it holds |
|---|---|
| `theme.json` | id, name, description, `requires`, `turn_names` |
| `tunables.json` | every number that controls feel (AP per turn, ages, chances) |
| `terms.json` | UI words, e.g. `org` = "Family", `territory` = "Turf" |
| `names.json` | first names per gender, `surnames` |
| `lifecycle.json` | death chance, fertility, lineage, who you continue as, AI scope, AP formula |
| `stats`, `resources`, `genders`, `traits` | the character model (resources can be per-character or per-faction) |
| `actions` | everything a character can do (targets: none / character / territory) |
| `events` | story beats with text and options, fired by triggers |
| `offices` | council seats and territory jobs with per-turn effects |
| `succession` | inheritance laws: candidate pools, filter, score |
| `opinion_rules` | conditional opinion modifiers |
| `schemes`, `secrets` | multi-turn plots; secrets (which can be false), exposure effects |
| `templates`, `territory_types` | how generated people look; what each territory produces |
| `scenarios` | starting map, factions, houses, characters, secrets, playable characters |

### The rule language
Every rule is a JSON array: `["op", arg, ...]`. There are three kinds.

```
values      ["+", ["stat", "actor", "cunning"], 5]
conditions  ["and", ["is_adult", "target"], [">=", ["res", "actor", "money"], 100]]
effects     [["add_res", "actor", "money", -100],
             ["add_opinion", "target", "actor", 20, 12, "Bribed"]]
```

- **Scopes** name who a rule talks about: `actor`, `target`, `territory`, `org`, `it` (loop item),
  `player`, `scope:<saved>`, `#<id>`. Chain them with dots: `actor.spouse`, `territory.owner.leader`.
- **Pools** are groups to count, pick from or loop over: `["org_members","actor"]`,
  `["children","actor"]`, `["rival_leaders","actor"]`, `["adjacent","actor"]`, ...
- **Text** in events and logs uses placeholders: `{actor.name}`, `{target.full_name}`,
  `{territory.name}`, `{actor.res.money}`, `{term.org}`, `{date}`.
- The full op list is in `specs/plan.md`. The validator rejects unknown ops, wrong argument
  counts, unknown ids and bad scopes, and reports the file and entry.

### Example: add a new action
```
// data/themes/underkings/actions/my_actions.json
[{"id": "shakedown", "name": "Shakedown", "target": "character",
  "valid": ["and", ["not", ["same_org", "actor", "target"]], ["is_adult", "target"]],
  "cost": {"ap": 1},
  "success": ["clamp", ["+", 40, ["*", 5, ["stat", "actor", "muscle"]]], 5, 95],
  "on_success": [
    ["add_res", "actor", "money", 30],
    ["add_opinion", "target", "actor", -20, 16, "Shaken down"],
    ["log", "{actor.name} squeezed {target.name} for cash."]],
  "on_failure": [["add_res", "actor", "heat", 5]],
  "ai_weight": ["if", ["has_trait", "actor", "greedy"], 3, 1]}]
```
Save, press **Reload data** in game, and the button appears. Then run `validate.gd`.

### Data-driven patterns (no engine code needed)
- **Stress (CK3):** a resource plus trait-conditional effects in actions and events.
- **Laws / policies:** faction `vars` set by actions and read by conditions.
- **Heat / task force:** a resource plus an event with a threshold condition.
- **False information:** `["add_secret", subject, type, false, knower]` creates a rumour the
  knower believes; exposing it runs `on_expose_false` instead of `on_expose`.

## 6. Working on the engine (agentic workflow)

### Invariants (enforced by tests where possible)
- No theme content in `engine/` (`tests/test_agnostic.gd` fails if a theme id appears there).
- No game-feel numbers in code: they go in `tunables.json`; UI numbers go in `ui/ui_tunables.json`.
- New mechanics = new ops in the op tables in `engine/core/expr.gd` (+ validator kind + test).
- Factories create entities; UI is built in code (only `ui/main.tscn` exists).
- All randomness through `world.rng`. Same seed gives the same game, including after save/load.
- Docs: `CLAUDE.md`, `specs/plan.md`, `specs/decisions.md` (append-only), README, this guide.

### Map of the code
| Path | Role |
|---|---|
| `engine/core/` | DataDB (load/merge), Validator, Expr (rule language), Text (templates) |
| `engine/model/` | World, Character, Org, Territory: state only, serialisable |
| `engine/systems/` | opinion, actions, events, lifecycle, succession, offices, schemes, knowledge, ai, turn |
| `engine/factories/` | CharacterFactory, WorldFactory |
| `engine/game.gd` | the facade the UI and tools use |
| `engine/debug/invariants.gd` | world consistency checks used by tests and soak |
| `ui/` | menu, game screen, map, style |
| `tests/` | headless tests; `fixtures/mini` is the smallest theme that exercises everything |

### The loop
1. Branch: `git checkout -b feat/vX.Y-name`.
2. Write a failing test in `tests/test_*.gd` (methods named `test_*`). Any engine error fails it.
3. Implement; `tools/check.sh`; run the tests; soak the affected theme.
4. Merge `--no-ff` into `main`, tag `vX.Y.Z`, push. Append decisions to `specs/decisions.md`.
5. Update the **Status** column in `specs/plan.md`. **To resume, start at the first row not marked done.**

### GDScript gotchas met in this repo
- `var x := world.foo()` won't compile when `world` is untyped: write `var x: int = ...`.
- JSON numbers load as floats; ids are always strings; 64-bit values are saved as strings.
- Godot's JSON sorts object keys, so saves store entity lists as arrays to keep iteration
  order (and therefore determinism) stable.

## 7. Status and roadmap

| Version | Scope | Status |
|---|---|---|
| v0.1.0 | data loader, validator, rule language, test runner | done |
| v0.2.0 | simulation core + deterministic save/load | done |
| v0.3.0 | invariants, soak/validate tools, agnostic guard | done |
| v0.4.0 | playable UI | done |
| v0.5.0 | Underkings theme (playable) | done |
| v0.6.0 | Crowns medieval theme (agnosticism proof) | done |
| v0.6.1 | independent review: 14 fixes (second model) | done |
| v0.7.0 | Underkings depth, Intel panel, polish | done |
| v0.8.0 | prune dead characters from hot paths, relations graph, portraits, content pass from playtest | next |

**Evidence at v0.7.0:** 65 headless tests (470 checks) green; Underkings, Crowns and the test theme
each soaked 300 turns on several seeds with zero invariant violations or engine errors
(Underkings ~110 ms/turn at 55–95 living characters).

**Known gaps:** balance is tuned from AI-vs-AI telemetry only (no human playtest yet); dead
characters stay in memory (fine for a few hundred turns); on-death events run before succession;
same-named characters still possible once a name pool is exhausted.

## 8. Troubleshooting
- **Menu shows a theme with "Data errors":** run `validate.gd` on it; each line names the file and entry.
- **A test fails with "engine error":** something called `push_error` or a script errored; the
  file and line follow.
- **Tags missing on GitHub:** fetch them from the delivered `.bundle` file:
  `git fetch dynasty-engine.bundle "refs/tags/*:refs/tags/*"` then `git push origin --tags`.
- **Nothing renders on a headless server:** use `xvfb-run` and `--rendering-driver opengl3`.

## 9. Design basis: what carries across themes

The engine was scoped by asking, for each system in Crusader Kings 2/3 and Star Dynasties, whether
it works unchanged in any setting (crime family, medieval realm, space dynasty) and what form it
must take to be pure data.

| Mechanic | Seen in | Agnostic? | Engine form |
|---|---|---|---|
| Characters with stats + personality traits | CK2, CK3, Star Dynasties | Yes | `stats`, `traits` data; trait stat mods, opposites, inheritance |
| Opinion between characters (modifiers, decay) | CK2/CK3 | Yes | `opinion_rules` (conditional) + timed mods + trait affinity |
| Families, houses, birth, death, ageing | all | Yes | lifecycle rules as expressions; lineage via gender data |
| Succession on death (laws) | CK2/CK3 | Yes | `succession` laws = candidate pools + filter + score |
| Turn-based with action points | Star Dynasties | Yes (simpler, testable) | AP formula expression; actions cost AP |
| Councillors / offices doing recurring jobs | CK, Star Dynasties, Cartel Kings note | Yes | `offices` with slots, optional territory target, per-turn effects |
| Character interactions (accept/decline) | CK3 | Yes | `actions` with valid/accept/success/effects/AI weight |
| Schemes/plots running for turns | CK2 plots, CK3 schemes | Yes | `schemes`: progress, discovery, outcomes |
| Secrets, hooks, blackmail | CK3 | Yes | `secrets` with levels; hooks with strength/expiry |
| Information that can be false, spreading by proximity | Cartel Kings note | Yes (differentiator) | secret instances have `truth`; spread chance by level |
| Event chains with text + options | CK2/CK3 (on_actions) | Yes | `events` with triggers (`on_turn`, `on_death`, `on_action:<id>` …) |
| Map of provinces/holdings producing income | CK | Yes as abstract node graph | `territories` + `territory_types` per-turn effects |
| Threshold pressure (law heat → task force) | Cartel Kings note | Yes | resource + event condition |
| Stress | CK3 | Yes **as data only** | a resource + trait-conditional effects; no engine code |
| Laws / org policies | CK2 | Yes as data | org `vars` + actions that set them + conditions that read them |
| Armies, levies, sieges, map painting | CK | No heavy, theme-specific, art-heavy | out of scope; conflict = actions with success formulas |
| Religion / culture as hard systems | CK | No | expressible as traits/vars/orgs if a theme wants it |
| Real-time with pause | CK | No | turn-based instead (deterministic, testable) |

Key choices that follow: **turn-based with action points** (Star Dynasties) instead of real-time
with pause, because it is deterministic and testable; **rules as JSON expressions** mirroring how
CK3's own script separates triggers, effects and on-actions; **armies/sieges and map painting left
out**, because they are art-heavy and theme-specific (conflict is an action with a success formula).

PAGEBREAK

INCLUDE:docs/ops_reference.md
