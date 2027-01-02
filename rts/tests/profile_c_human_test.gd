extends SceneTree
# Brief 411: a match with a person (side 0, no bot) against the hard bot on Profile C, the way the game puts it up
# (ui/shell.gd begin with the switch of the setup page), every action through controls.command as a button does it.
#   godot --headless --script rts/tests/profile_c_human_test.gd -- play|all [rules]
# "play": ten honest minutes, nothing given. "all": money and time are given, to press every button of T2 and T3.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Rules=preload("res://rts/rules.gd")
const Bot=preload("res://rts/bot/bot.gd")
const DT=.04
var shell
var s
var sim
var works
var me=0
var passed=0
var failed=0
var cheat=false
var pressed=[]             # [clock, unit kind, command, minerals taken, elements taken]
var spent_by_press=[0.,0.]
var gone_by_itself=[]      # whatever was paid or queued on the side of the person with nobody pressing
var seen_money=[0.,0.]
var start_ids={}
var moved={}               # tank id -> farthest from where it was first seen
var from={}

func _initialize(): go.call_deferred()

func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func clock()->String: return "%d:%02d"%[int(sim.clock)/60,int(sim.clock)%60]
func purse(): return sim.purses[me]
func mine(kind:String)->Array: return sim.units_of(me).filter(func(u): return u.kind==kind)
func done_of(kind:String)->Array: return mine(kind).filter(func(u): return u.progress>=1.)

# What is queued, studied or being remade on the side of the person: must only change by a press (or by finishing).
func load_of()->Array:
	var out=[]
	for u in sim.units_of(me):
		if u.building():
			for q in u.job.get("queue",[]): out.append("q:%s:%s"%[u.kind,q.get("hull",q.get("study",q.get("kind","")))])
			var r=u.job.get("refit")
			if r!=null: out.append("refit:%s:%s"%[u.kind,r.get("id","")])
		if u.job.has("paid_install") and u.job.paid_install!=null: out.append("install:%d"%u.id)
	if works.research[me]!=null: out.append("hq_research")
	return out

var last_load=[]
var by_press=false
func step_once():
	var m=purse().spent
	var before=last_load
	sim.step(DT)
	var now=load_of()
	for q in now:
		if now.count(q)>before.count(q): gone_by_itself.append([clock(),q])
	if purse().spent>m+.001: gone_by_itself.append([clock(),"money",purse().spent-m])
	last_load=now
	for u in sim.units_of(me):
		if u.kind!="tank": continue
		if not from.has(u.id): from[u.id]=u.pos()
		moved[u.id]=maxf(float(moved.get(u.id,0.)),u.pos().distance_to(from[u.id]))

func run(seconds:float,done:=Callable())->bool:
	var t=0.
	while t<seconds and sim.winner<0:
		if done.is_valid() and done.call(): return true
		step_once()
		t+=DT
		if cheat and int(t*25)%250==0:
			purse().earn(maxf(0.,3000.-purse().minerals))
			purse().elements=maxf(purse().elements,600.)
	return done.is_valid() and done.call()

func select(u):
	if u==null: return
	s.controls.set_mode("")
	s.selection.set_units([u])
	s.ui.refresh()

func button(id:String)->Dictionary:
	for b in s.ui.commands():
		if b.id==id: return b
	return {}

# Presses a command with the present selection and notes what it took.
func press(id:String)->bool:
	var m=purse().minerals
	var e=purse().elements
	var spent=purse().spent
	var said=[]
	var hear=func(text): if text!="": said.append(text)
	s.controls.note.connect(hear)
	s.controls.command(id)
	s.controls.note.disconnect(hear)
	var took=[m-purse().minerals,e-purse().elements]
	last_load=load_of()
	pressed.append([clock(),id,took[0],took[1]])
	print("PRESS ",clock()," ",id,"  -",snappedf(took[0],.01)," М  -",snappedf(took[1],.01)," Э","" if said.is_empty() else "  сказано: "+"; ".join(said))
	return said.is_empty()

