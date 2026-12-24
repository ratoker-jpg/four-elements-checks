extends "res://rts/tests/house_scene.gd"
# The new headquarters (RTS_NEW_HQ=1) on the real map: auto/run.ps1 hq_shots <what> -> RTS_RUN_DIR/hq/*
#   look    as on the two drawings, close, usual and far camera, four sides, day and night, a tank beside it, idle and hurt
#   build   its five stages and a builder printing it
#   film    15 seconds: work, the door, night, under fire, welded, the end; 30 pictures a second
#   price   what it costs, against the older one
#   states  its levels
func go():
	var args=OS.get_cmdline_user_args()
	var what=args[0] if args else "look"
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/hq/"
	DirAccess.make_dir_recursive_absolute(folder)
	if not Structure.fine.get("hq",false):
		print("BAD set RTS_NEW_HQ=1")
		quit(1)
		return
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
	for u in sim.units_of(0): if not u.building(): u.body.hide()
	await call("hq_"+what)
	print("END hq ",what," pictures ",shots_)
	quit()

# the house in the middle of the frame, its antenna in it
func frame_(c:Vector2,size:float): look(c+Vector2(0,-1.5).rotated(-deg_to_rad(world.YAW)),size)
func own(turn:=0.,side:=1)->Array:
	var u=hq()
	sim.paused=true
	var b=u.body
	b.set_color(side)
	b.set_working(true)
	b.level=1.
	b.rotation.y=deg_to_rad(world.YAW+turn)       # 0: its gate looks straight at the viewer
	return [b,u.at]

# On the drawing the gate looks 41 degrees to the right of the viewer.
const DRAWN=41.
func hq_look():
	var q=own(DRAWN)
	var b=q[0]
	var c:Vector2=q[1]
	at_hour("day",.5)
	frame_(c,14.6)
	b.set_process(false)
	b.clock=1.16
	b.advance(0.)
	await frames(90)
	await save("drawing")
	b.rotation.y+=PI
	await frames(6)
	await save("drawing_back")
	b.rotation.y-=PI
	for k in [["gen",Vector2(-3.2,.6)],["gate",Vector2(1.6,2.4)],["top",Vector2(-2.6,-3.4)],["tank",Vector2(4.4,-.6)]]:
		var v:Vector2=k[1]
		look(c+Vector2(v.x,v.y).rotated(-deg_to_rad(world.YAW)),6.2)
		await frames(8)
		await save("near_"+k[0])
	b.rotation.y+=PI
	b.door=0.
	b.clock=6.
	b.advance(0.)
	for k in [["door",Vector2(-1.6,1.6)],["vent",Vector2(2.2,1.8)]]:
		var v:Vector2=k[1]
		look(c+v.rotated(-deg_to_rad(world.YAW)),6.2)
		await frames(8)
		await save("near_"+k[0])
	b.clock=1.16
	# four sides, day and night
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for i in 4:
			b.rotation.y=deg_to_rad(world.YAW+DRAWN+90.*i)
			b.advance(0.)
			frame_(c,15.5)
			await frames(60 if i==0 else 8)
			await save("side_%s_%d"%[hour,i])
	b.rotation.y=deg_to_rad(world.YAW+DRAWN)
	# as it is played: with a tank, its colours, three heights of the camera
	at_hour("day",.5)
	var t=Tank.new()
	world.add_child(t)
	var kit=OS.get_environment("RTS_OWN_TANKS")=="1"
	t.setup("viking","thunder","green",0,0)
	t.position=world.place(c+Vector2(5.2,7.2).rotated(-deg_to_rad(world.YAW)))
	t.rotation.y=deg_to_rad(world.YAW+120.)
	look(c+Vector2(.6,1.6).rotated(-deg_to_rad(world.YAW)),17.)
	await frames(60)
	await save("tank_beside")
	for size in [24.,34.,50.,53.,62.]:
		look(c,size)
		await frames(10)
		await save("game_%d"%int(size))
	for i in 4:
		b.set_color(i)
		frame_(c,16.)
		await frames(20)
		await save("colour_%d"%i)
	b.set_color(1)
	# at work, idle, no energy, hurt
	for step in ["work","idle","dark","half","quarter"]:
		b.set_working(step!="idle")
		b.set_power(step!="dark")
		for i in 60: b.advance(1./60.)
		b.hurt({"half":.5,"quarter":.8}.get(step,0.))
		b.advance(0.)
		frame_(c,15.5)
		await frames(20)
		await save("state_"+step)
	b.hurt(0.)

