extends RefCounted
# Made-up states of exactly the shape ui_state.state must have. For pictures and checks only, never in a real match.
const Feed=preload("res://rts/ui/feed.gd")
const UiState=preload("res://rts/ui_state.gd")
const NAMES=["idle","army","build","factory","hq","alert","tank","ready","separator","powerplant","deposit","foe","foe_base","harvester","site","many","lack","late_workshop","late_market","late_market_wait","late_reactor","late_burning","late_soon","late_foe","late_shield","late_shield_rest","tank_ward"]
const HULLS=[["wasp",6,2,1,"Q"],["hornet",7,2,1,"W"],["hunter",9,3,2,"E"],["viking",10,3,2,"R"],["dictator",10,3,2,"T"],["titan",13,4,3,"Y"],["mammoth",14,4,3,"U"]]
const GUNS=[["smoky",5,1,"A"],["railgun",8,1,"S"],["flamethrower",6,2,"D"],["freeze",5,2,"F"],["isida",6,2,"G"],["twins",6,2,"H"],["ricochet",7,3,"J"],["thunder",8,3,"K"],["shotgun",7,3,"L"],["vulcan",7,3,"Z"]]

static func cmd(id:String,key:String,label:String,more:={})->Dictionary:
	return {"id":id,"key":key,"label":label,"enabled":true,"reason":"","selected":false}.merged(more,true)
static func care(id:String,icon:String,text:String,count:int,title:String,more:String)->Dictionary: return {"id":id,"icon":icon,"text":text,"count":count,"title":title,"more":more,"units":[]}
static func army_commands()->Array:
	return [cmd("move","M","Ехать"),cmd("attack_move","A","Атака до точки"),cmd("stop","S","Стоп"),cmd("hold","H","Держать"),cmd("patrol","P","Патруль")]

static func tanks(from:int,n:int,hull:String,gun:String,mods:Array,hp:float,xp:float,ready:=0,active:=false)->Array:
	var out=[]
	var full=float(Feed.facts(hull,gun,mods[0]).hp)
	for i in n: out.append({"id":from+i,"team":0,"kind":"tank","type":hull+"/"+gun,"name":UiState.HULLS[hull]+" + "+UiState.GUNS[gun],"hull":hull,"gun":gun,"hull_mod":mods[0],"gun_mod":mods[1],"hp":full*hp,"max_hp":full,"xp":xp,"ready":i<ready,"order":"move","queued":0,"active":active})
	return out
static func one(kind:String,name:String,hp:float,full:float,more:={})->Dictionary:
	return {"id":1,"team":0,"kind":kind,"type":kind,"name":name,"hp":hp,"max_hp":full,"order":"idle","queued":0,"active":true}.merged(more,true)

static func group(n:int,icon:String,name:String,count:int,selected:=false)->Dictionary: return {"n":n,"icon":icon,"name":name,"count":count,"kind":"","selected":selected}

static func cells(list:Array,names:Dictionary,tier:int,chosen:String,purse:float)->Array:
	var out=[]
	for q in list:
		var hull=q.size()==5
		var need=int(q[3 if hull else 2])
		var c={"id":q[0],"name":names[q[0]],"key":q[-1],"minerals":q[1],"energy":q[2] if hull else 0,"selected":q[0]==chosen,"tier":need if need>tier else 0,"enabled":need<=tier,"reason":"Нужен T%d"%need if need>tier else "","lack":false}
		if c.enabled and q[1]>purse:
			c.lack=true
			c.enabled=false
			c.reason="Не хватает %d минералов"%(q[1]-purse)
		out.append(c)
	return out

static func factory(tier:int,hull:String,gun:String,purse:float,queue:Array)->Dictionary:
	var h=HULLS.filter(func(q): return q[0]==hull)[0]
	var g=GUNS.filter(func(q): return q[0]==gun)[0]
	var f=Feed.facts(hull,gun)
	var price=h[1]+g[1]
	return {"hulls":cells(HULLS,UiState.HULLS,tier,hull,1e9),"guns":cells(GUNS,UiState.GUNS,tier,gun,1e9),"queue":queue,"queue_max":5,
		"choice":{"hull":hull,"gun":gun,"name":UiState.HULLS[hull]+" + "+UiState.GUNS[gun],"facts":[["прочн.",f.hp],["урон",f.damage],["ход",f.speed]],"minerals":price,"energy":h[2],
			"enabled":price<=purse,"lack":price>purse,"reason":"" if price<=purse else "Не хватает %d минералов"%(price-purse)}}