# Waits till the button of `who` is on and presses it. who: Callable giving the unit or null.
var reasons={}
func act(title:String,who:Callable,id:String,wait:float,menu:="")->bool:
	var why=["нет такой кнопки или здания"]
	var at=func()->bool:
		var u=who.call()
		if u==null:
			why[0]="нет здания"
			return false
		select(u)
		if menu!="": s.controls.command(menu)
		s.ui.refresh()
		var b=button(id)
		if b.is_empty():
			why[0]="кнопки %s нет на карточке"%id
			return false
		why[0]=b.reason
		if reasons.get(title,"")!=b.reason:
			reasons[title]=b.reason
			if b.reason!="": print("  серая ",title,": «",b.reason,"» ",clock())
		return b.enabled
	# asked for twice a second, as often as a person would look
	var t=0.
	while t<wait and sim.winner<0:
		if at.call(): break
		run(.5)
		t+=.5
	if not at.call():
		ok(title,false,"за %d с так и не стала доступна: %s"%[int(wait),why[0]])
		return false
	var b=button(id)
	var m=purse().minerals
	var e=purse().elements
	press(id)
	if id.begins_with("build_"):
		ok(title,s.controls.mode=="place","")
		return true
	var tm=m-purse().minerals
	var te=e-purse().elements
	ok(title,true)
	# an exchange of the trade centre gives back in the other coin: its button names only what is paid
	if id.begins_with("trade_"):
		ok(title+": обмен прошёл",(tm>0. and te<0.) or (tm<0. and te>0.),"минералы %s, элементы %s"%[-tm,-te])
	elif b.get("price",0.)>0. or b.get("elements",0.)>0.:
		ok(title+": списано как на кнопке",absf(tm-float(b.price))<.01 and absf(te-float(b.elements))<.01,"кнопка %s М %s Э, списано %s М %s Э"%[b.price,b.elements,tm,te])
	return true

func cell(type:String)->Vector2i:
	var from_:Vector2=sim.bases[me].at
	var best=INF
	var pick=Vector2i(-999,-999)
	var centre=works.build.cell_of(from_)
	for x in range(-20,21):
		for y in range(-20,21):
			var c=centre+Vector2i(x,y)
			var d=works.build.centre(c).distance_to(from_)
			if d>=best or d<14. or c in used: continue
			if works.build.can_build(me,type,c,-1.,false)!="": continue
			best=d
			pick=c
	return pick
var used=[]

func builder():
	var l=mine("builder")
	return l[0] if l else null

# The builder is sent to put up a house by its button and a click on the ground.
func build(type:String,wait:float=240.)->bool:
	var had=mine(type).size()
	if not act("стройка "+type,builder,"build_"+type,wait,"build_menu"): return false
	var c=cell(type)
	if c.x==-999:
		var why={}
		var centre=works.build.cell_of(sim.bases[me].at)
		for x in range(-20,21):
			for y in range(-20,21):
				var r:String=works.build.can_build(me,type,centre+Vector2i(x,y),-1.,false)
				why[r]=why.get(r,0)+1
		print("  нет клетки для ",type,": ",why)
	used.append(c)
	var money=purse().minerals
	var el=purse().elements
	var point:Vector2=works.build.centre(c)
	s.cam.look_at_point(point,true)
	s.cam.place()
	var at:Vector2=s.cam.project(s.stage.place(point))
	for i in 400:
		s.controls.place(at,false)
		if s.controls.clicked.is_empty(): break
		s.controls.look_round()
	last_load=load_of()
	print("  место ",c,"  -",money-purse().minerals," М -",el-purse().elements," Э")
	var up=run(150.,func(): return done_of(type).size()>had)
	ok("построено: "+type,up,"%s, энергия %d из %d"%[clock(),purse().used(),purse().supply()])
	return up

func first(kind:String)->Callable:
	return func():
		var l=done_of(kind)
		return l[0] if l else null

func tank_of(hull:String)->Callable:
	return func():
		var l=mine("tank").filter(func(u): return u.body.hull_type==hull)
		return l[0] if l else null

