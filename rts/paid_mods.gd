extends RefCounted
# K4 paid detail stages; the building's physical T is separate. All monetary quotes use the pure ledger.
const Q=preload("res://rts/paid_mod_quotes.gd")
static func on(econ:Dictionary)->bool: return Q.on(econ)
static func code(part:String,id:String,stage:int)->String: return "paid_mod_%s_%s_%d"%[part,id,stage]
static func valid_part(econ:Dictionary,part:String,id:String)->bool:
	return part in ["hull","gun"] and econ.tier[part].has(id) and econ.price[part].has(id)
static func write_book(tech):
	for part in ["hull","gun"]:
		for id in tech.econ.tier[part]:
			for stage in [1,2,3]:
				var k=code(part,id,stage)
				var q=Q.quote_research(tech.econ,stage,stage)
				# Research defaults remain UNSET until an explicit profile provides all rows and scope.
				tech.book[k]={"id":k,"kind":"paid_mod","section":"hulls" if part=="hull" else "guns","of":id,"part":part,"stage":stage,"rival":"","tier":maxi(stage,int(tech.econ.tier[part][id])),"price":{"minerals":q.get("minerals",0.),"elements":q.get("elements",0.)},"time":q.get("seconds",0.),"gives":{}}
static func research_quote(tech,team:int,it:Dictionary,b=null)->Dictionary:
	var q=Q.quote_research(tech.econ,tech.sim.purses[team].tier,it.stage)
	if not q.ok: return q
	# Existing cheap-lab perk keeps its percentage, on the already-discounted E amount, no ceil for paid M.
	var cut:float=tech.built_gain(b,"discount") if b!=null else 0.
	if not Q.number(cut) or cut<0. or cut>1.: return Q.error("invalid_lab_discount")
	q.elements*=1.-cut
	return q
static func unlock_conditions(tech,team:int,it:Dictionary)->Array:
	var out=[]
	if not tech.opened(team,it.of): out.append({"what":"before","id":"open_"+it.of})
	if it.stage>1 and not tech.known(team,code(it.part,it.of,it.stage-1)): out.append({"what":"before","id":code(it.part,it.of,it.stage-1)})
	# Candidate: preserve existing legacy M3 gate when workshop_perks is OFF; new workshop_perks may lift mastery.
	if it.stage==3 and not tech.sim.works.late.mastery(team): out.append({"what":"paid_mod_mastery"})
	var q=Q.quote_research(tech.econ,it.stage,it.stage)
	if not q.ok: out.append({"what":"paid_mod_config","reason":q.reason})
	return out
static func refusal(sim,team:int,part:String,id:String,target)->String:
	if not valid_part(sim.econ,part,id) or not Q.whole(target,0,3): return "Недопустимая модификация"
	var tier:int=sim.purses[team].tier
	if int(target)>tier: return preload("res://rts/s_rules.gd").tier_words(sim.econ,int(target))
	if int(target)==0: return ""
	if not sim.works.tech.opened(team,id): return "Открой в лаборатории"
	if int(target)==3 and not sim.works.late.mastery(team): return "Нужен оружейный цех для M3"
	for stage in range(1,int(target)+1):
		if not sim.works.tech.known(team,code(part,id,stage)): return "Изучи эту деталь M%d в лаборатории"%stage
	return ""
static func max_unlocked(sim,team:int,part:String,id:String)->int:
	for stage in [3,2,1]:
		if refusal(sim,team,part,id,stage)=="": return stage
	return 0
# free_gun: the level of the gun this factory gives for nothing (tech.free_gun): neither paid for nor to be studied.
static func quote_new(sim,team:int,hull:String,gun:String,hull_mod,gun_mod,free_gun:=0)->Dictionary:
	if not valid_part(sim.econ,"hull",hull) or not valid_part(sim.econ,"gun",gun): return Q.error("invalid_part")
	var q=Q.quote_kit(sim.econ,"new",{"hull":0,"gun":0},{"hull":hull_mod,"gun":gun_mod},sim.purses[team].tier)
	if not q.ok: return q
	waive(q,free_gun)
	# Keep the requested exact quote visible even if a study is not yet unlocked; an invalid stage still has no quote.
	q.mod_elements=q.elements
	q.base_elements=sim.purses[team].tank_elements(hull,gun)
	q.elements+=q.base_elements
	q.minerals=sim.purses[team].tank_price(hull,gun)
	q.hull_mod=int(hull_mod)
	q.gun_mod=maxi(int(gun_mod),free_gun)
	var h=refusal(sim,team,"hull",hull,hull_mod)
	var g="" if int(gun_mod)<=free_gun else refusal(sim,team,"gun",gun,gun_mod)
	if h!="" or g!="":
		q.ok=false
		q.reason=h if h!="" else g
	return q

# Takes the steps of the gun up to `level` out of a quote of a new tank; returns the elements taken out.
static func waive(q:Dictionary,level:int)->float:
	var back:=0.
	for row in q.gun.steps:
		if row.to<=level:
			back+=row.elements
			row.elements=0.
	q.gun.elements-=back
	q.elements-=back
	return back

# Candidate live installation: requires 5 seconds without shot/hit, still at idle/hold with no queued command.
# While work runs, any movement order or resumed combat cancels it at normal begun refund; death loses the price.
static func contact(sim,u):
	if u!=null and u.kind=="tank" and on(sim.econ): u.job.paid_last_contact=sim.clock
