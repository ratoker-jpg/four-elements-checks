extends RefCounted
# Optional S Hard research ordering only. Ratios are nominal game-stat capacity, NOT predicted damage,
# survival, income or wins. Count current/paid-queued units plus at most one independently chosen
# currently legal & affordable prospective kit. No hidden observations or future income assumed.
const Flags=preload("res://rts/bot/k4_hard_flags.gd")
const S=preload("res://rts/s_rules.gd")
const Progress=preload("res://rts/bot/k4_progression.gd")
const M=preload("res://rts/paid_mods.gd")
const Q=preload("res://rts/paid_mod_quotes.gd")
const HP=preload("res://rts/hull_hp.gd")
const HORIZON=600.
static func on(bot)->bool:
	return S.on(bot.sim.econ,"perks") and M.on(bot.sim.econ) and Flags.active(bot.sim.econ,"perk_value_v1",bot.level,bot.team,bot.sim.sides.size())
static func optional(tech,id)->bool:
	return tech.book.has(id) and tech.book[id].kind in ["perk","percent","paid_mod"]
static func unknown(study,id:String,reason:String):
	var key=id+"/"+reason
	if study.p17_perk_unknown.has(key): return
	study.p17_perk_unknown[key]=true
	study.bot.tell("perk_value_v1_unknown",["не понимаю",id,reason])
	study.sim.works.log_once(study.bot.team,"perk_value_v1 не понимаю "+id+" "+reason)
static func part(it:Dictionary)->String:
	return "hull" if it.section=="hulls" else "gun"
static func ratio(a:float,b:float)->float:
	return clampf(b/a-1.,-1.,1.) if a>0. else -1.
static func damage(a:Dictionary)->float:
	if a.has("damage_min") and a.has("damage_max"): return (float(a.damage_min)+float(a.damage_max))*.5
	return float(a.get("damage_per_sec",a.get("damage_per_shot",0.)))
static func raw_gun(id:String,lev:int)->Dictionary:
	return Tank.rules.types[id].levels[lev]
static func gain(study,it:Dictionary,lev:int)->Dictionary:
	var g:Dictionary=it.gives
	var id:String=it.of
	var kind:String=part(it)
	if it.kind=="paid_mod":
		if lev!=int(it.stage)-1: return {"ok":true,"value":0.}
		if kind=="hull":
			return {"ok":true,"value":ratio(HP.full(study.sim.hulls,id,lev),HP.full(study.sim.hulls,id,it.stage))}
		var a=raw_gun(id,lev)
		var b=raw_gun(id,it.stage)
		var d=ratio(damage(a),damage(b))
		if id=="isida": d=minf(d,ratio(float(a.heal_per_sec),float(b.heal_per_sec)))
		return {"ok":true,"value":d} if d>=0. else {"ok":false,"reason":"no_positive_primary_M_stat"}
	if it.kind=="percent":
		# Only one direct stat and no competing negative/conditional effects; do not score a mixed
		# effect as if all of its benefit were unconditional.
		if g.size()==1:
			if g.has("hp") or g.has("damage") or g.has("speed") or g.has("turret") or g.has("turn") or g.has("recharge"):
				return {"ok":true,"value":clampf(float(g.values()[0]),0.,1.)}
			if g.has("reload") and id in ["smoky","railgun","thunder","twins"]:
				var a=raw_gun(id,lev)
				var factor=1.+float(g.reload)
				if factor>0.:
					if id=="railgun":
						var delay=float(a.shot_delay)
						if study.tech.sides[study.bot.team].half.get(id,"")=="railgun_quick":
							delay*=1.+float(study.tech.book.railgun_quick.gives.charge)
						return {"ok":true,"value":ratio(float(a.charge)*factor+delay,float(a.charge)+delay)}
					return {"ok":true,"value":ratio(factor,1.)}
		return {"ok":false,"reason":"mixed_or_contextual_percent_effect"}
	match it.id:
		"smoky_reload": return {"ok":true,"value":ratio(1.+float(g.reload),1.)}
		"railgun_quick":
			var a=raw_gun(id,lev)
			return {"ok":true,"value":ratio(float(a.charge)+float(a.shot_delay)*(1.+float(g.charge)),float(a.charge)+float(a.shot_delay))}
		"wasp_eye": return {"ok":true,"value":float(g.sight)}
		"mammoth_march": return {"ok":true,"value":float(g.speed)}
		"hunter_agile": return {"ok":true,"value":float(g.turn)}
		"isida_vampire":
			return {"ok":true,"value":ratio(float(raw_gun(id,lev).self_heal_pct),100.*float(g.heal))}
	return {"ok":false,"reason":"conditional_or_multiple_stats_no_defensible_use_fraction"}