# A study of the laboratory by its tile (ui/lab.gd sends "study:<id>").
func study(id:String,wait:float)->bool:
	var lab=first("laboratory")
	var why=["?"]
	var can=func()->bool:
		var u=lab.call()
		if u==null: return false
		select(u)
		var v=s.ui.tech().view(me,[u])
		if not v.items.has(id):
			why[0]="плитки %s нет в лаборатории"%id
			return false
		var it=v.items[id]
		why[0]=it.state+" "+preload("res://rts/ui/study.gd").reason(it)
		if reasons.get(id,"")!=why[0]:
			reasons[id]=why[0]
			if it.state!="ready": print("  плитка ",id,": ",why[0]," ",clock())
		return it.state=="ready"
	var t=0.
	while t<wait and sim.winner<0:
		if can.call(): break
		run(.5)
		t+=.5
	if not can.call():
		ok("изучить "+id,false,why[0])
		return false
	var m=purse().minerals
	var e=purse().elements
	var it=s.ui.tech().view(me,[lab.call()]).items[id]
	press("study:"+id)
	var tm=m-purse().minerals
	var te=e-purse().elements
	ok("изучить "+id,absf(tm-float(it.price.minerals))<.01 and absf(te-float(it.price.elements))<.01,"цена %s М %s Э, списано %s М %s Э"%[it.price.minerals,it.price.elements,tm,te])
	var got=run(float(it.time)*3.+30.,func(): return works.tech.known(me,id))
	ok("изучено "+id,got,clock())
	return got

func setup():
	var world=World.new()
	world.map_name="duel"
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	var args=OS.get_cmdline_user_args()
	shell.options.rules=args[1] if args.size()>1 else "c"
	shell.lobby.set_who(1,"hard")
	shell.options.goals=false
	await shell.begin()
	s=shell.session
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	me=s.selection.team
	last_load=load_of()

func go():
	var args=OS.get_cmdline_user_args()
	var part=args[0] if args.size()>0 else "play"
	cheat=part=="all"
	await setup()
	ok("правила: Профиль C взят",Rules.profile=="c" and Rules.fault()=="" and sim.econ.r2.on and sim.econ.k4.paid_mods.on,"profile=%s %s"%[Rules.profile,Rules.fault()])
	ok("человек: старт 200 М (плюс черта фракции)",purse().minerals>=200.,"%s М, фракция %s"%[purse().minerals,sim.sides[me].faction])
	var bots=sim.parts.filter(func(p): return p.get_script()==Bot)
	ok("бот только у соперника",bots.size()==1 and bots[0].team!=me and bots[0].level=="hard",str(bots.map(func(b): return [b.team,b.level])))
	ok("залежи: человек не в числе компьютерных сторон",not works.deposits.bold.has(me))
	if part=="idle": idle()
	elif part=="play": play()
	else: all_buttons()
	var own=gone_by_itself
	ok("у человека само ничего не заказано, не улучшено и не оплачено",own.is_empty(),str(own.slice(0,8)))
	ok("танки человека без приказа далеко не ездили",moved.values().all(func(d): return d<30.),str(moved.values().map(func(d): return snappedf(d,.1))))
	print("END PASS ",passed," BAD ",failed,"  часы матча ",clock(),"  победитель ",sim.winner,"  правила '",Rules.profile,"'")
	shell.close_match()
	await process_frame
	await process_frame
	quit(1 if failed>0 else 0)

# Ten minutes and not a single press of the person: nothing may move, be paid or be ordered on its side.
func idle():
	var spent=purse().spent
	var made=mine("tank").size()+mine("builder").size()+mine("harvester").size()
	run(600.)
	ok("без нажатий: потрачено 0",purse().spent==spent,str(purse().spent-spent))
	ok("без нажатий: ни одной новой машины",mine("tank").size()+mine("builder").size()+mine("harvester").size()<=made)
	var b=sim.parts.filter(func(p): return p.get_script()==Bot)[0]
	print("соперник за это время: ",sim.units_of(b.team).map(func(u): return u.kind).reduce(func(a,k): a[k]=a.get(k,0)+1; return a,{}))

