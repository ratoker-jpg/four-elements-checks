extends RefCounted
# Test-only HARD policy: throughput is a forecast, not an extra resource. No game state writes here.
const R2=preload("res://rts/r2.gd")
const TechBudget=preload("res://rts/bot/k4_tech_economy.gd")
const SPAN=60.0
const LEAST=20.0

static func enabled(bot,key:String)->bool:
	if bot.level!="hard" or not R2.on(bot.sim.econ): return false
	var q=bot.sim.econ.get("k4",{}).get(key,{})
	if not (q is Dictionary and typeof(q.get("on"))==TYPE_BOOL and q.on and q.get("teams") is Array): return false
	var selected:bool=q.teams.is_empty()      # [] is every seat, as in k4_hard_flags.gd
	for n in q.teams:
		if not (n is float or n is int) or not is_finite(float(n)) or float(n)!=floorf(float(n)) or int(n)<0 or int(n)>=bot.sim.sides.size(): return false
		if int(n)==int(bot.team): selected=true
	return selected

# Integrate actual worker-seconds so newly queued machines do not dilute the measured per-hauler flow.
static func sample(bot):
	var hist:Array=bot.k4_flow
	var now:float=bot.sim.clock
	var delivered:float=bot.view.purse.brought
	var n:int=bot.view.of("harvester").size()
	if hist and hist[-1][0]==now: return
	var exposure:float=0.0 if hist.is_empty() else hist[-1][2]+(now-float(hist[-1][0]))*int(hist[-1][3])
	hist.append([now,delivered,exposure,n,float(bot.view.purse.stock)])
	while hist.size()>1 and now-float(hist[1][0])>=SPAN: hist.pop_front()

static func per_worker(hist:Array)->float:
	if hist.size()<2 or float(hist[-1][0])-float(hist[0][0])<LEAST: return 0.0
	var exposure:float=float(hist[-1][2])-float(hist[0][2])
	return maxf(0.0,(float(hist[-1][1])-float(hist[0][1]))*60.0/exposure) if exposure>0.0 else 0.0

