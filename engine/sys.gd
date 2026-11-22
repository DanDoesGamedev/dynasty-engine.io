extends RefCounted
## Late-bound system registry.
## Systems call each other through here (runtime load) so no script preloads
## another in a cycle. load() is cached by Godot, so this is cheap.

static func expr():        return load("res://engine/core/expr.gd")
static func text():        return load("res://engine/core/text.gd")
static func opinion():     return load("res://engine/systems/opinion.gd")
static func actions():     return load("res://engine/systems/actions.gd")
static func events():      return load("res://engine/systems/events.gd")
static func lifecycle():   return load("res://engine/systems/lifecycle.gd")
static func succession():  return load("res://engine/systems/succession.gd")
static func offices():     return load("res://engine/systems/offices.gd")
static func schemes():     return load("res://engine/systems/schemes.gd")
static func knowledge():   return load("res://engine/systems/knowledge.gd")
static func ai():          return load("res://engine/systems/ai.gd")
static func turn():        return load("res://engine/systems/turn.gd")
static func chars():       return load("res://engine/factories/character_factory.gd")
