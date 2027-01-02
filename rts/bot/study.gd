extends RefCounted
# The laboratory of the bot: which machines this match will be fought with, what to open for them and when,
# the perks, the levels of the factory, the pairs of the buildings. It asks only tech.gd about its own side.
# Numbers and the lists of machines: bot.json, "study".
const K4Capacity=preload("res://rts/bot/k4_capacity.gd")
const POSTS=["turret","radar","outpost"]
const R2=preload("res://rts/r2.gd")
const K4Progression=preload("res://rts/bot/k4_progression.gd")
const PaidBot=preload("res://rts/bot/paid_mods.gd")
const FactoryTrace=preload("res://rts/bot/factory_trace.gd")
const K4TechPlan=preload("res://rts/bot/k4_tech_plan.gd")
const SRules=preload("res://rts/s_rules.gd")
var bot
var sim
var view
var tech
var cfg:Dictionary
var plan_:Dictionary       # the doctrine of this match
var title=""
var tastes={}              # pair -> which half it will take, drawn once: the style leans one way
var mix_=[]                # what the factories should make now, counted again when something opens
var known=-1
var p17_perk_unknown={}       # first explanatory receipt per candidate/reason
const P17PerkValue=preload("res://rts/bot/p17_perk_value.gd")

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	tech=sim.works.tech
	cfg=bot.book.study
	var list=cfg.doctrines.keys()
	title=list[bot.rng.randi()%list.size()]
	plan_=cfg.doctrines[title]
	for of in cfg.halves:
		# the posts came later: drawn aside, so that the rest of the bot goes on as it did
		tastes[of]=float(hash([bot.rng.seed,of])%1000)/1000. if of in POSTS or of in tech.SECOND or of in tech.THIRD or of in tech.FOURTH else bot.rng.randf()

# The half this style leans to is taken six times out of ten, the other one the rest: neither may be known beforehand.
var told={}                # pair -> half, for series that compare two halves
func half_of(of:String)->String:
	if sim.diagnostic_predicate((told.has(of)),bot.team,"study:33:1"): return sim.diagnostic_choice(told[of],bot.team,"Study.forced_half",{"of":of})
	var q=cfg.halves[of]
	var first:bool=bot.styles[0][1] in q.first_for      # the style it began with: later nearly everybody turns to economy
	var lean=float(cfg.lean)
	var choice=q.pair[0] if (tastes[of]<lean)==first else q.pair[1]
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("research_half_selected",bot.team,"Study.half_of",{"of":of,"choice":choice,"taste":tastes[of],"lean":lean,"first_style":first})
	return choice

# The pairs of brief 102 by what the side has before it now, so that no half is always the one. No dice: with the
# pairs switched off the bot goes on exactly as without them.
func half_now(of:String)->String:
	if sim.diagnostic_predicate((told.has(of)),bot.team,"study:42:1"): return sim.diagnostic_choice(told[of],bot.team,"Study.forced_half",{"of":of})      # a series that compares two halves
	if of=="harvester" and R2.cargo_study_disabled(sim.econ): return sim.diagnostic_choice("harvester_speed",bot.team,"Study.forced_half",{"of":of,"reason":"fixed_cargo"})
	match of:
		# its harvesters have been driven off lately, or the ore by the base is gone and no outpost shortens the road: faster;
		# else carry more, which pays better on a short road
		"harvester": return sim.diagnostic_choice(("harvester_speed" if chased() or (bot.base.count("outpost")<1 and bot.base.posts.far_ore()!=null) else "harvester_cargo"),bot.team,"Study.half_now",{"of":of})
		# it builds far from home: an outpost, or the far ore that asks for one
		"builder": return sim.diagnostic_choice(("builder_floor" if bot.base.count("outpost")>0 or bot.base.posts.far_ore()!=null else "builder_fast"),bot.team,"Study.half_now",{"of":of})
		# elements to spare (a pile, or a separator that cooks more of them): the laboratory is what holds it back
		"laboratory": return sim.diagnostic_choice(("laboratory_fast" if view.purse.elements>=float(cfg.pair_elements) or tech.sides[bot.team].half.get("separator","")=="separator_elements" else "laboratory_cheap"),bot.team,"Study.half_now",{"of":of})
		"reactor": return sim.diagnostic_choice(("reactor_long" if view.done("factory").size()>1 else "reactor_strong"),bot.team,"Study.half_now",{"of":of})
		"shield": return sim.diagnostic_choice(("shield_wide" if view.of("tank").size()>=int(cfg.pair_army) else "shield_hard"),bot.team,"Study.half_now",{"of":of})
	return ""

