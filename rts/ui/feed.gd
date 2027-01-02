extends RefCounted
# Between ui_state.gd and the plates. Whatever ui_state already gives is passed on untouched; what it does not give yet
# is filled with a harmless default, so the interface works before the economy and after it. The full list of fields
# is in reports/37_ui.md and, as living data, in mock_state.gd.
const UiState=preload("res://rts/ui_state.gd")
const HullHp=preload("res://rts/hull_hp.gd")
const Study=preload("res://rts/ui/study.gd")
const Controls=preload("res://rts/controls.gd")
const ICONS={"attack_move":"attack","build_menu":"build","return_cargo":"back","build_separator":"separator","build_powerplant":"powerplant","build_factory":"factory","build_laboratory":"laboratory","build_turret":"turret","build_radar":"radar","build_outpost":"outpost","build_workshop":"workshop","build_market":"market","build_reactor":"reactor","build_shield":"shield","trade_elements":"separator_elements","trade_minerals":"separator_minerals","ignite":"reactor","ward":"titan_cover","train_harvester":"harvester","train_builder":"builder","idle_worker":"idle","rotate":"spin","cancel_order":"cancel","modification:0":"separator_minerals","modification:1":"separator_elements","refit":"separator"}
const SHORT={"attack_move":"Атака","build_powerplant":"Станция","build_workshop":"Цех","build_market":"Торг. центр","build_reactor":"Реактор","build_shield":"Щит","trade_elements":"Купить","trade_minerals":"Продать","ignite":"Запуск","ward":"Щит","return_cargo":"Сдать","idle_worker":"Рабочий","army":"Армия","upgrade_hull":"Корпус","upgrade_gun":"Пушка","train_harvester":UiState.NAMES.harvester,"train_builder":UiState.NAMES.builder,"rally":"Сбор","cancel":"Отмена","cancel_order":"Отмена","demolish":"Снести","rotate":"Поворот","research":"Изучить","modification:0":"Минералы","modification:1":"Элементы","refit":"Уровень"}
# What a button does, for the hint.
const ABOUT={"move":"Едет не останавливаясь, стреляет на ходу","attack_move":"Едет и дерётся со всеми, кого встретит","stop":"Бросает приказ, отвечает на огонь","hold":"Не сходит с места, стреляет по тем, кто рядом","patrol":"Ездит туда и обратно, пока не отменишь",
	"gather":"Дальше клик по кристаллам","return_cargo":"Везёт сырьё в штаб или сепаратор","build_menu":"Сепаратор, электростанция, завод, лаборатория",
	"build_separator":"Делает из сырья минералы и элемент","build_powerplant":"Без энергии заводы и сепараторы стоят","build_factory":"Собирает танки","build_laboratory":"Открывает корпуса и пушки, улучшает завод","build_turret":"Сама стреляет по врагу. Ставь у въезда на базу","build_radar":"Слышит врага в тумане, точки на карте","build_outpost":"Сдавать руду вдали от базы. Ставь у дальней залежи и пошли туда сборщиков","build_workshop":"Пока он стоит, танки могут дорасти до M3","build_market":"Меняет минералы на элементы и обратно","build_reactor":"Здания рядом на 40 % быстрее, потом взрыв","build_shield":"Даёт щит танкам, которых назовёшь","trade_elements":"Тратит один заряд обмена","trade_minerals":"Тратит один заряд обмена","ignite":"90 с здания рядом быстрее на 40 %, потом взрыв заденет всех вокруг","ward":"Запас прочности поверх брони, не чинится","rally":"Куда поедут новые машины","rotate":"Повернуть ворота","research":"Новые корпуса и пушки откроет лаборатория",
	"train_harvester":"Возит сырьё с залежей","train_builder":"Строит здания: не больше трёх, на своей земле быстрее","upgrade_hull":"Больше прочности, за набранный опыт","upgrade_gun":"Больше урона, за набранный опыт","idle_worker":"Выберет и покажет, ещё раз — следующего","army":"Выберет все танки","cancel_order":"За неначатое вернётся вся цена","demolish":"Здание исчезнет, половина цены вернётся"}
const ROLES={"wasp":"Самый быстрый и самый хрупкий","hornet":"Быстрый, чуть крепче Рейдера","hunter":"Середина: и ход, и броня","viking":"Крепкий и ещё подвижный","dictator":"Прочный, идёт неспешно","titan":"Тяжёлый, держит удар","mammoth":"Самый прочный и самый медленный",
	"smoky":"Ровный огонь одиночными","railgun":"Долго заряжается, бьёт далеко, прошивает: 2-му 15 %, 3-му 5 %","flamethrower":"Жжёт вблизи, враг горит и дальше","freeze":"Вблизи замораживает и замедляет","isida":"Лечит своих вблизи. Бьёт врага и чинит себя","twins":"Частые выстрелы, средняя дальность","ricochet":"Снаряды отскакивают от стен","thunder":"Взрыв задевает соседей","shotgun":"Залп дробью вблизи","vulcan":"Раскручивается и строчит долго, но перегревается"}
