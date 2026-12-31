extends RefCounted
# The bot under economy.r2: as many separators as the raw that comes in asks for, their mode by what it saves for,
# a level up while the heap grows. Kept in the bot (bot.r2), nothing of it without the rules.
const R2=preload("res://rts/r2.gd")
const SPAN=60.             # the raw that comes in is taken over the last minute
const LEAST=20.
const SPARE=60.            # minerals kept over the price of a level

# How many separators are wanted.
static func separators(bot)->int:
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
	if purse.stock>float(econ.r2.portion)*4.: n=maxi(n,have.size()+1)
	var most:int=int(econ.r2.bot.separators[clampi(purse.tier,1,3)-1])
	if not bot.cfg.smart: most=int(bot.cfg.separators)
	return clampi(n,1,most)

# One order at the most; true if it gave one.
static func step(bot)->bool:
	var sim=bot.sim
	if not R2.on(sim.econ): return false
	var purse=bot.view.purse
	bot.heap.append([sim.clock,purse.brought])
	while bot.heap.size()>1 and sim.clock-bot.heap[1][0]>=SPAN: bot.heap.pop_front()
	var have:Array=bot.view.done("separator")
	if have.is_empty(): return false
	var to:=1 if purse.elements<elements_wanted(bot) else 0
	var other:=have.filter(func(b): return R2.mode(b)!=to)
	if other: return not bot.order(other,{"type":"modification","to":to}).done.is_empty()
	# a level while the heap grows, one at a time
	if purse.stock<float(sim.econ.r2.portion)*2. or have.any(func(b): return sim.works.tech.refitting(b)): return false
	var low=null
	for b in have:
		if low==null or R2.level(b)<R2.level(low): low=b
	if R2.level_refusal(sim,low)!="" or purse.minerals<float(sim.econ.r2.upgrade[str(R2.level(low)+1)].minerals)+SPARE: return false
	return not bot.order([low],{"type":"refit"}).done.is_empty()

# Elements the next level of the headquarters and the next study ask for.
static func elements_wanted(bot)->float:
	var sim=bot.sim
	var purse=bot.view.purse
	var want:=0.
	if purse.tier<bot.tier_target() and sim.works.research[bot.team]==null: want+=float(sim.econ.tier.research[str(purse.tier+1)].elements)
	var tech=sim.works.tech
	if not tech.free:
		var line=tech.ordered(bot.team)
		for id in bot.study.wishes():
			if not tech.book.has(id) or tech.known(bot.team,id) or line.has(id): continue
			var it:Dictionary=tech.book[id]
			if it.rival!="" and (tech.known(bot.team,it.rival) or line.has(it.rival)): continue
			if not tech.conditions(bot.team,it,line).is_empty(): continue
			want+=float(it.price.elements)
			break
	if purse.parts_on(): want+=8.      # parts of the next tanks cost elements too
	return maxf(want,bot.late.kept())
