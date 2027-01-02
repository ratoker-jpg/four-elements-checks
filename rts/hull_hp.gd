extends RefCounted
# The full strength of a hull of a modification, the one place that says it (brief 439). As a rule it is the hp of
# hulls.json times the factor of the M. Where rules.json "hull_hp" is on (the rules S) every hull has a number of its own
# for each M, the one of the game the hulls are taken from.
const Traits=preload("res://rts/traits.gd")
static func full(hulls:Dictionary,hull:String,mod:int)->float:
	var own:Dictionary=Traits.rule("hull_hp")
	if own.on: return float(own.by_m[hull][mod])
	return float(hulls.hulls[hull].hp)*float(hulls.m_level_multipliers[str(mod)].hp)