# Raw material and the shares of the energy that go with the made-up numbers.
static func raw(waiting:int,mined:int,digging:int,separators:int,piled:=false)->Dictionary:
	return {"waiting":waiting,"mined":mined,"digging":digging,"bringing":digging-6 if digging else 0,"sorting":mini(digging,separators*150),"could":separators*150,"separators":separators,"piled":piled,"stalled":false}
static func parts(used:int,supply:int)->Dictionary:
	var houses=mini(used,8*maxi(0,used/18+1))
	var workers=mini(used-houses,2+used/12)
	var ordered=mini(used-houses-workers,3)
	return {"buildings":[houses,"завод 8, сепаратор 8 × 2"],"workers":[workers,"сборщик 1 × 3, строитель 1"],"tanks":[used-houses-workers-ordered,"лёгкий 2 × 3, средний 3 × 2"],"ordered":[ordered,"заказ 3" if ordered else ""],"hq":20,"plants":(supply-20)/15,"plant":15}

# The objects with buffs: a map for two has two of them, a map for four has four.
static func place(state_:String,buff:="",title:="",left:=0,part:=0.,team:=-1)->Dictionary:
	return {"at":Vector2(-62,58),"state":state_,"buff":buff,"title":title,"about":"","left":left,"part":part,"team":team,"who":"" if team<0 else ("me" if team==0 else "foe")}
static func objects(name:String)->Dictionary:
	var two=[place("known","klad","Клад"),place("open")]
	match name:
		"army": return {"places":[place("taking","hospital","Полевой госпиталь",7,.4,0),place("shut","","",174,.97,1),place("known","assembly","Ударный конвейер"),place("open")],
			"works":[{"buff":"fury","title":"Ярость","does":"урон +25 %","about":"Танки наносят на 25 % больше урона","left":24,"part":.8,"bad":false},{"buff":"mining","title":"Добыча","does":"добыча ×2","about":"","left":51,"part":.85,"bad":false},{"buff":"mark","title":"Метка","does":"по вам +25 %","about":"","left":38,"part":.84,"bad":true}]}
		"alert": return {"places":[place("taking","fury","Ярость",3,.75,1),place("stuck","hospital","Полевой госпиталь")],"works":[{"buff":"mark","title":"Метка","does":"по врагу +25 %","about":"","left":44,"part":.97,"bad":false,"laid":true},{"buff":"mark","title":"Метка","does":"по вам +25 %","about":"","left":38,"part":.84,"bad":true}]}
	return {"places":two,"works":[]}
# The buildings of T3 (late.gd, unit_view)
static func late(name:String)->Dictionary:
	var s=state("tank_perks")
	var q={"late_workshop":["workshop",{}],
		"late_market":["market",{"charges":3,"waiting":[],"share":[]}],"late_market_wait":["market",{"charges":1,"waiting":[12.4,38.],"share":[.69,.05]}],
		"late_reactor":["reactor",{"fire":false,"left":90.,"near":4}],"late_burning":["reactor",{"fire":true,"left":63.,"near":4}],"late_soon":["reactor",{"fire":true,"left":11.2,"near":4}],"late_foe":["reactor",{"fire":true}],
		"late_shield":["shield",{"rest":0.,"share":1.}],"late_shield_rest":["shield",{"rest":37.5,"share":.37}]}
	if name=="tank_ward":
		s.commands=s.commands.duplicate()+[cmd("ward","D","Дать щит",{"enabled":false,"reason":"Генератор набирает силу: ещё 48 с"})]
		return s
	var kind:String=q[name][0]
	var view={"kind":kind,"most":3,"refill":40.,"time":90.,"warn":15.,"speed":1.4,"tanks":6,"strength":200,"life":90}.merged(q[name][1])
	var mine:bool=name!="late_foe"
	s.merge({"selected":[one(kind,UiState.NAMES[kind],640,800,{"late":view})],"own":mine,"works":null},true)
	if not mine: s.selected[0].team=1
	s.commands=[]
	match kind:
		"market": s.commands=[cmd("trade_elements","E","Купить элементы",{"price":60,"hint":"3 элемента за 60 минералов"}),cmd("trade_minerals","M","Продать элементы",{"hint":"20 минералов за 3 элемента"})]
		"reactor": s.commands=[cmd("ignite","F","Запустить реактор",{"hint":"Погасить будет нельзя"} if not view.fire else {"enabled":false,"reason":"Уже горит, погасить нельзя"})]
		"shield": s.commands=[cmd("ward","D","Дать щит",{} if view.rest<=0. else {"enabled":false,"reason":"Генератор набирает силу: ещё 38 с"})]
	if not mine: s.commands=[]
	if kind=="reactor" and mine and view.fire: s.blast={"left":view.left,"at":Vector2.ZERO,"soon":view.left<=view.warn}
	return s