const ORDERS={"idle":"Ждёт приказа","move":"Едет","attack_move":"Едет с боем","attack":"Атакует","stop":"Стоит","hold":"Держит место","patrol":"Патрулирует","gather":"Копает","return_cargo":"Везёт груз","build":"Строит","rally":"Точка сбора"}
const ORDER_ICON={"idle":"idle","attack_move":"attack","return_cargo":"back"}
const TITLES=preload("res://rts/names.gd").BUILDINGS

static var hulls=JSON.parse_string(FileAccess.get_file_as_string("res://hulls.json"))
static var tiers=preload("res://rts/rules.gd").all().economy.tier
const SRules=preload("res://rts/s_rules.gd")
static var econ=preload("res://rts/rules.gd").all().economy      # which rules are on: rts/rules_mode.gd lays it anew
static var reusable_reactor=bool(preload("res://rts/rules.gd").all().late.reactor.get("reusable",{}).get("on",false))
static var guns=JSON.parse_string(FileAccess.get_file_as_string("res://guns.json"))
# The highest level there is for now (economy.gd) and what the buttons say under it.
static func ceiling()->int: return UiState.Economy.top({"tier":tiers})
static func about(id:String)->String:
	if SRules.lab_tiers(econ):
		if id=="build_laboratory": return "Изучает T2, T3, ступени M1–M3 и перки. Сразу для всех заводов"
		if id=="build_workshop": return "Открывает исследования перков в лаборатории"
		if id=="build_turret": return "Сама стреляет по врагу. У штаба или Форпоста, не больше двух на базу"
		if id=="build_outpost": return "Принимает руду вдали от базы и делает рабочих. Рядом с ним можно строить"
		if id=="build_powerplant": return "+%d энергии. Без энергии здания и турели стоят"%int(econ.energy.plant)
	if ceiling()<2 and id=="build_menu": return "Сепаратор, электростанция, завод"
	if ceiling()<2 and id=="research": return "Пока играем на T1"
	if ceiling()<3 and id=="build_workshop": return "Откроет последний уровень танков"
	if reusable_reactor and id in ["build_reactor","ignite"]: return "Многоразовый форсаж, потом перегрев и перезарядка, без взрыва"
	return ABOUT.get(id,"")

# ui_state.state of a running match -> the full state. "sim" adds what the plain dictionary does not have yet.
static func live(raw:Dictionary,sim,selection,controls)->Dictionary:
	var s=raw.duplicate()
	var out=[]
	for u in raw.get("selected",[]):
		var q=u.duplicate()
		var unit=sim.units.get(u.id)
		if unit and unit.c:
			for pair in [["hull","hull_type"],["gun","turret_type"],["hull_mod","hull_mod"],["gun_mod","turret_mod"]]:
				if not q.has(pair[0]): q[pair[0]]=unit.body.get(pair[1])
		out.append(q)
	s.selected=out
	s.player=selection.team
	s.friends=sim.allies(selection.team)
	var groups=[]
	for g in raw.get("groups",[]):
		var q=g.duplicate()
		var list=selection.groups[g.n]
		if not q.has("selected"): q.selected=list==selection.picked
		if not q.has("icon") and list: q.icon="hull_"+list[0].body.hull_type if list[0].c else "hq%d"%list[0].body.tier if list[0].kind=="hq" and "tier" in list[0].body and list[0].body.tier>1 else list[0].kind
		groups.append(q)
	s.groups=groups
	s.objects=preload("res://rts/ui/objects.gd").read(sim.objects,selection.team,s.friends)
	# a message about a capture carries the sign of what was taken
	if sim.objects and "объект" in str(s.get("message","")).to_lower():
		for id in sim.objects.cfg.buffs: if sim.objects.cfg.buffs[id].title in s.message: s.objects.told=id
	preload("res://rts/ui/economy_feed.gd").fill(s,sim,selection,controls)
	return complete(s)

