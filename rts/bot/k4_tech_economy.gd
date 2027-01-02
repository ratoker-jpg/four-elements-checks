extends RefCounted
# Optional support for the single persistent HARD tech plan. This module has NO strategy of its own.
# It reads a cached goal from Bot.tech_progression and spends neither currency; only the real Order API does.
const R2=preload("res://rts/r2.gd")
const KEY="bot_tech_economy_support"

static func enabled(bot)->bool:
	if bot.level!="hard" or not R2.on(bot.sim.econ): return false
	var q=bot.sim.econ.get("k4",{}).get(KEY,{})
	if not (q is Dictionary and typeof(q.get("on"))==TYPE_BOOL and q.on and q.get("teams") is Array): return false
	var chosen:bool=q.teams.is_empty()        # [] is every seat, as in k4_hard_flags.gd
	for n in q.teams:
		if not (n is int or n is float) or not is_finite(float(n)) or floorf(float(n))!=float(n) or int(n)<0 or int(n)>=bot.sim.sides.size(): return false
		if int(n)==int(bot.team): chosen=true
	return chosen

static func nonnegative(n)->bool: return (n is int or n is float) and is_finite(float(n)) and float(n)>=0.

# The core returns an actual cached quote of the NEXT real step, not a sum of the future build. No call to
# Study.wishes, tier_target, Base.plan, Army.wanted or another policy evaluator is made here.
static func reserve(bot)->Dictionary:
	if not enabled(bot) or not "tech_progression" in bot: return {}
	var core=bot.tech_progression
	if core==null or not core.has_method("economy_reserve"): return {}
	var q=core.economy_reserve()
	if not q is Dictionary or typeof(q.get("active"))!=TYPE_BOOL or not q.active or typeof(q.get("paused"))!=TYPE_BOOL or q.paused: return {}
	for key in ["minerals","elements","energy"]:
		if not nonnegative(q.get(key)): return {}
	if floorf(float(q.energy))!=float(q.energy): return {}
	return {"minerals":float(q.minerals),"elements":float(q.elements),"energy":int(q.energy),"phase":str(q.get("phase",""))}

# Never lock an unrelated currency merely because the goal still lacks the other currency. Recovery of the
# first separator and first pair of collectors is explicitly exempted by the caller, independent of reserve.
static func allows(bot,q:Dictionary,m:float,e:float,energy:=0)->bool:
	if q.is_empty(): return true
	var p=bot.view.purse
	return (m<=0. or p.minerals-m>=q.minerals-.001) and (e<=0. or p.elements-e>=q.elements-.001) and (energy<=0 or p.spare()-energy>=q.energy)

static func pure_batches(dm:float,de:float,m:float,e:float)->float:
	return maxf(dm/m if m>0. else (INF if dm>.001 else 0.),de/e if e>0. else (INF if de>.001 else 0.))

# Relaxed batches to fill BOTH targets using the actual two recipes, not a fixed preference or made-up
# change to ratios. Cost is a continuous lower bound; a mixed solution is possible between the two extremes.
static func batches(dm:float,de:float,a:Dictionary,b:Dictionary)->float:
	var best:=minf(pure_batches(dm,de,a.minerals,a.elements),pure_batches(dm,de,b.minerals,b.elements))
	var det:float=a.minerals*b.elements-a.elements*b.minerals
	if absf(det)>.0001:
		var x:float=(dm*b.elements-b.minerals*de)/det
		var y:float=(a.minerals*de-dm*a.elements)/det
		if x>=0. and y>=0.: best=minf(best,x+y)
	return best

# Respect in-flight batch mode (mode changes affect the NEXT batch). This is only an income forecast,
# not a spending allowance; actual spends always use current purse. Include just already committed own ore.
static func choose_mode(bot,have:Array,q:Dictionary)->int:
	if q.is_empty() or have.is_empty(): return -1
	var p=bot.view.purse
	var econ:Dictionary=bot.sim.econ
	var current:=R2.mode(have[0])
	var pending_m:float=p.part_minerals
	var pending_e:float=p.part_elements
	var portion:float=econ.r2.portion
	if not p.deficit():
		for b in have:
			if not R2.busy(b) or bot.sim.works.tech.refitting(b): continue
			var due:=R2.gives(econ,int(b.job.batch))
			pending_m+=due.minerals*float(b.job.work)/portion
			pending_e+=due.elements*float(b.job.work)/portion
	var dm:=maxf(0.,q.minerals-p.minerals-floorf(pending_m+.000001))
	var de:=maxf(0.,q.elements-p.elements-floorf(pending_e+.000001))
	var a:=R2.gives(econ,0)
	var b:=R2.gives(econ,1)
	var left0:=batches(maxf(0.,dm-a.minerals),maxf(0.,de-a.elements),a,b)
	var left1:=batches(maxf(0.,dm-b.minerals),maxf(0.,de-b.elements),a,b)
	var to:=current
	if left0<left1-.000001: to=0
	elif left1<left0-.000001: to=1
	# When the next unit of either mode is sufficient, keep current mode rather than chattering.
	bot.tell("k4_tech_economy_mode",[q,dm,de,pending_m,pending_e,left0,left1,to])
	return to