# Only this side's workforce, queues, sites, separator levels, pace, purse and recent deposits.
# No multiplier for temporary reactor drive: use only sustained capacity when planning a workforce.
static func plan(bot)->Dictionary:
	var v=bot.view
	var p=v.purse
	var t=bot.sim.works.tech
	var econ:Dictionary=bot.sim.econ
	var have:Array=v.done("separator")
	var h:int=v.of("harvester").size()
	var pending:int=bot.base.queued("harvester")
	var unit:=per_worker(bot.k4_flow)
	var running:=0.0
	var future:=0.0
	var boost=null
	var boost_add:=0.0
	var grow=null
	var grow_add:=0.0
	var spare:int=p.spare()
	var protected:=TechBudget.reserve(bot)
	var energy_floor:int=maxi(bot.base.worker_hold,p.energy_of("wasp"))
	if not protected.is_empty(): energy_floor=maxi(energy_floor,int(protected.energy))
	var optional_worker:bool=TechBudget.allows(bot,protected,float(p.price("harvester")),0.,p.energy_of("harvester"))
	var optional_separator:bool=TechBudget.allows(bot,protected,float(p.price("separator")),float(p.elements_of("separator")),p.energy_of("separator"))
	var tier1:=R2.speed(econ,1)
	var planned:int=bot.base.count("separator")-have.size()
	for b in have:
		var lev:=R2.level(b)
		var mode:=clampi(int(b.job.get("pace",0)),-1,1)
		var mul:float=float(t.cfg.pace.speed[mode+1])
		var rate:=R2.speed(econ,lev)*mul
		if t.refitting(b):
			var job:Dictionary=b.job.refit
			future+=R2.speed(econ,int(job.get("level",lev)))*mul
			continue
		running+=rate
		future+=rate
		if mode<1 and t.paced(b) and spare-(t.energy_at(b,1)-t.energy_at(b,mode))>=energy_floor:
			var gain:=R2.speed(econ,lev)*float(t.cfg.pace.speed[2])-rate
			if gain>boost_add:
				boost_add=gain
				boost=b
		var quote:Dictionary=econ.r2.upgrade.get(str(lev+1),{})
		if lev<3 and R2.level_refusal(bot.sim,b)=="" and p.minerals-float(quote.minerals)>=bot.base.saving and TechBudget.allows(bot,protected,float(quote.minerals),float(quote.elements)):
			var gain:float=(R2.speed(econ,lev+1)-R2.speed(econ,lev))*mul
			if gain>grow_add:
				grow_add=gain
				grow=b
	future+=maxi(0,planned)*tier1
	var incoming:float=unit*(h+pending)
	var target:int=mini(int(bot.cfg.harvesters),int(bot.book.styles[bot.style].harvesters))
	var wanted_more:bool=h+pending<target and bot.style=="economy" and (h+pending<2 or optional_worker)
	var forecast:float=incoming+unit if wanted_more else incoming
	var batch:float=econ.r2.portion
	var backlog:bool=p.stock>=batch*2.0
	# Two unloaded holds can look like a backlog for one tick. Require it to survive an entire batch cycle.
	var window:float=60.0*batch/maxf(running,tier1)
	var saw_old:=false
	for point in bot.k4_flow:
		if float(point[0])<bot.sim.clock-window: saw_old=true; continue
		if point.size()<5 or float(point[4])<batch*2.0: backlog=false; break
	backlog=backlog and saw_old
	# A brief delivery gap is not a reason to expand. A persistent heap is actual work even without a fresh arrival.
	var extra:bool=forecast>future+maxf(.01,unit*.5) or backlog
	var action:="hold"
	var need:int=maxi(1,bot.base.count("separator"))
	if extra and planned==0 and not have.any(func(b): return t.refitting(b)):
		if boost!=null and (forecast<=future+boost_add+.01 or not wanted_more and backlog and incoming<=future+boost_add+.01): action="pace"
		elif grow!=null and (forecast<=future+grow_add+.01 or need>=int(econ.r2.bot.separators[clampi(p.tier,1,3)-1])): action="upgrade"
		elif need<int(econ.r2.bot.separators[clampi(p.tier,1,3)-1]) and (have.is_empty() or optional_separator):
			action="separator"
			need+=1
		elif boost!=null: action="pace"
	# Hire for demonstrably usable throughput (full next load or at least half the marginal output).
	# Selected early-army opening keeps the ready gate's next combat order over a speculative third hauler.
	var capacity_ok:bool=unit>0.0 and future-incoming>=unit*.5 and not backlog
	var rush_now:bool=bot.style=="rush" and not v.done("factory").is_empty() and v.of("tank").size()<int(bot.plan("wave"))
	var hire:bool=h+pending<2 or (capacity_ok and not rush_now and optional_worker)
	var result={"workers":h,"pending":pending,"unit":unit,"incoming":incoming,"forecast":forecast,"running":running,
		"future":future,"backlog":backlog,"surplus_tolerance":unit*.5,"stock":float(p.stock),"action":action,"separators":need,"hire":hire,
		"bank_m":float(p.minerals),"bank_e":float(p.elements),"energy_spare":spare,"energy_kept":energy_floor,"gain_pace":boost_add,
		"gain_level":grow_add,"next_worker_cost":float(p.price("harvester")),"planning_more":wanted_more,"reason":"recovery" if h+pending<2 else ("reserve_wave" if rush_now else ("usable_flow" if capacity_ok else "capacity_first")),
		"boost_id":int(boost.id) if boost!=null else -1,"grow_id":int(grow.id) if grow!=null else -1}
	if not protected.is_empty():
		result["technology_reserve"]=protected
		result["optional_worker"]=optional_worker
		result["optional_separator"]=optional_separator
		if capacity_ok and not rush_now and not optional_worker and h+pending>=2: result["reason"]="technology_reserve"
	return result

static func note(bot,topic:String,q:Dictionary):
	bot.tell("k4_"+topic,[q.duplicate()])

static func apply_equipment(bot,q:Dictionary)->bool:
	if q.action!="upgrade": return false
	for b in bot.view.done("separator"):
		if b.id==q.grow_id:
			var protected:=TechBudget.reserve(bot)
			if not protected.is_empty():
				var quote:Dictionary=bot.sim.econ.r2.upgrade.get(str(R2.level(b)+1),{})
				if quote.is_empty() or not TechBudget.allows(bot,protected,float(quote.minerals),float(quote.elements)): return false
			var r:Dictionary=bot.order([b],{"type":"refit"})
			bot.tell("k4_capacity_order",["refit",b.id,r.reason,not r.done.is_empty(),q])
			return not r.done.is_empty()
	return false