static func complete(s:Dictionary)->Dictionary:
	s.merge({"selected":[],"own":false,"subgroup":"","types":[],"commands":[],"mode":"","mode_text":"","groups":[],"alerts":[],
		"minerals":0,"elements":0,"tier":1,"energy":null,"raw":null,"clock":0.,"winner":-1,"paused":false,"message":"","warning":"",
		"build":null,"factory":null,"hq":null,"works":null,"deposit":null,"summary":null,"care":[],"player":0,"friends":[0],"objects":{"places":[],"works":[]}})
	var e=s.energy
	if s.warning=="" and e and e.used>e.supply:
		s.warning="Не хватает %d энергии: заводы и сепараторы стоят"%(e.used-e.supply)
		if s.get("lab_tiers",false):      # Profile S: workers, studies and turrets stand as well
			s.warning="Не хватает %d энергии: здания и турели стоят"%(e.used-e.supply)
			if e.supply<e.cap: s.warning+=". Построй электростанцию"
	var lead=active(s)
	var list=[]
	for c in s.commands:
		var b=c.duplicate()
		b.merge({"icon":ICONS.get(c.id,c.id),"short":SHORT.get(c.id,c.label)})
		b.key=key(str(c.get("key","")))
		b.merge({"about":about(c.id)})
		if c.id.begins_with("upgrade_"): b.accent=b.enabled
		list.append(b)
	if s.mode and not list.any(func(b): return b.id=="cancel"): list.append({"id":"cancel","key":"Esc","label":"Отмена","short":"Отмена","icon":"cancel","enabled":true})
	list.append({"id":"idle_worker","key":"F1","label":"Свободный рабочий","short":"Рабочий","icon":"idle","enabled":true,"about":ABOUT.idle_worker,"count":s.get("free",0)})
	list.append({"id":"army","key":"F2","label":"Вся армия","short":"Армия","icon":"army","enabled":true,"about":ABOUT.army})
	s.commands=list
	# he who only looks has nothing to command and nobody to look after
	if s.get("watching",false): s.merge({"commands":[],"warning":"","care":[],"mode":"","mode_text":""},true)
	s.card=card(s)
	studies(s)
	return s

# The plate of the laboratory, the pace of a building, the pair it may be rebuilt with. Nothing of it without the rules.
static func studies(s:Dictionary):
	s.merge({"tech":null,"lab":null,"pace":null,"fit":null})
	var u=active(s)
	if s.tech==null or u==null or not s.own or u.get("build",u.get("progress",1.))<1.: return
	var t=u.get("tech",{})
	if u.kind=="laboratory":
		s.lab=Study.board(s.tech,u,s.get("lab_section","guns"),keys_)
		s.lab.up=s.get("lab_up","")
		s.card=null
		# what is studied, not who studies it
		s.lab_queue=s.get("lab_queue",[]).map(func(q):
			var it=s.tech.items.get(q.get("study",""))
			return q.merged({"photo":Study.portrait(it),"name":Study.title(it)},true) if it else q)
	if t.has("pace"):
		s.pace=t.pace.merged({"reason":Study.lack(t.pace.need[0],{"kind":"pace","of":u.kind}) if t.pace.need else "",
		"keys":[["pace_slower","Z"],["pace_faster","X"]].map(func(q): return ("Shift " if Controls.shifted(u.kind,s.get("lab_section","guns"),econ,q[0]) else "")+q[1])})
		pace_short(s)
	if t.has("fit"):
		var it=s.tech.items[t.fit.id].duplicate()
		it.erase("takes")      # of the study, not of the works on the house
		it.merge(t.fit,true)
		s.fit=Study.face(it)
		# a burning reactor is not rebuilt (tech.gd refuses), so the card does not call it ready
		if u.kind=="reactor" and s.fit.state in ["ready","short"] and u.get("late",{}).get("fire",false): s.fit.merge({"state":"short","reason":"Сначала пусть догорит форсаж"},true)
# Any faster speed may lack energy, not the fastest alone: from slow back to usual takes more too.
static func pace_short(s:Dictionary):
	var e=s.get("energy")
	var p:Dictionary=s.pace
	p.short=[false,false,false]
	if e==null: return
	var now_:=int(p.now)+1
	for i in range(now_+1,3):
		var more:int=int(p.energy[i])-int(p.energy[now_])
		var spare:int=int(e.supply)-int(e.used)
		if more<=spare: continue
		p.short[i]=true
		if p.reason=="": p.reason="Не хватает %d энергии"%(more-maxi(0,spare))
static var keys_=JSON.parse_string(FileAccess.get_file_as_string("res://rts/hotkeys.json"))

static func key(name:String)->String: return {"Escape":"Esc","Space":"Пробел","BackSpace":"Backspace","Delete":"Del","CapsLock":"Caps Lock"}.get(name,name.replace("+"," "))
static func active(s:Dictionary):
	for u in s.selected: if u.get("active",false): return u
	return s.selected[0] if s.selected else null

