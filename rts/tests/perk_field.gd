extends "res://rts/tests/kit.gd"
# Perk parts in a real match, window off the screen:
#   auto/run.ps1 perks_field shots      all twelve with the camera of the game, day and night -> RTS_RUN_DIR/perks/field_*.png
#   auto/run.ps1 perks_field bench      40 tanks bare and dressed by turns in one run: card and processor. Only under D:\Temp\rts\QUIET
const Perks=preload("res://rts/perk_parts.gd")
const Contact=preload("res://rts/contact.gd")
var folder=""

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or not args[0] in ["shots","bench","ill"]:
		print("END perks_field: shots | bench | ill")
		quit(1)
		return
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/perks/"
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
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var c=meadow(30.,16.)
	var ids=Perks.all()
	var right=Vector2(1,-1).normalized()        # across the screen
	var near=Vector2(1,1).normalized()          # towards the viewer
	var list=[]
	for i in ids.size():
		var k=kit_for(ids[i])
		var at=c+right*((i/2-2.5)*5.6)+near*((i%2)*7.6-3.8)
		var t=sim.spawn_tank(0,[k[0],k[1],1+i%3,1+i%3],at,(near*.8+right*[-.6,.6][int(i/2)%2]).normalized())
		if t==null: continue
		sim.drill.start(t,{"type":"hold"})
		if not Perks.on(t.body,ids[i]): print("BAD ",ids[i])
		list.append(t)
	s.selection.set_units([])
	s.cam.look_at_point(c,true)
	for q in [["day",.5],["night",.5]]:
		at_hour(q[0],q[1])
		for size in [34.,20.]:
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
		print("COST 40 tanks, 80 parts, ",["card ms","processor ms","draws"][k]," bare ",snappedf(bare,.001)," dressed ",snappedf(full,.001)," more ",snappedf(full-bare,.001))

# Burning, frozen and turned over, close: RTS_RUN_DIR/perks/ill_*.png
func ill():
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	var c=meadow(24.,12.)
	var ids=Perks.all()
	var right=Vector2(1,-1).normalized()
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
	for q in [["burn",1.],["freeze",-1.],["over",0.]]:
		for t in list:
			t.heat=q[1]
			if q[0]!="over": fx.status_update(t,q[0],true)
			else:
				t.visual.rotation.z=PI
				t.visual.position.y=t.hull_height
		for i in 110:
			await process_frame
			for t in list: if fx._status.has(t): fx._update_status(0.)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder+"ill_%s.png"%q[0])
		print("SHOT ill_",q[0])
		for t in list: fx.status_clear(t)
		await frames(5)
	# taken off while burning: nothing of the frost or fire stays behind
	for t in list: Perks.clear(t)
