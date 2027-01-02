extends RefCounted
# Optional hard-only K4 late progression. Decisions use the bot's own view/purse/studies, never
# the unfiltered enemy list. Mechanic flags remain independent. Orders still use bot.order/Orders.issue.
const Economy=preload("res://rts/economy.gd")
const Levels=preload("res://rts/k4_building_levels.gd")
const SRules=preload("res://rts/s_rules.gd")

static func on(bot)->bool: return bot.level=="hard" and bool(bot.sim.econ.get("k4",{}).get("hard_progression",{}).get("on",false))
static func cfg(bot)->Dictionary: return bot.sim.econ.k4.hard_progression
static func workshop_policy(bot)->bool: return on(bot) and Economy.workshop_perks_on(bot.sim.econ)
# The tier from which a workshop and perks are worth a thought: under S they open at T2, before that at T3.
static func from_tier(bot)->int: return int(SRules.cfg(bot.sim.econ,"perks").get("tier",2)) if SRules.on(bot.sim.econ,"perks") else 3
static func level_policy(bot)->bool:
	return on(bot) and (Levels.on(bot.sim.econ,"radar") or Levels.on(bot.sim.econ,"laboratory"))
static func mark(bot,topic:String,word:String,data:Array=[]):
	bot.tell(topic,[word]+data)
	# Keep a bounded first occurrence per reason/result in the game's normal per-side journal.
	bot.sim.works.log_once(bot.team,topic+" "+word)
static func local_threat(bot,at:Vector2)->bool:
	var clear:=float(bot.study.cfg.refit_clear)
	return bot.view.foe_tanks().any(func(t): return t.alive and t.pos().distance_to(at)<clear)
static func stable(bot)->bool:
	return not bot.view.purse.deficit() and not bot.view.done("factory").is_empty() and not bot.view.done("separator").is_empty()
static func reserve(bot)->float:
	var amount:=maxf(float(bot.base.saving),float(bot.study.cfg.refit_spare))
	var p=bot.view.purse
	if p.tier<bot.tier_target() and bot.sim.works.research[bot.team]==null:
		amount=maxf(amount,float(bot.sim.econ.tier.research[str(p.tier+1)].minerals))
	return amount
static func counts(study)->Dictionary:
	# Active parts are the main evidence of usefulness. Already paid factory kits are secondary.
	var have={}
	for u in study.view.of("tank"):
		for of in [u.body.hull_type,u.body.turret_type]:
			if not have.has(of): have[of]={"active":0,"queued":0}
			have[of].active+=1
	for f in study.view.done("factory"):
		for q in f.job.queue:
			if not q.has("hull") or not q.has("gun"): continue
			for of in [q.hull,q.gun]:
				if not have.has(of): have[of]={"active":0,"queued":0}
				have[of].queued+=1
	return have
# Choose one meaningful candidate per currently used part, sorted by realised usage.
# Existing half_of maintains the doctrine's choice between the two real perks; the built-in
# percentage choice is used only for the same useful part after its paid perk.
static func opportunities(study,require_workshop:=true)->Array:
	var bot=study.bot
	if not workshop_policy(bot) or study.view.purse.tier<from_tier(bot) or study.tech.free: return []
	if require_workshop and bot.view.done("workshop").is_empty(): return []
	var tech=study.tech
	var have:=counts(study)
	var line:Dictionary=tech.ordered(bot.team)
	var perc:Array=tech.percents.wishes(bot.team,bot.rng.seed)
	var list=[]
	for part in have:
		var n:Dictionary=have[part]
		if n.active<int(cfg(bot).get("part_min",2)) or not tech.opened(bot.team,part): continue
		var candidate=""
		if study.cfg.halves.has(part):
			var offer:String=study.half_of(part)
			var options:Array=study.cfg.halves[part].pair
			# A chosen/queued half excludes its rival; never ask for a different half.
			if not options.any(func(id): return tech.known(bot.team,id) or line.has(id)):
				if tech.book.has(offer) and tech.book[offer].kind=="perk": candidate=offer
		if candidate=="":
			for id in perc:
				if tech.book.has(id) and tech.book[id].of==part: candidate=id; break
		if candidate=="" or line.has(candidate) or tech.known(bot.team,candidate): continue
		var it:Dictionary=tech.book[candidate]
		var need:Array=tech.conditions(bot.team,it,line)
		if not require_workshop: need=need.filter(func(q): return q.what!="workshop")
		if need.is_empty(): list.append({"id":candidate,"part":part,"active":n.active,"queued":n.queued,"score":2*n.active+n.queued})
	list.sort_custom(func(a,b): return a.score>b.score or (a.score==b.score and a.id<b.id))
	return list
