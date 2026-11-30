extends SceneTree
## Generate docs/ops_reference.md from the op tables in engine/core/expr.gd.
##   ./godot.sh --headless --path . -s res://tools/ops_reference.gd

const Expr = preload("res://engine/core/expr.gd")
const V = preload("res://engine/core/validator.gd")

func _table(title: String, ops: Dictionary) -> String:
	var keys: Array = ops.keys()
	keys.sort()
	var s := "### %s\n\n| Op | Arguments |\n|---|---|\n" % title
	for k in keys:
		var args: Array = []
		for a in ops[k]:
			args.append(str(a))
		s += "| `%s` | %s |\n" % [k, ", ".join(args) if not args.is_empty() else "—"]
	return s + "\n"

func _initialize() -> void:
	var out := "## Appendix: rule language reference (generated)\n\n"
	out += "Generated from `engine/core/expr.gd`; rerun `tools/ops_reference.gd` after adding ops. "
	out += "Argument kinds: `value` number expression, `cond` condition, `effects` effect list, `scope` who "
	out += "(actor, target.spouse, ...), `pool` group, `?x` optional, `x*` any number. Other kinds are ids "
	out += "checked against the theme (stat, res, trait, event, office, template, secret, scheme, gender, ttype).\n\n"
	out += _table("Values", Expr.VALUE_OPS) + _table("Conditions", Expr.COND_OPS) + _table("Effects", Expr.EFFECT_OPS)
	out += "### Pools\n\n`" + "`, `".join(V.POOL_KINDS) + "`\n\n"
	out += "### Scope steps\n\nRoots: `" + "`, `".join(V.SCOPE_ROOTS) + "`, `scope:<saved>`, `#<id>`. Steps: `" + "`, `".join(V.SCOPE_NAV) + "`.\n"
	var f := FileAccess.open("res://docs/ops_reference.md", FileAccess.WRITE)
	f.store_string(out)
	f.close()
	print("wrote docs/ops_reference.md")
	quit()
