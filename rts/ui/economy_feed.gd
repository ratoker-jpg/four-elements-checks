extends RefCounted
# The names of the economy (ui_state.gd of branch "economy", match.works, match.purses) -> the fields of the plates.
# Only reads. Does nothing while the match has no economy. Fields that are already there are left alone.
const UiState=preload("res://rts/ui_state.gd")
const R2=preload("res://rts/r2.gd")
const WORDS={"separator":"сырьё в минералы","powerplant":"даёт энергию","factory":"собирает танки и рабочих","laboratory":"новые корпуса и пушки","workshop":"открывает M3","market":"минералы на элементы","reactor":"+40 %, потом взрыв","shield":"щит для танков"}

static func fill(s:Dictionary,sim,selection,controls):
	var works=sim.get("works")
	if works==null: return
	var econ=sim.econ
	var purse=sim.purses[selection.team]
	s.care=care(sim,selection.team)
	s.blast=blast(sim,selection.team)
	s.free=sim.units_of(selection.team).filter(func(u): return u.worker() and u.idle()).size()
	for u in s.selected: person(u,sim,econ)
	var hulls=[]
	var guns=[]
	var make=null
	var rest=[]
	for c in s.commands:
		var b=c.duplicate()
		b.lack=not b.enabled and (b.reason.begins_with("Не хватает") or b.reason.begins_with("Нет энергии"))
		if b.reason.begins_with("Нужен T"): b.tier=int(b.reason.trim_prefix("Нужен T"))
		if b.id.begins_with("hull_") or b.id.begins_with("gun_"):
			var hull:bool=b.id.begins_with("hull_")
			var id=b.id.trim_prefix("hull_" if hull else "gun_")
			(hulls if hull else guns).append({"id":id,"name":b.label,"key":b.key,"minerals":int(b.price),"energy":purse.energy_of(id) if hull else 0,"selected":b.selected,"enabled":b.enabled,"reason":b.reason,"tier":b.get("tier",0)})
			if b.reason==UiState.CLOSED and s.get("tech"): (hulls if hull else guns)[-1].merge({"study":"open_"+id,"elements":int(s.tech.items["open_"+id].price.elements)})
			continue
		if b.id=="assemble":
			make=b
			continue
		if not b.has("cost"): b.cost=cost(b,purse,econ)
		if b.id=="cancel_order": b.icon="cancel"
		rest.append(b)
	# cells go as the keys lie on the keyboard
	hulls.sort_custom(func(a,b): return "QWERTYU".find(a.key)<"QWERTYU".find(b.key))
	guns.sort_custom(func(a,b): return "ASDFGHJKLZ".find(a.key)<"ASDFGHJKLZ".find(b.key))
	s.commands=rest
	var lead=null
	for u in s.selected: if u.get("active",false): lead=u
	if lead==null or not s.own: return
	var unit=sim.units.get(lead.id)
	if unit==null: return
	if make and s.get("factory")==null:
		var kit=controls.kit
		var f=load("res://rts/ui/feed.gd").facts(kit.hull,kit.gun)
		s.factory={"hulls":hulls,"guns":guns,"queue":line(unit,works,int(econ.queue)),"queue_max":int(econ.queue),
			"choice":{"hull":kit.hull,"gun":kit.gun,"name":UiState.HULLS[kit.hull]+" + "+UiState.GUNS[kit.gun],"facts":[["прочн.",f.hp],["урон",f.damage],["ход",f.speed]],
				"minerals":int(make.price),"energy":purse.energy_of(kit.hull),"enabled":make.enabled,"reason":make.reason,"lack":make.lack}}
	if unit.kind=="laboratory" and s.get("tech") and unit.progress>=1.:
		s.lab_section=controls.lab_section
		s.lab_queue=line(unit,works,int(econ.queue))
	if s.get("factory") and lead.get("tech",{}).has("mod"): s.factory.mod=lead.tech.mod
	if unit.kind=="hq" and s.get("hq")==null: s.hq=headquarters(unit,works,econ,purse)
	if unit.kind=="separator" and s.get("works")==null and R2.on(econ): s.works=R2.facts(sim,unit)
	if unit.kind=="separator" and s.get("works")==null:
		var cycle=works.tech.cycle(unit)
		s.works={"facts":[["Сырьё на складе",str(int(unit.job.store))],["Из %d сырья"%int(cycle.raw),UiState.Names.minerals(int(cycle.minerals))],["И ещё",UiState.Names.elements(int(cycle.elements))]],"work":float(unit.job.cycle)/float(cycle.time)}
	if unit.kind=="powerplant" and s.get("works")==null:
		s.works={"facts":[["Даёт энергии","+%d"%int(econ.energy.plant)],["Всего доступно",str(purse.supply())]]}
	if s.mode=="place" and s.get("build")==null:
		var type:String=controls.place_type
		s.build={"id":type,"name":UiState.NAMES[type],"text":"%d с, %s"%[int(econ.time[type]),WORDS[type]],"minerals":int(purse.price(type)),"elements":int(purse.elements_of(type)),"energy":purse.energy_of(type)}
		var ghost=s.get("ghost",{})
		if ghost and ghost.get("reason","")!="" and s.message=="": s.message=ghost.reason

