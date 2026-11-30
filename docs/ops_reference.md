## Appendix: rule language reference (generated)

Generated from `engine/core/expr.gd`; rerun `tools/ops_reference.gd` after adding ops. Argument kinds: `value` number expression, `cond` condition, `effects` effect list, `scope` who (actor, target.spouse, ...), `pool` group, `?x` optional, `x*` any number. Other kinds are ids checked against the theme (stat, res, trait, event, office, template, secret, scheme, gender, ttype).

### Values

| Op | Arguments |
|---|---|
| `*` | value* |
| `+` | value* |
| `-` | value, value* |
| `/` | value, value |
| `abs` | value |
| `age` | scope |
| `children` | scope |
| `clamp` | value, value, value |
| `count` | pool, ?cond |
| `floor` | value |
| `hook_strength` | scope, scope |
| `if` | cond, value, value |
| `max` | value, value* |
| `members` | scope |
| `min` | value, value* |
| `opinion` | scope, scope |
| `rand` | value, value |
| `res` | scope, res |
| `round` | value |
| `secret_count` | scope, scope |
| `stat` | scope, stat |
| `territories` | scope |
| `trait_count` | scope |
| `tun` | tunable |
| `turn` | — |
| `var` | scope, str, ?value |

### Conditions

| Op | Arguments |
|---|---|
| `!=` | value, value |
| `<` | value, value |
| `<=` | value, value |
| `==` | value, value |
| `>` | value, value |
| `>=` | value, value |
| `adjacent_to_owned` | scope, scope |
| `and` | cond* |
| `chance` | value |
| `exists` | scope |
| `false` | — |
| `gender` | scope, gender |
| `has_flag` | scope, str |
| `has_hook` | scope, scope |
| `has_office` | scope, str |
| `has_org` | scope |
| `has_secret` | scope, str |
| `has_trait` | scope, trait |
| `has_var` | scope, str |
| `in_scheme` | scope, str |
| `is` | scope, scope |
| `is_adult` | scope |
| `is_alive` | scope |
| `is_child_of` | scope, scope |
| `is_leader` | scope |
| `is_married` | scope |
| `is_player` | scope |
| `is_relative` | scope, scope |
| `is_spouse` | scope, scope |
| `knows_secret` | scope, scope, str |
| `not` | cond |
| `or` | cond* |
| `org_kind` | scope, str |
| `owns` | scope, scope |
| `same_gender` | scope, scope |
| `same_house` | scope, scope |
| `same_org` | scope, scope |
| `scheme_against` | scope, scope, str |
| `true` | — |
| `ttype` | scope, ttype |

### Effects

| Op | Arguments |
|---|---|
| `add_ap` | scope, value |
| `add_hook` | scope, scope, ?value, ?value |
| `add_opinion` | scope, scope, value, ?value, ?str |
| `add_res` | scope, res, value |
| `add_secret` | scope, secret, ?value, ?scope |
| `add_stat` | scope, stat, value |
| `add_trait` | scope, trait |
| `add_var` | scope, str, value |
| `chance` | value, effects, ?effects |
| `clear_flag` | scope, str |
| `clear_office` | scope |
| `divorce` | scope |
| `expose_secret` | scope, str |
| `for_each` | pool, cond, effects |
| `game_over` | str |
| `if` | cond, effects, ?effects |
| `join_org` | scope, scope |
| `kill` | scope, ?str, ?scope |
| `learn_secret` | scope, scope, str |
| `leave_org` | scope |
| `log` | str, ?str |
| `marry` | scope, scope |
| `notify` | str |
| `pick` | str, pool, ?cond, ?value |
| `random` | weighted |
| `remove_trait` | scope, trait |
| `save_scope` | str, scope |
| `set_flag` | scope, str, ?value |
| `set_leader` | scope, scope |
| `set_office` | scope, office, ?scope |
| `set_res` | scope, res, value |
| `set_var` | scope, str, value |
| `spawn` | template, ?dict |
| `start_scheme` | scheme, scope, scope |
| `transfer_territory` | scope, scope |
| `trigger_event` | event, ?scope, ?scope |
| `use_hook` | scope, scope |
| `victory` | str |

### Pools

`all`, `org_members`, `children`, `relatives`, `house`, `org_leaders`, `rival_leaders`, `office_holders`, `unaffiliated`, `territories`, `owned`, `adjacent`

### Scope steps

Roots: `actor`, `target`, `territory`, `org`, `it`, `player`, `scope:<saved>`, `#<id>`. Steps: `spouse`, `father`, `mother`, `org`, `leader`, `liege`, `killer`, `office_territory`, `parent`, `owner`.