# One of its harvesters was driven from its ore under fire in the last pair_hit seconds. A hit at the base is not
# that: there is always one by the time the pair is studied.
func chased()->bool:
	var ore=bot.sim.works.deposits
	return ore.feared.get(bot.team,{}).values().any(func(until): return until-ore.FEAR>view.now()-float(cfg.pair_hit))

# ---------- what to make ----------
# The list of the doctrine, as much of it as is open; what is closed gives its share to the light ones of the start.
func mix()->Array:
	var tier:int=view.purse.tier
	var stamp:int=tech.sides[bot.team].done.size()*10+tier
	if sim.diagnostic_predicate((stamp==known),bot.team,"study:66:1"): return mix_
	known=stamp
	mix_=[]
	var missing=0.
	for k in list_of(tier):
		if sim.diagnostic_predicate((tech.closed_kit(bot.team,k[0],k[1])==""),bot.team,"study:71:2"): mix_.append(k)
		else: missing+=float(k[2])
	if sim.diagnostic_predicate((missing>0.),bot.team,"study:73:1"):
		for k in list_of(1)+(list_of(2) if tier>2 else []):
			if sim.diagnostic_predicate((tech.closed_kit(bot.team,k[0],k[1])=="" and not mix_.any(func(q): return q[0]==k[0] and q[1]==k[1])),bot.team,"study:75:3"): mix_.append([k[0],k[1],float(k[2])*missing])
	return mix_
func list_of(tier:int)->Array: return cfg.start if tier<2 else plan_[str(mini(tier,3))]

# ---------- what to study ----------
# In the order of need; the first one that can still be had is what the elements are kept for.
func wishes()->Array:
	var out=[]
	var tier:int=view.purse.tier
	# Profile S: the next T is a study, and it comes before all else when the bot wants it
	if SRules.lab_tiers(sim.econ) and bot.tier_target()>tier: out.append("tier%d"%(tier+1))
	# A turret cannot appear merely because HQ reached tier 3. Propose its own legal lab study under pressure.
	if K4Capacity.enabled(bot,"bot_research_access") and tier>=3 and tech.book.has("open_turret") and not tech.known(bot.team,"open_turret"):
		var contested:bool=bot.war.defended>0.0 and view.now()-bot.war.defended<240.0
		if contested: out.append("open_turret")
	var parts=[]
	for t in [2,3]:
		if sim.diagnostic_predicate((t>tier),bot.team,"study:86:2"): break
		for k in list_of(t):
			for what in [k[1],k[0]]: if sim.diagnostic_predicate((not what in parts and not tech.opened(bot.team,what)),bot.team,"study:88:28"): parts.append(what)
	# so many with every level before anything else
	var first=maxi(0,int(cfg.opens_first)*(tier-1)-(tech.sides[bot.team].open.size()-tech.cfg.open.start.size()))
	for i in mini(first,parts.size()): out.append("open_"+parts[i])
	# under S the first two perks of a workshop go before the paid steps of M, or their turn never comes
	if SRules.on(sim.econ,"perks") and bot.cfg.smart and K4Progression.workshop_policy(bot) and tech.sides[bot.team].done.keys().filter(func(id): return tech.book.get(id,{}).get("kind","")=="perk").size()<2:
		out.append_array(K4Progression.perk_wishes(self).slice(0,1))
	if PaidBot.on(bot): out.append_array(PaidBot.wishes(bot))
	if sim.diagnostic_predicate((bot.cfg.smart),bot.team,"study:92:1"):
		# cheap, needs no refit and pays back at once: right after the first opens, so that it is at work by minute 12
		if sim.diagnostic_predicate((view.of("harvester").size()>0),bot.team,"study:94:2"): out.append(half_now("harvester"))
		out.append("factory_m1")
		if sim.diagnostic_predicate((tier>=3),bot.team,"study:96:2"): out.append("factory_m2")
		if not K4Progression.workshop_policy(bot): out.append_array(perks())
	for i in range(first,parts.size()): out.append("open_"+parts[i])
	if sim.diagnostic_predicate((bot.cfg.smart),bot.team,"study:99:1"):
		if K4Progression.workshop_policy(bot): out.append_array(K4Progression.perk_wishes(self))
		for of in ["separator","factory"]+POSTS: if sim.diagnostic_predicate((view.done(of).size()>0),bot.team,"study:100:43"): out.append(half_of(of))
		if sim.diagnostic_predicate((view.of("builder").size()>0),bot.team,"study:101:2"): out.append(half_now("builder"))
		for of in ["laboratory","reactor","shield"]: if sim.diagnostic_predicate((view.done(of).size()>0),bot.team,"study:102:47"): out.append(half_now(of))
		if not K4Progression.workshop_policy(bot): out.append_array(tech.percents.wishes(bot.team,bot.rng.seed))      # last: nothing else waits for them
	return sim.diagnostic_choice(out,bot.team,"Study.wishes",{"tier":tier})

