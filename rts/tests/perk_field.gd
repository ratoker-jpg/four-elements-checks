extends "res://rts/tests/kit.gd"
# Perks in a real match, window off the screen:
#   auto/run.ps1 perks_field shots      bare and both halves of every pair with the camera of the game, day and night -> RTS_RUN_DIR/perks/field_*.png
#   auto/run.ps1 perks_field ill        all twelve burning, frozen and as wrecks -> RTS_RUN_DIR/perks/ill_*.png
#   auto/run.ps1 perks_field bench      40 tanks bare and dressed by turns in one run: card and processor. Only under D:\Temp\rts\QUIET
const Perks=preload("res://rts/perk_parts.gd")
const Contact=preload("res://rts/contact.gd")
var folder=""

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0] in ["shots","bench","ill","first","party"]:
		print("END perks_field: shots | bench | ill | first | party")
		quit(1)
		return
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/perks/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var began=Time.get_ticks_msec()
	await stage()
	print("COST loading ",Time.get_ticks_msec()-began," ms, pictures ",snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.,.1)," MB, meshes ",snappedf(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)/1048576.,.1)," MB, memory ",snappedf(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.,.1)," MB")
	Contact.light(world.sun,world.cam.environment,2)
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	sim=s.sim
	works=sim.works
	await call(args[0])
	print("END perks_field")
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

# Level open ground for a parade.
func meadow(w:float,l:float)->Vector2:
	var best=INF
	var pick=hq().at
	for x in range(-24,25):
		for y in range(-24,25):
			var p=hq().at+Vector2(x,y)*3.
			var d=p.distance_to(hq().at)
			if d<16. or d>=best: continue
			var open_=true
			for i in 7:
				for k in 5:
					if open_ and sim.field.space(p+Vector2((i/6.-.5)*w,(k/4.-.5)*l))<1.2: open_=false
			if open_:
				best=d
				pick=p
	return pick

func kit_for(id:String)->Array:
	var who=Perks.owner(id)
	return [who,"smoky"] if who in Tank.HULLS else ["hunter",who]

func shots():
	print("PASS" if sim.works.tech.perks.dressed.get_connections().size()==1 else "BAD"," the session listens to the laboratory")
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var right=Vector2(1,-1).normalized()        # across the screen
	var near=Vector2(1,1).normalized()          # towards the viewer
	var c=meadow(40.,12.)+right*14.+near*15.
	var pairs=Perks.PAIRS.keys()
	for i in 18:
		var who=pairs[int(i/3)]
		var gun=who in Tank.TURRETS
		var t=Tank.new()
		world.add_child(t)
		t.setup("viking" if gun else who,who if gun else "smoky",["green","cyan","yellow","purple","cyan","green"][int(i/3)],1+int(i/3)%3,1+int(i/3)%3)
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+right*((i%6)-2.5)*3.9+near*(int(i/6)*6.4-6.4))
		var look=(near*.8+right*[-.9,.6][int(i/3)%2]).normalized()
		t.rotation.y=atan2(-look.x,-look.y)
		if i%3 and not Perks.on(t,Perks.PAIRS[who][i%3-1]): print("BAD ",who)
	s.selection.set_units([])
	s.cam.look_at_point(c,true)
	for q in [["day",.5],["night",.5]]:
		at_hour(q[0],q[1])
		for size in [34.]:
			s.cam.size=size
			s.cam.goal_size=size
			await frames(70)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"field_%s_%d.png"%[q[0],int(size)])
			print("SHOT field_%s_%d"%[q[0],int(size)])

func bench():
	var c=meadow(30.,20.)
	var tanks=[]
	var ids=Perks.all()
	for i in 40:
		var gun=["railgun","smoky","isida"][i%3]
		var hull=["viking","titan","wasp"][(i/3)%3]
		var t=Tank.new()
		world.add_child(t)
		t.setup(hull,gun,["green","cyan"][i%2],i%4,i%4)
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+Vector2((i%8-3.5)*4.2,(i/8-2)*4.6))
		t.rotation.y=i*.7
		tanks.append(t)
	at_hour("day",.5)
	sim.paused=true
	s.cam.look_at_point(c,true)
	s.cam.size=34.
	s.cam.goal_size=34.
	var view=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view,true)
	await frames(200)
	var got={false:[[],[],[]],true:[[],[],[]]}
	for turn in 12:
		var worn=turn%2==1
		for i in 40:
			if worn:
				Perks.on(tanks[i],Perks.PAIRS[tanks[i].turret_type][i%2])
				Perks.on(tanks[i],Perks.PAIRS[tanks[i].hull_type][(i/2)%2])
			else: Perks.clear(tanks[i])
		await frames(60)
		for i in 260:
			await process_frame
			got[worn][0].append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			got[worn][1].append(RenderingServer.viewport_get_measured_render_time_cpu(view)+RenderingServer.get_frame_setup_time_cpu())
			got[worn][2].append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var mid=func(a:Array)->float:
		a.sort()
		return a[a.size()/2]
	for k in 3:
		var bare=mid.call(got[false][k])
		var full=mid.call(got[true][k])
		print("COST 40 tanks, 80 perks, ",["card ms","processor ms","draws"][k]," bare ",snappedf(bare,.001)," dressed ",snappedf(full,.001)," more ",snappedf(full-bare,.001))