# The row of houses beside the small map (yards.gd): few of them, or more than one column holds.
static func yards(name:String)->Array:
	var row=func(id,kind,what,face,clock,done,more,stop="",on=false): return {"id":id,"kind":kind,"what":what,"face":face,"name":"","stop":stop,"more":more,"clock":clock,"done":done,"picked":on}
	var out=[row.call(1,"factory","tank",["hull_viking","gun_twins"],"1:05",.4,4,"",name=="factory"),row.call(2,"factory","idle",["factory"],"1 с",0.,0),row.call(3,"laboratory","study",["gun_smoky"],"23 с",.7,1,"energy" if name in ["lack","alert"] else "")]
	if name in ["many","hq","ready"]: for i in 6: out.append(row.call(10+i,"laboratory" if i>4 else "factory","idle" if i==5 else "tank",["laboratory"] if i==5 else ["hull_titan","gun_shotgun"],"48 с",.2*i,i))
	return out
static func make(name:String)->Dictionary:
	var s=late(name) if name.begins_with("late_") or name=="tank_ward" else state(name)
	if not s.has("yards") and not name in ["idle","build"]: s.yards=yards(name)
	s.energy.parts=parts(s.energy.used,s.energy.supply)
	s.objects=objects(name)
	if not s.has("raw"): s.raw={"army":raw(410,6240,380,2,true),"build":raw(0,0,0,0),"alert":raw(35,4120,160,2),"factory":raw(65,1480,150,1),"hq":raw(48,1900,142,1)}.get(name,raw(24,760,110,1))
	return s