# ---------- the middle plate ----------
static func card(s:Dictionary):
	var u=active(s)
	if u==null:
		var d=s.deposit
		if d==null: return null
		return {"kind":"deposit","title":d.title,"left":int(d.left),"full":int(d.full),"endless":d.endless,"note":"занято мест: %d из %d"%[d.busy,d.slots] if d.has("busy") else "сырьё для сепаратора"}
	if u.has("hull") and s.selected.size()>1: return army(s)
	if u.has("hull"):
		var one=tank(u,u.team==s.player,whose(s,u))
		if u.get("paid_mods",false): one.merge({"paid_mods":true,"paid_install":u.get("paid_install")})
		# what the laboratory has given to this hull and this gun
		if s.own: one.perks=[Study.perk_of(s.get("tech"),u.hull),Study.perk_of(s.get("tech"),u.gun)]
		return one
	if u.kind in ["builder","harvester"]: return worker(s,u)
	var base={"title":TITLES.get(u.kind,u.name),"hp":u.hp,"max_hp":u.max_hp,"team":u.team,"icon":u.kind+str(u.level) if u.get("level",1)>1 else u.kind}
	base.title+=whose(s,u)
	if u.get("build",1.)<1.: return base.merged({"kind":"building","build":u.build})
	if s.own and u.kind=="factory" and s.factory:
		var with=func(q): return q.merged({"perk":Study.perk_of(s.get("tech"),q.id)})
		var card_={"kind":"factory","lab_tiers":s.get("lab_tiers",false),"hulls":s.factory.hulls.map(with),"guns":s.factory.guns.map(with),"choice":s.factory.choice,"tier":s.tier,"mod":s.factory.get("mod",null),"tech":s.get("tech")!=null}
		if s.factory.has("level"): card_.merge({"factory_level":s.factory.level,"level_refit":s.factory.get("level_refit")})
		return card_
	if u.get("late",{}): return base.merged({"kind":"late","late":u.late,"own":s.own})
	if s.own and u.kind=="hq" and s.hq:
		var house={"kind":"hq","tech":s.get("tech")!=null,"tier":s.tier,"research":s.hq.get("research"),"next":s.hq.get("next")}
		if s.hq.has("plain"): house.merge({"plain":true,"workers":s.hq.workers})
		return base.merged(house)
	return base.merged({"kind":"building","facts":s.works.facts if s.own and s.works else [],"work":s.works.get("work",-1.) if s.own and s.works else -1.})

static func army(s:Dictionary)->Dictionary:
	var types=[]
	var at={}
	for u in s.selected:
		if not u.has("hull"): continue
		if not at.has(u.type):
			at[u.type]={"type":u.type,"hull":u.hull,"gun":u.gun,"hull_mod":u.hull_mod,"gun_mod":u.gun_mod,"name":UiState.HULLS[u.hull]+" + "+UiState.GUNS[u.gun],"count":0,"now":0.,"full":0.,"best":0.,"ready":0,"active":u.get("active",false)}
			types.append(at[u.type])
		var t=at[u.type]
		t.count+=1
		t.now+=u.hp
		t.full+=u.max_hp
		t.best=maxf(t.best,u.get("xp",0.))
		t.ready+=int(u.get("ready",false))
		# of different levels the lowest is shown: that is who needs care
		t.hull_mod=mini(t.hull_mod,u.hull_mod)
		t.gun_mod=mini(t.gun_mod,u.gun_mod)
	for t in types:
		t.hp=snappedf(t.now/maxf(1.,t.full),.01)
		t.xp=snappedf(t.best,.01)
		for q in ["now","full","best"]: t.erase(q)
	return {"kind":"army","types":types,"team":s.selected[0].team,"no_xp":s.get("no_xp",false)}

# The word after the name of a thing that is not the player's.
static func whose(s:Dictionary,u:Dictionary)->String:
	if u.team==s.player: return ""
	return " союзника" if u.team in s.friends else " врага"

static func tank(u:Dictionary,own:=true,tail:="")->Dictionary:
	var f=facts(u.hull,u.gun,u.hull_mod,u.gun_mod)
	var list=[["Урон",f.damage],["Ход, м/с",f.speed]]
	if own: list.append([ORDERS.get(u.get("order","idle"),""),"+%d"%u.queued if u.get("queued",0) else ""])
	return {"kind":"tank","run":f.run,"title":UiState.HULLS[u.hull]+" + "+UiState.GUNS[u.gun]+tail,"team":u.team,"hp":u.hp,"max_hp":u.max_hp,"hull":u.hull,"gun":u.gun,"hull_mod":u.hull_mod,"gun_mod":u.gun_mod,"xp":snappedf(u.get("xp",0.),.01),"ready":u.get("ready",false),"xp_now":u.get("xp_now",0),"xp_need":u.get("xp_need",0),"facts":list}