func mode_of()->int:
	var l=done_of("separator")
	return int(l[0].job.get("mode",0)) if l else -1

func play():
	build("separator")
	build("powerplant")
	build("factory")
	# the separator by its two buttons
	var sep=first("separator")
	var before=mode_of()
	act("режим сепаратора: элементы",sep,"modification:1",60.)
	run(2.)
	ok("режим сепаратора переключён",before==0 and mode_of()==1,"%d -> %d"%[before,mode_of()])
	# a tank that costs elements: Wasp with Railgun
	var factory=first("factory")
	# a third harvester, as a person would
	act("заказ сборщика",factory,"train_harvester",90.)
	select(factory.call())
	press("hull_wasp")
	press("gun_railgun")
	s.ui.refresh()
	var b=button("assemble")
	print("  кнопка заказа: ",b.get("label","")," ",b.get("price",0)," М ",b.get("elements",0)," Э «",b.get("reason",""),"»")
	ok("цена танка в минералах и элементах видна до заказа",b.get("price",0)==70. and b.get("elements",0)==2.)
	act("заказ танка Васп + Рельса",factory,"assemble",120.)
	run(90.,func(): return mine("tank").any(func(u): return u.body.turret_type=="railgun"))
	ok("танк с элементами собран",mine("tank").any(func(u): return u.body.turret_type=="railgun"),clock())
	build("laboratory")
	# a modification: research, then on a live tank
	study("paid_mod_hull_wasp_1",120.)
	var t=tank_of("wasp")
	act("М1 корпуса на живой танк",t,"upgrade_hull",90.)
	run(20.,func(): return mine("tank").any(func(u): return u.body.hull_mod==1))
	ok("живой танк получил М1 корпуса",mine("tank").any(func(u): return u.body.hull_mod==1))
	var sep_job=done_of("separator")
	# the level of the factory: first the headquarters
	var home=func(): return sim.bases[me]
	act("штаб до T2",home,"research",420.)
	run(120.,func(): return purse().tier>=2)
	ok("штаб стал T2",purse().tier>=2,clock())
	act("завод до T2",factory,"factory_level",240.)
	run(90.,func(): return done_of("factory") and int(done_of("factory")[0].job.get("level",1))==2)
	ok("завод стал T2",done_of("factory") and int(done_of("factory")[0].job.get("level",1))==2,clock())
	study("open_hunter",200.)
	select(factory.call())
	press("hull_hunter")
	press("gun_smoky")
	act("заказ Хантера (T2, после открытия)",factory,"assemble",120.)
	run(60.,func(): return mine("tank").any(func(u): return u.body.hull_type=="hunter"))
	ok("Хантер собран",mine("tank").any(func(u): return u.body.hull_type=="hunter"),clock())
	if sim.clock<600.: run(600.-sim.clock)
	ok("матч шёл не меньше десяти минут",sim.clock>=599.,clock())
	print("касса в конце: ",snappedf(purse().minerals,.1)," М ",snappedf(purse().elements,.1)," Э; добыто ",int(purse().mined),", сделано элементов ",purse().made_elements)

