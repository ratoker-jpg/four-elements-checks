extends RefCounted
# The laboratory: what every side has studied, what it may study, the queues of its laboratories, and what a factory makes of it.
# The interface reads view() and unit_view() and nothing else: reports/59_contract.md. Here are numbers and names, never sentences,
# except the short refusals of orders. Numbers: rules.json, "tech"; every part has its own "on".
signal event(team:int,what:String,id:String)
const GUNS=["smoky","railgun","flamethrower","freeze","isida","twins","ricochet","thunder","shotgun","vulcan"]
const HULLS=["wasp","hornet","hunter","viking","dictator","titan","mammoth"]
const Perks=preload("res://rts/perks.gd")
const SECOND=["freeze","shotgun","vulcan","hornet","hunter","mammoth"]      # the later six pairs: rules.json, "second_wave"
const THIRD=["flamethrower","thunder","dictator"]      # and three more: "third_wave"
const FOURTH=["twins","ricochet"]      # the two last guns: "fourth_wave"
const Percents=preload("res://rts/percents.gd")
const Economy=preload("res://rts/economy.gd")
const Names=preload("res://rts/names.gd")
const R2=preload("res://rts/r2.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const K4Levels=preload("res://rts/k4_building_levels.gd")
const TurretRule=preload("res://rts/k4_turret.gd")
const SRules=preload("res://rts/s_rules.gd")
const CLOSED="Открой в лаборатории"
var sim
var econ
var cfg:Dictionary
var free:=false            # nothing to study and nothing withheld: bare checks, or the whole laboratory switched off
var book={}                # id -> what never changes about it, in the order of the screen
var perks                  # what the halves do to tanks (perks.gd)
var percents               # the plain improvements that follow a perk (percents.gd)
var sides=[]               # per team, see fresh()

# Of one side: what is open, taken halves, the level of its factories, the best level its tanks have ever had of every gun and hull.
static func fresh(start:Array)->Dictionary:
	var open={}
	for k in start: open[k]=true
	return {"open":open,"done":{},"half":{},"mod":0,"best":{},"told":{}}

func _init(match_,on:=true):
	sim=match_
	econ=sim.econ
	cfg=sim.traits.rule("tech")
	free=not on or not cfg.on
	for team in sim.sides.size(): sides.append(fresh(cfg.open.start))
	percents=Percents.new(self)
	write_book()
	perks=Perks.new(self)

# ---------- the list of studies ----------
func price_of(q:Dictionary)->Dictionary: return {"elements":int(q.get("elements",0)),"minerals":int(q.get("minerals",0))}
func write_book():
	book.clear()
	if SRules.lab_tiers(econ):      # Profile S: T2 and T3 for all factories at once, first on the screen
		for n in [2,3]:
			if n>Economy.top(econ): continue
			var q:Dictionary=econ.s.lab_tiers[str(n)]
			book["tier%d"%n]={"id":"tier%d"%n,"kind":"tier","section":"buildings","of":"tier","level":n,"rival":"","tier":1,"price":price_of(q),"time":float(q.time),"gives":{}}
	if TurretRule.on(econ) and sim.traits.rule("turret").on: book["open_turret"]=TurretRule.study(econ)
	for part in [["guns",GUNS,econ.tier.gun],["hulls",HULLS,econ.tier.hull]]:
		if not cfg.open.on: break
		var list:Array=part[1].duplicate()
		var at=func(k): return int(part[2][k])*100+part[1].find(k)
		list.sort_custom(func(a,b): return at.call(a)<at.call(b))
		for k in list:
			var tier=int(part[2][k])
			var q:Dictionary=cfg.open.get(str(tier),{})
			if k in cfg.open.start: q={}
			book["open_"+k]={"id":"open_"+k,"kind":"open","section":part[0],"of":k,"rival":"","tier":tier,"price":price_of(q),"time":float(q.get("time",0.)),"gives":{}}
	if cfg.mod.on and not FactoryLevels.on(econ) and not PaidMods.on(econ):
		for n in [1,2]:
			var q=cfg.mod[str(n)]
			var id="factory_m%d"%n
			book[id]={"id":id,"kind":"mod","section":"buildings","of":"factory","rival":"","tier":int(q.tier),"price":price_of(q),"time":float(q.time),"gives":{}}
	if PaidMods.on(econ): PaidMods.write_book(self)
	if cfg.pair.on:
		for of in ["separator","factory","turret","radar","outpost"]:
			# a building the rules have switched off has nothing to study
			if of in ["turret","radar","outpost"] and not sim.traits.rule(of).on: continue
			if of=="separator" and R2.on(econ): continue      # every separator has its own mode and level there
			if K4Levels.on(econ,of): continue
			write_pair(of,"pair","buildings",cfg.pair,cfg.pair[of])
		# the pairs of brief 102, a switch each; the two worker machines have nothing to rebuild
		for of in ["harvester","builder","laboratory","reactor","shield"]:
			if not cfg.pair.on_of.get(of,false) or (of in ["reactor","shield"] and not sim.traits.rule("late")[of].on): continue
			if K4Levels.on(econ,of): continue
			write_pair(of,"pair","workers" if of in ["harvester","builder"] else "buildings",cfg.pair,cfg.pair[of])

	if cfg.perk.on: for of in cfg.perk:
		if not of in GUNS and not of in HULLS: continue      # the other numbers lie there too
		if of in SECOND and not cfg.perk.second_wave and not Economy.workshop_perks_on(econ): continue
		if of in THIRD and not cfg.perk.get("third_wave",false) and not Economy.workshop_perks_on(econ): continue
		if of in FOURTH and not cfg.perk.get("fourth_wave",false) and not Economy.workshop_perks_on(econ): continue
		var part="guns" if of in GUNS else "hulls"
		# a half is of no use before its owner is, so it asks for the same level
		var least:int=int(econ.s.perks.tier) if SRules.on(econ,"perks") else 3 if Economy.workshop_perks_on(econ) else int(cfg.perk.tier)
		write_pair(of,"perk",part,cfg.perk,cfg.perk[of],maxi(least,int((econ.tier.gun if of in GUNS else econ.tier.hull)[of])))
	if book.has("smoky_crit"): book.smoky_crit.gives=Perks.crit_facts(float(cfg.perk.crit.share))
	by_rules()
	percents.write()

# Halves that mean something else under the newer rules: one number of the two stays, "words" names the text for it.
# A new dictionary each time: the numbers of rules.json are shared by every match.
func by_rules():
	if book.has("factory_temper"):
		var q:Dictionary=book.factory_temper.gives
		var paid:=PaidMods.on(econ)
		book.factory_temper.gives={"gun_mod":q.gun_mod} if paid else {"xp":q.xp}
		if paid: book.factory_temper.words="factory_temper_paid"
	if book.has("harvester_cargo"):
		var q:Dictionary=book.harvester_cargo.gives
		var fixed:=R2.fixed_cargo(econ)
		book.harvester_cargo.gives={"work":q.work} if fixed else {"cargo":q.cargo}
		if fixed: book.harvester_cargo.words="harvester_cargo_fixed"

# Two halves of one choice; the first one stands on the left.
func write_pair(of:String,kind:String,part:String,q:Dictionary,halves:Dictionary,tier:=0):
	var names=halves.keys()
	# without experience a half that only gives it is a dud: it is not offered
	if SRules.no_xp(econ): names=names.filter(func(k): return halves[k].keys()!=["xp"])
	for i in names.size(): book[names[i]]={"id":names[i],"kind":kind,"section":part,"of":of,"rival":names[1-i] if names.size()==2 else "","tier":tier if tier else int(q.tier),"price":price_of(q),"time":float(q.time),"gives":halves[names[i]]}

# ---------- what is known ----------
func known(team:int,id:String)->bool:
	if sides[team].done.has(id): return true
	if id=="open_turret": return false      # a building study is not a tank part in open.start
	return id.begins_with("open_") and sides[team].open.has(id.trim_prefix("open_"))
func opened(team:int,what:String)->bool:
	if Tank.Edition.friend() and (what in HULLS or what in GUNS) and not Tank.Edition.part(what): return false
	return free or not cfg.open.on or sides[team].open.has(what)
# Why a tank of these parts may not be made, "" if it may. The level is asked before (produce.gd).
func closed_kit(team:int,hull:String,gun:String)->String: return "" if opened(team,hull) and opened(team,gun) else CLOSED

# Where it lies now: [laboratory, place in the queue], [] when nobody has ordered it.
func ordered(team:int)->Dictionary:
	var out={}
	for u in sim.units.values():
		if u.team!=team or u.kind!="laboratory" or not u.alive: continue
		var line:Array=u.job.queue
		for i in line.size(): out[line[i].study]=[u,i]
	return out
func labs(team:int)->Array: return sim.works.finished(team,"laboratory")

# What a perk waits for: that a tank of this side has once had this gun or hull at that level (M2). Once is for good,
# the tank may be lost right after. A tank made or given at that level counts as well, with the help of one behind too.
func count(team:int,it:Dictionary)->Dictionary:
	var want=int(cfg.perk.level)
	return {"what":"level","have":mini(want,int(sides[team].best.get(it.of,0))),"want":want}
# A tank has come to the side or has grown (match.gd, works.gd).
func reached(team:int,t):
	var best:Dictionary=sides[team].best
	best[t.hull_type]=maxi(int(best.get(t.hull_type,0)),t.hull_mod)
	best[t.turret_type]=maxi(int(best.get(t.turret_type,0)),t.turret_mod)

# Conditions first: they stay whatever money there is. `line`: ordered(team).
func conditions(team:int,it:Dictionary,line:Dictionary)->Array:
	if it.id=="harvester_cargo" and R2.cargo_study_disabled(econ): return [{"what":"cargo_fixed"}]
	if it.rival!="" and line.has(it.rival): return [{"what":"rival"}]
	var out=[]
	var purse=sim.purses[team]
	# above the ceiling of the wave nothing else matters: it is simply not here yet
	if it.tier>Economy.top(econ): return [{"what":"later"}]
	if purse.tier<it.tier: out.append({"what":"tier","have":purse.tier,"want":it.tier})
	if it.id=="factory_m2" and not known(team,"factory_m1"): out.append({"what":"before","id":"factory_m1"})
	if it.id=="tier3" and purse.tier<2: out.append({"what":"before","id":"tier2"})
	if it.kind=="paid_mod": out+=PaidMods.unlock_conditions(self,team,it)
	if it.kind=="perk":
		if not opened(team,it.of): out.append({"what":"before","id":"open_"+it.of})
		if not Economy.workshop_perks_on(econ):
			var n=count(team,it)
			if n.have<n.want: out.append(n)
	# Workshop grants access only. Perks and the follow-up percent still use the real paid lab queue.
	if Economy.workshop_perks_on(econ) and (it.kind in ["perk","percent"] or it.kind=="pair" and SRules.on(econ,"perks")) and not sim.works.late.perk_workshop_ready(team):
		out.append({"what":"workshop"})
	out+=percents.conditions(team,it,line)
	return out
# Then what will come by itself: money, a place in the queue, the laboratory.
func lacks(team:int,it:Dictionary,ready:Array)->Array:
	var out=[]
	var purse=sim.purses[team]
	var cost:Dictionary=asked(it,ready,team)
	for k in ["elements","minerals"]:
		if purse.get(k)<cost[k]-.001: out.append({"what":k,"have":purse.get(k) if it.kind=="paid_mod" else floori(purse.get(k)+.001),"want":cost[k]})
	if ready.is_empty(): out.append({"what":"lab"})
	elif ready.all(func(u): return u.job.queue.size()>=int(cfg.queue)): out.append({"what":"queue"})
	return out

func item(team:int,id:String,line:Dictionary,ready:Array)->Dictionary:
	var it:Dictionary=book[id]
	var out=it.duplicate()
	out.merge({"state":"ready","need":[],"done":0.,"left":it.time,"lab":0})
	if it.kind=="perk" and not Economy.workshop_perks_on(econ): out.count=count(team,it)
	out.price=asked(it,ready,team)
	# "time" is the number of the book; how long it will take in the laboratory it goes to: its level, its pace
	var into=taker(it,ready)
	if into!=null: out.takes=it.time/maxf(.01,study_speed(into))
	if known(team,id): out.state="taken"
	elif it.rival!="" and known(team,it.rival) or percents.lost(team,it): out.state="lost"
	elif line.has(id):
		var b=line[id][0]
		out.lab=b.id
		out.state="active" if line[id][1]==0 else "queued"
		if it.kind=="paid_mod":
			var paid=b.job.queue[line[id][1]]
			out.price={"minerals":paid.cost,"elements":paid.get("elements",0.)}
		if out.state=="active":
			var q=b.job.queue[0]
			out.left=q.left/study_speed(b)
			out.done=clampf(1.-q.left/q.time,0.,1.)
	else:
		out.need=conditions(team,it,line)
		if out.need: out.state="closed"
		else:
			out.need=lacks(team,it,ready)
			if out.need: out.state="short"
	return out

# ---------- for the interface ----------
# `chosen`: the laboratories the player has selected, an order goes to one of them; empty for all of the side.
func view(team:int,chosen:Array=[])->Dictionary:
	var out={}
	if not free:
		var line=ordered(team)
		var ready=chosen if chosen else labs(team)
		for id in book: out[id]=item(team,id,line,ready)
	return {"items":out,"labs":labs(team).size(),"queue_max":int(cfg.queue)}

# Of one building; a foreign one tells only which lamp is lit.
func unit_view(u)->Dictionary:
	var out={}
	if not u.building() or u.progress<1.: return out
	if u.kind=="laboratory": out.section=lamp(u,sim.player)
	if u.team!=sim.player: return out
	if u.kind=="factory" and not FactoryLevels.on(econ) and not PaidMods.on(econ): out.mod={"now":mod_of(u),"choices":choices(u.team),"extra":float(cfg.mod.extra)}
	if paced(u):
		var need=[]
		var now_=int(u.job.get("pace",0))
		var more:int=energy_at(u,1)-energy_at(u,now_)
		if now_<1 and more>sim.purses[u.team].spare(): need.append({"what":"energy","have":maxi(0,sim.purses[u.team].spare()),"want":more})
		out.pace={"now":now_,"speed":cfg.pace.speed.duplicate(),"energy":[-1,0,1].map(func(n): return energy_at(u,n)),"need":need}
	if K4Levels.on(econ,u.kind): out.k4_level=K4Levels.facts(sim,u)
	var half:String=sides[u.team].half.get(u.kind,"")
	if half!="" and cfg.pair.on and not FactoryLevels.upgrading(u) and not K4Levels.on(econ,u.kind): out.fit=fitting(u,half)
	return out

func fitting(u,half:String)->Dictionary:
	var r=cfg.pair.refit
	var out={"id":half,"state":"ready","price":price_of(r),"time":float(r.time),"done":0.,"left":float(r.time),"need":[]}
	if fit(u)==half: out.state="taken"
	elif u.job.get("refit")!=null:
		var q=u.job.refit
		out.merge({"state":"active","done":clampf(1.-q.left/q.time,0.,1.),"left":q.left},true)
	else:
		var have:float=sim.purses[u.team].minerals
		if have<float(r.minerals)-.001: out.merge({"state":"short","need":[{"what":"minerals","have":floori(have+.001),"want":int(r.minerals)}]},true)
	return out

# What this side knows of a lamp: in the fog the one it saw the last time.
func lamp(u,team:int)->String:
	if sim.vision==null or not sim.hostile(team,u.team) or sim.seen(team,u): return section(u)
	var last=sim.vision.remembered(team).get(u.id)
	return last.info.get("section","") if last else ""
# How far the headquarters has grown: 0 T1, 1 T2, 2 T3, between them the share of the next level already studied.
func grown(team:int)->float:
	# Profile S: the headquarters takes the look of the T the laboratory has studied
	if SRules.lab_tiers(econ): return sim.purses[team].tier-1.
	var r=sim.works.research[team]
	var level:int=sim.purses[team].tier
	return level-1.+(clampf(1.-r.left/r.time,.001,.999) if r!=null else 0.)

# The part of the laboratory whose study is under way: the colour of its lamp.
func section(u)->String:
	if u.kind!="laboratory" or u.job.queue.is_empty(): return ""
	return book[u.job.queue[0].study].section

# ---------- orders ----------
# Why this study may not be ordered here and now, "" if it may.
func can_study(b,id:String)->String:
	if free or not book.has(id): return "Такого исследования нет"
	var it:Dictionary=book[id]
	if known(b.team,id): return "Уже изучено"
	var line=ordered(b.team)
	if line.has(id): return "Уже изучается"
	if it.rival!="" and known(b.team,it.rival): return "Взята другая половина"
	if percents.lost(b.team,it): return "Уже взят другой процент"
	for n in conditions(b.team,it,line):
		match n.what:
			"rival": return "Заказана другая половина"
			"tier": return SRules.tier_words(econ,n.want)
			"later": return Economy.LATER
			"cargo_fixed": return "Кузов фиксирован: 80 / 160"
			"level": return Names.raise(it.of,n.want)
			"workshop": return "Нужен готовый оружейный цех"
			"paid_mod_config": return "Не задана цена/время исследования M"
			"paid_mod_mastery": return "Нужен оружейный цех для M3"
			"before": return "Сначала изучи T2" if n.id=="tier2" else "Сначала изучи предыдущую M этой детали" if it.kind=="paid_mod" and str(n.id).begins_with("paid_mod_") else "Сначала завод M1" if n.id=="factory_m1" else "Сначала изучи перк" if it.kind=="percent" else CLOSED
	if b.progress<1.: return "Ещё строится"
	if b.job.queue.size()>=int(cfg.queue): return "Очередь лаборатории полна"
	if it.kind=="paid_mod" and not PaidMods.research_quote(self,b.team,it,b).ok: return "Некорректная цена M"
	var cost:=price(b,it)
	return sim.purses[b.team].shortage(cost.minerals,cost.elements)

func order_study(b,id:String)->String:
	var reason=can_study(b,id)
	if reason!="": return reason
	var it:Dictionary=book[id]
	var cost:=price(b,it)
	if it.kind=="paid_mod":
		if not sim.purses[b.team].pay(cost.minerals,cost.elements): return "Не хватает ресурсов"
	else: sim.purses[b.team].pay(cost.minerals,cost.elements)
	b.job.queue.append({"id":sim.works.produce.next_item,"study":id,"cost":float(cost.minerals),"elements":float(cost.elements),"time":it.time,"left":it.time})
	sim.works.produce.next_item+=1
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("study_enqueued",b.team,"Tech.order_study",{"laboratory":b.id,"item":b.job.queue[-1]})
	return ""

# ---------- what a factory makes ----------
# The two levels it may choose from: the freshest and the one before. One when nothing has been studied.
func choices(team:int)->Array:
	if FactoryLevels.on(econ) or PaidMods.on(econ): return [0]
	var top:int=sides[team].mod
	if Tank.Edition.friend(): top=mini(1,top)
	return [top-1,top] if top>0 else [0]
func mod_of(b)->int:
	var list=choices(b.team)
	return list[0] if b.job.get("older",false) else list[-1]
func set_mod(b,to:int)->String:
	if FactoryLevels.on(econ): return "Модификации деталей пока отдельно"
	var list=choices(b.team)
	if not to in list: return "Сначала изучи завод M%d"%to if to>list[-1] else "M%d завод больше не собирает"%to
	b.job.older=to!=list[-1]
	return ""
# The freshest level costs more and takes longer.
func dearer(b,mod:int)->float: return 1.+float(cfg.mod.extra) if not FactoryLevels.on(econ) and mod>0 and mod==sides[b.team].mod else 1.


# ---------- faster and slower ----------
# Any building that lives on energy. The rest have nothing to pay with: it would be a gift.
func paced(b)->bool: return cfg.pace.on and not free and b.building() and not b.kind in ["hq","workshop"] and sim.purses[b.team].energy_of(b.kind)>0
func energy_at(b,to:int)->int: return roundi(sim.purses[b.team].energy_of(b.kind)*float(cfg.pace.energy[to+1]))
func set_pace(b,to:int)->String:
	if not paced(b): return "Это здание не разогнать"
	if b.progress<1.: return "Ещё строится"
	if absi(to)>1: return "Такой скорости нет"
	var now_=int(b.job.get("pace",0))
	if to==now_: return ""
	var purse=sim.purses[b.team]
	var reason=purse.no_energy(energy_at(b,to)-energy_at(b,now_))
	if reason!="": return reason
	b.job.pace=to
	purse.reserve("u%d"%b.id,energy_at(b,to))
	return ""
func speed(b)->float: return sim.works.late.drive.speed(b,float(cfg.pace.speed[int(b.job.get("pace",0))+1]))

# ---------- the pair of a building ----------
func fit(b)->String: return "" if K4Levels.on(econ,b.kind) else b.job.get("fit","")
func refitting(b)->bool: return b.job.get("refit")!=null
func order_refit(b)->String:
	if b.kind=="separator" and R2.on(econ): return R2.order_level(sim,b)
	if K4Levels.on(econ,b.kind): return K4Levels.order(sim,b)
	var half:String=sides[b.team].half.get(b.kind,"")
	if half=="" or not cfg.pair.on: return "Сначала изучи перестройку в лаборатории"
	if b.progress<1.: return "Ещё строится"
	if fit(b)!="": return "Уже перестроено"
	if refitting(b): return "Уже перестраивается"
	if b.kind=="reactor" and sim.works.late.drive.burning(b): return "Реактор уже горит"
	var r=cfg.pair.refit
	var reason=sim.purses[b.team].shortage(float(r.minerals),float(r.get("elements",0)))
	if reason!="": return reason
	sim.purses[b.team].pay(float(r.minerals),float(r.get("elements",0)))
	b.job.refit={"id":half,"left":float(r.time),"time":float(r.time)}
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("refit_enqueued",b.team,"Tech.order_refit",{"building":b.id,"refit":b.job.refit,"cost_m":float(r.minerals),"cost_e":float(r.get("elements",0))})
	return ""
func cancel_refit(b):
	var r=cfg.pair.refit
	var k=float(econ.refund_started) if b.job.refit.left<b.job.refit.time else 1.
	var q:Dictionary=b.job.refit      # a level of a separator carries its own price
	sim.purses[b.team].refund(float(q.get("minerals",r.minerals))*k,float(q.get("elements",r.get("elements",0)))*k)
	b.job.refit=null
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("refit_cancelled",b.team,"Tech.cancel_refit",{"building":b.id,"refit":q,"refund_m":float(q.get("minerals",r.minerals))*k,"refund_e":float(q.get("elements",r.get("elements",0)))*k})
func rebuild(b,dt:float):
	b.job.refit.left-=dt
	if b.job.refit.left>0.: return
	if b.job.refit.id in ["level","factory_level"]:
		var q:Dictionary=b.job.refit
		b.job.level=q.level
		b.job.cost+=q.minerals          # a teardown gives back its share of the level too
		b.job.elements=b.job.get("elements",0.)+q.elements
		b.job.refit=null
		if q.id=="factory_level":
			sim.works.log_once(b.team,"factory T%d"%q.level)
			sim.note_at=b.at
			sim.note.emit(b.team,"Завод T%d готов"%q.level)
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("refit_completed",b.team,"Tech.rebuild",{"building":b.id,"refit":q})
		return
	b.job.fit=b.job.refit.id
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("refit_completed",b.team,"Tech.rebuild",{"building":b.id,"refit":b.job.refit})
	b.job.refit=null
	if b.kind=="outpost": sim.posts.fitted(b)
	event.emit(b.team,"fitted",b.job.fit)
# What a separator turns into what: {raw, minerals, elements, time}.
var cycles_={}
func cycle(b)->Dictionary:
	var half=fit(b)
	if half=="": return econ.cycle
	if not cycles_.has(half):
		var k=float(cfg.pair.cycles)
		var gives=book[half].gives
		cycles_[half]={"raw":float(econ.cycle.raw)*k,"time":float(econ.cycle.time)*k,"minerals":float(gives.minerals),"elements":float(gives.elements)}
	return cycles_[half]
# ---------- what a half changes ----------
# A share or a number of a half by its key: of a machine's pair at once, of a building once it is rebuilt.
func gain(team:int,of:String,key:String)->float:
	var half:String=sides[team].half.get(of,"")
	return float(book[half].gives.get(key,0.)) if half!="" else 0.
func built_gain(b,key:String,neutral:=0.)->float:
	var half:=fit(b)
	return float(book[half].gives.get(key,neutral)) if half!="" else neutral
# The laboratory.
func study_speed(b)->float: return speed(b)*(K4Levels.multiplier(econ,b) if K4Levels.on(econ,b.kind) else 1.+built_gain(b,"speed"))
# What a study costs here: a thrifty laboratory asks fewer elements, rounded up, but not for its own pair.
func price(b,it:Dictionary)->Dictionary:
	if it.kind=="paid_mod":
		var q=PaidMods.research_quote(self,b.team,it,b)
		return {"minerals":q.get("minerals",0.),"elements":q.get("elements",0.)}
	var cut:=built_gain(b,"discount") if it.of!="laboratory" else 0.
	return it.price if cut==0. else {"elements":ceili(it.price.elements*(1.-cut)-.001),"minerals":it.price.minerals}
# Of these laboratories, the one an order goes to: the shortest queue, among equal the cheapest. The screen shows its
# price and measures "not enough" by it, so what is shown is what is paid.
func taker(it:Dictionary,ready:Array):
	var best=null
	for b in ready:
		if best==null or b.job.queue.size()<best.job.queue.size() or (b.job.queue.size()==best.job.queue.size() and price(b,it).elements<price(best,it).elements): best=b
	return best
func asked(it:Dictionary,ready:Array,team:=-1)->Dictionary:
	var b=taker(it,ready)
	if b: return price(b,it)
	if it.kind=="paid_mod" and team>=0:
		var q=PaidMods.research_quote(self,team,it)
		return {"minerals":q.get("minerals",0.),"elements":q.get("elements",0.)}
	return it.price
# The builder.
func build_rate(team:int)->float: return 1.+gain(team,"builder","build")
# The share of its time a tank takes in this factory.
func belt(b)->float: return 1.+float(book.factory_belt.gives.time) if fit(b)=="factory_belt" else 1.
# A tank out of the gate of a tempering factory has seen something already.
func temper(b,u): if fit(b)=="factory_temper" and not PaidMods.on(econ): u.xp+=float(book.factory_temper.gives.xp)
# The level of the gun a tank of this factory has without paying for it (a tempering factory under paid modifications).
func free_gun(b)->int:
	if b==null or not PaidMods.on(econ) or fit(b)!="factory_temper": return 0
	return int(book.factory_temper.gives.gun_mod)

# ---------- time ----------

func step(b,dt:float):
	var line:Array=b.job.queue
	if line.is_empty(): return
	line[0].left-=dt*study_speed(b)
	if line[0].left<=0.:
		var q=line.pop_front()
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("study_completed",b.team,"Tech.step",{"laboratory":b.id,"item":q})
		learn(b.team,q.study)

# Once a second: has a pair of some side come within reach?
var since_=0.
func tick(dt:float):
	perks.step(dt)
	since_+=dt
	if since_<1.: return
	since_=0.
	if free or not cfg.perk.on: return
	for team in sides.size():
		var line=ordered(team)
		for id in book:
			var it:Dictionary=book[id]
			if it.kind!="perk" or sides[team].told.has(it.of): continue
			# the choice is made already, whichever half: nothing to ask, now or later
			if [id,it.rival].any(func(k): return line.has(k) or known(team,k)):
				sides[team].told[it.of]=true
				continue
			if (not Economy.workshop_perks_on(econ) and count(team,it).have<int(cfg.perk.level)) or not conditions(team,it,{}).is_empty(): continue
			sides[team].told[it.of]=true
			sim.works.log_once(team,"unlocked "+it.of)
			event.emit(team,"unlocked",id)

func learn(team:int,id:String):
	var it:Dictionary=book[id]
	var s:Dictionary=sides[team]
	s.done[id]=true
	match it.kind:
		"tier":
			var purse=sim.purses[team]
			purse.tier=maxi(purse.tier,int(it.level))
			sim.note.emit(team,"Изучен T%d: все заводы собирают новые корпуса и пушки"%int(it.level))
		"open":
			if id!="open_turret": s.open[it.of]=true      # building unlock stays in done; tank-part counts are unchanged
		"mod": s.mod=int(id.right(1))
		"pair": s.half[it.of]=id
		"perk":
			s.half[it.of]=id
			perks.dress_all(team,it.of)
		"percent": percents.learned(team,it)
	sim.works.log_once(team,"study "+id)
	event.emit(team,"studied",id)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("study_learned",team,"Tech.learn",{"study":id,"kind":it.kind})

# The laboratory is gone: what was being studied is lost, most of its price is not.
func razed(b):
	var purse=sim.purses[b.team]
	for i in b.job.queue.size():
		var q=b.job.queue[i]
		var k=float(econ.refund_started) if i==0 and q.left<q.time else 1.
		purse.refund(q.cost*k,q.get("elements",0.)*k)
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("study_aborted",b.team,"Tech.razed",{"laboratory":b.id,"item":q,"refund_m":q.cost*k,"refund_e":q.elements*k,"reason":"laboratory_razed"})
		if i==0: event.emit(b.team,"stopped",q.study)
	b.job.queue.clear()
