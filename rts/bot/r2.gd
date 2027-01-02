extends RefCounted
# The bot under economy.r2: as many separators as the raw that comes in asks for, their mode by what it saves for,
# a level up while the heap grows. Kept in the bot (bot.r2), nothing of it without the rules.
const K4Capacity=preload("res://rts/bot/k4_capacity.gd")
const TechBudget=preload("res://rts/bot/k4_tech_economy.gd")
const R2=preload("res://rts/r2.gd")
const SPAN=60.             # the raw that comes in is taken over the last minute
const LEAST=20.
const SPARE=60.            # minerals kept over the price of a level

# How many separators are wanted.
static func separators(bot)->int:
	if K4Capacity.enabled(bot,"bot_capacity"): return int(K4Capacity.plan(bot).separators)
	var sim=bot.sim
	var purse=bot.view.purse
	var econ:Dictionary=sim.econ
	var seen:Array=bot.heap
	var rate:float=(purse.brought-seen[0][1])/maxf(LEAST,sim.clock-seen[0][0])*60. if seen else 0.
	var have:Array=bot.view.done("separator")
	# what the standing ones take in by their levels and pace; what is missing is covered by new ones of T1
	var can:=0.
	for b in have: can+=R2.speed(econ,R2.level(b))*sim.works.tech.speed(b)
	var n:int=have.size()+ceili(maxf(0.,rate-can)/R2.speed(econ,1))
	if bot.sim.diagnostic_predicate((purse.stock>float(econ.r2.portion)*4.),bot.team,"r2:21:1"): n=maxi(n,have.size()+1)
	var most:int=int(econ.r2.bot.separators[clampi(purse.tier,1,3)-1])
	if bot.sim.diagnostic_predicate((not bot.cfg.smart),bot.team,"r2:23:1"): most=int(bot.cfg.separators)
	var choice=clampi(n,1,most)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("separator_count_selected",bot.team,"R2Bot.separators",{"result":choice,"raw_per_min":rate,"capacity_per_min":can,"current_count":have.size(),"stock":purse.stock,"before_cap":n,"cap":most})
	return choice

# One order at the most; true if it gave one.
static func step(bot)->bool:
	var sim=bot.sim
	if bot.sim.diagnostic_predicate((not R2.on(sim.econ)),bot.team,"r2:29:1"): return false
	var purse=bot.view.purse
	bot.heap.append([sim.clock,purse.brought])
	while bot.sim.diagnostic_predicate((bot.heap.size()>1 and sim.clock-bot.heap[1][0]>=SPAN),bot.team,"r2:32:1"): bot.heap.pop_front()
	var k4:=K4Capacity.enabled(bot,"bot_capacity")
	if k4: K4Capacity.sample(bot)
	var have:Array=bot.view.done("separator")
	if bot.sim.diagnostic_predicate((have.is_empty()),bot.team,"r2:34:1"): return false
	var protected:=TechBudget.reserve(bot)
	var to:=TechBudget.choose_mode(bot,have,protected)
	if to<0: to=1 if purse.elements<elements_wanted(bot) else 0
	var other:=have.filter(func(b): return R2.mode(b)!=to)
	if bot.sim.diagnostic_predicate((other),bot.team,"r2:37:1"): return not bot.order(other,{"type":"modification","to":to}).done.is_empty()
	if bot.p12_basic!=null and bot.p12_basic.weak():return false # mode switching above remains available, no optional refit spending
	if k4:
		var q:=K4Capacity.plan(bot)
		K4Capacity.note(bot,"capacity",q)
		return K4Capacity.apply_equipment(bot,q)
	# a level while the heap grows, one at a time
	if bot.sim.diagnostic_predicate((purse.stock<float(sim.econ.r2.portion)*2. or have.any(func(b): return sim.works.tech.refitting(b))),bot.team,"r2:39:1"): return false
	var low=null
	for b in have:
		if bot.sim.diagnostic_predicate((low==null or R2.level(b)<R2.level(low)),bot.team,"r2:42:2"): low=b
	if bot.sim.diagnostic_predicate((R2.level_refusal(sim,low)!="" or purse.minerals<float(sim.econ.r2.upgrade[str(R2.level(low)+1)].minerals)+SPARE),bot.team,"r2:43:1"): return false
	if not protected.is_empty():
		var cost:Dictionary=sim.econ.r2.upgrade[str(R2.level(low)+1)]
		if not TechBudget.allows(bot,protected,float(cost.minerals),float(cost.elements)): return false
	return not bot.order([low],{"type":"refit"}).done.is_empty()

# Only read the already selected offer. Use the same own-lab selection and quote as the paid research order;
# without a lab Tech.asked still applies the current headquarters catch-up discount. No second Army.wanted draw.
static func study_elements(bot,tech,it:Dictionary)->float:
	if it.kind=="paid_mod" and K4Capacity.enabled(bot,"bot_capacity"):
		return float(tech.asked(it,tech.labs(bot.team),bot.team).elements)
	return float(it.price.elements)

# Elements the next level of the headquarters and the next study ask for.
static func elements_wanted(bot)->float:
	if bot.p12_rush_active or bot.p12_basic!=null and bot.p12_basic.weak(): return 8. # paid parts only, no research savings
	var sim=bot.sim
	var purse=bot.view.purse
	var want:=0.
	if bot.sim.diagnostic_predicate((purse.tier<bot.tier_target() and sim.works.research[bot.team]==null),bot.team,"r2:51:1"): want+=float(sim.econ.tier.research[str(purse.tier+1)].elements)
	var tech=sim.works.tech
	if bot.sim.diagnostic_predicate((not tech.free),bot.team,"r2:53:1"):
		var line=tech.ordered(bot.team)
		for id in bot.study.wishes():
			if bot.sim.diagnostic_predicate((not tech.book.has(id) or tech.known(bot.team,id) or line.has(id)),bot.team,"r2:56:3"): continue
			var it:Dictionary=tech.book[id]
			if bot.sim.diagnostic_predicate((it.rival!="" and (tech.known(bot.team,it.rival) or line.has(it.rival))),bot.team,"r2:58:3"): continue
			if bot.sim.diagnostic_predicate((not tech.conditions(bot.team,it,line).is_empty()),bot.team,"r2:59:3"): continue
			want+=study_elements(bot,tech,it)
			break
	if bot.sim.diagnostic_predicate((purse.parts_on()),bot.team,"r2:62:1"): want+=8.      # parts of the next tanks cost elements too
	var choice=maxf(want,bot.late.kept())
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("elements_reserve_selected",bot.team,"R2Bot.elements_wanted",{"next_need":want,"reserve":choice})
	return choice