static func perk_wishes(study)->Array:
	if not workshop_policy(study.bot): return []
	var bot=study.bot
	var home=bot.view.hq()
	if not stable(bot) or home==null or local_threat(bot,home.at):
		mark(bot,"k4_perks","hold_economy_or_threat")
		return []
	var candidates:=opportunities(study)
	if candidates.is_empty(): mark(bot,"k4_perks","no_useful_ready_part")
	else: mark(bot,"k4_perks","useful",[candidates[0].id,candidates[0].active,candidates[0].queued])
	return candidates.map(func(q): return q.id)
static func want_workshop(bot)->bool:
	if not workshop_policy(bot): return false
	var p=bot.view.purse
	var home=bot.view.hq()
	if p.tier<from_tier(bot) or bot.base.count("workshop")>0:
		mark(bot,"k4_workshop","tier_or_existing")
		return false
	if not stable(bot) or bot.view.done("laboratory").is_empty() or home==null:
		mark(bot,"k4_workshop","missing_economy_or_lab")
		return false
	if local_threat(bot,home.at):
		mark(bot,"k4_workshop","defend_first")
		return false
	if bot.view.of("tank").size()<int(bot.book.late.veterans):
		mark(bot,"k4_workshop","too_few_tanks")
		return false
	var q:=opportunities(bot.study,false)
	if q.is_empty():
		mark(bot,"k4_workshop","no_useful_part")
		return false
	# Keep one existing reserve for essential purchases; no repeated expensive tech with a weak base. Under S the reserve holds
	# the price of the next T, which a bot that builds tanks never has on top: the build planner saves up for the workshop itself.
	if not SRules.on(bot.sim.econ,"perks") and p.minerals-p.price("workshop")<reserve(bot):
		mark(bot,"k4_workshop","reserve",[p.minerals,p.price("workshop"),reserve(bot)])
		return false
	# The real build planner handles elements/energy/site. Reserve its normal E price when wanted.
	mark(bot,"k4_workshop","want",[q[0].id,q[0].active,q[0].queued,p.elements_of("workshop")])
	return true
static func workshop_result(bot,result:Dictionary,why:String):
	if workshop_policy(bot):
		mark(bot,"k4_workshop_order","accepted" if result.done else "refused",[why,result.reason])
static func study_result(study,it:Dictionary,result:Dictionary):
	if workshop_policy(study.bot) and it.kind in ["perk","percent"]:
		mark(study.bot,"k4_perk_order","accepted" if result.done else "refused",[it.id,result.reason])
# Return the admissible future research work, independent of paid-M policy. Paid jobs already in
# the laboratory count, but this helper does not request, price, or install a paid modification.
static func research_work(study)->float:
	var tech=study.tech
	var total:=0.
	var line:Dictionary=tech.ordered(study.bot.team)
	for b in study.view.done("laboratory"):
		for q in b.job.queue: total+=float(q.left)
	var n=0
	var seen={}
	for id in study.wishes():
		if seen.has(id) or not tech.book.has(id) or tech.known(study.bot.team,id) or line.has(id): continue
		seen[id]=true
		var it:Dictionary=tech.book[id]
		if not tech.conditions(study.bot.team,it,line).is_empty(): continue
		if it.rival!="" and tech.known(study.bot.team,it.rival): continue
		total+=float(it.time)
		n+=1
		if n>=int(cfg(study.bot).get("project_studies",5)): break
	return total