# States of the laboratory and of what it changes: not in NAMES, the plate is larger than the others and has its own checks.
const LABS=["lab_all","lab_empty","lab_busy","lab_choice","lab_poor","lab_hulls","lab_buildings","lab_done","lab_workers","factory_m","tank_perks","pace","fit","fit_busy"]
static func laboratory(s:Dictionary,name:String):
	var t=preload("res://rts/ui/mock_tech.gd").new()
	t.open+=["hunter","isida"]
	t.best={"smoky":2,"railgun":1,"isida":2,"viking":1,"wasp":2}
	var tab="guns"
	match name:
		"lab_empty":
			t.open=t.START.duplicate()
			t.best={"railgun":1}
			t.elements=9.
			t.minerals=35.
		"lab_all":              # everything at once: closed, open, with a perk, being studied, a lost half
			t.elements=14.
			t.open+=["freeze"]
			t.best.smoky=2
			t.taken=["smoky_crit","factory_m1","wasp_eye"]
			t.queue=["isida_vampire"]
			t.done=.62
		"lab_busy": t.queue=["open_freeze","open_twins"]
		"lab_choice": t.elements=64.
		"lab_poor": t.elements=5.
		"lab_hulls":
			tab="hulls"
			t.elements=64.
			t.queue=["wasp_eye"]
		"lab_buildings":
			tab="buildings"
			t.taken=["factory_m1","separator_minerals"]
			t.elements=31.
		"lab_done":
			t.tier=3
			t.elements=58.
			t.open=t.GUNS+["wasp","hornet"]
			t.best={"smoky":2,"railgun":2,"isida":2}
			t.taken=["smoky_crit","railgun_whole","isida_vampire"]
		"lab_workers": tab="workers"
		"factory_m":
			t.taken=["factory_m1","smoky_crit","railgun_quick","wasp_eye"]
			t.mod=1
		"tank_perks": t.taken=["wasp_steady","railgun_whole"]
		"fit","fit_busy":
			t.taken=["separator_elements"]
			t.fit="separator_elements"
			t.fit_state="ready" if name=="fit" else "active"
			t.pace={1:0 if name=="fit" else 1}
		"pace": t.pace={1:1}
	s.merge({"tier":t.tier,"minerals":int(t.minerals),"elements":int(t.elements),"tech":t.view(0),"energy":{"used":44,"supply":65,"cap":100 if t.tier<3 else 150}},true)
	if name.begins_with("lab_"):
		s.merge({"lab_section":tab,"lab_queue":t.queue.map(func(id): return {"study":id,"kind":"laboratory","progress":.4 if id==t.queue[0] else 0.,"begun":id==t.queue[0]}),
			"selected":[one("laboratory","Лаборатория",900,900,{"tech":t.unit_view({"id":1,"kind":"laboratory"}),"queue":t.line()})],"commands":([cmd("cancel_order","","Отменить последнее")] if t.queue else [])+[cmd("demolish","Delete","Снести")]},true)
	elif name=="tank_perks": s.merge({"selected":tanks(10,1,"wasp","railgun",[1,1],.7,.55,0,true),"commands":army_commands()},true)
	elif name=="factory_m":
		s.merge(state("factory"),false)
		s.selected=[one("factory","Завод",1200,1200,{"tech":t.unit_view({"id":1,"kind":"factory"})})]
		s.factory=factory(2,"hornet","railgun",140,[{"hull":"hunter","gun":"isida","mod":1,"name":"Страж + Тесла","progress":.3,"begun":true}])
		s.factory.mod=s.selected[0].tech.mod
		for q in s.factory.hulls+s.factory.guns:
			var it=s.tech.items["open_"+q.id]
			if q.tier==0 and it.state!="taken": q.merge({"study":"open_"+q.id,"elements":int(it.price.elements),"enabled":false,"reason":"Открой в лаборатории"},true)
		s.commands=state("factory").commands
	else:
		s.merge({"selected":[one("separator","Сепаратор",900,900,{"tech":t.unit_view({"id":1,"kind":"separator"})})],"works":{"facts":[["Сырьё на складе","65"],["Из 15 сырья","10 минералов"],["И ещё","1 элемент"]],"work":.45},"commands":[cmd("demolish","Delete","Снести")]},true)
