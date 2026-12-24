extends "res://rts/tests/kit.gd"
# New houses next to the headquarters and the factory on the real map, window off the screen:
#   auto/run.ps1 houses shots [faction]     close and game camera, day and night -> RTS_RUN_DIR/houses/*.png
#   auto/run.ps1 houses small [faction]     turret of both levels and radar
#   auto/run.ps1 houses drone [film]        the drones of the headquarters: rest, way, welding, night, shot down
#   auto/run.ps1 houses outpost [film]      a harvester tips its load, the belt, the crusher, the bunker
#   auto/run.ps1 houses one <kind>          one house: close by day and by night, at work, idle, among the others
#   auto/run.ps1 houses states hq|factory|separator|powerplant|laboratory    what has been done to it, every state close and from afar
#   auto/run.ps1 houses sides              the four factions, each with its own section on the lamp, day and night
#   auto/run.ps1 houses build <kind>        a builder prints it, a picture every half second
#   auto/run.ps1 houses film <kind>         all frames of the film: print, work, loss
#   auto/run.ps1 houses drones              what eight welding drones cost
#   auto/run.ps1 houses fine <kind>         the older model and the detailed one on the same spot: far, near, day, night
#   auto/run.ps1 houses life turret         how it moves: looks round, fires, grows, night, no energy, hurt; 30 pictures a second
#   auto/run.ps1 houses price <kind>        what twenty of each cost
#   auto/run.ps1 houses cost                triangles and draws of every house
const KINDS=["laboratory","turret","radar","outpost","workshop","market","reactor","shield"]
const SIZE={"laboratory":[4.,6.4],"turret":[2.,2.6],"radar":[2.,5.5],"outpost":[4.,4.8],"workshop":[4.,4.2],"market":[4.,4.6],"reactor":[4.,5.],"shield":[4.,4.]}      # half of the side, height
const State=preload("res://rts/house_state.gd")
const Shield=preload("res://rts/shield.gd")
const Overload=preload("res://rts/overload.gd")
const Contact=preload("res://rts/contact.gd")
var folder=""
var shots_=0
var spots={}

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0] in ["shots","small","drone","outpost","one","states","sides","build","film","cost","drones","fine","price","life","round","beside","wear","age"]:
		print("END houses: shots | sides | build | film | cost")
		quit(1)
		return
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/houses/"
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
	# the rules do not know these houses yet: numbers for the test only
	works.cfg=works.cfg.duplicate(true)
	works.build.cfg=works.cfg
	for type in KINDS:
		works.cfg.size[type]=SIZE[type]
		works.cfg.hp[type]=900.
		works.cfg.time[type]=22.
	await call("round_" if args[0]=="round" else args[0],args[1] if args.size()>1 else "")
	print("END houses")
	quit()

func frames(n:int): for i in n: await process_frame

func at_hour(name:String,share:float):
	var d=sim.day
	var t=0.
	for p in d.PHASES:
		if p==name: break
		t+=float(d.rules.length[p])
	d.clock=t+float(d.rules.length[name])*share-float(d.rules.start)
	while d.clock<0.: d.clock+=d.round_
	sim.daylight=d.daylight()

func save(file:String,ext:="png"):
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	if ext=="png": im.save_png(folder+file+".png")
	else: im.save_jpg(folder+file+".jpg",.94)
	shots_+=1

func look(at:Vector2,size:float):
	s.cam.look_at_point(at,true)
	sim.eye_at=at        # a match that stands still does not look round by itself
	sim.eye_far=size*1.25+14.
	s.cam.size=size
	s.cam.goal_size=size

# Four cells in a row on open ground near the own headquarters.
func row()->Array:
	var from=works.build.cell_of(hq().at)
	var best=INF
	var pick=[]
	for x in range(-12,13):
		for y in range(-12,13):
			var c=from+Vector2i(x,y)
			var d=works.build.centre(c).distance_to(hq().at)
			if d>=best: continue
			var four=[c,c+Vector2i(3,0),c+Vector2i(0,3),c+Vector2i(3,3)]
			if four.all(func(q): return works.build.can_build(0,"powerplant",q,-1.,false)==""):
				best=d
				pick=four
	return pick

func town():
	rich(0,4000.,300.)
	var cells=row()
	for i in 4:
		var type=["powerplant","factory","separator","laboratory"][i]
		spots[type]=put_down(type,cells[i])
	run(1.)