static func money(p:Dictionary,rate:float)->float:
	return float(p.get("minerals",0.))+rate*float(p.get("elements",0.))
static func value_part(study,it:Dictionary,rate:float)->float:
	var x:Array=study.view.purse.part_price(part(it),it.of)
	return float(x[0])+rate*float(x[1])
static func useful_fraction(ready:float)->float: return clampf((HORIZON-ready)/HORIZON,0.,1.)
# Do not choose a different hypothetical tank for each research. One legal next kit is a deliberately
# bounded scenario independent of research candidate; actual queue items are considered separately.
static func prospective(study)->Dictionary:
	var mix:Array=study.mix().duplicate()
	mix.sort_custom(func(a,b): return float(a[2])>float(b[2]) or (float(a[2])==float(b[2]) and str(a[0])+str(a[1])<str(b[0])+str(b[1])))
	for f in study.view.done("factory"):
		if not f.job.queue.is_empty() or study.tech.refitting(f): continue
		for k in mix:
			var h:String=k[0]
			var g:String=k[1]
			var hm=M.max_unlocked(study.sim,study.bot.team,"hull",h)
			var gm=M.max_unlocked(study.sim,study.bot.team,"gun",g)
			while true:
				if study.sim.works.produce.can_tank(study.bot.team,h,g,f,hm,gm)=="":
					var v:Dictionary=study.sim.works.produce.tank_offer(f,h,g,hm,gm)
					return {"hull":h,"gun":g,"hull_mod":hm,"gun_mod":int(v.gun_mod),"m":float(v.minerals),"e":float(v.elements),"time":float(v.time),"free_gun":study.tech.free_gun(f)}
				if hm==0 and gm==0: break
				if hm>=gm and hm>0: hm-=1
				else: gm-=1
	return {}