static func safe(sim,u)->bool:
	if u==null or not u.alive or not u.combat() or not is_instance_valid(u.body) or not u.body.alive: return false
	var seconds=Q.cfg(sim.econ).get("safe_seconds",5.)
	if not Q.number(seconds) or float(seconds)<5.: return false
	if u.c.fighting<float(seconds) or sim.clock-float(u.job.get("paid_last_contact",-1e9))<float(seconds): return false
	if not u.order.type in ["idle","hold"] or not u.queue.is_empty() or u.order.has("help") or u.c.firing: return false
	if u.m==null or not u.m.arrived or u.m.v.length()>.2 or u.m.pinned or u.body.down: return false
	return not (is_instance_valid(u.c.foe) and u.c.foe.alive and u.c.clear)
static func install_quote(sim,u,part:String,hull_target=null,gun_target=null)->Dictionary:
	if not on(sim.econ): return Q.error("disabled")
	if u==null or not u.alive or not u.combat() or not is_instance_valid(u.body) or not u.body.alive: return Q.error("Танк уже подбит")
	if not part in ["hull","gun","both"]: return Q.error("Недопустимая деталь")
	var h:int=u.body.hull_mod
	var g:int=u.body.turret_mod
	var hto=h if part=="gun" else mini(3,h+1) if hull_target==null else hull_target
	var gto=g if part=="hull" else mini(3,g+1) if gun_target==null else gun_target
	# Refuse contradictory explicit target fields rather than silently ignoring edits.
	if (part=="gun" and hull_target!=null and hull_target!=h) or (part=="hull" and gun_target!=null and gun_target!=g): return Q.error("Недопустимая деталь")
	if not Q.whole(hto,0,3) or not Q.whole(gto,0,3) or hto<h or gto<g: return Q.error("Недопустимая модификация")
	if hto==h and gto==g: return Q.error("Это уже выбранная модификация")
	if hto>h:
		var no=refusal(sim,u.team,"hull",u.body.hull_type,hto)
		if no!="": return Q.error(no)
	if gto>g:
		var no=refusal(sim,u.team,"gun",u.body.turret_type,gto)
		if no!="": return Q.error(no)
	var q=Q.quote_kit(sim.econ,"retrofit",{"hull":h,"gun":g},{"hull":hto,"gun":gto},sim.purses[u.team].tier)
	if not q.ok: return q
	var one=Q.cfg(sim.econ).get("install_seconds_one",3.)
	var both=Q.cfg(sim.econ).get("install_seconds_both",5.)
	if not Q.number(one) or not Q.number(both) or float(one)<=0. or float(both)<float(one): return Q.error("Некорректное время установки M")
	var hs=int(hto)-h
	var gs=int(gto)-g
	var pairs=mini(hs,gs)
	q.seconds=float(pairs)*float(both)+float(absi(hs-gs))*float(one)
	q.hull_from=h
	q.gun_from=g
	q.hull_to=int(hto)
	q.gun_to=int(gto)
	q.part=part
	q.minerals=0.
	return q
static func install_refusal(sim,u,part:String,hull_target=null,gun_target=null)->String:
	var q=install_quote(sim,u,part,hull_target,gun_target)
	if not q.ok: return q.reason
	if u.job.get("paid_install")!=null: return "Уже устанавливается модификация"
	if not safe(sim,u): return "Остановись вне боя минимум на 5 секунд"
	return sim.purses[u.team].shortage(q.minerals,q.elements)
static func event(sim,u,name:String,data:Dictionary):
	# Optional FULL observer from another patch; no dependency or extra action on a clean game.
	if "diagnostic_full" in sim and sim.diagnostic_full.is_valid(): sim.diagnostic_event("paid_mod_"+name,u.team,"PaidMods",data.merged({"unit":u.id},true))
static func start(sim,u,part:String,hull_target=null,gun_target=null)->String:
	var no=install_refusal(sim,u,part,hull_target,gun_target)
	if no!="": return no
	var q=install_quote(sim,u,part,hull_target,gun_target)
	if not q.ok: return q.reason
	if not sim.purses[u.team].pay(q.minerals,q.elements): return "Не хватает ресурсов"
	# Store exact payment and origin. Nothing is paid again when work completes.
	u.job.paid_install={"quote":q.duplicate(true),"left":q.seconds,"time":q.seconds,"origin":u.pos(),"started_at":sim.clock}
	event(sim,u,"started",{"quote":q,"position":u.pos()})
	return ""
static func cancel(sim,u,why:="player_cancelled")->String:
	var j=u.job.get("paid_install")
	if j==null: return "Нет установки M"
	u.job.erase("paid_install")
	var refund=0.
	if u.alive and is_instance_valid(u.body) and u.body.alive and not sim.out(u.team):
		refund=float(sim.econ.refund_started) if j.left<j.time else 1.
		sim.purses[u.team].refund(j.quote.minerals*refund,j.quote.elements*refund)
	event(sim,u,"cancelled",{"reason":why,"quote":j.quote,"left":j.left,"refund_m":j.quote.minerals*refund,"refund_e":j.quote.elements*refund})
	return ""
static func step(works,u,dt:float):
	var j=u.job.get("paid_install")
	if j==null: return
	var sim=works.sim
	if not u.alive or not u.body.alive or sim.out(u.team):
		cancel(sim,u,"unit_lost")
		return
	if not safe(sim,u) or u.pos().distance_to(j.origin)>.25:
		cancel(sim,u,"combat_or_moved")
		return
	j.left-=dt
	if j.left>0.: return
	var q=j.quote
	if u.body.hull_mod!=q.hull_from or u.body.turret_mod!=q.gun_from:
		cancel(sim,u,"stage_changed")
		return
	u.job.erase("paid_install")
	works.apply_paid_mods(u,q)
	event(sim,u,"completed",{"quote":q,"position":u.pos()})
