extends "res://rts/tests/factory_scene.gd"
# The painted turret on the real map, window off the screen (brief 314):
#   auto/run.ps1 turret_shots [all|views|fire|life|build]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "all"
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
	sim.purses[0].gift+=300      # energy for all the houses of the pictures
	for k in ["views","fire","life","build"]:
		if part in ["all",k]: await call({"build":"built"}.get(k,k))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func built():
	at_hour("day",.5)
	var u=await work_("turret")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.GunL1.visible and not u.body.moving.GunL2.visible)
	await shot("build_done",40)

func views():
	var cells=row()
	var t1=put_down("turret",cells[0])
	var t2=put_down("turret",cells[0]+Vector2i(2,0))
	t2.body.set_level(2)
	for t in [t1,t2]: t.body.aim(Vector2(.35,.03))
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=(t1.at+t2.at)*.5+Vector2(0,5.5)
		sim.fleet.place(tank[0].m)
	check("the painted turret stands, the older one is gone",t1.body.young() and t1.body.spare.is_empty())
	var mid:Vector2=(t1.at+t2.at)*.5
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(mid,13.)
		await shot(hour+"_near",70)
		for size in [24,45,75]:
			look(mid if size<40 else (mid+hq().at)*.5,float(size))
			await shot("%s_%d"%[hour,size],20)
	at_hour("day",.5)
	for i in 4:
		for t in [t1,t2]: t.body.aim(Vector2(.35+i*TAU/4.,[.03,.6,-.2,.2][i]))
		look(mid,12.)
		await shot("turn_%d"%i,120)
	for i in 4:
		var u=put_down("turret",cells[2]+Vector2i(i*2-2,3))
		if i%2: u.body.set_level(2)
		u.body.set_color([1,0,2,3][i])
		u.body.aim(Vector2(.35,.03))
		if i==1: mid=u.at
		elif i==2: mid=(mid+u.at)*.5
	look(mid,19.)
	await shot("sides_day",60)
	at_hour("night",.4)
	await shot("sides_night",40)
	at_hour("day",.5)

# Both barrels by turns on both levels, frame by frame, then the change.
func fire():
	var u=put_down("turret",open_place())
	var b=u.body
	at_hour("day",.5)
	look(u.at,9.)
	for level in [1,2]:
		b.set_level(level)
		b.aim(Vector2(.9,.1))
		await frames(110)
		for i in 2:
			b.shoot()
			for k in 5: await shot("shot_%d_%d_%d"%[level,i,k],[1,1,2,4,10][k])
			await frames(60)
	b.set_level(1)
	b.aim(Vector2(.6,.0))
	await frames(80)
	b.upgrade()
	for i in 10: await shot("grow_%02d"%i,42)
	await frames(60)
	check("level 1 became level 2",b.rank==2 and b.moving.GunL2.visible and b.moving.SkinB.visible and not b.moving.SkinA.visible)

func life():
	var u=put_down("turret",open_place())
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("night",.4)
	look(u.at,13.)
	await frames(120)
	sim.purses[0].reserve("test",999)
	await shot("nopower",110)
	check("dark without energy",b.level==0.)
	sim.purses[0].release("test")
	at_hour("day",.5)
	await frames(80)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	look(u.at,22.)
	await shot("picked",60)
	sim.hurt(u,u.full*.35)
	await shot("hurt_1",90)
	sim.hurt(u,u.full*.45)
	await shot("hurt_2",150)
	var pick=load("res://rts/pick.gd").new(sim,s.cam)
	check("a click on the house finds it",pick.at(s.cam.project(b.global_position+Vector3.UP*2.),0)==u)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	s.selection.set_units([])
	look(u.at,15.)
	sim.hurt(u,1e9)
	for i in 5: await shot("death_%d"%i,20)