static func person(u:Dictionary,_sim,econ):
	if not u.has("build"): u.build=u.get("progress",1.)
	if u.has("next_xp"):
		u.ready=u.get("upgrades",0)>0
		u.xp_now=int(u.xp)
		u.xp_need=int(u.next_xp)
		if u.ready or u.next_xp<=0: u.xp=1.
		else: u.xp=clampf(float(u.xp)/u.next_xp,0.,1.)
	if u.has("load"):
		u.cargo=u.load
		u.cargo_max=int(u.get("load_max",econ.cargo))

static func cost(b:Dictionary,purse,econ)->Dictionary:
	var out={"mineral":int(b.get("price",0.)),"element":int(b.get("elements",0.))}
	var kind=b.id.trim_prefix("build_").trim_prefix("train_")
	if b.id.begins_with("train_") or (b.id.begins_with("build_") and b.id!="build_menu"):
		out.merge({"energy":purse.energy_of(kind),"time":int(econ.time[kind])})
		if kind=="powerplant": out.gives=int(econ.energy.plant)
	if b.id=="research" and purse.tier<UiState.Economy.top(econ): out.time=int(econ.tier.research[str(purse.tier+1)].time)
	return out

# The own reactor that burns and is the nearest to its end.
static func blast(sim,team:int):
	var out=null
	var drive=sim.works.late.drive
	for u in sim.units.values():
		if u.team!=team or not drive.burning(u): continue
		if out==null or drive.left(u)<out.left: out={"left":drive.left(u),"at":u.at,"soon":drive.left(u)<=float(drive.cfg.warn)}
	return out