func put_down(type:String,c:Vector2i,team:=0):
	var u=works.raise_building(team,type,at_of(type,c),0.,0.)
	u.progress=1.
	u.hp_left=u.full
	u.seen_hp=u.full
	u.body.set_build_progress(1.)
	if not type in KINDS: works.finished_building(u)
	if u.body.has_method("set_working"): u.body.set_working(true)
	return u

# One cell for the small ones: they stand in the middle of a cell, the big ones where four meet.
func at_of(type:String,c:Vector2i)->Vector2: return works.build.centre(c)+(Vector2.ZERO if SIZE.get(type,[4.])[0]>2. else Vector2(2.,2.))

# What a house does in the pictures and in the film: [frame, call].
func acts(type:String,b)->Array:
	match type:
		"market": return [[330,func(): b.trade(-1)]]
		"reactor":
			var near=func(q):
				for o in spots.values(): Overload.on(o.body,q)
			return [[0,func(): b.ignite()],[150,func(): near.call(.45)],[300,func():
				b.danger(1.)
				near.call(1.)],[500,func():
				b.explode()
				for o in spots.values(): Overload.cool(o.body,9.)]]
		"shield":
			# three machines in front of it get their shields, are hit, the last one loses it
			var list=[]
			var here=Vector2(b.global_position.x,b.global_position.z)
			var kits=[["wasp","smoky",0,0],["hunter","railgun",1,1],["mammoth","thunder",2,2]]
			for k in 3:
				var t=sim.spawn_tank(0,kits[k],here+Vector2(-5.5+k*4.6,7.2-k*.4),Vector2(.4,.9).normalized())
				if t:
					sim.drill.start(t,{"type":"hold"})
					list.append(t.body)
			var hit=func(k,left):
				if k<list.size() and Shield.of(list[k]):
					var s_=Shield.of(list[k])
					s_.hit(s_.global_transform*Vector3(.45+.3*sin(left*9.),.55,.7).normalized(),left)
			var out=[]
			for k in 3: out.append([150+k*45,func():
				b.give()
				if k<list.size(): Shield.on(list[k],0)])
			for q in [[300,1,.8],[330,2,.7],[345,1,.5],[404,2,.4],[475,1,.3],[505,2,.3],[560,1,.1],[596,1,0.],[620,2,.1],[650,2,0.]]: out.append([q[0],hit.bind(q[1],q[2])])
			return out
		"workshop": return [[200,func(): b.order_done()]]
	return []

const STATES={"hq":[["plain"],["t2_20","tier_2",.2],["t2_80","tier_2",.8],["t2_94","tier_2",.94],["t2","tier_2",1.],["t3_60","tier_3",.6],["t3","tier_3",1.]],
	"factory":[["plain"],["m1_50","factory_m1",.5],["m1","factory_m1",1.],["m2","factory_m2",1.],["belt_50","factory_belt",.5],["belt","factory_belt",1.],["temper","factory_temper",1.],["m2_temper","factory_m2",1.,"factory_temper",1.],["m2_belt","factory_m2",1.,"factory_belt",1.]],
	"separator":[["plain"],["elements","separator_elements",1.],["elements_50","separator_elements",.5],["minerals","separator_minerals",1.]],
	"powerplant":[["plain"],["fast","fast",1.],["slow","slow",1.],["refit","refit",.5]],
	"laboratory":[["guns","guns",1.],["hulls","hulls",1.],["buildings","buildings",1.],["workers","workers",1.],["fast","fast",1.,"guns",1.],["slow","slow",1.,"guns",1.]]}
func states(type:String):
	rich(0,4000.,300.)
	put_down("powerplant",row()[0])
	var b=hq().body
	var at:Vector2=hq().at
	if type!="hq":
		var u=put_down(type,row()[3])
		b=u.body
		at=u.at
		if type=="factory": b.start_production()
	run(.5)
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for size in ([17. if type=="hq" else 12.,34.] if hour=="day" else [17. if type=="hq" else 12.]):
			look(at+Vector2(-1.,-1.)*(1.6 if type=="hq" else .8),size)
			for q in STATES[type]:
				State.clear(b)
				await frames(2)
				for k in range(1,q.size(),2): if not State.put(b,q[k],q[k+1]): print("BAD ",q)
				await frames(70 if type in ["powerplant","laboratory"] else 24)
				await save("st_%s_%s_%d_%s"%[type,hour,int(size),q[0]])
			State.clear(b)