func all_buttons():
	purse().earn(3000.)
	purse().elements=600.
	build("separator")
	build("powerplant")
	build("powerplant")
	build("factory")
	build("laboratory")
	var home=func(): return sim.bases[me]
	var factory=first("factory")
	var sep=first("separator")
	act("штаб до T2",home,"research",60.)
	run(200.,func(): return purse().tier>=2)
	act("сепаратор до T2",sep,"refit",60.)
	run(90.,func(): return done_of("separator") and int(done_of("separator")[0].job.get("level",1))==2)
	ok("сепаратор стал T2",int(done_of("separator")[0].job.get("level",1))==2)
	build("powerplant")
	act("завод до T2",factory,"factory_level",60.)
	run(90.,func(): return int(done_of("factory")[0].job.get("level",1))==2)
	study("open_hunter",60.)
	study("open_viking",60.)
	act("штаб до T3",home,"research",60.)
	run(200.,func(): return purse().tier>=3)
	ok("штаб стал T3",purse().tier>=3,clock())
	act("завод до T3",factory,"factory_level",90.)
	run(120.,func(): return int(done_of("factory")[0].job.get("level",1))==3)
	ok("завод стал T3",int(done_of("factory")[0].job.get("level",1))==3,clock())
	act("сепаратор до T3",sep,"refit",60.)
	run(90.,func(): return int(done_of("separator")[0].job.get("level",1))==3)
	study("open_titan",60.)
	# new modifications: research M1..M3 of a gun and of a hull, then a new tank with them and a live one
	study("paid_mod_gun_smoky_1",60.)
	study("paid_mod_hull_wasp_1",60.)
	study("paid_mod_gun_smoky_2",120.)
	study("paid_mod_hull_wasp_2",120.)
	build("workshop")
	study("paid_mod_gun_smoky_3",120.)
	study("paid_mod_hull_wasp_3",120.)
	select(factory.call())
	press("hull_wasp")
	press("gun_smoky")
	press("paid_stage:hull:3")
	press("paid_stage:gun:2")
	s.ui.refresh()
	var b=button("assemble")
	print("  кнопка заказа М3+М2: ",b.get("price",0)," М ",b.get("elements",0)," Э «",b.get("reason",""),"»")
	var n=mine("tank").size()
	act("заказ танка с М3 корпуса и М2 пушки",factory,"assemble",60.)
	run(90.,func(): return mine("tank").any(func(u): return u.body.hull_mod==3 and u.body.turret_mod==2))
	ok("новый танк вышел с М3/М2",mine("tank").any(func(u): return u.body.hull_mod==3 and u.body.turret_mod==2))
	var old=func():
		var l=mine("tank").filter(func(u): return u.body.hull_type=="wasp" and u.body.hull_mod==0)
		return l[0] if l else null
	var chosen=old.call()
	ok("есть старый танк М0 для установки",chosen!=null)
	if chosen:
		act("обе детали М на живой танк",func(): return chosen,"upgrade_both",60.)
		run(30.,func(): return chosen.body.hull_mod>0 and chosen.body.turret_mod>0)
		ok("живой танк получил М обеих деталей",chosen.body.hull_mod>0 and chosen.body.turret_mod>0,"M%d/M%d"%[chosen.body.hull_mod,chosen.body.turret_mod])
	# turret: the study of it in the laboratory, then the builder
	study("open_turret",60.)
	build("turret")
	build("powerplant")
	build("powerplant")
	build("radar")
	build("outpost")
	build("market")
	if done_of("market"):
		act("обмен: купить элементы",first("market"),"trade_elements",30.)
		act("обмен: продать элементы",first("market"),"trade_minerals",60.)
	# the own land at the start is small and the test has filled it: spare buildings make room for the last two
	for type in ["radar","powerplant","powerplant","market"]:
		var spare=done_of(type)
		if spare: works.remove_building(spare.back())
	used.clear()      # the cells of the buildings taken away are free again
	run(2.)
	build("shield")
	build("reactor")
	build("powerplant")
	# three more tanks for the shield
	for i in 3:
		act("ещё танк %d"%(i+1),factory,"assemble",60.)
		run(40.)
	var tanks=mine("tank")
	s.selection.set_units(tanks)
	s.ui.refresh()
	run(70.,func(): return button("ward").get("enabled",false))
	s.selection.set_units(mine("tank"))
	s.ui.refresh()
	var w=button("ward")
	ok("кнопка щита на танках",w.get("enabled",false),w.get("reason","нет кнопки"))
	var before=works.late.ward.on.size()
	press("ward")
	run(2.)
	ok("щит лёг на 3 танка и больше",works.late.ward.on.size()-before>=3,"на %d"%(works.late.ward.on.size()-before))
	act("запуск реактора",first("reactor"),"ignite",90.)
	run(3.)
	ok("реактор горит",done_of("reactor") and works.late.drive.burning(done_of("reactor")[0]))
	var turrets=done_of("turret")
	if turrets:
		select(turrets[0])
		print("  карточка турели: ",s.ui.commands().map(func(q): return [q.id,q.enabled,q.reason]))