# Who stands without work and what is overlooked; only what the player already owns.
static func care(sim,team:int)->Array:
	var works=sim.works
	var e=sim.purses[team]
	var found={"factory":[],"builder":[],"harvester":[],"ready":[],"separator":[],"laboratory":[],"site":works.build.forsaken(team).map(func(b): return b.id)}
	var tech=works.get("tech")
	var ripe=tech.view(team).items.values().filter(func(it): return it.state=="ready").size() if tech else 0
	for u in sim.units_of(team):
		if u.building():
			if u.progress<1.: continue
			if u.kind=="factory" and u.job.queue.is_empty(): found.factory.append(u.id)
			if u.kind=="laboratory" and ripe and u.job.queue.is_empty(): found.laboratory.append(u.id)
			# more than two full loads lie before the separator
			if u.kind=="separator" and (e.stock>=float(sim.econ.r2.portion)*4. if R2.on(sim.econ) else u.job.store>=float(sim.econ.cargo)*2.): found.separator.append(u.id)
		elif u.worker():
			if u.idle() and (u.kind=="builder" or u.job.get("state","")=="idle"): found[u.kind].append(u.id)
		elif u.kind=="tank" and works.pending(u)>0: found.ready.append(u.id)
	var out=[]
	for q in [["site","build","Стройка брошена","Здание недостроено","Клик покажет её. Выбери строителя и щёлкни по ней правой кнопкой"],["factory","factory","Завод стоит","Завод без заказов","Клик выберет его"],["builder","builder","Строитель ждёт","Строитель без дела","Клик выберет его: дальше B — строить"],["harvester","harvester","Сборщик ждёт","Сборщик без дела","Клик выберет его: дальше правый клик по кристаллам"],["ready","ready","Улучшить","Танки набрали опыт","Клик выберет их: дальше Z — корпус, X — пушка"],["separator","separator","Сырьё копится","Сепаратор не успевает","Строй ещё сепаратор" if not e.deficit() else "Не хватает энергии: нужна электростанция"],["laboratory","laboratory","Лаборатория ждёт","Лаборатория свободна","Клик выберет её: можно изучить %d"%ripe]]:
		var list=found[q[0]]
		if list: out.append({"id":q[0],"icon":q[1],"text":q[2],"count":list.size(),"title":q[3],"more":q[4],"units":list,"urgent":q[0] in ["separator","site"]})
	return out

# Every order of a line can be taken back by itself.
static func line(unit,works,_most:int)->Array:
	var out=[]
	var list=unit.job.queue
	for i in list.size():
		var q=list[i]
		var part=works.produce.progress(unit) if i==0 else 0.
		var item={"progress":part,"begun":part>0.,"cancel":"cancel_queue_%d@%d.%d"%[i,unit.id,q.id]}       # the order clicked, not just its place
		if q.has("hull"): item.merge({"hull":q.hull,"gun":q.gun,"name":UiState.HULLS[q.hull]+" + "+UiState.GUNS[q.gun]})
		elif q.has("study"): item.merge({"study":q.study,"kind":"laboratory","name":"Исследование"})
		else: item.merge({"kind":q.kind,"name":UiState.NAMES[q.kind]})
		out.append(item)
	return out

static func headquarters(unit,works,econ,purse)->Dictionary:
	var out={"research":null,"next":null,"queue":line(unit,works,int(econ.queue))}
	var r=works.research[unit.team]
	if r: out.research={"tier":r.tier,"progress":1.-r.left/r.time,"left":r.left}
	if purse.tier>=3: return out
	var tier=purse.tier+1
	var q=econ.tier.research[str(tier)]
	var n={"tier":tier,"minerals":int(q.minerals),"elements":int(q.elements),"time":int(q.time),"cap_from":int(econ.energy.cap[tier-2]),"cap_to":int(econ.energy.cap[tier-1]),"hulls":[],"guns":[]}
	for h in UiState.HULLS: if int(econ.tier.hull[h])==tier: n.hulls.append({"id":h,"name":UiState.HULLS[h]})
	for g in UiState.GUNS: if int(econ.tier.gun[g])==tier: n.guns.append({"id":g,"name":UiState.GUNS[g]})
	n.later=tier>UiState.Economy.top(econ)      # the next level is not in the game yet: no price, no seconds
	out.next=n
	return out

# Rows of the page after a match; null without an economy.
# `teams`: the sides in the order of the columns. A row: its name and a number for each of them.
static func rows(sim,teams:Array)->Array:
	var works=sim.works
	var out=[["Танков собрано"],["Танков потеряно"],["Сырья добыто"],["Зданий построено"],["Урон нанесён"]]
	for team in teams:
		var s=works.stats[team]
		var values=[s.tanks,s.lost,int(sim.purses[team].mined),s.built,int(s.damage)]
		for i in out.size(): out[i].append(values[i])
	return out