# The pairs of what it really has on the field, the most of it first.
func perks()->Array:
	var have={}
	for u in view.of("tank"):
		for k in [u.body.hull_type,u.body.turret_type]: have[k]=have.get(k,0)+1
	var list=[]
	for of in cfg.halves:
		if sim.diagnostic_predicate((of in ["separator","factory"]+POSTS or have.get(of,0)<2 or not tech.book.has(cfg.halves[of].pair[0])),bot.team,"study:113:2"): continue
		list.append([-have[of],of])
	list.sort_custom(func(a,b): return a[0]<b[0] or (a[0]==b[0] and a[1]<b[1]))
	return list.map(func(q): return half_of(q[1]))

func step()->bool:
	if sim.diagnostic_predicate((tech.free),bot.team,"study:119:1"): return false
	var labs=view.done("laboratory")
	if sim.diagnostic_predicate((refits()),bot.team,"study:121:1"):
		bot.tell("study",["refit"])
		return true
	if sim.diagnostic_predicate((labs.is_empty()),bot.team,"study:124:1"):
		bot.tell("study",["no_lab"])
		return false
	var idle=labs.filter(func(u): return u.job.queue.is_empty() and (not K4Progression.level_policy(bot) or not tech.refitting(u)))
	if sim.diagnostic_predicate((idle.is_empty()),bot.team,"study:128:1"):
		bot.tell("study",["busy"])
		return false
	var p=view.purse
	# the next level of the headquarters comes first when its time is near
	var kept=0.
	if sim.diagnostic_predicate((not SRules.lab_tiers(sim.econ) and view.hq().alive and p.tier<bot.tier_target() and sim.works.research[bot.team]==null),bot.team,"study:134:1"): kept=float(sim.econ.tier.research[str(p.tier+1)].elements)
	kept+=bot.late.kept()
	var line=tech.ordered(bot.team)
	var wish_list=wishes()
	var goal=""
	if bot.tech_progression!=null:
		goal=bot.tech_progression.study_goal()
		if goal!="":
			wish_list=wish_list.filter(func(id): return id!=goal)
			wish_list.push_front(goal)
	if P17PerkValue.on(bot): wish_list=P17PerkValue.rank(self,wish_list,idle,goal)
	var unlock_flow=K4TechPlan.enabled(bot,"hard_unlock_flow")
	var opens_only=false
	var deferred_saving=0.
	for wish_index in wish_list.size():
		var id=wish_list[wish_index]
		if opens_only and not str(id).begins_with("open_"): continue
		if sim.diagnostic_predicate((not tech.book.has(id) or tech.known(bot.team,id) or line.has(id)),bot.team,"study:138:2"): continue
		var it:Dictionary=tech.book[id]
		if sim.diagnostic_predicate((it.rival!="" and (tech.known(bot.team,it.rival) or line.has(it.rival))),bot.team,"study:140:2"): continue
		var blocks=tech.conditions(bot.team,it,line)
		if sim.diagnostic_predicate((not blocks.is_empty()),bot.team,"study:142:2"):
			if sim.diagnostic_predicate((bot.diagnostic_note.is_valid()),bot.team,"study:143:3"): bot.diagnostic_note.call("study_candidate",["conditions",id,blocks])
			continue
		if sim.diagnostic_predicate((bot.diagnostic_note.is_valid()),bot.team,"study:145:2"): bot.diagnostic_note.call("study_candidate",["allowed",id])
		# what opens a machine never waits for the headquarters: without it the level is of no use
		var keep=kept if it.kind!="open" else 0.
		var lab=K4Progression.taker(self,it,idle) if K4Progression.level_policy(bot) else tech.taker(it,idle)
		var cost:Dictionary=tech.price(lab,it)
		if bot.tech_progression!=null and id!=goal and not bot.tech_progression.allow_spending(float(cost.minerals),float(cost.elements)):
			bot.tech_progression.note("hold_study",{"id":id,"quote":cost})
			continue
		if it.kind=="paid_mod":
			# Optional paid candidates cannot starve the existing tier/building reserve or bypass the real lab.
			var why=tech.can_study(lab,id)
			bot.tell("paid_mods",["study_candidate",id,why,cost,keep,bot.base.saving,p.elements,p.minerals])
			if why!="" or p.elements-keep<cost.elements or p.minerals-cost.minerals<bot.base.saving: continue
		if sim.diagnostic_predicate((p.elements-keep<cost.elements),bot.team,"study:150:2"):
			bot.tell("study",["elements",id,float(cost.elements),keep])
			if unlock_flow and it.kind!="open" and wish_list.slice(wish_index+1).any(func(next): return str(next).begins_with("open_")):
				opens_only=true
				bot.tell("tech_unlock_flow",["defer_elements",id])
				continue
			FactoryTrace.study_block(bot,p,id,it,lab,cost,keep,wish_list,wish_index,line,"elements")
			return false
		if sim.diagnostic_predicate((p.minerals<cost.minerals),bot.team,"study:153:2"):
			if unlock_flow and it.kind!="open" and wish_list.slice(wish_index+1).any(func(next): return str(next).begins_with("open_")):
				opens_only=true
				deferred_saving=maxf(deferred_saving,float(cost.minerals))
				bot.tell("tech_unlock_flow",["defer_minerals",id])
				continue
			bot.base.saving+=float(cost.minerals)
			bot.tell("study",["minerals",id,float(cost.minerals)])
			FactoryTrace.study_block(bot,p,id,it,lab,cost,keep,wish_list,wish_index,line,"minerals")
			return false
		var result:Dictionary=bot.order([lab],{"type":"study","what":id})
		var done:bool=not result.done.is_empty()
		K4Progression.study_result(self,it,result)
		bot.tell("study",["order" if done else "wait",id])
		if not done: FactoryTrace.study_block(bot,p,id,it,lab,cost,keep,wish_list,wish_index,line,"order_refused",result.reason)
		return done
	if deferred_saving>0.: bot.base.saving+=deferred_saving
	bot.tell("study",["nothing"])
	return false

