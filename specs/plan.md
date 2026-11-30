# Dynasty Engine — plan & spec

## Goal
A reusable, theme-agnostic engine for character-driven dynasty strategy (the Crusader Kings
family), where a game is a folder of JSON. First game: **Underkings** — a crime-family
dynasty sim (from the 2021 *Underkings / Cartel Kings / Mafia Lords* notes). The engine must
let new resources, traits, actions, events, offices, map nodes and text be added as files,
without code changes.

## Genre evaluation — what is theme-agnostic

| Mechanic | Seen in | Agnostic? | Engine form |
|---|---|---|---|
| Characters with stats + personality traits | CK2, CK3, Star Dynasties | ✅ | `stats`, `traits` data; trait stat mods, opposites, inheritance |
| Opinion between characters (modifiers, decay) | CK2/CK3 | ✅ | `opinion_rules` (conditional) + timed mods + trait affinity |
| Families, houses, birth, death, ageing | all | ✅ | lifecycle rules as expressions; lineage via gender data |
| Succession on death (laws) | CK2/CK3 | ✅ | `succession` laws = candidate pools + filter + score |
| Turn-based with action points | Star Dynasties | ✅ (simpler, testable) | AP formula expression; actions cost AP |
| Councillors / offices doing recurring jobs | CK, Star Dynasties, Cartel Kings note | ✅ | `offices` with slots, optional territory target, per-turn effects |
| Character interactions (accept/decline) | CK3 | ✅ | `actions` with valid/accept/success/effects/AI weight |
| Schemes/plots running for turns | CK2 plots, CK3 schemes | ✅ | `schemes`: progress, discovery, outcomes |
| Secrets, hooks, blackmail | CK3 | ✅ | `secrets` with levels; hooks with strength/expiry |
| Information that can be false, spreading by proximity | Cartel Kings note | ✅ (differentiator) | secret instances have `truth`; spread chance by level |
| Event chains with text + options | CK2/CK3 (on_actions) | ✅ | `events` with triggers (`on_turn`, `on_death`, `on_action:<id>` …) |
| Map of provinces/holdings producing income | CK | ✅ as abstract node graph | `territories` + `territory_types` per-turn effects |
| Threshold pressure (law heat → task force) | Cartel Kings note | ✅ | resource + event condition |
| Stress | CK3 | ✅ **as data only** | a resource + trait-conditional effects; no engine code |
| Laws / org policies | CK2 | ✅ as data | org `vars` + actions that set them + conditions that read them |
| Armies, levies, sieges, map painting | CK | ❌ heavy, theme-specific, art-heavy | out of scope; conflict = actions with success formulas |
| Religion / culture as hard systems | CK | ❌ | expressible as traits/vars/orgs if a theme wants it |
| Real-time with pause | CK | ❌ | turn-based instead (deterministic, testable) |

Key observation: CK3's own modding layer already separates *triggers* (conditions),
*effects* and *on_actions* in script. This engine copies that split, in JSON.

## Architecture (summary)
- `DataDB` loads `data/core` → required packs → theme. Category = `<cat>.json` and/or
  `<cat>/*.json`. Later packs override by id; `_patch` merges; `_delete` removes.
- `Validator` checks fields, expression op names/arity/arg kinds and cross-references.
- `Expr` evaluates values, conditions and effects. Op tables are the single source of truth.
- `World` holds state (characters, orgs, houses, territories, secrets, hooks, schemes, log).
- Systems are static functions over `world`. Turn order: player → AI → schemes → offices →
  territories → lifecycle → `on_turn` events → knowledge spread → expiry → next turn.
- `Game` facade: `new_game`, `perform`, `end_turn`, `choose_event`, `save`, `load`.

## Versions (branch → merge → tag)
| Tag | Scope | Gate | Status |
|---|---|---|---|
| v0.1.0 | scaffold, test runner, DataDB, Validator, Expr, Text, factory basics | data + expr tests | ✅ done |
| v0.2.0 | simulation core: world model, WorldFactory, opinion, offices, actions, lifecycle, succession, events, schemes, knowledge, AI, turn loop, save/load | world/turn tests; save→load→continue deterministic | ✅ done |
| v0.3.0 | system depth tests + soak/validate tools + invariants + agnostic guard | 300-turn soak clean | ✅ done |
| v0.4.0 | playable UI (menu, map, panels, actions, events, log, save/load) | UI smoke tests + screenshot | ✅ done |
| v0.5.0 | Underkings theme (lean, playable) | validates, soak clean, screenshot | ✅ done |
| v0.6.1 | independent review fixes (Sonnet reviewer, branch `review/fable-1`) | suite green after merge | ✅ done |
| v0.6.0 | small medieval theme (Crowns) proving agnosticism; stress/laws as pure data | both themes soak clean | ✅ done (Underkings depth moved to v0.7) |
| v0.7.0 | Underkings depth (heists, payroll, sit-downs), Intel panel, review leftovers, log polish | full suite + soaks | ✅ done |
| v0.8.0 | AI perf (identical hashes), portraits, Feelings, Dynasty tab, Help, autosave, search, legend, log links, exact binary saves, export presets, new_theme/balance/ops tools; second review (Underkings balance) merged; Boss of Bosses victory; AI offers ask the player | 88 tests + soaks (3× Underkings, Crowns, mini) + balance report | ✅ done |
| v0.9.0 | per-resource `decay` field (replace chance-100 decay events), auto-resolve single-option player events, soak telemetry per Family, decisions on the four open design questions in `docs/guide.md` §7 | full suite | ☐ |

