extends RefCounted
const FactoryLevels=preload("res://rts/factory_levels.gd")
const PaidBot=preload("res://rts/bot/paid_mods.gd")
const FactoryTrace=preload("res://rts/bot/factory_trace.gd")
# The factories: what to assemble, where the new machines gather, and the levels earned in battle.
const K4Capacity=preload("res://rts/bot/k4_capacity.gd")
const SRules=preload("res://rts/s_rules.gd")
var bot
var sim
var view
var upgraded=0.
var ordered=-99.
# what to make: study.gd, as far as it is open

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view

# The role furthest behind its share; a support machine only when there is somebody to heal.
func wanted()->Array:
	var have={}
	var total=0
	for u in view.of("tank"):
		have[u.type()]=have.get(u.type(),0)+1
		total+=1
	for f in view.done("factory"):
		for q in f.job.queue:
			if sim.diagnostic_predicate((q.has("kind")),bot.team,"army:24:3"): continue        # a worker stands in the same line
			var key=q.hull+"/"+q.gun
			have[key]=have.get(key,0)+1
			total+=1
	var list=[]
	for k in bot.study.mix():
		if sim.diagnostic_predicate((k[1]=="isida" and total<5),bot.team,"army:30:2"): continue
		list.append([k[2]*(total+1)-have.get(k[0]+"/"+k[1],0),k])
	list.sort_custom(func(a,b): return a[0]>b[0])
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("army_composition_ranked",bot.team,"Army.wanted",{"current_and_queued":have,"total":total,"ranked_candidates":list})
	var order_=list.map(func(q): return q[1])
	# Deliberate first support offer only if legal, affordable, and no existing/ordered healer.
	if K4Capacity.enabled(bot,"bot_field_support") and view.purse.tier==1:
		var ours:Array=view.of("tank")
		var medics:=0
		for k in have:
			if str(k).ends_with("/isida"): medics+=int(have[k])
		var hurt:=ours.filter(func(u): return u.body.hp<u.body.max_hp and u.body.turret_type!="isida")
		if medics==0 and ours.size()>=2 and (hurt.size()>0 or (bot.style=="tech" and ours.size()>=3)):
			var can:bool=view.done("factory").any(func(b): return sim.works.produce.can_tank(bot.team,"hornet","isida",b)=="")
			bot.tell("k4_support",["heal_target" if hurt else "preserve_army",hurt.map(func(u): return u.id),can])
			if can: order_.push_front(["hornet","isida",0.])
	return order_

# Only to let a bot exercise the new building rule. No new expansion/defence strategy.
# A legal, affordable upgrade of the single highest gate; stop filling that gate until its present queue drains.
func upgrade_gate():
	if bot.p12_basic!=null and bot.p12_basic.weak():return null
	if bot.tech_progression!=null: return bot.tech_progression.factory_candidate()
	if not FactoryLevels.on(sim.econ):
		FactoryTrace.candidate(bot,"rule_off")
		return null
	if not sim.econ.k4.factory_levels.bot_upgrade:
		FactoryTrace.candidate(bot,"bot_upgrade_off")
		return null
	var p=view.purse
	if p.tier<2:
		FactoryTrace.candidate(bot,"hq_below_T2",p)
		return null
	var own_count:int=view.of("tank").size()
	if own_count<3:
		FactoryTrace.candidate(bot,"fewer_than_three_tanks",p,own_count)
		return null
	var gates=view.done("factory")
	if gates.is_empty():
		FactoryTrace.candidate(bot,"no_finished_factory",p,own_count,gates)
		return null
	if gates.any(func(f): return FactoryLevels.upgrading(f)):
		FactoryTrace.candidate(bot,"one_factory_level_in_progress",p,own_count,gates)
		return null
	gates.sort_custom(func(a,b): return FactoryLevels.level(a)>FactoryLevels.level(b) or (FactoryLevels.level(a)==FactoryLevels.level(b) and a.id<b.id))
	var f=gates[0]
	if FactoryLevels.level(f)>=p.tier:
		FactoryTrace.candidate(bot,"highest_already_at_hq_tier",p,own_count,gates,f)
		return null
	if sim.works.tech.refitting(f):
		FactoryTrace.candidate(bot,"highest_other_refit",p,own_count,gates,f)
		return null
	var why=FactoryLevels.refusal(sim,f)
	if why!="" and why!="Сначала закончите очередь":
		FactoryTrace.candidate(bot,FactoryTrace.refusal_class(why),p,own_count,gates,f,why)
		return null
	var q=FactoryLevels.quote(sim,f)
	if q.is_empty():
		FactoryTrace.candidate(bot,"empty_level_quote",p,own_count,gates,f,why,q)
		return null
	var shortage: String=p.shortage(float(q.minerals),float(q.elements))
	if shortage!="":
		FactoryTrace.candidate(bot,FactoryTrace.refusal_class(shortage),p,own_count,gates,f,why,q,shortage)
		return null
	if p.minerals-float(q.minerals)<maxf(bot.base.saving,tier_price()):
		FactoryTrace.candidate(bot,"mineral_reserve",p,own_count,gates,f,why,q,shortage)
		return null
	FactoryTrace.candidate(bot,"candidate_ready" if why=="" else "candidate_wait_queue",p,own_count,gates,f,why,q,shortage)
	return f