const Structure=preload("res://structure.gd")
func model_of(kind:String,detailed:bool,at:Vector2,level:=1):
	Structure.fine[kind]=detailed
	var b=load("res://"+kind+".tscn").instantiate()
	world.add_child(b)
	b.set_color(1)
	b.position=world.place(at)
	b.set_build_progress(1.)
	b.set_working(true)
	if level==2 and b.has_method("set_level"): b.set_level(2)
	if b.has_method("aim"): b.aim(Vector2(.45,.08))
	return b
func fine(kind:String):
	rich(0,4000.,300.)
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var c:Vector2=hq().at+Vector2(1,1).normalized()*19.-Vector2(1,-1).normalized()*7.
	for detailed in [false,true]:
		for level in ([1,2] if kind=="turret" else [1]):
			var b=model_of(kind,detailed,c,level)
			await frames(80)
			for hour in ["day","night"]:
				at_hour(hour,.5)
				for size in [["far",34.],["near",9. if kind=="turret" else 16.]]:
					look(c-Vector2(1,1)*(.6 if level==1 else 1.6),size[1])
					await frames(20)
					await save("fine_%s_%s_%d_%s_%s"%[kind,"new" if detailed else "old",level,hour,size[0]])
			if detailed and level==1: for half in State.NAMES.get(kind,[]):
				State.put(b,half)
				for size in [["far",34.],["near",9. if kind=="turret" else 16.]]:
					at_hour("day",.5)
					look(c-Vector2(1,1)*.6,size[1])
					await frames(20)
					await save("fine_%s_%s_%s"%[kind,half,size[0]])
			b.free()

# A real house of the match in open ground: with its spot on the ground, its rules asleep.
func alone(kind:String)->Array:
	rich(0,4000.,300.)
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	Structure.fine[kind]=true
	var c:Vector2i=row()[3]
	var u=put_down(kind,c)
	u.body.set_process(true)
	run(.2)
	sim.paused=true      # the rules would give it energy and strength back every tick
	return [u,u.at]
# [second, what happens]
func life(kind:String):
	var q=await alone(kind)
	var b=q[0].body
	var c:Vector2=q[1]
	at_hour("day",.5)
	b.guard=true
	var low=func(): look(c-Vector2(1,1)*.5,8.5)
	var high=func(): look(c-Vector2(1,1)*1.6,10.5)
	var acts_=[[0.,low],[.9,func(): b.aim(Vector2(1.15,.06))],[1.8,b.shoot],[2.2,b.shoot],[2.6,b.shoot],
		[3.5,func():
			high.call()
			b.upgrade()
			b.grow=.16],[4.,func(): b.grow=maxf(b.grow,.46)],[7.9,func(): b.aim(Vector2(-.35,-.06))],[8.7,b.shoot],[9.0,b.shoot],[9.3,b.shoot],[9.6,b.shoot],
		[10.5,func(): at_hour("night",.4)],[11.3,func(): b.set_power(false)],
		[13.4,func():
			b.set_power(true)
			at_hour("day",.5)
			b.hurt(.62)],[13.7,func(): b.aim(Vector2(.5,.0))]]
	await frames(30)
	for i in 456:
		while acts_ and i/30.>=acts_[0][0]: acts_.pop_front()[1].call()
		b.set_process(true)
		await frames(2)
		await save("life_%04d"%i,"jpg")

# Six sides of it, day and night, in the light of the game: houses round turret
func round_(kind:String):
	var q=await alone(kind)
	var b=q[0].body
	var c:Vector2=q[1]
	for level in ([1,2] if kind=="turret" else [1]):
		if level==2: b.set_level(2)
		for i in 6:
			b.set_process(false)
			b.rotation.y=[0.,-PI/3.,-PI*2./3.,PI,PI*2./3.,PI/3.][i]
			if "yaw" in b:
				b.yaw=.25
				b.pitch=.06
			b.level=1.
			b.advance(0.)
			at_hour("day",.5)
			look(c-Vector2(1,1)*(.5 if level==1 else 1.5),8.5 if level==1 else 11.)
			await frames(12)
			await save("round_%d_%d"%[level,i])
	for i in 2:       # as it stands on the drawing: from the front, the gun to the left
		if "yaw" in b: b.set_level(i+1)
		b.rotation.y=-PI*.04
		if "yaw" in b:
			b.yaw=-.12
			b.pitch=.0
		b.level=1.
		b.advance(0.)
		look(c-Vector2(1,1)*(.5 if i==0 else 1.55),6.6 if i==0 else 8.6)
		await frames(12)
		await save("drawing_%d"%(i+1))
	at_hour("night",.4)
	b.advance(.01)
	await frames(20)
	await save("round_night")

