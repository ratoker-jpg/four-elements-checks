extends "res://rts/tests/factory_scene.gd"
# The painted shield generator on the real map, window off the screen (brief 320, report 319):
#   auto/run.ps1 shield_shots [all|built|views|life]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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
	sim.purses[0].tier=3
	for k in ["views","life","built"]: if part in ["all",k]: await call(k)
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func views():
	var u=put_down("shield",open_place())
	var b=u.body
	at_hour("day",.5)
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=u.at+Vector2(-1.5,6.2)
		sim.fleet.place(tank[0].m)
	check("the painted house stands",b.young() and b.moving.has("Rod7"),"crown %.2f tall %.1f"%[b.crown,u.tall])
	look(u.at+Vector2(0,1.),13.)
	b.set_process(false)
	b.set_working(true)
	for i in 5:
		b.open=i/4.
		b.level=1.
		b.advance(0.)
		await shot("open_%d"%i,12)
	b.set_process(true)
	await frames(30)
	b.give()
	for i in 4: await shot("give_%d"%i,8)
	var h:Vector2=(u.at+hq().at)*.5
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,24.)
		await shot(hour+"_24",50)
		look(h,45.)
		await shot(hour+"_45",20)
		look(u.at,70.)
		await shot(hour+"_70",20)
	at_hour("day",.5)
	for i in 4:
		b.set_color(i)
		look(u.at,15.)
		await shot("side_%d"%i,20)
	at_hour("night",.4)
	for i in [0,2,3]:
		b.set_color(i)
		await shot("side_night_%d"%i,20)
	at_hour("day",.5)
	b.set_color(sim.color(0))

func life():
	var u=put_down("shield",open_place())
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("day",.5)
	look(u.at,14.)
	await frames(200)
	check("at work the petals are open",b.open==1. and b.core.visible)
	sim.purses[0].reserve("test",999)      # the side is short of energy: rts/works.gd tells the house
	await shot("nopower",220)
	check("without energy they close and the core is dark",b.open==0. and not b.core.visible and b.level==0.)
	sim.purses[0].release("test")
	await frames(200)
	check("with energy they open again",b.open==1.)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	look(u.at,24.)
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
	look(u.at,16.)
	sim.hurt(u,1e9)
	for i in 5: await shot("death_%d"%i,22)

func built():
	at_hour("day",.5)
	var u=await work_("shield")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.Rod3.visible)
	if u:
		look(u.at,14.)
		await shot("build_done",60)
