extends "res://rts/tests/factory_scene.gd"
# The painted weapons workshop on the real map, window off the screen (briefs 315, 320):
#   auto/run.ps1 workshop_shots [all|build|views|life]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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
	for k in ["build","views","life"]:
		if part in ["all",k]: await call({"build":"built"}.get(k,k))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func built():
	at_hour("day",.5)
	var u=await work_("workshop")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.Gun.visible)
	await shot("build_done",40)

func views():
	var cells=row()
	var r=put_down("workshop",cells[1])
	var b=r.body
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=r.at+Vector2(1.5,6.5)
		sim.fleet.place(tank[0].m)
	check("the painted workshop stands, the older one is gone",b.young() and b.spare.is_empty(),"crown %.2f"%b.crown)
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		var at:Vector2=(r.at+hq().at)/2.
		for size in [13,24,45,70]:
			look(at if size>24 else r.at,float(size))
			await shot("%s_%d"%[hour,size],70)
	at_hour("day",.5)
	look(r.at+Vector2(0,1.5),8.)
	for i in 5:
		await frames(96)
		await save("work_%d"%i,"jpg")
	var turn:float=s.cam.turn
	for i in 3:
		s.cam.turn=turn+90.*(i+1)
		look(r.at,12.)
		await shot("around_%d"%i,20)
	s.cam.turn=turn
	var list=[r]
	for i in 3: list.append(put_down("workshop",cells[2]+Vector2i(i*3,3)))
	var at:=Vector2.ZERO
	for i in 4:
		list[i].body.set_color([1,0,2,3][i])
		at+=list[i].at/4.
	for i in 4:
		look(list[i].at,13.)
		await shot("side_%d"%i,30)
	at_hour("night",.4)
	for i in 4:
		look(list[i].at,13.)
		await shot("side_night_%d"%i,20)
	at_hour("day",.5)

func life():
	var u=put_down("workshop",open_place())
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("day",.5)
	look(u.at,13.)
	await frames(200)
	var was=[b.turn,b.way]
	await frames(60)
	check("the gun turns, the crane goes",b.turn!=was[0] and b.way>was[1] and b.brush.visible)
	sim.purses[0].reserve("test",999)      # the side is short of energy: rts/works.gd tells the house
	await frames(150)
	was=[b.turn,b.way]
	await frames(30)
	check("without energy it is dark and still",was==[b.turn,b.way] and b.level==0. and not b.bay.visible and not b.brush.visible)
	await shot("nopower",2)
	sim.purses[0].release("test")
	await frames(150)
	check("it works again",b.level==1. and b.pace==1.)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	look(u.at,22.)
	await frames(60)
	sim.hurt(u,u.full*.35)
	await shot("hurt_1",90)
	sim.hurt(u,u.full*.45)
	await shot("hurt_2",150)
	var over:Vector2=s.cam.project(b.global_position+Vector3.UP*2.)
	var pick=load("res://rts/pick.gd").new(sim,s.cam)
	check("a click on the house finds it",pick.at(over,0)==u)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	s.selection.set_units([])
	look(u.at,15.)
	sim.hurt(u,1e9)
	for i in 5: await shot("death_%d"%i,20)
