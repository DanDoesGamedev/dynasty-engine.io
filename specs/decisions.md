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

## 2026-11-30 — v0.5 Underkings
- **Underkings uses `player_follows: org`**: you play the Family, not only the bloodline. With
  `house`, autoplay lost the line in 58–179 turns (daughters' children take the husband's house).
- Balance from soak telemetry: hits cost 150 and are rarer; Lean On no longer grants hooks
  (742 hooks / 179 turns was noise). 3 seeds × 300 turns: no violations, 4 Families survive,
  24–71 turf changes, ~105 ms/turn at 55–95 living characters.
- `notify` now logs only for the acting player (it showed "You've dug up…" for rivals' schemes).
- Secret field `blackmail` renamed `leverage` (it collided with an action id in the agnostic guard);
  the guard now ignores comment lines.

## 2026-11-30 — v0.6 Crowns (agnosticism proof)
- Second theme, medieval, built with **zero engine changes**: different stats/resources/actions.
  Stress (CK3) = a resource + trait-conditional effects + a threshold event. Tax law = an org
  `var` set by actions, read by territory yields and an unrest event. 3 seeds × 300 turns clean,
  ~40 ms/turn.
- Agnostic guard treats engine field names (`kind`, `type`, `level`) as generic words.
- Known cosmetic issue: small name pools produce same-named characters ("two Matildas").
## 2026-11-30 — review fixes (behaviour changes)
- **Player continuation searches the whole eligible set.** If the first-choice heir fails
  `player_follows` (e.g. a child in another house), the player now continues as the eldest living
  adult of family/house/org who satisfies it; game over only when nobody does. Choices queued for the
  dead character are dropped at once.
- **Only a dead player is replaced.** A living leader who leaves or is promoted out of an org keeps
  playing their own character; the org still gets an heir.
- **Dead characters and dissolved orgs are not valid targets** of `set_leader`, `join_org`,
  `set_office`, `transfer_territory`.
- **Event nesting is capped** by tunable `event_max_depth` (data cycles end instead of overflowing).
- **UI refresh restores the RNG state** (tooltips may evaluate `chance`/`rand`); duplicate unanswered
  `ask_player` requests from one actor are refused; loading a save always returns control to the player.
- **Validator** now rejects: scheme actions without a character target, unknown succession pools,
  unknown event triggers/scopes/references, orgs without a leader or whose leader is not a member,
  duplicate scenario ids, empty `-`/`min`/`max`.

## 2026-11-30 — v0.7 polish (incl. review leftovers)
- Merged independent review (`review/fable-1`, Sonnet): 14 fixes incl. save snapshot aliasing,
  atomic load, event recursion bound (`event_max_depth`), player-heir fallback, UI refresh no
  longer consumes game RNG. Tagged v0.6.1.
- Secrets about dead subjects are pruned in `Knowledge.expire` (unbounded growth, review item).
- New names prefer ones no living character uses.
- Events with no text log only when `log: true` (bookkeeping events were spamming "Payroll").
- Intel panel: secrets you know, leverage you hold, leverage held over you.
- Still open (review): dead characters never leave `characters{}` (O(all-ever) scans; fine at
  ~170 total after 300 turns); on_death events run before succession; heirs from other orgs
  are possible if a law's pools allow it (data should filter with `same_org`).

## 2026-11-30 — v0.8 AI performance
- Profiled Underkings: AI was 82 of ~110 ms/turn; opinion evaluation ~113 µs/call dominated.
- `Opinion.memo_begin/end` caches opinions only while `AI.act_once` scores options (a pure
  phase), and `AI._gate` skips target-independent failing actions after target sampling.
- Proof of no behaviour change: 60-turn autoplay save hashes identical before/after for
  Underkings and Crowns (seed 4). Underkings 60 turns: 7.2 s → 5.6 s.

## 2026-11-30 — save precision + export
- **Saves use `JSON.stringify(..., full_precision=true)`.** Default stringify keeps ~15 significant
  digits, so fractional resources (heat 42.8333…) changed in the last bits on load and an
  Underkings game drifted after save/load. Found by a new real-content determinism test.
- `export_presets.cfg` (Windows, Linux) includes `*.json`: Godot exports only resources by
  default and would ship a build with no game data. Export templates are not in the repo.
- Transient `event_depth` is reset every turn as a safety net.

## 2026-11-30 — binary saves; second review merged
- **Save files are Godot binary Variant (`store_var`, `.sav`).** Even `full_precision` JSON
  didn't round-trip: Godot's JSON parser reads long float strings back inexactly
  (…757096 → …757025), so Underkings drifted after load. Binary is bit-exact and keeps
  int/float types. Legacy JSON saves still load; `Game.export_json` writes a readable copy.
- Merged `review/sonnet-2` (Underkings balance, Sonnet): rubber-banding against the one-Family
  map monopoly seen in every seed, a lifeline for landless Families, heat/notoriety with teeth
  (grand jury, surveillance, raids pinch members), Respect/Dread decay and sinks (pull strings,
  tribute, banquet), less AI spam, more real rats. Data-only, as `_patch` files.
- Engine fix from that review: a landless AI now considers every territory (it previously had
  an empty candidate list and could never retake land).
- Open design questions from the review (need Dan): elimination rule for landless Families;
  should AI face arrests like the player; can the player verify intel; cap on Family size.

## 2026-12-15 — ddgd.io hub integration (web build, not live)
- Added `ddgd.json` (`status: wip`, so the hub card shows "in development"; flip to `live` to ship)
  and `scripts/validate-manifest.mjs`.
- Added a **Web** export preset (single-threaded, so GitHub Pages needs no COOP/COEP headers) and
  `.github/workflows/deploy.yml`: tests, Godot 4.5.1 web export, Pages deploy on `main`.
  CI injects the hub **Quit** link and version badge into Godot's generated `index.html`.
- Repo must be public under DanDoesGamedev with Pages source = GitHub Actions for the hub to list it.
- Not verified: web export has not been run locally (no Godot here); first CI run is the test.
- Desktop-only limitation: UI is laid out for 1600×900 mouse input; not yet checked at 390×844
  touch. No `shots` block yet (needed before `live`).