static func state(name:String)->Dictionary:
	var s={"clock":220.,"tier":1,"minerals":96,"elements":4,"energy":{"used":21,"supply":35,"cap":50},"own":true,
		"groups":[group(1,"hull_wasp","Рейдер + Гвоздь",1),group(4,"factory","Завод",1),group(5,"hq","Штаб",1)]}
	var hq={"tier":2,"minerals":100,"elements":15,"time":45,"cap_from":50,"cap_to":100,
		"hulls":HULLS.filter(func(q): return q[3]==2).map(func(q): return {"id":q[0],"name":UiState.HULLS[q[0]]}),
		"guns":GUNS.filter(func(q): return q[2]==2).map(func(q): return {"id":q[0],"name":UiState.GUNS[q[0]]})}
	var line=[{"hull":"hornet","gun":"railgun","name":"Корсар + Рельса","progress":.6,"begun":true},{"hull":"wasp","gun":"smoky","name":"Рейдер + Гвоздь","progress":0.,"begun":false},{"hull":"wasp","gun":"railgun","name":"Рейдер + Рельса","progress":0.,"begun":false}]
	if name in LABS: laboratory(s,name)
	# "lab_of_mammoth": its branch with both halves to choose; "on-hornet_rover-freeze_brittle": the card of a tank with these two
	if name.begins_with("lab_of_"):
		laboratory(s,"lab_done")
		var t=preload("res://rts/ui/mock_tech.gd").new()
		var of=name.trim_prefix("lab_of_")
		t.tier=3
		t.elements=64.
		t.open=t.GUNS+t.HULLS
		t.best={of:2}
		s.merge({"tech":t.view(0),"elements":64,"lab_section":"hulls" if of in t.HULLS else "guns"},true)
	elif name.begins_with("on-"):
		laboratory(s,"tank_perks")
		var t=preload("res://rts/ui/mock_tech.gd").new()
		t.taken=Array(name.split("-").slice(1))
		s.tech=t.view(0)
		s.selected=tanks(10,1,t.taken[0].get_slice("_",0),t.taken[1].get_slice("_",0),[1,1],.7,.55,0,true)
	match name:
		"army":
			s.merge({"clock":686.,"tier":2,"minerals":212,"elements":9,"energy":{"used":60,"supply":65,"cap":100},
				"selected":tanks(10,3,"viking","twins",[2,2],.92,.4,0,true)+tanks(20,4,"hunter","flamethrower",[1,1],.76,.7)+tanks(30,5,"wasp","railgun",[0,0],.84,1.,2),
				"commands":army_commands()+[cmd("upgrade_hull","Z","Улучшить корпус",{"hint":"Прочность 130 → 148"}),cmd("upgrade_gun","X","Улучшить пушку",{"hint":"Урон 50–81 → 78–120"})],
				"care":[care("factory","factory","Завод стоит",1,"Завод без заказов","Клик выберет его"),care("ready","ready","Улучшить",2,"Танки набрали опыт","Клик выберет их: дальше Z — корпус, X — пушка")],
				"groups":[group(1,"hull_viking","Варяг + Близнецы",12,true),group(2,"harvester",UiState.NAMES.harvester,4),group(4,"factory","Завод",2),group(5,"hq","Штаб",1)]},true)
		"build":
			s.merge({"clock":4.,"minerals":150,"elements":0,"energy":{"used":5,"supply":20,"cap":50},"mode":"build",
				"selected":[one("builder",UiState.NAMES.builder,140,140)],
				"build":{"id":"factory","name":"Завод","text":"30 с, собирает танки","minerals":50,"energy":8},
				"commands":[cmd("build_separator","S","Сепаратор",{"price":40,"cost":{"mineral":40,"energy":8,"time":22}}),cmd("build_powerplant","E","Электростанция",{"price":35,"cost":{"mineral":35,"gives":15,"time":22}}),cmd("build_factory","F","Завод",{"price":50,"selected":true,"cost":{"mineral":50,"energy":8,"time":30}}),cmd("cancel","Escape","Назад")],
				"groups":[group(3,"builder",UiState.NAMES.builder,1,true),group(5,"hq","Штаб",1)]},true)
		"factory","lack":
			var poor=name=="lack"
			s.merge({"clock":292.,"minerals":9 if poor else 64,"elements":7,"energy":{"used":27,"supply":35,"cap":50},
				"selected":[one("factory","Завод",1200,1200)],
				"factory":factory(1,"hornet","railgun",9 if poor else 64,[] if poor else line),
				"commands":[cmd("train_harvester","C",UiState.NAMES.harvester,{"price":30,"enabled":not poor,"lack":poor,"reason":"Не хватает 21 минерала" if poor else "","cost":{"mineral":30,"energy":1,"time":8}}),cmd("train_builder","B",UiState.NAMES.builder,{"price":30,"enabled":not poor,"lack":poor,"reason":"Не хватает 21 минерала" if poor else "","cost":{"mineral":30,"energy":1,"time":8}}),cmd("rally","V","Точка сбора"),cmd("cancel","Escape","Отменить последний заказ",{"enabled":not poor,"reason":"Очередь пуста" if poor else ""})],
				"groups":[group(1,"hull_wasp","Рейдер + Гвоздь",3),group(4,"factory","Завод",1,true),group(5,"hq","Штаб",1)]},true)
		"hq":
			s.merge({"clock":391.,"minerals":48,"elements":3,"energy":{"used":29,"supply":35,"cap":50},
				"selected":[one("hq","Штаб",3000,3000)],"hq":{"research":{"tier":2,"progress":.38,"left":28.},"next":hq,"queue":[]},
				"commands":[cmd("research","T","Изучить T2",{"selected":true,"hint":"Изучается, осталось 28 с"}),cmd("cancel_order","","Отменить последнее")],
				"groups":[group(1,"hull_wasp","Рейдер + Гвоздь",5),group(4,"factory","Завод",1),group(5,"hq","Штаб",1,true)]},true)
		"ready":            # headquarters with nothing under way and a queue of workers
			s.merge({"minerals":22,"selected":[one("hq","Штаб",2100,3000)],"hq":{"research":null,"next":hq,"queue":[{"kind":"harvester","name":UiState.NAMES.harvester,"progress":.4,"begun":true},{"kind":"builder","name":UiState.NAMES.builder,"progress":0.,"begun":false}]},
				"commands":[cmd("research","T","Изучить T2",{"enabled":false,"lack":true,"reason":"Не хватает 78 минералов и 11 элементов"}),cmd("train_harvester","G",UiState.NAMES.harvester,{"price":30,"enabled":false,"lack":true,"reason":"Не хватает 8 минералов"}),cmd("train_builder","B",UiState.NAMES.builder,{"price":30,"enabled":false,"lack":true,"reason":"Не хватает 8 минералов"}),cmd("rally","V","Точка сбора"),cmd("cancel","Escape","Отменить последний заказ")]},true)
		"alert":
			s.merge({"clock":847.,"tier":2,"minerals":118,"elements":12,"energy":{"used":58,"supply":50,"cap":100},
				"selected":tanks(10,1,"viking","twins",[2,2],.9,.4,0,true)+tanks(20,3,"hunter","flamethrower",[1,1],.52,.7),"commands":army_commands(),
				"alerts":[{"point":Vector2(-70,-70),"text":"Атакуют электростанцию","time":846.}],
				"groups":[group(1,"hull_viking","Варяг + Близнецы",4,true),group(2,"harvester",UiState.NAMES.harvester,4),group(4,"factory","Завод",2),group(5,"hq","Штаб",1)]},true)
		"tank": s.merge({"selected":tanks(10,1,"wasp","railgun",[1,0],.7,.55,0,true),"commands":army_commands()},true)
		"many":
			var all=[]
			for i in 7: all+=tanks(10+i*10,2+i%3,HULLS[i][0],GUNS[i][0],[i%4,i%3],.4+.08*i,.1*i,int(i==2),i==0)
			s.merge({"selected":all,"commands":army_commands()},true)
		"separator": s.merge({"selected":[one("separator","Сепаратор",900,900)],"works":{"facts":[["Сырьё на складе","65"],["Из 15 сырья","10 минералов"],["И ещё","1 элемент"]],"work":.45}},true)
		"powerplant": s.merge({"selected":[one("powerplant","Электростанция",430,800)],"works":{"facts":[["Даёт энергии","+15"],["Всего доступно","35"]]}},true)
		"site": s.merge({"selected":[one("factory","Завод",500,1200,{"build":.42})],"commands":[cmd("cancel_order","","Отменить стройку")]},true)
		"deposit": s.merge({"deposit":{"title":"Средняя залежь","left":1180,"full":1600,"endless":false,"busy":2,"slots":2}},true)
		"harvester": s.merge({"selected":[one("harvester",UiState.NAMES.harvester,160,200,{"order":"gather","cargo":54,"cargo_max":80})],"commands":[cmd("move","M","Ехать"),cmd("stop","S","Стоп"),cmd("hold","H","Держать"),cmd("patrol","P","Патруль"),cmd("gather","G","Копать"),cmd("return_cargo","C","Сдать груз")]},true)
		"foe":
			var foe=tanks(10,1,"titan","thunder",[2,1],.62,0.,0,true)
			foe[0].team=1
			s.merge({"own":false,"selected":foe},true)
		"foe_base": s.merge({"own":false,"selected":[one("hq","Штаб",1900,3000,{"team":1})]},true)
	return s
