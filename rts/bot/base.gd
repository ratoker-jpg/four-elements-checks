extends RefCounted
# The household: workers, energy, what to build next and where, research, and the way out of a dead end.
var bot
var sim
var view
var spots
var posts             # turrets, the radar and the outpost (posts.gd)
var saving=0.             # minerals kept for what must come next
var no_room={}            # type -> time until which it is not tried
var stuck={}              # builder id -> [time the plan was given, its cell]
var energy_hold=0         # energy the army must leave free for a building
var worker_hold=0         # and for the workers that keep the side alive
var picked={}             # type -> cell found, ordered on the next decision
var tried={}              # cell -> plans given for it: a place that keeps coming to nothing is left alone
var stage=""             # what the building of the next thing waits for, for the journal of a match
var sent={}               # site id -> [builders sent to it in vain, since when, how far the walls have got]
var why_=""               # by what next_type() chose last, only told to the window of the developer
const GIVE_UP=4           # after so many goes without a brick laid
const PATIENCE=20.        # and no sooner than this
const HALT=40.            # so long on the way to a site, not getting anywhere and no wall growing: he is stuck
const HEADWAY=8.          # metres that count as getting somewhere: a machine that dithers against a wall stays within them
var going={}              # builder id -> [when he last got somewhere, where he stood, how far the walls were, the site]