# The studied half into every building of the kind, one at a time, when the money does not hurt.
func refits()->bool:
	if bot.tech_progression!=null and bot.tech_progression.blocks_optional_refits(): return false
	if sim.diagnostic_predicate((not bot.cfg.smart),bot.team,"study:165:1"): return false
	if K4Progression.refit(self): return true
	var r=tech.cfg.pair.refit
	if sim.diagnostic_predicate((view.purse.minerals<float(r.minerals)+float(cfg.refit_spare)),bot.team,"study:167:1"): return false
	# a house being rebuilt stands: one at a time in the whole base, never all of it at once
	if sim.diagnostic_predicate((view.buildings().any(func(u): return tech.refitting(u))),bot.team,"study:169:1"): return false
	for of in ["separator","factory"]+POSTS+["laboratory","reactor","shield"]:
		if sim.diagnostic_predicate((not tech.sides[bot.team].half.has(of)),bot.team,"study:171:2"): continue
		for b in view.done(of):
			# a gun or a shield is not put out of work with the enemy at hand
			if sim.diagnostic_predicate((of in ["turret","shield"] and view.seen.any(func(v): return v.combat() and v.alive and v.pos().distance_to(b.pos())<float(cfg.refit_clear))),bot.team,"study:174:3"): continue
			if sim.diagnostic_predicate((tech.fit(b)=="" and (of!="factory" or b.job.queue.is_empty()) and not (of=="reactor" and sim.works.late.drive.burning(b))),bot.team,"study:175:3"): return not bot.order([b],{"type":"refit"}).done.is_empty()
	return false

# When does it want a laboratory: with the second level, a separator and a factory standing; a beginner thinks of it late.
func wants_lab()->bool:
	if SRules.lab_tiers(sim.econ) and not tech.free and bot.tier_target()>view.purse.tier and not view.done("factory").is_empty() and bot.base.count("laboratory")<1: return true
	if K4Capacity.enabled(bot,"bot_research_access") and view.purse.tier==1:
		if tech.free or int(sim.econ.tier.building.get("laboratory",2))>1 or not bool(sim.econ.get("k4",{}).get("paid_mods",{}).get("on",false)): return false
		if view.done("factory").is_empty() or view.done("separator").is_empty() or bot.base.count("laboratory")>0: return false
		var ours:Array=view.of("tank")
		var need:bool=not ours.is_empty() and (bot.style=="tech" or ours.any(func(u): return u.body.hp<u.body.max_hp))
		bot.tell("k4_lab",["paid_component_access",bot.style,need,ours.size()])
		return need
	return not tech.free and view.purse.tier>=2 and sim.clock>=float(bot.cfg.lab) and view.done("separator").size()>0 and view.done("factory").size()>0 and bot.base.count("laboratory")<1
