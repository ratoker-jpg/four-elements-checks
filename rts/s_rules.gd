extends RefCounted
# The switches of Profile S, the rebuild after the Terrans of StarCraft II (brief 434, docs 31): rules.json, economy.s, all
# off; rts/balance/profile_s.json turns them on over Profile C. Every mechanic of S asks here and nowhere else.
static func cfg(econ:Dictionary,key:String)->Dictionary: return econ.get("s",{}).get(key,{})
static func on(econ:Dictionary,key:String)->bool: return bool(cfg(econ,key).get("on",false))

# T2 and T3 are studied in the laboratory for the whole side; the headquarters opens nothing.
static func lab_tiers(econ:Dictionary)->bool: return on(econ,"lab_tiers")
# Harvesters and builders are made by the headquarters and the outposts, the factory makes tanks only (item 6a).
static func local_workers(econ:Dictionary)->bool: return on(econ,"local_workers")
static func makes_workers(econ:Dictionary,kind:String)->bool: return kind=="hq" or kind=="outpost" if local_workers(econ) else kind=="factory"
# Levels of separators, laboratories and radars need no headquarters; a separator works on while it grows.
static func free_levels(econ:Dictionary)->bool: return on(econ,"free_levels")
static func no_xp(econ:Dictionary)->bool: return on(econ,"no_xp")

# The level a refusal asks for, 0 when it asks for none: the words differ between the rules.
static func tier_asked(reason:String)->int:
	if reason.begins_with("Нужен T"): return int(reason.trim_prefix("Нужен T"))
	if reason.begins_with("Сначала изучи T"): return int(reason.trim_prefix("Сначала изучи T"))
	return 0
static func tier_words(econ:Dictionary,n:int)->String:
	return "Сначала изучи T%d в лаборатории"%n if lab_tiers(econ) else "Нужен T%d"%n