# What the match does to it: houses wear turret -> new, after a quarter of an hour, under fire, welded
func wear(kind:String):
	var q=await alone(kind)
	var b=q[0].body
	var c:Vector2=q[1]
	at_hour("day",.5)
	await frames(120)      # the lamps of the night go out slowly
	b.set_process(false)
	if "spark_next" in b: b.spark_next=INF      # time stands: a spark would hang there
	for level in ([1,2] if kind=="turret" else [1]):
		if level==2: b.set_level(2)
		if b.pools: b.pools.hide()      # it stands still: the light of the night would lie there by day
		b.rotation.y=-PI*.04
		if "yaw" in b: b.yaw=-.12
		b.level=1.
		b.hurt(0.)
		b.grime=0.
		for step in ["new","old","fire","fire2","welded"]:
			match step:
				"old":
					b.weathered=0.
					b.weather(900.)
				"fire": b.hurt(.45)
				"fire2": b.hurt(.82)
				"welded": b.hurt(0.)
			b.show_wear()
			b.advance(0.)
			for far in ([false,true] if level==1 else [false]):
				look(c-Vector2(1,1)*(.5 if level==1 else 1.5),34. if far else 7.6 if level==1 else 9.6)
				await frames(12)
				await save("wear_%d_%s%s"%[level,step,"_far" if far else ""])

# The same in ten seconds: a quarter of an hour goes by in three, then it is shot at and welded: houses age turret
func age(kind:String):
	var q=await alone(kind)
	var b=q[0].body
	var c:Vector2=q[1]
	at_hour("day",.5)
	look(c-Vector2(1,1)*1.2,9.4)
	b.guard=true
	b.set_level(2)
	b.hurt(0.)
	b.grime=0.
	b.weathered=0.
	var hits=[[3.4,.14],[3.9,.30],[4.5,.46],[5.1,.62],[5.8,.82]]
	await frames(30)
	for i in 300:
		var t=i/30.
		if t<3.: b.weather(minf(900.,maxf(0.,t-.4)*350.))
		while hits and t>=hits[0][0]: b.hurt(hits.pop_front()[1])
		if t>6.9 and t<9.2: b.hurt(.82*(1.-(t-6.9)/2.3))
		elif t>=9.2: b.hurt(0.)
		b.set_process(true)
		await frames(2)
		await save("age_%04d"%i,"jpg")

# Next to the factory, in the colours of the four sides: houses beside turret
func beside(kind:String):
	rich(0,4000.,300.)
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var c:Vector2=hq().at+Vector2(1,1).normalized()*21.
	var right=Vector2(1,-1).normalized()
	var b=model_of(kind,true,c+right*5.5)
	var f=load("res://factory.tscn").instantiate()
	world.add_child(f)
	f.position=world.place(c-right*3.)
	if f.has_method("set_build_progress"): f.set_build_progress(1.)
	at_hour("day",.5)
	look(c-Vector2(1,1)*.8,15.)
	for i in 4:
		b.set_color(i)
		if f.has_method("set_color"): f.set_color(i)
		await frames(40)
		await save("beside_%d"%i)