# Under S, once T3 is studied, the first machine of T3 is saved up for: otherwise the steps of M on the cheaper ones eat
# every element and a cheaper machine takes every hundred of minerals. [] when there is nothing to save for.
func first_t3(kinds:Array)->Array:
	var p=view.purse
	if not SRules.lab_tiers(sim.econ) or p.tier<3 or view.of("tank").size()<6: return []
	if view.of("tank").any(func(u): return p.tank_tier(u.body.hull_type,u.body.turret_type)>=3): return []
	for f in view.done("factory"):
		if f.job.queue.any(func(q): return q.has("hull") and q.has("gun") and p.tank_tier(q.hull,q.gun)>=3): return []
	var out:Array=[]
	for k in kinds:
		if p.tank_tier(k[0],k[1])<3: continue
		if out.is_empty() or p.tank_elements(k[0],k[1])<p.tank_elements(out[0],out[1]) or (p.tank_elements(k[0],k[1])==p.tank_elements(out[0],out[1]) and p.tank_price(k[0],k[1])<p.tank_price(out[0],out[1])): out=k
	return out

# Under S the next T is a study of the laboratory: with an army on the field its minerals are put aside, or it never starts
# (the study asks for them only in the turns its laboratory stands idle, and a machine takes every hundred before that).
func tier_price()->float:
	var p=view.purse
	if not SRules.lab_tiers(sim.econ) or p.tier>=bot.tier_target() or sim.works.research[bot.team]!=null or view.done("laboratory").is_empty() or view.of("tank").size()<8: return 0.
	var q:Dictionary=sim.econ.tier.research[str(p.tier+1)]
	return float(q.minerals) if p.elements>=float(q.elements) else 0.