const Spots=preload("res://rts/bot/spots.gd")
const P11Expansion=preload("res://rts/bot/p11_expansion.gd")
var expansion=null
const Posts=preload("res://rts/bot/posts.gd")
const K4Capacity=preload("res://rts/bot/k4_capacity.gd")
const R2=preload("res://rts/r2.gd")
const SRules=preload("res://rts/s_rules.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	spots=Spots.new(bot)
	posts=Posts.new(bot)
	if P11Expansion.enabled(bot): expansion=P11Expansion.new()

# Notes about builders that are gone and sites that are built or gone.
func tidy():
	if sim.diagnostic_predicate((stuck or sent or going),bot.team,"base:37:1"):
		var mine:Dictionary=view.mine()
		for id in stuck.keys(): if sim.diagnostic_predicate((not mine.has(id)),bot.team,"base:39:26"): stuck.erase(id)
		for id in going.keys(): if sim.diagnostic_predicate((not mine.has(id)),bot.team,"base:40:26"): going.erase(id)
		for id in sent.keys(): if sim.diagnostic_predicate((not mine.has(id) or mine[id].progress>=1.),bot.team,"base:41:25"): sent.erase(id)
	spots.tidy()

func step():
	if not sim.diagnostic_full.is_valid():
		step_actual()
		return
	var before={"saving":saving,"energy_hold":energy_hold,"worker_hold":worker_hold,"stage":stage,"why":why_,"no_room":no_room.duplicate()}
	step_actual()
	var after={"saving":saving,"energy_hold":energy_hold,"worker_hold":worker_hold,"stage":stage,"why":why_,"no_room":no_room.duplicate()}
	if before!=after: sim.diagnostic_event("base_policy_changed",bot.team,"Base.step",{"before":before,"after":after})

func step_actual():
	tidy()
	saving=0.
	energy_hold=0
	var hq=view.hq()
	if sim.diagnostic_predicate((hq==null or not hq.alive),bot.team,"base:49:1"): return
	if expansion!=null: expansion.assess(bot)
	elif bot.p12_basic!=null: bot.p12_basic.expansion.tend(bot)
	if sim.diagnostic_predicate((no_separator()),bot.team,"base:50:1"): saving+=view.purse.price("separator")
	# before anything else is spent, while there is somebody to dig and somebody to build
	if sim.diagnostic_predicate((no_separator() and roomy("separator") and view.of("builder").size()>0 and view.of("harvester").size()>0),bot.team,"base:52:1"):
		construct()
		return
	if sim.diagnostic_predicate((workers(hq)),bot.team,"base:55:1"): return
	if sim.diagnostic_predicate((research(hq)),bot.team,"base:56:1"): return
	construct()

# economy.r2: without a separator only the trickle of the headquarters comes in, so it is put up before anything else,
# the first one of the match as well as one that was lost.
func no_separator()->bool: return R2.on(sim.econ) and count("separator")==0

# ---------- workers ----------
# Only a factory makes them; they share its line with the tanks.
func queued(kind:String)->int:
	var n=0
	for b in view.buildings(): n+=b.job.queue.filter(func(q): return q.get("kind","")==kind).size()
	return n

# How far from here the nearest deposit with ore left in it is.
func ore_from(p:Vector2)->float:
	var best:=INF
	for d in sim.works.deposits.list:
		if not d.dead: best=minf(best,p.distance_to(d.at))
	return best

func workers(_hq)->bool:
	var p=view.purse
	var builders=view.of("builder").size()+queued("builder")
	var harvesters=view.of("harvester").size()+queued("harvester")
	var local:bool=SRules.local_workers(sim.econ)
	var gates=view.done("hq")+view.done("outpost") if local else view.done("factory")
	var independent:bool=local and bot.level=="hard" and bool(sim.econ.k4.get("worker_queues_v1",{}).get("on",false)) and (sim.econ.k4.worker_queues_v1.get("teams",[]).is_empty() or bot.team in sim.econ.k4.worker_queues_v1.teams)
	if FactoryLevels.on(sim.econ) and not local: gates=gates.filter(func(f): return not FactoryLevels.upgrading(f))
	# nobody digs: the money for a harvester (and for the factory that makes it) is taken back from wherever it went
	if sim.diagnostic_predicate((harvesters==0),bot.team,"base:76:1"):
		var need=p.price("harvester")+(p.price("factory") if count("factory")==0 and not local else 0.)
		if sim.diagnostic_predicate((p.minerals<need and raise_money()),bot.team,"base:78:2"):
			bot.tell("worker",["raise","harvester",need])
			return true
	# tanks share the line and the grid: the energy of the workers that keep the side alive is not theirs
	worker_hold=(maxi(0,2-harvesters)+maxi(0,1-builders))*p.energy_of("harvester")
	energy_hold=worker_hold
	var kind=""
	if sim.diagnostic_predicate((harvesters<1),bot.team,"base:85:1"): kind="harvester"
	elif sim.diagnostic_predicate((builders<1),bot.team,"base:86:1"): kind="builder"
	elif expansion!=null and expansion.wanted_workers(bot,harvesters): kind="harvester"
	elif sim.diagnostic_predicate((harvesters<bot.plan("harvesters")),bot.team,"base:87:1"):
		if K4Capacity.enabled(bot,"bot_capacity"):
			var q:=K4Capacity.plan(bot)
			K4Capacity.note(bot,"worker_forecast",q)
			if q.hire: kind="harvester"
			elif builders<int(bot.cfg.get("builders",1)) and (builders<1 or needs_hand()): kind="builder"
		else: kind="harvester"
	elif sim.diagnostic_predicate((builders<int(bot.cfg.get("builders",1))),bot.team,"base:88:1"): kind="builder"
	elif sim.diagnostic_predicate((builders<2 and needs_hand()),bot.team,"base:89:1"): kind="builder"
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("worker_priority_selected",bot.team,"Base.workers",{"kind":kind,"builders_including_queue":builders,"harvesters_including_queue":harvesters,"energy_hold":worker_hold,"gates":gates.map(func(u): return u.id)})
	if sim.diagnostic_predicate((kind==""),bot.team,"base:90:1"):
		bot.tell("worker",[])
		return false
	# First factory before optional hiring; do not break recovery of the last worker of either kind.
	if independent and harvesters>=1 and builders>=1 and view.done("factory").is_empty():
		bot.tell("worker_queues_v1",["factory_first",kind,builders,harvesters])
		return false
	var price=p.price(kind)
	if bot.tech_progression!=null:
		if not bot.tech_progression.allow_worker(kind,builders,harvesters,price,p.energy_of(kind)):
			bot.tell("tech_plan_hold",["worker",kind,price])
			return false
		if harvesters>=2 and builders>=1:
			var protected:int=bot.tech_progression.protected_gate_id()
			if protected>=0: gates=gates.filter(func(f): return f.id!=protected)
	if sim.diagnostic_predicate((harvesters<2 or builders<1),bot.team,"base:94:1"): saving+=price
	var available=gates.filter(func(g): return g.job.queue.is_empty()) if independent else gates
	if sim.diagnostic_predicate((available.is_empty() or (not independent and queued("harvester")+queued("builder")>0)),bot.team,"base:95:1"):
		if independent: bot.tell("worker_queues_v1",["no_idle_gate",kind,gates.map(func(g): return [g.id,g.job.queue.size()])])
		bot.tell("worker",["no_gate" if gates.is_empty() else "queued",kind])
		return false
	# no energy left for the worker that keeps the side alive: the next power plant comes first
	gates.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
	# Profile S: a harvester is made at the home nearest to ore, the headquarters or an outpost
	if expansion!=null and local:
		var assigned=expansion.local_gate(bot,gates,kind,independent)
		if assigned==null: return false
		gates=[assigned]
	else:
		if independent: gates=available
		if local and kind=="harvester": gates.sort_custom(func(a,b): return ore_from(a.at)<ore_from(b.at))
		if local: gates=[gates[0]]
	var no:String=sim.works.produce.can_worker(bot.team,kind,gates[0])
	if sim.diagnostic_predicate((no!=""),bot.team,"base:101:1"):
		bot.tell("worker",["cant",kind,no])
		return false
	var done:bool=not bot.order(gates,{"type":"train","what":kind}).done.is_empty()
	if independent: bot.tell("worker_queues_v1",["order" if done else "refused",kind,gates[0].id,builders,harvesters,queued("builder"),queued("harvester")])
	bot.tell("worker",["order" if done else "wait",kind])
	return done

# No harvester and no money for one: whatever was paid ahead is taken back.
func raise_money()->bool:
	for b in view.buildings():
		if sim.diagnostic_predicate((b.progress<1.),bot.team,"base:111:2"):
			if sim.diagnostic_predicate((b.kind=="factory" and not SRules.local_workers(sim.econ)),bot.team,"base:112:3"): continue       # the harvester will come out of it
			return not bot.order([b],{"type":"cancel"}).done.is_empty()
		if sim.diagnostic_predicate((b.job.queue.size()>0 and not b.job.queue.any(func(q): return q.get("kind","")=="harvester" or q.get("rescue",false))),bot.team,"base:114:2"):
			return not bot.order([b],{"type":"cancel"}).done.is_empty()
	var hq=view.hq()
	if sim.diagnostic_predicate((sim.works.research[bot.team]!=null and hq.job.queue.is_empty()),bot.team,"base:117:1"): return not bot.order([hq],{"type":"cancel"}).done.is_empty()
	return false

# ---------- research ----------
func research(hq)->bool:
	# Profile S: T2 and T3 are studied in the laboratory (study.gd); the levels of the headquarters are left to the player
	if SRules.lab_tiers(sim.econ): return false
	var p=view.purse
	var target:int=bot.tier_target()
	if bot.tech_progression!=null: bot.tech_progression.consider_hq(target)
	if sim.diagnostic_predicate((p.tier>=target or sim.works.research[bot.team]!=null),bot.team,"base:123:1"):
		bot.tell("tier",[])
		return false
	if bot.tech_progression!=null and not bot.tech_progression.allow_hq():
		bot.tell("tech_plan_hold",["hq",target,bot.tech_progression.economy_reserve()])
		return false
	if sim.diagnostic_predicate((view.done("separator").is_empty()),bot.team,"base:126:1"):
		bot.tell("tier",["no_separator"])
		return false
	if sim.diagnostic_predicate((bot.t2_held()),bot.team,"base:129:1"):
		bot.tell("tier",["held"])
		return false
	if sim.diagnostic_predicate((view.of("tank").size()<3 and view.foe_tanks().size()>0 and not bot.t2_due()),bot.team,"base:132:1"):
		bot.tell("tier",["threat"])
		return false
	var r=sim.econ.tier.research[str(p.tier+1)]
	var no:String=sim.works.produce.can_research(bot.team)
	if sim.diagnostic_predicate((no==""),bot.team,"base:137:1"):
		bot.tell("tier",["order",p.tier+1])
		return not bot.order([hq],{"type":"research"}).done.is_empty()
	if sim.diagnostic_predicate((p.elements>=float(r.elements)*.7),bot.team,"base:140:1"): saving+=float(r.minerals)
	bot.tell("tier",["wait",p.tier+1,float(r.minerals),float(r.elements),no])
	return false

# ---------- buildings ----------
func plans(type:String)->int: return sim.works.build.plans.filter(func(q): return q.team==bot.team and q.type==type).size()
func count(type:String)->int: return view.of(type).size()+plans(type)
# Energy there will be when everything begun is finished.
func supply_coming()->int:
	var n=plans("powerplant")+view.of("powerplant").filter(func(u): return u.progress<1.).size()
	return mini(view.purse.cap(),view.purse.supply()+n*int(sim.econ.energy.plant))

# Minerals have been piling up for a while and every gate has work: one more factory, then the pile is watched anew.
# At the end of long matches a bot of two gates sat on two or three thousand. bot.json, "hoard"; a beginner has none of it.
# "duel" is for matches of two sides: between four the bigger armies only made it harder to finish anybody (48 matches
# with it and without, 24.12), and two against two counts as four.
var rich_since=INF
func hoards()->bool: return switched(bot.cfg.hoard.on)
func switched(value)->bool: return str(value)=="true" or str(value)=="duel" and sim.sides.size()==2

# The grid is full below the ceiling of the level, there is money, and the only builder is at another site or on its way
# to one: four fifths of the time without energy went so (journals of 24.12). A second pair of hands. bot.json, "hand".
func needs_hand()->bool:
	var q=bot.cfg.hand
	var p=view.purse
	if sim.diagnostic_predicate((not switched(q.on) or p.tier<2 or p.minerals<float(q.minerals)),bot.team,"base:165:1"): return false
	return p.supply()<p.cap() and p.spare()<int(q.spare) and view.of("builder").all(func(u): return u.order.type=="build")

func needs_gate()->bool:
	var q=bot.cfg.hoard
	if sim.diagnostic_predicate((not hoards() or view.purse.minerals<float(q.minerals)),bot.team,"base:170:1"):
		rich_since=INF
		return false
	rich_since=minf(rich_since,sim.clock)
	var gates=view.done("factory")
	var n=count("factory")
	if sim.diagnostic_predicate((view.purse.tier<2 or n!=gates.size() or n<bot.plan("factories") or n>=int(q.gates)),bot.team,"base:176:1"): return false
	if sim.diagnostic_predicate((view.now()<no_room.get("factory",0.)),bot.team,"base:177:1"): return false      # nowhere to put it: the rest of the building goes on
	return sim.clock-rich_since>=float(q.seconds) and gates.all(func(u): return not u.job.queue.is_empty())

func roomy(type:String)->bool: return view.now()>=no_room.get(type,0.)

# The same type back, with the reason kept for the window of the developer.
func pick_(type:String,why:String)->String:
	why_=why
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("build_priority_selected",bot.team,"Base.pick_",{"building":type,"reason":why,"energy_hold":energy_hold,"worker_hold":worker_hold,"saving":saving})
	return type
# P12: one HQ, T1 production only. Use existing legal construction, capacity, worker and pacing paths.
func p12_rush_type()->String:
	var p=view.purse
	var coming=supply_coming()
	var spare:int=coming-p.used()
	if count("separator")==0:
		if spare>=p.energy_of("separator"): return pick_("separator","p12_initial_separator")
		if coming<p.cap(): return pick_("powerplant","p12_separator_grid")
		return pick_("","p12_grid_cap")
	if count("factory")==0:
		if spare>=p.energy_of("factory")+p.energy_of("wasp"): return pick_("factory","p12_first_paid_gate")
		if coming<p.cap(): return pick_("powerplant","p12_factory_grid")
		return pick_("","p12_grid_cap")
	# One extra tank of available supply before waiting for a deficit; no blank overbuilt grid.
	if coming<mini(p.cap(),p.used()+maxi(6,p.energy_of("hornet")*2)):
		return pick_("powerplant","p12_army_grid")
	var ready=view.done("factory")
	var made:int=sim.works.stats[bot.team].tanks
	# Add capacity only after actual T1 production, with money for a following cheap T1 tank.
	var keep:float=p.tank_price("wasp","smoky")
	if bot.p12_adaptive!=null and (bot.p12_basic==null or not bot.p12_basic.weak() and expansion==null) and bot.p12_adaptive.can_expand(bot,keep): return pick_("outpost","p12_adaptive_expansion")
	if made>=2 and count("separator")<bot.plan("separators") and p.minerals>=p.price("separator")+keep and spare>=p.energy_of("separator"):
		return pick_("separator","p12_real_capacity")
	if count("factory")<2 and count("factory")==ready.size() and ready.size()>0 and ready.all(func(f): return f.job.queue.size()>=int(bot.cfg.queue)) and p.minerals>=p.price("factory")+keep and spare>=p.energy_of("factory"):
		return pick_("factory","p12_queued_gate_capacity")
	return pick_("","p12_all_remaining_for_T1")

func next_type()->String:
	if bot.p12_rush_active or bot.p12_basic!=null and bot.p12_basic.weak() and not bot.p12_basic.short(): return p12_rush_type()
	var p=view.purse
	var coming=supply_coming()
	if sim.diagnostic_predicate((no_separator() and roomy("separator")),bot.team,"base:189:1"):
		if sim.diagnostic_predicate((coming-p.used()>=p.energy_of("separator")),bot.team,"base:190:2"): return pick_("separator","none")
		if sim.diagnostic_predicate((coming<p.cap()),bot.team,"base:191:2"): return pick_("powerplant","for_separator")
		energy_hold=maxi(energy_hold,p.energy_of("separator"))
	if expansion!=null and not no_separator() and view.of("harvester").size()>0:
		if expansion.selected_kind=="powerplant": return pick_("powerplant","p11_grid_forecast")
		if expansion.selected_kind=="outpost" and count("powerplant")>0: return pick_("outpost","p11_base")
		if expansion.sep_needed(bot): return pick_("separator","p11_base_capacity")
	# nobody digs and no factory: it comes before everything else
	if sim.diagnostic_predicate((not SRules.local_workers(sim.econ) and view.of("harvester").is_empty() and count("factory")<1 and coming-p.used()>=p.energy_of("factory")),bot.team,"base:194:1"): return pick_("factory","no_digger")
	# the factory fits into the headquarters' own energy: with it first the workers come a minute sooner
	if count("factory")<1 and K4Capacity.enabled(bot,"bot_opening"):
		# Compare the first usable gate, not an empty factory. All costs come from the live profile.
		var gift:Array=sim.traits.of_team[bot.team].get("gift",[]) if not sim.traits.gifted.has(bot.team) else []
		var gifted_energy:int=p.energy_of(str(gift[0])) if gift.size()>0 else 0
		var rush:bool=bot.style=="rush" or (gift.size()>0 and bot.style!="economy")
		var worker_start:bool=false
		if not rush and bot.style=="economy" and K4Capacity.enabled(bot,"bot_capacity") and not SRules.local_workers(sim.econ):
			var q:=K4Capacity.plan(bot)
			worker_start=q.hire and int(q.workers)+int(q.pending)<bot.plan("harvesters") and p.minerals>=p.price("factory")+p.price("harvester")
		var want:String="wasp" if rush else "harvester"
		var need:int=p.energy_of("factory")+gifted_energy+p.energy_of(want)
		bot.tell("k4_opening",[bot.style,want,need,coming-p.used(),gifted_energy])
		if (rush or worker_start) and coming-p.used()>=need: return pick_("factory","gate_with_paid_unit")
		if count("powerplant")<1 and coming<p.cap(): return pick_("powerplant","grid_or_growth")
	elif sim.diagnostic_predicate((count("factory")<1 and bot.cfg.opening[0]=="factory" and coming-p.used()>=p.energy_of("factory")),bot.team,"base:196:1"): return pick_("factory","opening")
	if sim.diagnostic_predicate((count("powerplant")<1),bot.team,"base:197:1"): return pick_("powerplant","first_plant")
	for type in bot.cfg.opening:
		if sim.diagnostic_predicate((count(type)>0),bot.team,"base:199:2"): continue
		# without room for it in the grid a power plant comes first
		if sim.diagnostic_predicate((coming-p.used()>=p.energy_of(type)),bot.team,"base:201:2"): return pick_(type,"opening")
		if sim.diagnostic_predicate((coming<p.cap()),bot.team,"base:202:2"): return pick_("powerplant","for_"+type)
		energy_hold=maxi(energy_hold,p.energy_of(type))
		return pick_("","cap_"+type)
	if bot.tech_progression!=null:
		var goal:String=bot.tech_progression.build_goal()
		if goal!="" and count(goal)<1 and roomy(goal):
			var need:int=p.energy_of(goal)
			if coming-p.used()-worker_hold>=need: return pick_(goal,"tech_plan")
			if coming<p.cap(): return pick_("powerplant","tech_plan_energy")
	# a turret, the radar or an outpost when there is a reason (posts.gd): ahead of the plants the army keeps asking for,
	# or its turn would not come until the grid is at its ceiling. The radar is no such hurry: not ahead of a laboratory
	var post:String=posts.wanted()
	if bot.p12_basic!=null and post=="outpost": post="" # one expansion controller
	# a type there was no room for a moment ago is passed by: it must not stand in the way of the others
	if sim.diagnostic_predicate((post=="radar" and roomy("laboratory") and bot.study.wants_lab()),bot.team,"base:209:1"): post=""
	if sim.diagnostic_predicate((post!=""),bot.team,"base:210:1"):
		var need:int=p.energy_of(post)
		energy_hold=maxi(energy_hold,need)      # the army leaves it room
		if sim.diagnostic_predicate((need==0 or coming-p.used()-worker_hold>=need),bot.team,"base:213:2"): return pick_(post,"post")
		if sim.diagnostic_predicate((coming<p.cap()),bot.team,"base:214:2"): return pick_("powerplant","for_"+post)
	var after:String=bot.late.wants()
	# a building of T3 that takes no energy (the reactor) does not wait for the plants: the army asks for them without end
	if sim.diagnostic_predicate((after!="" and p.energy_of(after)==0),bot.team,"base:217:1"): return pick_(after,"late")
	if sim.diagnostic_predicate((coming<mini(p.cap(),p.used()+int(bot.cfg.get("ahead",6)))),bot.team,"base:218:1"): return pick_("powerplant","ahead")
	var wants=[]
	if sim.diagnostic_predicate((bot.study.wants_lab()),bot.team,"base:220:1"): wants.append("laboratory")
	if sim.diagnostic_predicate((after!=""),bot.team,"base:221:1"): wants.append(after)
	var made:int=sim.works.stats[bot.team].tanks
	if sim.diagnostic_predicate((count("separator")<bot.plan("separators") and made>=2),bot.team,"base:223:1"): wants.append("separator")
	if sim.diagnostic_predicate((count("factory")<bot.plan("factories") and (count("separator")>=(mini(2,bot.plan("separators")) if R2.on(sim.econ) else 2) or p.minerals>150.)),bot.team,"base:224:1"): wants.append("factory")
	# money piles up: more gates to spend it
	if sim.diagnostic_predicate((p.minerals>float(bot.cfg.get("spill",300.)) and count("factory")<int(bot.cfg.factories) and p.cap()-p.used()>=int(bot.cfg.get("spill_room",-999))),bot.team,"base:226:1"): wants.append("factory")
	if sim.diagnostic_predicate((needs_gate()),bot.team,"base:227:1"): wants.append("factory")
	for type in wants:
		if sim.diagnostic_predicate((not roomy(type)),bot.team,"base:229:2"): continue
		var need:int=p.energy_of(type)
		if sim.diagnostic_predicate((coming-p.used()-worker_hold>=need),bot.team,"base:231:2"): return pick_(type,"extra")      # an extra building never takes a worker's place
		if sim.diagnostic_predicate((coming<p.cap()),bot.team,"base:232:2"): return pick_("powerplant","for_"+type)
		# at the ceiling of the level: the machines to come leave room for another separator
		if sim.diagnostic_predicate((type=="separator"),bot.team,"base:234:2"): energy_hold=maxi(energy_hold,need)
	# room up to the ceiling of the level while there is money to fill it
	if sim.diagnostic_predicate((coming<mini(p.cap(),p.used()+(12 if p.minerals<250. or not bot.cfg.smart else 60))),bot.team,"base:236:1"): return pick_("powerplant","room")
	return pick_("","nothing")

func free_builder():
	for u in view.of("builder"):
		if sim.diagnostic_predicate((u.order.type!="build"),bot.team,"base:241:2"): return u
		# sent to walls that stand already, he may drive at a shut way for ever: nothing else tells the bot, which asks
		# only idle builders. He is taken off, and resume() sends him anew or gives the site up
		if sim.diagnostic_predicate((u.order.has("target") and halted(u)),bot.team,"base:244:2"):
			var site=u.order.target
			if sim.diagnostic_predicate((bot.order([u],{"type":"stop"}).done),bot.team,"base:246:3"):
				var q:Array=sent.get(site.id,[0,view.now(),site.progress])
				q[0]+=1          # a go in vain, the same as those resume() counts
				sent[site.id]=q
				going.erase(u.id)
		# somebody stands on the place and the walls never went up: give the plan up
		# or cannot find the way there: that place is not asked for again
		if sim.diagnostic_predicate((u.order.has("plan") and stuck.has(u.id) and bot.view.now()-stuck[u.id][0]>40.),bot.team,"base:253:2"):
			if sim.diagnostic_predicate((bot.order([u],{"type":"stop"}).done),bot.team,"base:254:3"):
				spots.bad[stuck[u.id][1]]=true
				stuck.erase(u.id)
	return null

func halted(u)->bool:
	var site=u.order.target
	var q=going.get(u.id)
	if sim.diagnostic_predicate((q==null or q[3]!=site or site.progress>q[2]+.001 or u.pos().distance_to(q[1])>HEADWAY),bot.team,"base:262:1"):
		going[u.id]=[view.now(),u.pos(),site.progress,site]
		return false
	return view.now()-q[0]>HALT

# A site nobody can drive up to takes every order and grows by nothing: it is cancelled for the refund and the
# household goes on, elsewhere.
func resume(builder,site):
	var q:Array=sent.get(site.id,[0,view.now(),-1.])
	if sim.diagnostic_predicate((site.progress>q[2]+.001),bot.team,"base:271:1"): q=[0,view.now(),site.progress]
	sent[site.id]=q
	if sim.diagnostic_predicate((q[0]>=GIVE_UP and view.now()-q[1]>=PATIENCE),bot.team,"base:273:1"):
		var cell:Vector2i=sim.works.build.cell_of(site.at)
		if sim.diagnostic_predicate((bot.order([site],{"type":"cancel"}).done.is_empty()),bot.team,"base:275:2"): return
		spots.bad[cell]=true
		sent.erase(site.id)
	elif sim.diagnostic_predicate((not bot.order([builder],{"type":"build","target":site}).done.is_empty()),bot.team,"base:278:1"): q[0]+=1

# Under S the ground round the headquarters fills up by the twentieth minute, and then no plant goes up and the factories
# stand for want of energy. A plant or a separator that found no place is looked for round the outposts in turn.
const ANY_BASE=["powerplant","separator"]
var full_here={}          # type -> searches that ended with no place
func other_base(type:String,near:Vector2)->Vector2:
	var n:int=full_here.get(type,0)
	if n==0 or not SRules.lab_tiers(sim.econ): return near
	var posts:Array=view.done("outpost")
	var i:=(n-1)%(posts.size()+1)
	return posts[i].at if i<posts.size() else near

func construct():
	var builder=free_builder()
	# a started site without a builder is finished first
	for b in view.buildings():
		if sim.diagnostic_predicate((b.progress<1. and builder!=null and not view.of("builder").any(func(u): return u.order.get("target")==b or u.queue.any(func(o): return o.get("target")==b))),bot.team,"base:284:2"):
			resume(builder,b)
			stage="site"
			bot.tell("build",["site",b.kind])
			return
	var type=next_type()
	stage="nothing" if type=="" else "no_room "+type
	if sim.diagnostic_predicate((type=="" or bot.view.now()<no_room.get(type,0.)),bot.team,"base:291:1"):
		bot.tell("build",["nothing" if type=="" else "no_room",type,why_])
		return
	var p=view.purse
	var price=p.price(type)
	if bot.tech_progression!=null and not bot.tech_progression.allow_build(type,price,p.elements_of(type),p.energy_of(type)):
		bot.tell("tech_plan_hold",["build",type,price,bot.tech_progression.economy_reserve()])
		return
	saving+=price
	stage="builder" if view.of("builder").size()>0 else "no_builder"
	if sim.diagnostic_predicate((builder==null),bot.team,"base:298:1"):
		bot.tell("build",[stage,type,why_,price])
		return
	stage="price "+type
	if sim.diagnostic_predicate((p.shortage(price,p.elements_of(type))!="" or p.no_energy(p.energy_of(type))!=""),bot.team,"base:302:1"):
		bot.tell("build",["price",type,why_,price,p.elements_of(type),p.energy_of(type)])
		return
	stage="place "+type
	bot.tell("build",["place",type,why_,price])
	# looking for a place and ordering it are both heavy: never in one frame
	if sim.diagnostic_predicate((not picked.has(type)),bot.team,"base:308:1"):
		var near:Vector2=bot.late.anchor() if type=="reactor" else posts.anchor(type)
		if expansion!=null: near=expansion.anchor(bot,type,near)
		if type=="outpost" and bot.p12_adaptive!=null and (bot.p12_basic==null or expansion==null): near=bot.p12_adaptive.anchor(bot,near)
		near=other_base(type,near)
		var found=spots.find(type,near)
		if sim.diagnostic_predicate((found==null),bot.team,"base:310:2"): return
		if sim.diagnostic_predicate((found==Vector2i(-999,-999)),bot.team,"base:311:2"):
			no_room[type]=view.now()+30.
			if type in ANY_BASE: full_here[type]=full_here.get(type,0)+1
		else: picked[type]=found
		return
	var cell:Vector2i=picked[type]
	if type=="outpost" and bot.p12_adaptive!=null and (bot.p12_basic==null or expansion==null) and not bot.p12_adaptive.legal_site(bot,sim.works.build.centre(cell)):
		picked.erase(type)
		return
	if expansion!=null and type=="outpost" and why_=="p11_base" and (expansion.destination==null or sim.works.build.centre(cell).distance_to(expansion.destination.at)>26. or not expansion.home_safe(bot)):
		picked.erase(type)
		return
	if type=="turret" and posts.turret_support.active() and not posts.turret_support.site(sim.works.build.centre(cell)):
		picked.erase(type)
		bot.tell("t3_turret",["stale_site"])
		return
	if sim.diagnostic_predicate((not bot.may()),bot.team,"base:315:1"): return
	picked.erase(type)
	var result=bot.order([builder],{"type":"build","what":type,"cell":cell})
	if type=="workshop": preload("res://rts/bot/k4_progression.gd").workshop_result(bot,result,why_)
	bot.tell("build",["order" if result.done else "refused",type,why_,price,result.reason])
	if sim.diagnostic_predicate((result.done),bot.team,"base:319:1"):
		stuck[builder.id]=[view.now(),cell]
		if sim.diagnostic_predicate((type=="factory"),bot.team,"base:321:2"): rich_since=INF
		tried[cell]=tried.get(cell,0)+1
		if sim.diagnostic_predicate((tried[cell]>=3),bot.team,"base:323:2"):
			spots.bad[cell]=true
			tried.erase(cell)
	elif sim.diagnostic_predicate((result.reason!=""),bot.team,"base:326:1"): spots.bad[cell]=true
