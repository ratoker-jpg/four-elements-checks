extends RefCounted
# Everything an interface has to show, already worked out. The interface draws it and calls controls.command(id).
signal changed(state)
signal alert(point,text)
const R2=preload("res://rts/r2.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const K4BuildingLevels=preload("res://rts/k4_building_levels.gd")
const TurretRule=preload("res://rts/k4_turret.gd")
const Names=preload("res://rts/names.gd")
const SRules=preload("res://rts/s_rules.gd")
const Flow=preload("res://rts/flow.gd")
const HULLS=Names.HULLS
const GUNS=Names.GUNS
const NAMES={"builder":Names.WORKERS.builder,"harvester":Names.WORKERS.harvester,"hq":Names.BUILDINGS.hq,"separator":Names.BUILDINGS.separator,"powerplant":Names.BUILDINGS.powerplant,"factory":Names.BUILDINGS.factory,"laboratory":Names.BUILDINGS.laboratory,"turret":Names.BUILDINGS.turret,"radar":Names.BUILDINGS.radar,"outpost":Names.BUILDINGS.outpost,"workshop":Names.BUILDINGS.workshop,"market":Names.BUILDINGS.market,"reactor":Names.BUILDINGS.reactor,"shield":Names.BUILDINGS.shield}
const LABELS={"move":"Ехать","attack_move":"Атака до точки","stop":"Стоп","hold":"Держать","patrol":"Патруль","gather":"Копать","return_cargo":"Сдать груз","build_menu":"Строить","build_separator":"Сепаратор","build_powerplant":"Электростанция","build_factory":"Завод","build_laboratory":"Лаборатория","build_turret":"Турель","build_radar":"Радар","build_outpost":"Форпост","build_workshop":"Оружейный цех","build_market":"Торговый центр","build_reactor":"Форсажный реактор","build_shield":"Генератор щита","trade_elements":"Купить элементы","trade_minerals":"Продать элементы","ignite":"Запустить реактор","ward":"Дать щит","cancel":"Отмена","cancel_order":"Отменить последнее","rotate":"Повернуть","rally":"Точка сбора","assemble":"Собрать","research":"Изучить","train_harvester":Names.WORKERS.harvester,"train_builder":Names.WORKERS.builder,"upgrade_hull":"Улучшить корпус","upgrade_gun":"Улучшить пушку","demolish":"Снести"}
const POSTS=["turret","radar","outpost"]
# The line of the card while one of them is being placed; the other buildings have theirs in ui/economy_feed.gd.
# Profile S has other words for the turret: it belongs to a base, rts/construct.gd
const POST_WORDS={"turret":"только на своей земле","radar":"далеко слышит врага","outpost":"принимает руду вдали"}
const MODES={"move":"куда ехать","attack_move":"куда атаковать","patrol":"докуда патрулировать","gather":"что копать","build":"что строить","rally":"точку сбора","place":"где строить","ward":"танк, которому дать щит"}
const CLOSED="Открой в лаборатории"
const Economy=preload("res://rts/economy.gd")
var sim
var selection
var controls
var state={}
var alerts=[]              # {point,text,time}
var message=""
var message_time=0.
var message_at=Vector2.INF   # where it happened, INF when nowhere in particular
var lost=""                  # the last of a trade has fallen: it stays on the line, other words join it
var lost_till=0.
var key_names={}
var flow                     # raw material a minute and who takes the energy

func _init(match_,selection_,controls_):
	sim=match_
	flow=Flow.new(sim)
	selection=selection_
	controls=controls_
	var raw=JSON.parse_string(FileAccess.get_file_as_string("res://rts/hotkeys.json"))
	for k in raw: key_names[k]=str(raw[k]).replace("+"," ")
	sim.alarm.connect(on_alarm)
	sim.note.connect(func(team,t):
		var at=sim.note_at
		sim.note_at=Vector2.INF
		if team==selection.team:
			post(t,at,4.)
			refresh())
	controls.note.connect(func(t):
		post(t,Vector2.INF,3.)
		refresh())
	controls.alert_point=last_alert
	sim.unit_gone.connect(last_worker)

func post(t:String,at:Vector2,seconds:float):
	if sim.clock<lost_till:
		message=lost+" · "+t
		message_time=maxf(message_time,sim.clock+seconds)
		return
	message=t
	message_at=at
	message_time=sim.clock+seconds

# The last one of a trade is gone: without it the economy stands, so it is said.
func last_worker(u):
	if u.team!=selection.team or not u.kind in Names.WORKERS or sim.out(u.team): return
	if sim.units_of(u.team).any(func(v): return v!=u and v.kind==u.kind): return
	lost=(lost+" · " if sim.clock<lost_till else "")+"Последний %s погиб"%Names.who(u.kind)
	lost_till=sim.clock+6.
	message=lost
	message_at=u.pos()
	message_time=lost_till
	refresh.call_deferred()

func on_alarm(team:int,p:Vector2,text:String):
	if team!=selection.team: return
	var cfg=sim.book.alerts
	# the same place again is not news, unless something weightier is hit there
	for a in alerts:
		if sim.clock-a.time<cfg.gap and a.point.distance_to(p)<cfg.near and Names.weight(a.text)>=Names.weight(text): return
	alerts.append({"point":p,"text":text,"time":sim.clock})
	if alerts.size()>8: alerts.pop_front()
	alert.emit(p,text)

# The one to look at: the weightiest of those still told, else the last one.
static func chief(list:Array,now:float,seconds:float):
	var best=null
	for a in list: if now-a.time<=seconds and (best==null or Names.weight(a.text)>=Names.weight(best.text)): best=a
	return best
const TOLD=8.                # seconds an alarm stays on the plate
func last_alert():
	var a=chief(alerts,sim.clock,TOLD)
	if a==null: a=chief(alerts.slice(-1),sim.clock,sim.book.alerts.life)
	return null if a==null else a.point

func name_of(u)->String:
	if u.c: return "%s M%d + %s M%d"%[HULLS[u.body.hull_type],u.body.hull_mod,GUNS[u.body.turret_type],u.body.turret_mod]
	if u.kind=="factory" and FactoryLevels.on(sim.econ) and (u.team==selection.team or sim.visible_to(selection.team,u)): return "Завод T%d"%FactoryLevels.level(u)
	return NAMES[u.kind]

func unit(u)->Dictionary:
	var d={"id":u.id,"team":u.team,"kind":u.kind,"type":u.type(),"name":name_of(u),"short":HULLS[u.body.hull_type]+"+"+GUNS[u.body.turret_type] if u.c else NAMES[u.kind],"hp":u.hp(),"max_hp":u.max_hp(),"order":u.order.type,"queued":u.queue.size(),"active":u.type()==selection.sub,"progress":u.progress}
	var works=sim.works
	if u.m: d.in_water=u.m.wet
	if u.c:
		var xp:bool=not SRules.no_xp(sim.econ)
		if xp: d.merge({"xp":int(u.xp),"next_xp":next_xp(u),"upgrades":works.pending(u)})
		if PaidMods.on(sim.econ) and u.team==selection.team:
			d.paid_mods=true
			if xp: d.next_xp=0
			var job=u.job.get("paid_install")
			if job!=null: d.paid_install={"left":job.left,"time":job.time,"quote":job.quote}
	elif u.kind=="harvester":
		d.load=int(u.job.load)
		d.load_max=int(sim.works.harvest.capacity(u))
	elif u.kind=="factory" and FactoryLevels.on(sim.econ) and (u.team==selection.team or sim.visible_to(selection.team,u)): d.level=FactoryLevels.level(u)
	elif u.kind=="turret":
		d.level=int(u.job.get("level",1))
		if u.team==selection.team and TurretRule.heat_on(sim.econ): d.turret_heat=TurretRule.facts(sim.econ,u.job)
	elif u.kind=="hq" and "tier" in u.body and u.body.tier>1: d.level=u.body.tier      # the picture of the house that stands
	if u.building() and u.team==selection.team:
		# what the building is making, first in the line with its progress
		d.queue=u.job.queue.map(func(q): return {"name":HULLS[q.hull]+" + "+GUNS[q.gun] if q.has("hull") else ("Исследование" if q.has("study") else NAMES[q.kind]),"cost":q.cost})
		if tech(): d.tech=tech().unit_view(u)
		d.late=works.late.unit_view(u)
		d.done=works.produce.progress(u)
		d.rally=u.job.rally
		if u.kind=="separator": d.store=int(sim.purses[u.team].stock if R2.on(sim.econ) else u.job.store)
		if u.kind=="hq" and works.research[u.team]!=null:
			var r=works.research[u.team]
			d.research={"tier":r.tier,"done":1.-r.left/r.time}
	elif u.kind=="reactor": d.late=works.late.unit_view(u)      # everybody who sees it knows whether it burns
	return d

# The studies, once the match has them: reports/59_contract.md
var stand_in=null              # for checks: a made-up one instead of that of the match
func tech(): return stand_in if stand_in else sim.works.get("tech")
# What the laboratory offers, null when there is nothing to study at all: then the screen is as it was without it.
func studies():
	var v=tech().view(selection.team,selection.mine().filter(func(u): return u.kind=="laboratory" and u.progress>=1.)) if tech() else null
	return v if v and v.items else null
# Why this hull or gun cannot be ordered yet: the level first, then the laboratory.
func closed_kit(id:String,need:int,purse)->String:
	if need>purse.tier: return Economy.refusal(sim.econ,need)
	if tech()==null: return ""
	var it=state.tech.items.get("open_"+id) if state.get("tech") else tech().view(selection.team).items.get("open_"+id)
	return "" if it==null or it.state=="taken" else CLOSED

func next_xp(u)->int:
	var waiting:int=sim.works.pending(u)
	var taken=u.ups+waiting
	var steps=sim.econ.xp.steps
	return int(steps[taken]) if taken<steps.size() and sim.works.room(u)>waiting else 0

# What a level of this part would give, in numbers.
static func gain(u,part:String)->String:
	var t=u.body
	var mod:int=t.hull_mod if part=="hull" else t.turret_mod
	if mod>=3: return ""
	var F=load("res://rts/ui/feed.gd")
	var a=F.facts(t.hull_type,t.turret_type,t.hull_mod,t.turret_mod)
	var b=F.facts(t.hull_type,t.turret_type,t.hull_mod+int(part=="hull"),t.turret_mod+int(part=="gun"))
	var head="M%d → M%d: "%[mod,mod+1]
	if part=="hull": return head+"прочность %s → %s, ход %s → %s м/с"%[a.hp,b.hp,a.speed,b.speed]
	return head+"урон %s → %s"%[a.damage,b.damage]

# One button: its key, whether it can be pressed, and why not.
func button(id:String,label:="",reason:="",price:=0.,elements:=0.)->Dictionary:
	return {"id":id,"key":key_names.get(id,""),"label":label if label else LABELS[id],"enabled":reason=="","reason":reason,"price":price,"elements":elements,"selected":controls.mode==id or (controls.mode=="place" and id=="build_"+controls.place_type)}

# What is about to be placed, for the three the plate of the economy has no words for.
func post_card():
	var type:String=controls.place_type
	if controls.mode!="place" or not type in POSTS: return null
	return {"id":type,"name":NAMES[type],"text":"%d с, %s"%[int(sim.econ.time[type]),"у штаба или Форпоста, до %d"%int(sim.econ.s.turret_bases.max) if type=="turret" and SRules.on(sim.econ,"turret_bases") else POST_WORDS[type]],"minerals":int(sim.econ.price[type]),"energy":sim.purses[selection.team].energy_of(type)}

# UI's ready gate for a queued command, in the same selection order as Orders.issue/work.
func ready_queue(kind:String,need:int=1):
	var ready=selection.mine().filter(func(v): return v.alive and sim.orders.can(v.kind,kind) and v.progress>=1.)
	ready.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
	if FactoryLevels.on(sim.econ) and (kind=="produce" or (kind=="train" and not SRules.local_workers(sim.econ))):
		var legal=ready.filter(func(v): return FactoryLevels.can_make(v,need)=="")
		if legal: ready=legal
	return ready[0] if ready else null

# The command card of the active type.
func commands()->Array:
	if not selection.own(): return []
	var list=selection.active()
	if list.is_empty(): return []
	var u=list[0]
	var team=selection.team
	var purse=sim.purses[team]
	var works=sim.works
	if controls.mode in ["build","place"]:
		var out=[]
		for type in works.build.TYPES:
			# a building appears here when the rules know its price and have not switched it off
			if not sim.econ.price.has(type) or (type in POSTS and not sim.traits.rule(type).on) or works.late.closed(type)!="": continue
			var need:int=Economy.building_tier(sim.econ,type)
			var reason=Economy.refusal(sim.econ,need) if need>purse.tier else TurretRule.refusal(sim.econ,works.tech,team,type)
			if reason=="": reason=works.build.needs_factory(team,type)
			if type=="reactor" and works.late.drive.reusable_on() and need<=purse.tier:
				var limit:String=works.late.drive.construction_refusal(works.build.count_of(team,type))
				if limit!="": reason=limit
			if reason=="": reason=purse.shortage(purse.price(type),purse.elements_of(type))
			if reason=="": reason=purse.no_energy(purse.energy_of(type),works.build.credit(selection.mine()))
			out.append(button("build_"+type,"",reason,purse.price(type),purse.elements_of(type)))
			# Profile S: one ceiling for the whole match, and what a station adds over it is only a spare one
			if type=="powerplant" and SRules.lab_tiers(sim.econ) and int(sim.econ.energy.hq)*purse.hq+int(sim.econ.energy.plant)*purse.plants>=purse.cap(): out[-1].hint="Потолок %d уже достигнут: эта будет только про запас"%purse.cap()
			if type=="workshop" and Economy.workshop_perks_on(sim.econ): out[-1].about="Открывает платные исследования перков и прибавок в лаборатории"
			if type=="reactor" and works.late.drive.reusable_on(): out[-1].hint="Один многоразовый реактор. Не взрывается"
			# the tile draws a photo only for the names it lists (ui/pane.gd); till these three are there, the sign of building
			if type in POSTS: out[-1].icon=type if type in load("res://rts/ui/pane.gd").SHOTS else "build"
			if need>Economy.top(sim.econ): out[-1].tier=need      # the lock of its level on the tile
		if controls.mode=="place": out.append(button("rotate"))
		out.append(button("cancel"))
		return out
	var out=[]
	match u.kind:
		"builder": for id in ["move","stop","hold","patrol","build_menu"]: out.append(button(id))
		"harvester":
			for id in ["move","stop","hold","patrol","gather"]: out.append(button(id))
			out.append(button("return_cargo","","" if selection.mine().any(func(v): return v.alive and sim.orders.can(v.kind,"return_cargo") and v.job.load>0.) else "Кузов пустой"))
			if R2.on(sim.econ): out[-1].about="Везёт сырьё в штаб или Форпост"
		"tank":
			for id in ["move","attack_move","stop","hold","patrol"]: out.append(button(id))
			if PaidMods.on(sim.econ):
				for part in ["hull","gun","both"]:
					var q=PaidMods.install_quote(sim,u,part)
					var why=PaidMods.install_refusal(sim,u,part)
					out.append(button("upgrade_"+part,"Поставить корпус M%d"%mini(3,u.body.hull_mod+1) if part=="hull" else "Поставить пушку M%d"%mini(3,u.body.turret_mod+1) if part=="gun" else "Поднять корпус и пушку на ступень",why,q.get("minerals",0.),q.get("elements",0.)))
					var takes:=float(q.get("seconds",0.))
					out[-1].hint="На выбранном танке, вне боя"+(" · %d с"%ceili(takes) if takes>0. else "")
					out[-1].about="Улучшение за элементы" if SRules.no_xp(sim.econ) else "Модификация за элементы, опыт для неё не нужен"
					out[-1].cost={"mineral":q.get("minerals",0.),"element":q.get("elements",0.),"time":q.get("seconds",0.)}
					if part=="both": out[-1].icon="ready"
				if u.job.get("paid_install")!=null: out.append(button("cancel_order","Отменить улучшение"))
			else:
				for part in ["hull","gun"]:
					var mod=func(v): return v.body.hull_mod if part=="hull" else v.body.turret_mod
					var open_=list.filter(func(v): return works.closed(v.team,mod.call(v),v)=="")
					var fit=open_.filter(func(v): return works.pending(v)>0)
					var best=fit[0] if fit else (open_.reduce(func(a,v): return v if v.xp>a.xp else a) if open_ else null)
					var reason=""
					if best==null: reason=works.closed(team,mod.call(list[0]),list[0])
					elif not fit: reason="Опыт %d из %d"%[int(best.xp),next_xp(best)] if next_xp(best)>0 else "Опыта пока мало"
					out.append(button("upgrade_"+part,"",reason))
					if best!=null: out[-1].hint=gain(best,part)
			# a shield for those who are selected, once the side has a generator
			if not works.late.standing(team,"shield").is_empty(): out.append(button("ward","",works.late.ward.can(team)))
		"market":
			for to in ["elements","minerals"]:
				var q=works.late.trade.deal(to)
				out.append(button("trade_"+to,"",works.late.trade.can(team,to),float(q.minerals) if to=="elements" else 0.,float(q.elements) if to=="minerals" else 0.))
				out[-1].hint="%s за %s"%([Names.elements(int(q.elements)),Names.minerals(int(q.minerals))] if to=="elements" else [Names.minerals(int(q.minerals)),Names.elements(int(q.elements))])
		"reactor":
			var burning:bool=works.late.drive.burning(u)
			if works.late.drive.reusable_on():
				out.append(button("ignite","",works.late.drive.can_ignite(u)))
				out[-1].hint="Многоразовый форсаж: потом перегрев и перезарядка, без взрыва"
			else:
				out.append(button("ignite","","Ещё строится" if u.progress<1. else ("Уже горит, погасить нельзя" if burning else "")))
				out[-1].hint="Погасить будет нельзя. Замедленные здания не ускорит"
		"shield": out.append(button("ward","",works.late.ward.can(team,list)))
		"hq" when SRules.lab_tiers(sim.econ):      # Profile S: nothing to study here; workers when they are made here
			if SRules.local_workers(sim.econ):
				var crew_gate=ready_queue("train")
				for kind in ["harvester","builder"]: out.append(button("train_"+kind,"",works.produce.can_worker(team,kind,crew_gate if crew_gate!=null else u),purse.price(kind)))
			out.append(button("rally"))
		"outpost" when SRules.local_workers(sim.econ):
			var crew_gate=ready_queue("train")
			if crew_gate!=null:
				for kind in ["harvester","builder"]: out.append(button("train_"+kind,"",works.produce.can_worker(team,kind,crew_gate),purse.price(kind)))
				out.append(button("rally"))
		"hq":
			var tier=mini(3,purse.tier+1)
			var r=sim.econ.tier.research[str(maxi(2,tier))]
			var shut:bool=tier>Economy.top(sim.econ)      # not yet in the game: no price to save for
			out.append(button("research","Изучить T%d"%tier,works.produce.can_research(team),0 if shut else r.minerals,0 if shut else r.elements))
			out.append(button("rally"))
		"separator":
			if R2.on(sim.econ) and u.progress>=1.:
				var to:=1-R2.mode(u)
				out.append(button("modification:%d"%to,"Выдавать элементы" if to==1 else "Выдавать минералы"))
				out[-1].hint="Со следующей порции"
				if R2.level(u)<3 and u.job.get("refit")==null:
					var next:=R2.level(u)+1
					var q:Dictionary=sim.econ.r2.upgrade[str(next)]
					var grows:bool=SRules.free_levels(sim.econ)      # Profile S: the level of the house is not the T of the side
					out.append(button("refit","Сепаратор: уровень %d"%next if grows else "Улучшить до T%d"%next,R2.level_refusal(sim,u),float(q.minerals),float(q.elements)))
					out[-1].hint="%d сырья в минуту, пока улучшается — %s"%[int(R2.speed(sim.econ,next)),"работает" if grows else "стоит"]
		"radar","laboratory":
			if K4BuildingLevels.on(sim.econ,u.kind) and u.progress>=1. and K4BuildingLevels.level(sim.econ,u)<3 and u.job.get("refit")==null:
				var next:=K4BuildingLevels.level(sim.econ,u)+1
				var q:=K4BuildingLevels.quote(sim.econ,u)
				var own:bool=SRules.free_levels(sim.econ)      # Profile S: the level of the house, in plain words
				if not q.is_empty():
					var words:String="%s: уровень %d"%[NAMES[u.kind],K4BuildingLevels.told(sim.econ,u.kind,next)] if own else "Улучшить до T%d"%next
					out.append(button("refit",words,K4BuildingLevels.refusal(sim,u),float(q.minerals),float(q.elements)))
					var more:=roundi(100.*(K4BuildingLevels.at(sim.econ,u.kind,next)/K4BuildingLevels.multiplier(sim.econ,u)-1.))
					if own: out[-1].hint=("Слышит врага дальше на %d %%; %d с"%[more,int(q.time)] if u.kind=="radar" else "Изучает быстрее на %d %%; %d с, изучение на это время стоит"%[more,int(q.time)])
					else: out[-1].hint=("%d %% базового радиуса"%roundi(100.*K4BuildingLevels.at(sim.econ,u.kind,next)) if u.kind=="radar" else "%d %% базовой скорости исследований"%roundi(100.*K4BuildingLevels.at(sim.econ,u.kind,next)))+"; %d с"%int(q.time)
		"turret":
			var q:Dictionary=sim.traits.rule("turret").upgrade
			if not SRules.on(sim.econ,"turret_bases") and u.progress>=1. and u.job.get("level",1)<2 and u.job.get("growing",0.)<=0.:
				out.append(button("upgrade_gun","Вторая пушка",purse.shortage(float(q.minerals)),float(q.minerals)))
		"factory":
			var hull:String=controls.kit.hull
			var gun:String=controls.kit.gun
			for h in HULLS:
				var need=int(sim.econ.tier.hull[h])
				var why=closed_kit(h,need,purse)
				if why=="" and FactoryLevels.on(sim.econ) and not list.any(func(f): return FactoryLevels.can_make(f,need)==""): why=FactoryLevels.can_make(u,need)
				out.append(button("hull_"+h,HULLS[h],why,float(purse.part_price("hull",h)[0]),float(purse.part_price("hull",h)[1])))
				out[-1].selected=h==hull
			for g in GUNS:
				var need=int(sim.econ.tier.gun[g])
				var why=closed_kit(g,need,purse)
				if why=="" and FactoryLevels.on(sim.econ) and not list.any(func(f): return FactoryLevels.can_make(f,need)==""): why=FactoryLevels.can_make(u,need)
				out.append(button("gun_"+g,GUNS[g],why,float(purse.part_price("gun",g)[0]),float(purse.part_price("gun",g)[1])))
				out[-1].selected=g==gun
			var gate=u
			if FactoryLevels.on(sim.econ):
				var legal=list.filter(func(f): return FactoryLevels.can_make(f,purse.tank_tier(hull,gun))=="")
				legal.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
				if legal: gate=legal[0]
			var mh:int=controls.paid_kit.hull if PaidMods.on(sim.econ) else 0
			var mg:int=controls.paid_kit.gun if PaidMods.on(sim.econ) else 0
			var shortest=ready_queue("produce",purse.tank_tier(hull,gun))
			if shortest!=null: gate=shortest
			var reason="Ещё строится" if gate.progress<1. else works.produce.can_tank(team,hull,gun,gate,mh,mg)
			var offer=works.produce.tank_offer(gate,hull,gun,mh,mg) if works.produce.has_method("tank_offer") else {"minerals":purse.tank_price(hull,gun)}
			out.append(button("assemble","Собрать %s + %s"%[HULLS[hull],GUNS[gun]],reason,float(offer.minerals),float(offer.get("elements",0.))))
			if FactoryLevels.on(sim.econ) or PaidMods.on(sim.econ): out[-1].time=float(offer.get("time",sim.econ.time.tank))
			if PaidMods.on(sim.econ):
				out[-1].paid_mods=true
				out[-1].hull_mod=mh
				var free:int=works.tech.free_gun(gate)
				out[-1].gun_mod=maxi(mg,free)
				out[-1].gun_free=free      # what any gun comes out with here, the one hovered too
				out[-1].stage_options={}
				for part in ["hull","gun"]:
					var given:int=free if part=="gun" else 0
					out[-1].stage_options[part]=range(4).map(func(n): return {"stage":n,"reason":"Закалка: пушка сразу M%d"%given if n<given else "" if n==given and given>0 else PaidMods.refusal(sim,team,part,controls.kit[part],n)})
			var crew=ready_queue("train")
			var crew_gate=crew if crew!=null else u
			if FactoryLevels.on(sim.econ):
				var legal=list.filter(func(f): return FactoryLevels.can_make(f,1)=="")
				legal.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
				if legal: crew_gate=legal[0]
			if not SRules.local_workers(sim.econ):
				for kind in ["harvester","builder"]: out.append(button("train_"+kind,"","Ещё строится" if crew_gate.progress<1. else works.produce.can_worker(team,kind,crew_gate),purse.price(kind)))
			if FactoryLevels.on(sim.econ) and FactoryLevels.level(u)<3 and u.progress>=1.:
				var q=FactoryLevels.quote(sim,u)
				var next=FactoryLevels.level(u)+1
				out.append(button("factory_level","Завод до T%d"%next,FactoryLevels.refusal(sim,u),float(q.minerals),float(q.elements)))
				out[-1].icon="factory"
				out[-1].time=float(q.time)
				out[-1].hint="%d с, пока улучшается — стоит"%int(q.time)
				if FactoryLevels.upgrading(u): out[-1].done=clampf(1.-u.job.refit.left/u.job.refit.time,0.,1.)
			out.append(button("rally"))
	if u.building() and u.kind!="hq" and u.progress<1.:
		var parallel=(u.kind=="factory" and ready_queue("produce")!=null) or (u.kind=="outpost" and SRules.local_workers(sim.econ) and ready_queue("train")!=null)
		if parallel:
			# Group production is available. Single-site cancellation remains on its own selection.
			pass
		else: out=[button("cancel_order","Отменить стройку")]
	elif u.building() and (u.job.queue.size()>0 or works.tech.refitting(u) or (u.kind=="hq" and works.research[team]!=null)): out.append(button("cancel_order"))
	var doomed:Array=controls.demolition_targets()
	if doomed:
		# the reason of 446: greyed only when none of the chosen may be taken down
		var held:Array=doomed.map(func(x): return works.build.leaves_turrets(x))
		out.append(button("demolish","",held[0] if held.all(func(r): return r!="") else ""))
		var rule=sim.traits.rule("demolish")
		var m:=0.
		var e:=0.
		for b in doomed:
			m+=float(b.job.cost)*float(rule.share)
			e+=float(b.job.get("elements",0.))*float(rule.share)
		out[-1].hint="Удерживай: снесётся %s, вернётся %d минералов"%[controls.demolition_names(doomed),int(m)]+(" и %d элементов"%int(e) if e>0. else "")
		out[-1].done=clampf(controls.demolishing/float(rule.hold),0.,1.)
	for b in out:
		# where the letter is busy the building takes it with Shift (controls.gd)
		if b.id in ["refit","factory_level"] and controls.shifted(u.kind,controls.lab_section,sim.econ,"refit"): b.key="Shift "+str(key_names.get("refit",""))
		if b.id in ["rally","train_harvester","train_builder"] and controls.shifted(u.kind,controls.lab_section,sim.econ,b.id): b.key="Shift "+str(key_names.get(b.id,""))
		if b.id=="demolish": b.key="Ctrl D"
	return out

# Out, with an ally or without: the player only looks, up to the page of the result.
func watching()->bool: return sim.out(selection.team)
# While the ally fights on there is nothing else to say to him, so that stays on the screen.
func words()->String:
	if sim.clock<message_time: return message
	if not watching() or sim.defeated(selection.team) or sim.winner>=0: return ""
	message_at=Vector2.INF
	var notice=sim.fallen_notice(selection.team)
	return notice if notice!="" else sim.ALONE

func refresh():
	# Also guard refreshes outside the frame loop. Clearing emits changed once.
	selection.prune_hidden()
	# a place that was being picked is not needed any more
	if watching() and controls.mode: controls.set_mode("")
	var groups=[]
	for n in 10:
		var g=selection.groups[n]
		if g: groups.append({"n":n,"count":g.size(),"kind":g[0].kind,"name":name_of(g[0])})
	var shown=selection.picked.map(unit)
	var team=selection.team
	var p=sim.purses[team]
	var ghost={}
	if controls.mode=="place": ghost=controls.ghost(controls.mouse)
	state={
		"selected":shown,"own":selection.own(),"subgroup":selection.sub,"types":selection.types(),
		"commands":commands(),"mode":controls.mode,"mode_text":MODES.get(controls.mode,""),"ghost":ghost,
		"groups":groups,"alerts":alerts.filter(func(a): return sim.clock-a.time<sim.book.alerts.life),
		"build":post_card(),
		"minerals":p.minerals,"elements":p.elements,"paid_mods":PaidMods.on(sim.econ),"tier":p.tier,"energy":{"used":p.used(),"supply":p.supply(),"cap":p.cap(),"deficit":p.deficit(),"parts":flow.energy(team)},"raw":flow.raw(team),
		"clock":sim.clock,"winner":sim.winner,"defeated":sim.defeated(team),"watching":watching(),"paused":controls.paused,
		"tech":studies(),
		"summary":sim.works.summary(team) if sim.winner>=0 or sim.defeated(team) else "",
		"message":words(),
	}
	changed.emit(state)

# The stand-in text screen until the real interface arrives.
func line()->String:
	if state.is_empty(): return ""
	var e=state.energy
	var top="Минералы %d · элемент %d · энергия %d из %d (потолок %d) · T%d"%[int(state.minerals),int(state.elements),e.used,e.supply,e.cap,state.tier]
	if e.deficit: top+=" · НЕ ХВАТАЕТ ЭНЕРГИИ: сепараторы и заводы стоят"
	var s=""
	var picked=state.selected
	if picked.is_empty(): s="ЛКМ или рамка выбрать · F2 вся армия · F1 свободный рабочий · Backspace штаб · F10 пауза и выход"
	else:
		var count={}
		for u in picked:
			# many machines: levels are dropped so the line stays short
			var k=("▸ " if u.active and state.types.size()>1 else "")+(u.name if picked.size()<4 else u.short)
			count[k]=count.get(k,0)+1
		s=("" if state.own else "ЧУЖОЙ: ")+", ".join(count.keys().map(func(k): return "%s ×%d"%[k,count[k]] if count[k]>1 else k))
		if picked.size()==1: s+=details(picked[0])
		var cards=state.commands
		if cards:
			var factory=cards.any(func(c): return c.id=="assemble")
			if factory:
				for part in ["hull_","gun_"]:
					s+="\n"+"  ".join(cards.filter(func(c): return c.id.begins_with(part)).map(func(c): return "%s%s %s %d%s"%["▸" if c.selected else "",c.key,c.label,c.price,"" if c.enabled else " ("+c.reason.to_lower()+")"]))
				cards=cards.filter(func(c): return not (c.id.begins_with("hull_") or c.id.begins_with("gun_")))
			s+="\n"+"   ".join(cards.map(func(c):
				var t="[%s] %s"%[c.key,c.label]
				if c.price>0.: t+=" %d"%c.price
				if c.elements>0.: t+="+%d эл."%c.elements
				if not c.enabled: t+=" ("+c.reason.to_lower()+")"
				return t))
			if state.own and picked[0].kind in ["tank","builder","harvester"]: s+="   ПКМ умный приказ · Shift очередь"
	if state.groups: s+="\nГруппы: "+"  ".join(state.groups.map(func(g): return "%d(%d)"%[g.n,g.count]))
	if state.mode=="place":
		var g=state.ghost
		s="ЛКМ поставить · R повернуть ворота · Shift ещё одно · Esc отмена"+("\n"+g.reason if g and g.reason else "")+"\n"+s
	elif state.mode: s="Выбери, "+state.mode_text+" (ЛКМ) · Esc отмена\n"+s
	s=top+"\n"+s
	if state.message: s=state.message+"\n"+s
	if state.paused: s="ПАУЗА · F10 продолжить · Q выйти из игры"
	if state.winner>=0 or state.defeated: s=("ПОБЕДА" if sim.won(selection.team) else "ПОРАЖЕНИЕ")+"\n"+state.summary+"\nF10, затем Q — выйти\n"+("" if not state.paused else "ПАУЗА · F10 продолжить · Q выйти из игры")
	return s

func details(u:Dictionary)->String:
	var s="   прочность %d из %d"%[ceili(u.hp),u.max_hp]
	if u.get("in_water",false): s+="   в воде"
	if u.progress<1.: s+="   строится %d%%"%int(u.progress*100.)
	if u.has("next_xp"):
		s+="   опыт %d"%u.xp
		if u.next_xp>0: s+=" из %d"%u.next_xp
		if u.upgrades>0: s+="   МОЖНО УЛУЧШИТЬ"
	if u.has("load"): s+="   в кузове %d"%u.load
	if u.has("store"): s+="   сырьё %d"%u.store
	if u.get("queue",[]).size()>0:
		s+="\nОчередь: "+", ".join(u.queue.map(func(q): return q.name))+"   готово %d%%"%int(u.done*100.)
	if u.has("research"): s+="\nИзучается T%d: %d%%"%[u.research.tier,int(u.research.done*100.)]
	return s