func hq_states():
	var q=own(DRAWN)
	var b=q[0]
	at_hour("day",.5)
	b.set_process(false)
	b.advance(0.)
	look(q[1]+Vector2(0,-3.).rotated(-deg_to_rad(world.YAW)),20.)
	await frames(60)
	for k in [["study",.5],["tier_2",1.],["tier_3",1.]]:
		State.clear(b)
		await frames(2)
		if not State.put(b,"tier_2" if k[0]=="study" else k[0],k[1]): print("BAD ",k)
		await frames(20)
		await save("level_"+k[0])

func hq_build():
	var q=own(DRAWN)
	var b=q[0]
	at_hour("day",.5)
	frame_(q[1],15.5)
	b.set_process(false)
	await frames(60)
	for i in 6:
		b.set_build_progress([.19,.39,.59,.79,.97,1.][i])
		b.advance(.5)
		await frames(6)
		await save("stage_%d"%(i+1))

func hq_film():
	var q=own(DRAWN+180.)
	var b=q[0]
	var c:Vector2=q[1]
	at_hour("day",.5)
	b.set_process(false)
	b.clock=1.2
	await frames(60)
	var u=hq()
	var burn=null
	for i in 450:
		var t=i/30.
		if t<4.6:       # from behind: the door
			look(c+Vector2(-.6,.8).rotated(-deg_to_rad(world.YAW)),lerpf(11.,13.,smoothstep(0.,4.6,t)))
		else: frame_(c,15.)
		if i==138: b.rotation.y=deg_to_rad(world.YAW+DRAWN)
		if t>=4.6 and t<8.: b.rotation.y=deg_to_rad(world.YAW+DRAWN+360.*smoothstep(4.8,8.,t))
		if i==246: at_hour("night",.4)
		if i==330:
			at_hour("day",.5)
			u.hp_left=u.full*.45
		if i in [330,342,354]: b.hurt({330:.2,342:.38,354:.55}[i])
		if i==372:
			u.hp_left=u.full*.2
			b.hurt(.8)
		if i==396:
			sim.paused=false
			sim.hurt(u,1e9)
		if is_instance_valid(b) and b.visible: b.advance(1./30.)
		await frames(2)
		await save("film_%04d"%i,"jpg")

func hq_price():
	at_hour("day",.5)
	sim.paused=true
	var c:Vector2=hq().at+hq().get_meta("front")*20.
	var view=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view,true)
	for size in [34.,62.]:
		look(c,size)
		var sums={}
		for turn in 4:
			for what in ["none","old","new"]:
				var all=[]
				if what!="none":
					for i in 6: all.append(model_of("hq",what=="new",c+Vector2((i%3)*10.-10.,(i/3)*10.-5.)))
				await frames(50)
				var list=[]
				var calls=0
				for i in 160:
					await process_frame
					list.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
					calls=maxi(calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				list.sort()
				sums[what]=sums.get(what,[])+[list[80]]
				print("COST size %d %s gpu %.3f ms calls %d tris %d"%[size,what,list[80],calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
				for b in all: b.free()
		for what in sums:
			sums[what].sort()
			print("COST TOTAL size %d six %s %.3f ms"%[size,what,(sums[what][1]+sums[what][2])*.5])