func produce()->bool:
	var p=view.purse
	var gather=bot.war.gather_point()
	for f in view.done("factory"):
		var distance:float=f.job.rally.distance_to(gather)
		if sim.diagnostic_predicate((distance>1.),bot.team,"army:39:2"):
			if FactoryTrace.active(bot): FactoryTrace.early(bot,"rally_first",p,{"factory":FactoryTrace.gate(f),"distance":distance,"requested_rally":gather})
			return not bot.order([f],{"type":"rally","point":gather}).done.is_empty()
	# the easy one leaves its gates standing between machines, as a beginner does
	var deficit:bool=p.deficit()
	var pause_blocked:bool=false
	if not deficit: pause_blocked=view.now()-ordered<float(bot.cfg.pause)
	if sim.diagnostic_predicate((deficit or pause_blocked),bot.team,"army:41:1"):
		if sim.diagnostic_predicate((p.deficit()),bot.team,"army:42:2"): bot.tell("make",["deficit"])
		if FactoryTrace.active(bot): FactoryTrace.early(bot,"energy_deficit" if deficit else "production_pause",p,{"deficit":deficit,"pause_evaluated":not deficit,"pause_blocked":pause_blocked if not deficit else null})
		return false
	var grow=upgrade_gate()
	if grow!=null:
		var why=FactoryLevels.refusal(sim,grow)
		if bot.tech_progression!=null: bot.tech_progression.note("factory_attempt",{"factory":grow.id,"actual_refusal":why})
		if why=="": return not bot.order([grow],{"type":"factory_level"}).done.is_empty()
	var finished=view.done("factory")
	var list=finished.filter(func(u): return u.job.queue.size()<int(bot.cfg.queue) and (not FactoryLevels.on(sim.econ) or (u!=grow and not FactoryLevels.upgrading(u))))
	if sim.diagnostic_predicate((list.is_empty()),bot.team,"army:45:1"):
		bot.tell("make",["no_gate" if view.done("factory").is_empty() else "queue"])
		return false
	list.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
	# with a few machines at home the next building or research may be saved for
	var reserve=bot.base.saving if view.of("tank").size()>=3 or bot.base.no_separator() else 0.
	if bot.base.expansion!=null: reserve=maxf(reserve,bot.base.expansion.booked)
	reserve=maxf(reserve,tier_price())
	var kinds=wanted()
	if bot.tech_progression!=null:
		var goal:Array=bot.tech_progression.production_goal()
		if not goal.is_empty():
			kinds=kinds.filter(func(k): return k[0]!=goal[0] or k[1]!=goal[1])
			kinds.push_front(goal)
	if bot.p12_basic!=null and bot.p12_basic.needs_scout(bot):
		kinds=kinds.filter(func(k):return k[0]!="wasp" or k[1]!="smoky")
		kinds.push_front(["wasp","smoky",0.])
	var saved:Array=[] if bot.p12_basic!=null and bot.p12_basic.weak() else first_t3(kinds)
	var held:float=p.tank_elements(saved[0],saved[1]) if saved else 0.      # elements kept for it
	if saved and p.elements>=held:
		# its elements are there: it goes first, and the minerals are waited for
		var can:String=sim.works.produce.can_tank(bot.team,saved[0],saved[1],list[0])
		var cost:float=sim.works.produce.tank_offer(list[0],saved[0],saved[1]).minerals
		if p.minerals-cost<reserve or can=="":
			if p.minerals-cost<reserve:
				bot.tell("make",["saving_for_t3",saved[0],saved[1],cost,reserve])
				return false
			ordered=view.now()
			var done:bool=not bot.order([list[0]],{"type":"produce","hull":saved[0],"gun":saved[1]}).done.is_empty()
			bot.tell("make",["order" if done else "wait",saved[0],saved[1]])
			return done
	var gates=list
	if FactoryLevels.on(sim.econ):
		for k in bot.study.list_of(1):
			if not kinds.any(func(a): return a[0]==k[0] and a[1]==k[1]): kinds.append(k)
	for i in kinds.size():
		var k=kinds[i]
		var tech_goal:bool=bot.tech_progression!=null and bot.tech_progression.is_goal_kit(k)
		if FactoryLevels.on(sim.econ):
			var checked=[]
			var observe=FactoryTrace.active(bot)
			list=gates.filter(func(f):
				var need:int=p.tank_tier(k[0],k[1])
				var no=FactoryLevels.can_make(f,need)
				if observe: checked.append({"factory":f.id,"level":int(f.job.get("level",1)),"required_tier":need,"actual_refusal":no})
				return no=="")
			if list.is_empty():
				if observe: FactoryTrace.filtered(bot,p,k,checked,finished,grow)
				continue
		if sim.diagnostic_predicate((view.of("tank").size()>=4 and p.spare()-p.energy_of(k[0])<bot.base.energy_hold),bot.team,"army:54:2"):
			bot.tell("make",["energy",k[0],k[1]])
			return false
		if PaidBot.on(bot):
			var keep=0.
			if view.of("tank").size()>=6 and p.tier<bot.tier_target() and sim.works.research[bot.team]==null: keep=float(sim.econ.tier.research[str(p.tier+1)].elements)
			var budget=maxf(0.,p.elements-keep-(held if p.tank_tier(k[0],k[1])<3 else 0.))
			if bot.tech_progression!=null and not tech_goal: budget=minf(budget,bot.tech_progression.remaining_elements_for_optional())
			var q=PaidBot.new_kit(bot,k[0],k[1],budget,list[0])
			if q.is_empty():
				bot.tell("paid_mods",["make_no_affordable_kit",k[0],k[1],p.elements,keep])
				continue
			var no=sim.works.produce.can_tank(bot.team,k[0],k[1],list[0],q.hull_mod,q.gun_mod)
			bot.tell("paid_mods",["make_candidate",list[0].id,k[0],k[1],q.hull_mod,q.gun_mod,q.minerals,q.elements,no,reserve,keep])
			if no=="":
				if bot.tech_progression!=null and not tech_goal and not bot.tech_progression.allow_spending(float(q.minerals),float(q.elements),p.energy_of(k[0])):
					bot.tech_progression.note("hold_kit",{"kit":k,"minerals":q.minerals,"elements":q.elements,"gate":list[0].id})
					continue
				if p.minerals-q.minerals<reserve:
					bot.tell("make",["reserve",k[0],k[1],q.minerals,reserve])
					return false
				ordered=view.now()
				var done:bool=not bot.order([list[0]],{"type":"produce","hull":k[0],"gun":k[1],"hull_mod":q.hull_mod,"gun_mod":q.gun_mod}).done.is_empty()
				bot.tell("make",["order" if done else "wait",k[0],k[1],q.hull_mod,q.gun_mod])
				if done and tech_goal: bot.tech_progression.accepted_kit(list[0],k)
				return done
			if p.minerals<q.minerals and p.minerals<60.:
				bot.tell("make",["short",k[0],k[1],q.minerals])
				return false
			continue
		# parts that cost elements: with an army at home the elements of the next level are not spent on them
		var el:float=p.tank_elements(k[0],k[1])
		if sim.diagnostic_predicate((el>0. and view.of("tank").size()>=6 and p.tier<bot.tier_target() and sim.works.research[bot.team]==null and p.elements-el<float(sim.econ.tier.research[str(p.tier+1)].elements)),bot.team,"army:59:2"):
			if sim.diagnostic_predicate((bot.diagnostic_note.is_valid()),bot.team,"army:60:3"): bot.diagnostic_note.call("make_candidate",["elements_kept_for_tier",k[0],k[1],list[0].id,el])
			continue
		var no:String=sim.works.produce.can_tank(bot.team,k[0],k[1],list[0])
		if sim.diagnostic_predicate((bot.diagnostic_note.is_valid()),bot.team,"army:63:2"): bot.diagnostic_note.call("make_candidate",[no if no!="" else "allowed",k[0],k[1],list[0].id])
		if sim.diagnostic_predicate((no==""),bot.team,"army:64:2"):
			var cost:float=sim.works.produce.tank_offer(list[0],k[0],k[1]).minerals
			if bot.tech_progression!=null and not tech_goal and not bot.tech_progression.allow_spending(cost,el,p.energy_of(k[0])):
				bot.tech_progression.note("hold_kit",{"kit":k,"minerals":cost,"elements":el,"gate":list[0].id})
				continue
			if sim.diagnostic_predicate((p.minerals-cost<reserve),bot.team,"army:66:3"):
				bot.tell("make",["reserve",k[0],k[1],cost,reserve])
				return false
			ordered=view.now()
			var done:bool=not bot.order([list[0]],{"type":"produce","hull":k[0],"gun":k[1]}).done.is_empty()
			bot.tell("make",["order" if done else "wait",k[0],k[1]])
			if done and tech_goal: bot.tech_progression.accepted_kit(list[0],k)
			return done
		# short of money: wait for the one that is needed, unless plenty lies about
		var price:float=sim.works.produce.tank_offer(list[0],k[0],k[1]).minerals
		if sim.diagnostic_predicate((p.minerals<price and p.minerals<60.),bot.team,"army:75:2"):
			bot.tell("make",["short",k[0],k[1],price])
			return false
	bot.tell("make",["cant"])
	return false