# Burning, frozen and as wrecks, close: RTS_RUN_DIR/perks/ill_*.png
func ill():
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var ids=Perks.all()
	var right=Vector2(1,-1).normalized()
	var c=meadow(24.,12.)-right*4.5
	var near=Vector2(1,1).normalized()
	var list=[]
	for i in ids.size():
		var k=kit_for(ids[i])
		var t=Tank.new()
		world.add_child(t)
		t.setup(k[0],k[1],"green",2,2)
		t.equip()
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+right*((i/2-2.5)*4.6)+near*((i%2)*5.4-2.7))
		t.rotation.y=2.6+.8*(i%3)
		Perks.on(t,ids[i])
		list.append(t)
	at_hour("day",.5)
	s.selection.set_units([])
	s.cam.look_at_point(c,true)
	s.cam.size=16.
	s.cam.goal_size=16.
	var fx=sim.fight.fx
	var ash=load("res://destroy.gd").new()
	for q in [["burn",1.],["freeze",-1.],["soot",0.]]:
		for t in list:
			t.heat=q[1]
			if q[0]!="soot": fx.status_update(t,q[0],true)
			else:
				for m in t.meshes: m.material_override=ash.burnt(m)
		for i in 110:
			await process_frame
			for t in list: if fx._status.has(t): fx._update_status(0.)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder+"ill_%s.png"%q[0])
		print("SHOT ill_",q[0])
		for t in list: fx.status_clear(t)
		await frames(5)

# The frame in which a drawing is seen for the first time in a match, beside a frame in which nothing happens.
func first():
	var c=meadow(30.,12.)
	s.cam.look_at_point(c,true)
	var list=[]
	var ids=Perks.all()
	if OS.get_cmdline_user_args().size()>1 and OS.get_cmdline_user_args()[1]=="back": ids.reverse()      # is the first one slow because it is the first?
	for i in ids.size():
		var k=kit_for(ids[i])
		var t=Tank.new()
		world.add_child(t)
		t.setup(k[0],k[1],["cyan","green"][i%2],3-i%3,3-i%3)
		t.set_process(false)
		t.set_physics_process(false)
		t.position=world.place(c+Vector2((i%6-2.5)*4.,(i/6)*5.))
		list.append(t)
	await frames(200)
	var step=func()->float:
		var a=Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		return (Time.get_ticks_usec()-a)/1000.
	var calm=[]
	for i in 120: calm.append(await step.call())
	calm.sort()
	print("COST calm frame ms: middle ",snappedf(calm[60],.01)," worst ",snappedf(calm[-1],.01))
	for i in ids.size():
		var a=Time.get_ticks_usec()
		Perks.on(list[i],ids[i])
		var put=(Time.get_ticks_usec()-a)/1000.
		var worst=0.
		for n in 4: worst=maxf(worst,await step.call())
		print("COST ",ids[i]," paint ",snappedf(put,.01)," ms, worst of four frames ",snappedf(worst+put,.01)," ms")
		await frames(20)

# A whole match of two bots seen as a player sees it: bars over the paint, the fog, tanks out of the factory. A picture every minute
# and at every fight -> RTS_RUN_DIR/perks/party_*.png
func party():
	const Bot=preload("res://rts/bot/bot.gd")
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	var bots=[Bot.join(sim,0,"medium",2),Bot.join(sim,1,"medium",2)]
	var next_=60.
	var worn={}
	var last=-99.
	for i in 60*60*4:
		if sim.winner>=0: break
		var hot=sim.units.values().any(func(u): return u.combat() and u.c.firing)
		sim.rate=5. if hot else 16.
		await process_frame
		for team in 2: for u in sim.units_of(team): if u.combat(): for id in Perks.of(u.body): worn[id]=worn.get(id,0)+1
		var at=null
		var why=""
		var busy=sim.units.values().filter(func(u): return u.combat() and u.c.firing and not Perks.of(u.body).is_empty())
		if busy.size()>=4 and sim.clock-last>25.:
			at=busy[0].pos()
			why="fight"
		elif sim.clock>=next_:
			next_+=60.
			var own=sim.units_of(0).filter(func(u): return u.combat() and not Perks.of(u.body).is_empty())
			at=own[0].pos() if own else hq().at
			why="minute"
		if at!=null:
			last=sim.clock
			sim.rate=1.
			s.cam.look_at_point(at,true)
			s.cam.size=34.
			s.cam.goal_size=34.
			await frames(4)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"party_%04d_%s.png"%[int(sim.clock),why])
			print("SHOT party_%04d_%s"%[int(sim.clock),why])
		if sim.clock>1500.: break
	print("COST match of ",int(sim.clock)," s, seen on the tanks: ",worn)
