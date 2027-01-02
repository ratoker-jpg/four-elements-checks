extends RefCounted
# Optional K4 individual lab/radar levels. Their two old perk halves are not part of this mode.
# All costs/times/multipliers here come from explicit candidate configuration in economy.k4.
const Economy=preload("res://rts/economy.gd")
const SRules=preload("res://rts/s_rules.gd")

static func on(econ:Dictionary,kind:String)->bool:
	return kind in ["radar","laboratory"] and bool(config(econ,kind).get("on",false))
static func config(econ:Dictionary,kind:String)->Dictionary:
	return econ.get("k4",{}).get("radar_levels" if kind=="radar" else "lab_levels",{})
static func base(econ:Dictionary,kind:String)->int: return int(config(econ,kind).get("base_tier",2 if kind=="radar" else 1))
static func level(econ:Dictionary,b)->int: return int(b.job.get("level",base(econ,b.kind)))
# The number the player reads. A radar begins at 2 in the book, T2 was asked for it once; under S the T has nothing to do with
# it, and a new radar is of the first level like any other house.
static func told(econ:Dictionary,kind:String,n:int)->int: return n-base(econ,kind)+1 if SRules.free_levels(econ) else n
static func multiplier(econ:Dictionary,b)->float:
	return at(econ,b.kind,level(econ,b)) if on(econ,b.kind) else 1.
static func at(econ:Dictionary,kind:String,n:int)->float:
	return float(config(econ,kind).multipliers[clampi(n,1,3)-1])
static func max_radius_multiplier(econ:Dictionary)->float:
	return float(config(econ,"radar").multipliers.max()) if on(econ,"radar") else 1.
static func quote(econ:Dictionary,b)->Dictionary:
	return config(econ,b.kind).upgrade.get(str(level(econ,b)+1),{})
static func refusal(sim,b)->String:
	if not on(sim.econ,b.kind): return "Такого улучшения нет"
	if not b.alive or b.progress<1.: return "Ещё строится"
	if b.job.get("refit")!=null: return "Уже улучшается"
	var n:=level(sim.econ,b)+1
	if n>3: return "Это уже T3"
	if n>Economy.top(sim.econ): return Economy.LATER
	var purse=sim.purses[b.team]
	if purse.tier<n and not SRules.free_levels(sim.econ): return "Нужен T%d"%n
	var q:=quote(sim.econ,b)
	if q.is_empty(): return "Цена улучшения не задана"
	return purse.shortage(float(q.minerals),float(q.elements))
static func order(sim,b)->String:
	var why:=refusal(sim,b)
	if why!="": return why
	var q:=quote(sim.econ,b)
	# Pay exactly once on acceptance. The existing generic level rebuild and cancel consume this record.
	if not sim.purses[b.team].pay(float(q.minerals),float(q.elements)): return "Не хватает ресурсов"
	b.job.refit={"id":"level","level":level(sim.econ,b)+1,"left":float(q.time),"time":float(q.time),"minerals":float(q.minerals),"elements":float(q.elements)}
	if "diagnostic_full" in sim and sim.diagnostic_full.is_valid(): sim.diagnostic_event("k4_refit_enqueued",b.team,"K4Levels.order",{"building":b.id,"kind":b.kind,"refit":b.job.refit})
	return ""
static func facts(sim,b)->Dictionary:
	var n:=level(sim.econ,b)
	var out={"tier":n,"multiplier":multiplier(sim.econ,b),"next":min(n+1,3),"refitting":b.job.get("refit")!=null}
	if n<3: out.quote=quote(sim.econ,b)
	if out.refitting:
		out.left=float(b.job.refit.left)
	return out