func upgrades()->bool:
	if sim.diagnostic_predicate((view.now()-upgraded<float(bot.cfg.upgrade_every)),bot.team,"army:82:1"): return false
	if PaidBot.on(bot):
		var p=view.purse
		var keep=0.
		if view.of("tank").size()>=6 and p.tier<bot.tier_target() and sim.works.research[bot.team]==null: keep=float(sim.econ.tier.research[str(p.tier+1)].elements)
		var saved:Array=first_t3(bot.study.mix())
		if saved: keep+=p.tank_elements(saved[0],saved[1])
		var budget=maxf(0.,p.elements-keep)
		if bot.tech_progression!=null: budget=minf(budget,bot.tech_progression.remaining_elements_for_optional())
		var q=PaidBot.retrofit(bot,budget)
		if q.is_empty(): return false
		upgraded=view.now()
		return not bot.order([q.unit],{"type":"upgrade","part":q.part}).done.is_empty()
	# one machine at a time: a new model is built on the spot, several at once would stall the frame
	for u in view.of("tank"):
		if sim.diagnostic_predicate((sim.works.pending(u)<=0),bot.team,"army:85:2"): continue
		var gun=u.body.turret_mod<=u.body.hull_mod and u.body.turret_mod<3
		upgraded=view.now()
		return not bot.order([u],{"type":"upgrade","part":"gun" if gun else "hull"}).done.is_empty()
	return false