**Resume rule:** the first row not marked ✅ is the next job. Unfinished work lives on its
`feat/*` branch; `main` only ever holds finished, green stages. Tags may be missing on the
remote (the session proxy refused tag pushes) — recreate from the `Merge feat/...` commits.

Later candidates: character portraits (procedural), relations UI graph, mod browser,
balance telemetry dashboard, Underkings content depth (jobs/heists as event chains).

## Data format reference

### Expressions
JSON arrays `["op", args...]`. Kinds: **value** (number), **condition** (bool),
**effects** (list of effect arrays). Op tables: `engine/core/expr.gd`.

Scopes: `actor`, `target`, `territory`, `org`, `it` (loop item), `player`,
`scope:<saved>`, `#<id>`; navigation `.spouse .father .mother .org .leader .liege .killer
.office_territory .parent .owner` (e.g. `territory.owner.leader`).

Pools (for `count`, `pick`, `for_each`, event targets): `["all"]`, `["org_members", s]`,
`["children", s]`, `["relatives", s]`, `["house", s]`, `["org_leaders"]`,
`["rival_leaders", s]`, `["office_holders", s, office]`, `["unaffiliated"]`,
`["territories"]`, `["owned", s]`, `["adjacent", s]`.

Values: `+ - * / min max clamp round floor abs if tun turn rand stat res opinion age var
count hook_strength trait_count members territories secret_count children`.

Conditions: `and or not true false >= <= > < == != has_trait is_alive is_adult is_player
is_leader has_org same_org same_house same_gender is_relative is_spouse is_child_of
is_married has_flag has_office exists is owns adjacent_to_owned knows_secret has_secret
has_hook in_scheme scheme_against gender chance org_kind ttype has_var`.

Effects: `add_res set_res add_stat add_trait remove_trait add_opinion kill set_flag
clear_flag set_var add_var log notify trigger_event if chance random marry divorce
transfer_territory join_org leave_org set_leader spawn set_office clear_office add_secret
learn_secret expose_secret add_hook use_hook start_scheme save_scope pick for_each add_ap
game_over victory`.

Text: `{actor.name} {target.full_name} {actor.spouse.name} {territory.name} {org.name}
{actor.res.<id>} {actor.stat.<id>} {actor.office} {actor.house} {term.<key>} {date}`.

### Categories (one file or a folder of files each)
- `theme.json` — id, name, description, requires[], use_core, turn_names[], playable
- `tunables.json` — numbers (see `data/core/tunables.json`)
- `terms.json` — UI words (`org`, `territory`, `ap`, `leader`, `year`, …)
- `names.json` — `{<gender>: [...], "surnames": [...]}`
- `lifecycle.json` — death_chance, fertility, fertility_chance, lineage, player_follows,
  default_succession, ap_formula, ai_actor
- `stats` — id, name, min, max, short
- `resources` — id, name, scope (`character`|`org`), start, min, max
- `genders` — id, name, lineage (bool), pronouns, weight
- `traits` — id, name, stats{}, opposites[], inherit_chance, random_weight,
  same_opinion, opposite_opinion, ai_mult{action: multiplier}
- `actions` — id, name, target (`none`|`character`|`territory`), available, valid, cost{ap,res},
  accept, success, on_success, on_failure, on_decline, scheme, cooldown, ai_weight,
  ask_player, player_only, ai_only, log_success/failure/decline
- `events` — id, title, text, trigger (`on_turn`|`on_death`|`on_birth`|`on_adult`|
  `on_marriage`|`on_succession`|`on_action:<id>`|`on_scheme:<id>`|`manual`), scope
  (`player`|`characters`|`org_leaders`|`none`), condition, chance, once, cooldown,
  target{pool, filter, score}, territory{pool, filter, score}, immediate, options[{text,
  condition, effects, ai_weight}]
- `offices` — id, name, slots, target (`none`|`territory`), max_per_target, valid, score,
  per_turn, on_appoint, stats{}
- `succession` — id, name, pools[], filter, score
- `opinion_rules` — id, label, value, when
- `schemes` — id, name, progress, discovery, max_turns, valid, on_success, on_failure,
  on_discovered
- `secrets` — id, name, level (`public`|`restricted`|`secret`), leverage, spread_chance,
  on_expose, on_expose_false
- `templates` — id, gender, age[min,max], stats{stat:[min,max]}, traits[], random_traits,
  resources{}, house (`new`|`none`|scope), office, on_spawn
- `territory_types` — id, name, color, per_turn
- `scenarios` — id, name, desc, player, playable[], houses[], orgs[], territories[],
  characters[], generate[], secrets[], on_start