# What M1 gives to the parts that are still M0, in numbers.
static func first_level(hull:String,gun:String,hull_mod:int,gun_mod:int)->String:
	var now=facts(hull,gun,hull_mod,gun_mod)
	var out=PackedStringArray()
	if hull_mod<1:
		var b=facts(hull,gun,1,gun_mod)
		out.append("корпус (Z): прочность %s → %s, ход %s → %s м/с"%[now.hp,b.hp,now.speed,b.speed])
	if gun_mod<1: out.append("пушка (X): урон %s → %s"%[now.damage,facts(hull,gun,hull_mod,1).damage])
	return "" if out.is_empty() else "M1 даст. "+"; ".join(out)

static func worker(s:Dictionary,u:Dictionary)->Dictionary:
	var same=s.selected.filter(func(q): return q.kind==u.kind)
	var now=0.
	var full=0.
	for q in same:
		now+=q.hp
		full+=q.max_hp
	var c={"kind":"worker","icon":u.kind,"title":u.name,"count":same.size(),"hp":now,"max_hp":full,"team":u.team}
	if not s.own: return c
	if s.build: c.what={"icon":s.build.id,"title":s.build.name,"text":s.build.text,"minerals":s.build.minerals,"elements":s.build.get("elements",0),"energy":s.build.energy}
	elif u.get("cargo",0)>0: c.cargo={"now":int(u.cargo),"full":int(u.cargo_max)}
	else:
		var o=u.get("order","idle")
		c.what={"icon":ORDER_ICON.get(o,o),"title":ORDERS.get(o,o),"text":"в очереди ещё %d"%u.queued if u.get("queued",0) else ("можно дать дело" if o=="idle" else "приказ выполняется")}
	return c

# Seconds to full speed, hull and level -> number, reckoned once.
static var runs={}
# Numbers of a tank of these levels, from the same files the fight uses.
static func facts(hull:String,gun:String,hull_mod:=0,gun_mod:=0)->Dictionary:
	var hp:=HullHp.full(hulls,hull,hull_mod)
	var g=guns.types[gun].levels[gun_mod]
	var damage=""
	if g.has("damage_min"): damage="%d–%d"%[roundi(g.damage_min),roundi(g.damage_max)]
	elif g.has("damage_per_shot"): damage=str(roundi(g.damage_per_shot))
	else: damage="%d/с"%roundi(g.damage_per_sec)
	var ref=guns.types[gun].levels[3]
	var fire=0.
	if g.has("damage_per_sec"): fire=g.damage_per_sec
	elif g.has("clip_size"): fire=g.damage_per_clip/(g.reload*(g.clip_size-1.)+g.charge)
	else: fire=(g.damage_min+g.damage_max)*.5/(g.charge+g.shot_delay if g.has("charge") else g.reload)
	# the same reach as in Tank.equip
	var reach=guns.scale*ref.get("range_min_damage",ref.get("range",0.))+guns.types[gun].adjust
	# speed and start come from physics.json, the numbers the tank drives by
	var drive:Dictionary=Tank.cfg.hulls[hull][str(hull_mod)]
	var key="%s/%d"%[hull,hull_mod]
	if not runs.has(key): runs[key]=Tank.run_up(drive).x      # the card asks every frame
	var run:float=runs[key]
	return {"values":{"hp":hp,"fire":fire,"speed":float(drive.maxSpeed),"run":run,"reach":reach},"hp":str(roundi(hp)),"damage":damage,"speed":("%.1f"%drive.maxSpeed).replace(".",","),"run":("%.1f"%run).replace(".",",")}

# The best of every quality among fresh tanks: the full length of the bars at the factory.
static var top={}
static func best(mod:=0)->Dictionary:
	if not top.has(mod): top[mod]=longest(mod)
	return top[mod]
static func longest(mod:int)->Dictionary:
	var top={}
	if top.is_empty():
		top={"hp":0.,"fire":0.,"speed":0.,"reach":0.}
		for h in UiState.HULLS:
			var v=facts(h,"smoky",mod,mod).values
			for q in ["hp","speed"]: top[q]=maxf(top[q],v[q])
		for g in UiState.GUNS:
			var v=facts("wasp",g,mod,mod).values
			for q in ["fire","reach"]: top[q]=maxf(top[q],v[q])
	return top