static func estimate(study,it:Dictionary,idle:Array,future:Dictionary,rate:float)->Dictionary:
	var lab=Progress.taker(study,it,idle) if Progress.level_policy(study.bot) else study.tech.taker(it,idle)
	if lab==null or study.tech.study_speed(lab)<=0.: return {}
	var price:Dictionary=study.tech.price(lab,it)
	var total=money(price,rate)
	var remain_m=maxf(0.,study.view.purse.minerals-float(price.minerals))
	var remain_e=maxf(0.,study.view.purse.elements-float(price.elements))
	var seconds=float(it.time)/study.tech.study_speed(lab)
	var part_type=part(it)
	var m_key="hull_mod" if part_type=="hull" else "gun_mod"
	var component_value=value_part(study,it,rate)
	var benefit=0.
	var existing=0
	var queued=0
	var forecast=0
	var had_unknown=false
	for u in study.view.of("tank"):
		var t=u.body
		if (t.hull_type if part_type=="hull" else t.turret_type)!=it.of: continue
		var lev:int=t.hull_mod if part_type=="hull" else t.turret_mod
		var gain_:Dictionary=gain(study,it,lev)
		if not gain_.ok:
			unknown(study,it.id,gain_.reason)
			had_unknown=true
			continue
		var fraction=useful_fraction(seconds)
		if it.kind=="paid_mod":
			if lev!=int(it.stage)-1 or not M.safe(study.sim,u) or u.job.get("paid_install")!=null: continue
			var q:Dictionary=Q.quote_piece(study.sim.econ,"retrofit",lev,it.stage,study.view.purse.tier)
			if not q.ok or float(q.get("elements",0.))>remain_e: continue
			remain_e-=float(q.elements)
			total+=rate*float(q.elements)
			fraction=useful_fraction(seconds+float(Q.cfg(study.sim.econ).get("install_seconds_one",3.)))
		benefit+=component_value*float(gain_.value)*fraction
		existing+=1
	# Already-paid queues retain their paid modifications: new M studies cannot change them.
	if it.kind!="paid_mod":
		for f in study.view.done("factory"):
			var eta=0.
			for q in f.job.queue:
				# Full nominal queue time, not an asserted exact delivery time.
				eta+=float(q.get("time",HORIZON))
				if q.get(part_type,"")!=it.of: continue
				var g:Dictionary=gain(study,it,int(q.get(m_key,0)))
				if not g.ok:
					unknown(study,it.id,g.reason)
					had_unknown=true
					continue
				benefit+=component_value*float(g.value)*useful_fraction(maxf(seconds,eta))
				queued+=1
	if not future.is_empty() and future.get(part_type,"")==it.of and remain_m>=float(future.m) and remain_e>=float(future.e):
		var lev=int(future[m_key])
		var g:Dictionary=gain(study,it,lev)
		if not g.ok:
			unknown(study,it.id,g.reason)
			had_unknown=true
		elif it.kind!="paid_mod":
			benefit+=component_value*float(g.value)*useful_fraction(maxf(seconds,float(future.time)))
			forecast=1
		elif lev==int(it.stage)-1 and not (part_type=="gun" and int(future.free_gun)>=int(it.stage)):
			var old_q=Q.quote_piece(study.sim.econ,"new",0,lev,study.view.purse.tier)
			var new_q=Q.quote_piece(study.sim.econ,"new",0,it.stage,study.view.purse.tier)
			if old_q.ok and new_q.ok:
				var extra=maxf(0.,float(new_q.elements)-float(old_q.elements))
				if remain_e>=float(future.e)+extra:
					total+=rate*extra
					benefit+=component_value*float(g.value)*useful_fraction(seconds+float(future.time))
					forecast=1
	if benefit<=0. or had_unknown: return {}
	return {"id":it.id,"score":benefit/maxf(1.,total),"benefit_proxy":benefit,"cost_proxy":total,"research_m":float(price.minerals),"research_e":float(price.elements),"seconds":seconds,"present":existing,"paid_queue":queued,"prospective":forecast}
static func rank(study,old:Array,idle:Array,forced:String)->Array:
	var bot=study.bot
	var tech=study.tech
	var market:Dictionary=study.sim.traits.rule("late").market
	# Fixed native marginal buy-quote numeraire, not assumed available trade or actual income.
	var rate=float(market.elements.minerals)/maxf(1.,float(market.elements.elements))
	var line=tech.ordered(bot.team)
	var future=prospective(study)
	var choices=[]
	var home=study.view.hq()
	for id in tech.book:
		if not optional(tech,id) or tech.known(bot.team,id) or line.has(id): continue
		var it:Dictionary=tech.book[id]
		if it.rival!="" and (tech.known(bot.team,it.rival) or line.has(it.rival)): continue
		if tech.percents.lost(bot.team,it) or not tech.conditions(bot.team,it,line).is_empty(): continue
		# Preserve native safety and feature eligibility of optional work.
		if it.kind=="paid_mod" and not bot.sim.econ.k4.paid_mods.get("bot_upgrade",false): continue
		if it.kind!="paid_mod" and not bot.cfg.smart: continue
		if it.kind!="paid_mod" and Progress.workshop_policy(bot) and (not Progress.stable(bot) or home==null or Progress.local_threat(bot,home.at)): continue
		var row=estimate(study,it,idle,future,rate)
		if not row.is_empty(): choices.append(row)
	choices.sort_custom(func(a,b): return a.score>b.score or (a.score==b.score and a.id<b.id))
	var out=[]
	var added=false
	for id in old:
		if optional(tech,id):
			if not added:
				out.append_array(choices.map(func(v): return v.id))
				added=true
			continue
		out.append(id)
	if not added: out.append_array(choices.map(func(v): return v.id))
	bot.tell("perk_value_v1",["600s_nominal_stat_proxy",rate,forced,choices])
	return out