static func lab_utility(study,b,quote:Dictionary,work:float)->float:
	var econ:Dictionary=study.sim.econ
	var n:=Levels.level(econ,b)
	var have:=Levels.multiplier(econ,b)
	var next:=Levels.at(econ,"laboratory",n+1)
	# Upgrade only when current work plus a bounded queue of realistically available studies
	# can repay the downtime. No arbitrary minute or unconditional upgrade.
	if next<=have: return -INF
	return work/maxf(1.,float(study.view.done("laboratory").size()))*(1./have-1./next)-float(quote.time)
static func radar_utility(study,b)->String:
	var bot=study.bot
	var econ:Dictionary=study.sim.econ
	var n:=Levels.level(econ,b)
	var ratio:=Levels.at(econ,"radar",n+1)/Levels.multiplier(econ,b)
	if ratio<=1.: return ""
	var ring:float=study.sim.posts.ring(b)
	for g in study.view.ghosts.values():    # recent observations, never hidden enemy state
		if g.kind!="tank": continue
		var d:float=b.at.distance_to(g.pos)
		if d>ring and d<=ring*ratio: return "known_annulus"
	var sight:float=study.sim.day.day_range(b)
	# A relevant direction, not random unexplored map edges: public enemy start marks.
	# Ask only about the explored area between us and those known starts.
	for start in study.view.starts():
		var d:float=b.at.distance_to(start.pos)
		if d<=sight: continue
		var p:Vector2=b.at+b.at.direction_to(start.pos)*minf(d,sight*(1.+ratio)*.5)
		if not study.view.explored(p): return "unexplored_approach"
	return ""
static func refit(study)->bool:
	var bot=study.bot
	if not level_policy(bot): return false
	if not stable(bot) or study.view.buildings().any(func(u): return study.tech.refitting(u)):
		mark(bot,"k4_level","hold_economy_or_other_refit")
		return false
	var p=study.view.purse
	var econ:Dictionary=study.sim.econ
	var options=[]
	var work:=research_work(study) if Levels.on(econ,"laboratory") else 0.
	for kind in ["radar","laboratory"]:
		if not Levels.on(econ,kind): continue
		for b in study.view.done(kind):
			var n:=Levels.level(econ,b)
			if n>=3 or p.tier<n+1: continue
			if local_threat(bot,b.at): continue
			var q:=Levels.quote(econ,b)
			if q.is_empty() or Levels.refusal(study.sim,b)!="" or p.minerals-float(q.minerals)<reserve(bot): continue
			if kind=="radar":
				var why:=radar_utility(study,b)
				if why!="": options.append({"u":b,"reason":why,"score":100000. if why=="known_annulus" else 1.,"from":n})
			else:
				var gain:=lab_utility(study,b,q,work)
				if gain>0.:
					# Prefer a productive lead lab; when multiple are idle/working, an idle one
					# avoids halting a paid research in flight for comparable payoff.
					options.append({"u":b,"reason":"research_payback","score":2.+gain+(1. if b.job.queue.is_empty() else 0.),"from":n})
	if options.is_empty():
		mark(bot,"k4_level","no_safe_useful_upgrade",[work,reserve(bot)])
		return false
	options.sort_custom(func(a,b): return a.score>b.score or (a.score==b.score and a.u.id<b.u.id))
	var best:Dictionary=options[0]
	var result:Dictionary=bot.order([best.u],{"type":"refit"})
	mark(bot,"k4_level_order","accepted" if result.done else "refused",[best.u.kind,best.u.id,best.from,best.from+1,best.reason,result.reason])
	return not result.done.is_empty()
static func taker(study,it:Dictionary,idle:Array):
	# Only for regular Hard study orders through the real tech API. Preserve canonical cheapest
	# order first, then prefer the actual faster ready lab if costs are tied.
	var old=study.tech.taker(it,idle)
	if old==null or not on(study.bot) or not Levels.on(study.sim.econ,"laboratory"): return old
	var best=old
	for b in idle:
		if study.tech.refitting(b): continue
		var a:Dictionary=study.tech.price(b,it)
		var c:Dictionary=study.tech.price(best,it)
		if a.elements==c.elements and a.minerals==c.minerals and (study.tech.refitting(best) or study.tech.study_speed(b)>study.tech.study_speed(best)):
			best=b
	return best
