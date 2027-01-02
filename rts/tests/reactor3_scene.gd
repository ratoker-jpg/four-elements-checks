extends "res://rts/tests/shield3_scene.gd"
# The overdrive reactor of T3 in its new look on the real map, window off the screen (brief 391 in the game, 407):
#   auto/run.ps1 reactor3_shots [two|clamps|turns|off|built|boom|far]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "two"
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
	rich(0,4000.,300.)
	for t in 2: sim.purses[t].gift+=300
	sim.purses[0].tier=3
	await call({"two":"with_tank","built":"make_it","far":"far3"}.get(part,part))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func house():
	var u=put_down("reactor",open_place())
	u.body.set_color(sim.color(0))
	return u

# The house with a tank beside it, day and night; the lens and the windows close.
func with_tank():
	var u=house()
	var b=u.body
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=u.at+Vector2(-1.5,6.2)
		sim.fleet.place(tank[0].m)
	await frames(240)
	var top:float=b.merged.mesh.get_aabb().end.y
	check("the reactor of T3 stands with a tank, new model",b.look=="reactor_t3_fine" and b.young() and b.merged.visible and tank.size()>0 and b.moving.has("Clamp5") and b.plan.triangles==9484,"%s, %d triangles"%[b.look,b.plan.triangles])
	check("the places of the fire are over the lid",b.plan.fires.all(func(q): return q[1]>=4.04),str(b.plan.fires))
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at+Vector2(0,1.5),13.)
		await shot("two_"+hour,60)
		look(u.at+Vector2(0,1.5),34.)
		await shot("two_%s_34"%hour,20)
		var cam=eye(u,Vector3(0,3.,0),32.,38.,7.6)
		await shot("core_"+hour,12)
		back(cam)

# The clamps closed and up; the steam of the towers through their slats.
func clamps():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at,14.)
	await frames(260)
	await shot("clamps_0",10)
	var cam=eye(u,Vector3(2.585,3.1,2.585),35.,30.,4.2)
	await shot("steam_rest",30)
	back(cam)
	b.ignite()
	b.danger(1.)
	await shot("clamps_1",320)
	check("the clamps are up near the blast",b.phase=="danger" and b.lifted(0)>.6,"%.2f rad"%b.lifted(0))
	check("steam over the towers",b.mist.any(func(q): return q.visible and q.position.y>2.7))
	cam=eye(u,Vector3(2.585,3.6,2.585),35.,30.,5.6)
	await shot("steam_hot",20)
	back(cam)
	at_hour("night",.4)
	await shot("clamps_night",30)
	b.validate_motion()

# Four colours by day and night, four turns of the house.
func turns():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(240)
	for i in 4:
		b.set_color(i)
		await shot("t3_colour_%d"%i,8)
	at_hour("night",.4)
	for i in 4:
		b.set_color(i)
		await shot("t3_colour_night_%d"%i,20)
	b.set_color(sim.color(0))
	at_hour("day",.5)
	var was:float=b.rotation.y
	for i in 4:
		b.rotation.y=was+i*PI/2.
		await shot("t3_turn_%d"%i,8)
	b.rotation.y=was

# Without energy, hurt and on fire.
func off():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at+Vector2(0,.3),12.)
	await frames(240)
	sim.purses[0].reserve("test",999)
	await shot("nopower_day",220)
	at_hour("night",.4)
	await shot("nopower_night",60)
	check("without energy it is dark",b.level==0. and not b.core.visible,"level %.2f"%b.level)
	sim.purses[0].release("test")
	at_hour("day",.5)
	await frames(150)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	await frames(60)
	sim.hurt(u,u.full*.35)
	await shot("hurt_1",90)
	sim.hurt(u,u.full*.5)
	await shot("hurt_2",150)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()

func make_it():
	at_hour("day",.5)
	var u=await work_("reactor")
	check("the builder prints the reactor of T3",u!=null and u.body.look=="reactor_t3_fine" and u.body.merged.visible and u.body.moving.Clamp3.visible and not u.body.moving.Ruin.visible)
	if u:
		look(u.at,14.)
		await shot("build_done",60)

# The blast as the rules drive it, and the ruin with its smoke.
func boom():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at,18.)
	await frames(200)
	var no:String=works.late.drive.ignite(u)
	check("the order to ignite is taken",no=="",no)
	u.job.fire=works.late.drive.span(u)-3.
	await frames(150)
	check("the rules tell it of the danger",b.phase=="danger" and b.near>.8,b.phase+" %.2f"%b.near)
	await shot("before",1)
	var wait=0
	while not b.phase in ["blast","ruin"] and wait<600:
		await process_frame
		wait+=1
	for i in 4: await shot("blast_%d"%i,[4,10,24,60][i])
	check("the ruin stays and nothing of the house",b.phase=="ruin" and b.moving.Ruin.visible and not b.merged.visible and not b.far.visible and b.moving.values().filter(func(n): return n.visible).size()==1)
	await shot("ruin_hot",120)
	look(u.at,14.)
	await shot("ruin_smoke",250)
	await shot("ruin_cold",800)
	at_hour("night",.4)
	await shot("ruin_night",20)

# Near and far view of the same house from the same place.
func far3():
	var u=house()
	var b=u.body
	at_hour("day",.5)
	look(u.at,19.)
	await frames(300)
	check("T3 with its far view",b.look=="reactor_t3_fine" and b.far!=null)
	b.set_process(false)
	for size in [13,50]:
		look(u.at,float(size))
		for q in [["near",1e6],["far",1.]]:
			b.merged.visibility_range_end=q[1]
			b.far.visibility_range_begin=q[1]
			for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
			await shot("switch_%s_%d"%[q[0],size],30)
	b.ranges()
	b.set_process(true)
	for size in [34.,70.]:
		look(u.at,size)
		await shot("far_%d"%int(size),20)
