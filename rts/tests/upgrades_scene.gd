extends "res://rts/tests/factory_scene.gd"
# Which upgrades are seen on the houses (brief 343, part 2). Every house plain and with every upgrade, from the height of the
# camera of the game (size 34, 1920x1080), by day, green. Upgrades are taken the way of a match: study, refit, pace, second gun.
#   auto/run.ps1 upgrades_shots   -> RTS_RUN_DIR/up/*.png and list.json (read by the sheet), END PASS n BAD m
# For every variant: <house>_<name>_a the frozen house, _b the same 0.7 s of its own life later; <house>__none without the house.
const HOUSES=["separator","factory","turret","radar","outpost","laboratory","reactor","shield","market"]
const AT=34.
const T0=3.
var list=[]
var spots_=[]

func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/up/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	Contact.light(world.sun,world.cam.environment,2)
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	sim=s.sim
	works=sim.works
	rich(0,40000.,4000.)
	sim.purses[0].gift+=900
	sim.purses[0].tier=3
	sim.drones.on=false
	for d in sim.drones.list: d.body.queue_free()
	sim.drones.list.clear()
	at_hour("day",.5)
	for type in HOUSES: await house_(type)
	var f=FileAccess.open(folder+"list.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(list," "))
	f.close()
	print("END PASS %d BAD %d"%[good,bad])
	quit()

# A free cell near the own headquarters, away from the houses that stand already.
func spot(type:String)->Vector2i:
	var from=works.build.cell_of(hq().at+hq().get_meta("front")*16.)
	var best=INF
	var pick=from
	for x in range(-14,15):
		for y in range(-14,15):
			var c=from+Vector2i(x,y)
			var at=works.build.centre(c)
			var d=at.distance_to(works.build.centre(from))
			if d>=best or works.build.can_build(0,type,c,0.,false)!="": continue
			if at.distance_to(hq().at)<13. or spots_.any(func(p): return at.distance_to(p)<11.): continue
			best=d
			pick=c
	spots_.append(works.build.centre(pick))
	return pick

# Everything of the house that moves by its own time, put at the moment t.
func still(b,t:float):
	b.set_process(false)
	b.clock=t
	b.level=1.
	b.flare=0.
	b.working=true
	b.powered=true
	for k in ["gone","beat","flow","spin","run"]: if k in b: b.set(k,t)
	if "open" in b: b.open=1.
	if "yaw" in b:
		b.yaw=.5
		b.pitch=0.
	b.advance(0.)
	var st=State.node(b)
	if st:
		st.set_process(false)
		st.clock=t
		st.bright=-1.
		st.follow()

func let_go(b):
	b.set_process(true)
	var st=State.node(b)
	if st: st.set_process(true)

func screen_box(b)->Array:
	var box:AABB=b.merged.get_aabb()
	box=box.merge(AABB(box.position-Vector3(1.5,0,1.5),box.size+Vector3(4.5,1.,3.)))
	var low=Vector2(INF,INF)
	var high=-low
	for i in 8:
		var p=s.cam.project(b.merged.global_transform*box.get_endpoint(i))
		low=low.min(p)
		high=high.max(p)
	return [int(low.x),int(low.y),int(ceil(high.x)),int(ceil(high.y))]

# The match stands, the others are out of sight: only the house itself differs between two pictures.
func grab(u,type:String,name:String,title:String,note:=""):
	await frames(120)
	var b=u.body
	look(u.at+Vector2(.8,0),AT)
	await frames(6)
	s.process_mode=Node.PROCESS_MODE_DISABLED
	var hidden=[]
	for o in sim.units.values():
		if o!=u and o.body.visible:
			o.body.visible=false
			hidden.append(o.body)
	still(b,T0)
	Engine.time_scale=0.
	var file="%s_%s"%[type,name]
	await frames(4)
	await save(file+"_a")
	var st=State.node(b)
	var worn=st!=null and st.more!=null and st.more.visible
	var row={"house":type,"name":name,"title":title,"note":note,"look":str(b.look),"state":str(State.of(b)),"overlay":worn,"tempo":b.tempo,"box":screen_box(b)}
	b.advance(.7)
	if st: st.step(.7)
	await frames(4)
	await save(file+"_b")
	if name=="plain":
		still(b,T0)
		await frames(4)
		await save(type+"__again")
		b.visible=false
		await frames(4)
		await save(type+"__none")
		b.visible=true
	list.append(row)
	print("PASS shot ",file," look=",row.look," state=",row.state," overlay=",worn," tempo=",b.tempo)
	good+=1
	Engine.time_scale=1.
	for n in hidden: n.visible=true
	let_go(b)
	s.process_mode=Node.PROCESS_MODE_INHERIT

# The half of a pair by the way of a match: studied, then the house is rebuilt.
func half_(u,id:String):
	u.job.fit=""
	await frames(12)
	works.tech.learn(0,id)
	var why:String=works.tech.order_refit(u)
	if why!="":
		check(id+": refit ordered",false,why)
		return
	u.job.refit.left=.05
	var i=0
	while works.tech.fit(u)!=id and i<900:
		await process_frame
		i+=1
	check(id+": rebuilt",works.tech.fit(u)==id)

func pace_(u,type:String,to:int,name:String,title:String):
	var why:String=works.tech.set_pace(u,to)
	if why!="":
		check("%s: pace %d"%[type,to],false,why)
		return
	await grab(u,type,name,title)
	works.tech.set_pace(u,0)

func study_(u,section:String)->bool:
	u.job.queue.clear()
	for id in works.tech.book:
		if works.tech.book[id].section!=section or works.tech.can_study(u,id)!="": continue
		if works.tech.order_study(u,id)=="": return true
	check("laboratory: a study of "+section,false)
	return false

func house_(type:String):
	var u=put_down(type,spot(type))
	if type in KINDS: works.finished_building(u)
	await frames(90)
	if type=="laboratory": u.job.queue.clear()
	await grab(u,type,"plain","без улучшения")
	match type:
		"separator":
			await half_(u,"separator_elements")
			await grab(u,type,"elements","половина «больше элементов»")
			await half_(u,"separator_minerals")
			await grab(u,type,"minerals","половина «больше минералов»")
		"factory":
			works.tech.learn(0,"factory_m1")
			await grab(u,type,"m1","завод M1")
			works.tech.learn(0,"factory_m2")
			await grab(u,type,"m2","завод M2")
			works.tech.sides[0].mod=0
			await half_(u,"factory_belt")
			await grab(u,type,"belt","половина «конвейер»")
			await half_(u,"factory_temper")
			await grab(u,type,"temper","половина «закалка»")
		"turret":
			await half_(u,"turret_light")
			await grab(u,type,"light","половина «против лёгких»")
			await half_(u,"turret_heavy")
			await grab(u,type,"heavy","половина «против тяжёлых»")
		"radar":
			await half_(u,"radar_far")
			await grab(u,type,"far","половина «дальний слух»")
			await half_(u,"radar_count")
			await grab(u,type,"count","половина «счёт целей»")
		"outpost":
			await half_(u,"outpost_fast")
			await grab(u,type,"fast_land","половина «широкая земля»")
			await half_(u,"outpost_plot")
			await grab(u,type,"plot","половина «готовый участок»")
		"laboratory":
			await half_(u,"laboratory_fast")
			await grab(u,type,"quick_science","половина «быстрая наука»")
			await half_(u,"laboratory_cheap")
			await grab(u,type,"cheap","половина «дешёвая наука»")
			u.job.fit=""
			for q in [["guns","лампа: пушки"],["hulls","лампа: корпуса"],["buildings","лампа: здания"],["workers","лампа: рабочие"]]:
				if study_(u,q[0]): await grab(u,type,"lamp_"+q[0],q[1])
		"reactor":
			await half_(u,"reactor_long")
			await grab(u,type,"long","половина «долгий разгон»")
			await half_(u,"reactor_strong")
			await grab(u,type,"strong","половина «сильный разгон»")
		"shield":
			await half_(u,"shield_wide")
			await grab(u,type,"wide","половина «широкий щит»")
			await half_(u,"shield_hard")
			await grab(u,type,"hard","половина «крепкий щит»")
	u.job.fit=""
	works.tech.sides[0].mod=0
	if works.tech.paced(u):
		if type=="laboratory" and study_(u,"guns"): await grab(u,type,"work","работает, обычный ход")
		await pace_(u,type,1,"quick","ход «быстро»")
		await pace_(u,type,-1,"slow","ход «медленно»")
	else: print("PASS no pace for ",type)
	if type=="laboratory": u.job.queue.clear()
	if type=="turret":
		var why:String=works.upgrade(u,"gun")
		if why!="":
			check("turret: the second gun",false,why)
			return
		u.job.growing=.05
		var i=0
		while u.job.get("level",1)!=2 and i<900:
			await process_frame
			i+=1
		check("turret: the second gun is up",u.job.get("level",1)==2 and u.body.rank==2)
		await grab(u,type,"gun2","вторая пушка")