func price(kind:String):
	rich(0,4000.,300.)
	at_hour("day",.5)
	var c:Vector2=hq().at+Vector2(1,1).normalized()*19.-Vector2(1,-1).normalized()*7.
	look(c,34.)
	var view=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view,true)
	var sums={}
	for turn in 4:
		for what in ["none","old","new","worn"]:
			var all=[]
			if what!="none": for i in 20: all.append(model_of(kind,what in ["new","worn"],c+Vector2(1,-1).normalized()*((i%5)*5.-10.)+Vector2(1,1).normalized()*((i/5)*5.-9.),1+i%2))
			if what=="worn":
				for b in all:
					b.grime=b.DUSTY
					b.hurt(.8)
			await frames(60)
			var list=[]
			var calls=0
			for i in 240:
				await process_frame
				list.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
				calls=maxi(calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			list.sort()
			sums[what]=sums.get(what,[])+[list[120]]
			print("COST %s gpu %.3f ms calls %d tris %d"%[what,list[120],calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
			for b in all: b.free()
	for what in sums:
		sums[what].sort()
		print("COST TOTAL %s %.3f ms"%[what,(sums[what][1]+sums[what][2])*.5])

func story():
	rich(0,4000.,300.)
	var cells=row()
	for i in 3: spots[i]=put_down(["factory","laboratory","powerplant"][i],cells[i])
	var u=put_down("reactor",cells[3])
	run(.5)
	at_hour("day",.5)
	look(u.at+Vector2(-4.,-4.),21.)
	var list=[[40,func(): u.body.ignite()],[260,func():
		for o in spots.values(): Overload.on(o.body,.5)],[480,func():
		u.body.danger(1.)
		for o in spots.values(): Overload.on(o.body,1.)],[780,func():
		u.body.explode()
		for o in spots.values(): Overload.cool(o.body,8.)]]
	for i in 1380:
		for q in list: if q[0]==i: q[1].call()
		if i==600: at_hour("night",.4)
		if i==960: at_hour("day",.5)
		await process_frame
		await save("reactor_%04d"%shots_,"jpg")

func one(type:String):
	rich(0,4000.,300.)
	var cells=row()
	if type=="shield": cells=[cells[0],cells[0],cells[0],open_place()]      # room for tanks in front of it
	else: for i in 3: spots[i]=put_down(["factory","laboratory","powerplant"][i],cells[i])
	var u=put_down(type,cells[3])
	run(.5)
	at_hour("day",.5)
	look(u.at+{"reactor":Vector2(-4.,-4.),"shield":Vector2(.4,3.)}.get(type,Vector2(-.6,-.6)),{"reactor":21.,"shield":15.}.get(type,12.))
	var list=acts(type,u.body)
	for i in 720:
		for q in list: if q[0]==i: q[1].call()
		if i==420: at_hour("night",.5)
		if i==560 and type=="reactor": at_hour("day",.5)
		await process_frame
		if i in [60,130,200,270,340,410,480,600,700] or type=="reactor" and i in [255,506,514,526,545] or type=="shield" and i in [308,408,606,660]: await save("%s_%03d"%[type,i])
	at_hour("day",.5)
	u.body.set_working(false)
	await frames(90)
	await save(type+"_idle")
	u.body.set_working(true)
	if type=="reactor":
		u.body.reset()
		u.body.ignite()
		for o in spots.values(): Overload.on(o.body,.8)
		await frames(320)
	for hour in ["day","night"]:
		at_hour(hour,.5)
		look((works.build.centre(cells[0])+u.at)*.5,34.)
		await frames(100)
		await save(type+"_game_"+hour)
	at_hour("day",.5)
	look(u.at,60.)
	await frames(10)
	await save(type+"_far")

# A harvester backs up to the hopper as at the separator and tips; the machine is driven by hand.
func tipping(u,each:Callable):
	var w=world.add_worker("harvester",1850.)
	w.rig.set_color(u.body.color_index)
	w.rig.set_process(false)
	w.rig.set_load(100)
	var dock=u.body.get_node("UnloadPoint")
	var stop=Vector2(dock.global_position.x,dock.global_position.z)
	var ahead_=Vector2(0,1)
	w.rotation.y=PI
	for i in 420:
		var away=5.2*(1.-smoothstep(0.,150.,i)) if i<360 else 0.
		if i>=345: away=3.4*smoothstep(345.,480.,i)*2.
		w.position=world.place(stop+ahead_*away)
		if i==155:
			w.rig.unload()
			u.body.receive(80.)
		w.rig._process(1./60.)
		w.step(world.effects,1./60.)
		await each.call(i)
	return w

func outpost(kind:String):
	rich(0,4000.,300.)
	var cells=row()
	var film_=kind=="film"
	put_down("factory",cells[0])
	put_down("laboratory",cells[1])
	put_down("powerplant",cells[2])
	var u=put_down("outpost",open_place() if film_ else cells[3])
	run(.5)
	var close=func(): look(u.at+Vector2(-.5,.4),12.5)
	at_hour("day",.5)
	close.call()
	u.body.fill(0.,0.)
	await frames(40)
	if not film_: await save("outpost_empty")
	var frame=func(i):
		await process_frame
		if film_: await save("outpost_%04d"%shots_,"jpg")
		elif i in [100,205,225,300]: await save("outpost_tip%d"%i)
	var w=await tipping(u,frame)
	for i in 700:
		if i==330: at_hour("night",.5)
		if i==520: at_hour("day",.5)
		if i==560: u.body.haul(70.)
		await process_frame
		if film_: await save("outpost_%04d"%shots_,"jpg")
		elif i in [60,300,420,690]: await save("outpost_run%d"%i)
	if film_: return
	w.queue_free()
	u.body.fill(60.,90.)
	for hour in ["day","night"]:
		at_hour(hour,.5)
		look((works.build.centre(cells[0])+works.build.centre(cells[3]))*.5,34.)
		await frames(90)
		await save("outpost_game_"+hour)
	look(u.at,60.)
	await frames(10)
	await save("outpost_far")

func drone(kind:String):
	rich(0,4000.,300.)
	var cells=row()
	var film_=kind=="film"
	var lab=put_down("laboratory",cells[1])
	var mill=put_down("factory",cells[0])
	run(.5)
	var d=sim.drones.of(0)[0]
	var follow=func(size:float): look(Vector2(d.body.position.x,d.body.position.z)+Vector2(-1.6,-1.6),size)
	var take=func(name:String,n:int,size:float):
		for i in n:
			follow.call(size)
			await process_frame
			if film_: await save("drone_%04d"%shots_,"jpg")
		if not film_: await save(name)
	at_hour("day",.5)
	await take.call("drone_rest",120,6.)
	for b in [lab]: b.hp_left=b.full*.55
	for i in 900:
		if d.heat>=1.: break
		follow.call(9.)
		await process_frame
		if film_: await save("drone_%04d"%shots_,"jpg")
	await take.call("drone_weld",40,5.)
	if not film_:
		var hot=0
		for i in 900:
			hot+=int(d.heat>.5)
			lab.hp_left=lab.full*.5
			await process_frame
		print("COST share of the time at a wall spent welding ",snappedf(hot/900.,.01))
		while d.heat<1.: await process_frame
	if not film_: await take.call("drone_weld2",30,5.)
	await take.call("drone_game",60,34.)
	at_hour("night",.5)
	await take.call("drone_night",60,6.)
	at_hour("day",.5)
	if not film_:
		lab.hp_left=lab.full
		mill.hp_left=mill.full*.5
		await frames(200)
		for i in 900:
			if d.heat>=1.: break
			await process_frame
		await take.call("drone_factory",20,5.)
	sim.drones.hurt(d,1e9)
	await take.call("drone_fall",28,8.)
	await take.call("drone_down",70,8.)

# Turret, turret of the second level and radar next to the headquarters.
func small(side:String):
	rich(0,4000.,300.)
	var cells=row()
	var house=put_down("factory",cells[0])
	put_down("laboratory",cells[1])
	var t1=put_down("turret",cells[2])
	var t2=put_down("turret",cells[2]+Vector2i(2,0))
	var r=put_down("radar",cells[3]+Vector2i(1,0))
	t2.body.set_level(2)
	run(1.)
	for u in [t1,t2,r]: if side!="": u.body.set_color(int(side))
	t1.body.aim(Vector2(-.25,.12))
	t2.body.aim(Vector2(-.25,.05))
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for q in [[t1,"turret1",5.6,1.2],[t2,"turret2",7.6,2.6],[r,"radar",8.4,3.0]]:
			look(q[0].at+Vector2(-1.,-1.)*q[3]*.62,q[2])
			await frames(50)
			if q[1]=="radar":
				q[0].body.clock=-2.6      # the dish looks to the viewer
				q[0].body.signal_caught()
				await frames(26)
			await save(q[1]+"_"+hour+side)
		look((house.at+t2.at)*.5,34.)
		await frames(20)
		await save("small_game_"+hour+side)
	at_hour("day",.5)
	# level 1 turns into level 2
	look(t1.at+Vector2(-1.5,-1.5),8.6)
	t1.body.upgrade()
	for i in 12:
		await frames(35)
		await save("grow_%02d"%i,"jpg")
	await frames(40)
	for i in 8:
		if i%4==0: t1.body.shoot()
		await frames([1,2,4,12][i%4])
		await save("shot_%02d"%i,"jpg")
	look((house.at+t2.at)*.5,60.)
	await frames(20)
	await save("small_far"+side)

func shots(side:String):
	town()
	var lab=spots.laboratory
	if side!="": for u in spots.values(): u.body.set_color(int(side))
	var middle=(lab.at+spots.powerplant.at)*.5
	for hour in [["day",.5],["night",.5]]:
		at_hour(hour[0],hour[1])
		lab.body.set_section("guns" if hour[0]=="day" else "hulls")
		look(lab.at+Vector2(-.5,-.5)*1.6,11.)
		await frames(150)
		await save("lab_close_"+hour[0]+side)
		look(middle,34.)
		await frames(20)
		await save("lab_game_"+hour[0]+side)
		look((middle+hq().at)*.5,60.)
		await frames(20)
		await save("lab_far_"+hour[0]+side)
	at_hour("day",.5)
	lab.body.set_working(false)
	look(lab.at+Vector2(-.5,-.5)*1.6,11.)
	await frames(80)
	await save("lab_idle"+side)
	lab.body.set_working(true)
	await frames(300)
	await save("lab_close_later"+side)

func sides(_a:String):
	var cells=row()
	var mid=Vector2.ZERO
	for i in 4:
		var u=put_down("laboratory",cells[i])
		u.body.set_color(i)
		u.body.set_section(u.body.SECTIONS.keys()[i])
		mid+=u.at/4.
	run(1.)
	look(mid,24.)
	for hour in ["day","night"]:
		at_hour(hour,.5)
		await frames(140)
		await save("lab_sides_"+hour)

# Open ground with room for the machine on the side of the viewer.
func open_place()->Vector2i:
	var near=hq().at+hq().get_meta("front")*14.
	var from=works.build.cell_of(near)
	var best=INF
	var pick=from
	for x in range(-9,10):
		for y in range(-9,10):
			var q=from+Vector2i(x,y)
			var at=works.build.centre(q)
			if at.distance_to(near)>=best or works.build.can_build(0,"separator",q,0.,false)!="": continue
			if [Vector2(5.5,4.75),Vector2(5.5,9),Vector2(1,7),Vector2(-1,9),Vector2(-1.5,13),Vector2(-5,5),Vector2(8,0)].any(func(p): return sim.field.space(at+p)<1.9): continue
			best=at.distance_to(near)
			pick=q
	return pick

func plan(type:String,c:Vector2i):
	var b=works.build
	var p={"id":b.next_plan,"team":0,"type":type,"cell":c,"yaw":0.,"rect":b.rect_at(b.centre(c),float(works.cfg.size[type][0])),"cost":0.}
	b.next_plan+=1
	b.plans.append(p)
	return p

# A builder comes from the side of the viewer. every: frames between two pictures.
func work(type:String,every:int,rate:float):
	var c=open_place()
	var at=works.build.centre(c)
	var b=of("builder")[0]
	b.m.p=at+Vector2(-1.5,13.)
	b.m.dir=Vector2.DOWN
	sim.fleet.place(b.m)
	s.selection.set_units([])
	look(at+Vector2(.6,2.2),17.5)
	await frames(30)
	sim.drill.start(b,{"type":"build","plan":plan(type,c),"what":type})
	var wait=0
	while b.job.state!="build":
		await process_frame
		wait+=1
		if wait%300==0: print("SHOT waits ",b.job.state," ",b.order.type," ",sim.note_at," at ",b.m.p," spot ",b.job.get("spot"))
		if wait>1500:
			print("BAD the builder did not get there")
			quit(1)
			return
	sim.rate=rate
	var n=0
	while of(type).is_empty() or of(type)[0].progress<1.:
		await process_frame
		if n%every==0: await save("%s_%04d"%[type,shots_],"jpg")
		n+=1
	sim.rate=1.
	return of(type)[0]

func build(type:String):
	var u=await work(type,30,2.8)
	for i in 6:
		await frames(20)
		await save("%s_%04d"%[type,shots_],"jpg")

func film(type:String):
	if type=="reactor":
		var made=await work(type,1,3.4)
		for i in 60:
			await process_frame
			await save("reactor_%04d"%shots_,"jpg")
		sim.forget(made)
		made.body.hide()
		await story()
		return
	var u=await work(type,1,3.4)
	u.body.set_working(true)
	if type!="laboratory": look(u.at+(Vector2(-1.2,-1.2) if type!="shield" else Vector2(.4,3.)),10. if type!="shield" else 15.)
	for i in {"turret":1080,"radar":420}.get(type,0):
		if type=="turret":
			if i==60: u.body.aim(Vector2(.75,.10))
			if i==560: u.body.aim(Vector2(-.45,-.05))
			if i in [150,200,250,660,685,710,735,760,785]: u.body.shoot()
			if i==290: u.body.upgrade()
			if i==820: u.body.guard=true
		elif i==110 or i==290: u.body.signal_caught()
		if type=="turret" and i==880 or type=="radar" and i==210: at_hour("night",.3)
		await process_frame
		await save("%s_%04d"%[type,shots_],"jpg")
	var list=acts(type,u.body)
	for i in 720 if type in ["workshop","market","shield"] else 0:
		for q in list: if q[0]==i: q[1].call()
		if i==500: at_hour("night",.4)
		await process_frame
		await save("%s_%04d"%[type,shots_],"jpg")
	for i in 420 if type=="laboratory" else 0:
		if i==200: u.body.set_section("hulls")
		if i==300: at_hour("night",.3)
		await process_frame
		await save("%s_%04d"%[type,shots_],"jpg")
	at_hour("day",.5)
	sim.hurt(u,u.full*.8)
	for i in 270:
		if i==90: sim.hurt(u,1e9)
		await process_frame
		await save("%s_%04d"%[type,shots_],"jpg")

# What one house adds to a frame of the camera of the game.
func cost(_a:String):
	at_hour("day",.5)
	var c=row()[0]
	look(works.build.centre(c),34.)
	await frames(30)
	sim.paused=true
	var bare=await count_()
	for type in ["factory","separator","powerplant"]+KINDS:
		var n=load("res://"+type+".tscn").instantiate()
		world.add_child(n)
		n.position=world.place(works.build.centre(c))
		if n.has_method("set_working"): n.set_working(true)
		if n.has_method("receive"): n.fill(80.,60.)
		await frames(60 if not n.has_method("receive") else 420)
		var now=await count_()
		print("COST ",type," draws ",now[0]-bare[0]," triangles ",now[1]-bare[1])
		if type=="reactor":
			n.ignite()
			await frames(300)
			now=await count_()
			print("COST reactor at full heat draws ",now[0]-bare[0]," triangles ",now[1]-bare[1])
		if type=="factory":
			Overload.on(n,1.)
			await frames(150)
			var hot_=await count_()
			print("COST overdrive on it adds draws ",hot_[0]-now[0]," triangles ",hot_[1]-now[1])
		n.queue_free()
		await frames(5)
	var tanks=[]
	for i in 10:
		var t=Tank.new()
		world.add_child(t)
		t.setup("viking","smoky","green",0,0)
		t.position=world.place(works.build.centre(c)+Vector2(i%5*4.-8.,i/5*5.-3.))
		tanks.append(t)
	await frames(10)
	var plain=await count_()
	for t in tanks: Shield.on(t,1)
	await frames(60)
	var under=await count_()
	print("COST ten shields add draws ",under[0]-plain[0]," triangles ",under[1]-plain[1])

# Eight drones at work in one view against none.
func drones(_a:String):
	at_hour("day",.5)
	var c=works.build.centre(row()[0])
	look(c,34.)
	sim.paused=true
	await frames(30)
	var Drone=preload("res://rts/drone.gd")
	var bare=await count_()
	var list=[]
	for i in 8:
		var d=Drone.new()
		d.seat=i
		d.at=c+Vector2(i%4*4.-6.,i/4*5.-3.)
		sim.add_child(d.build(i%4))
		list.append(d)
	var spent=0
	for i in 60:
		var t=Time.get_ticks_usec()
		for d in list:
			d.goal={"p":world.place(d.at)+Vector3(0,1.5,-1.),"out":Vector3.BACK}
			d.show(1./60.,world.place(d.at))
			d.heat=1.
			d.burn()
		spent+=Time.get_ticks_usec()-t
		await process_frame
	var now=await count_()
	print("COST eight drones welding: draws ",now[0]-bare[0]," triangles ",now[1]-bare[1]," script ms a frame ",snappedf(spent/60000.,.01))

func count_()->Array:
	await frames(3)
	return [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
