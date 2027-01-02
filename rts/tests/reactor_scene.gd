extends "res://rts/tests/factory_scene.gd"
# The painted reactor on the real map, window off the screen (brief 320, report 321):
#   auto/run.ps1 reactor_shots [all|built|views|life]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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
	for k in ["views","built","life"]: if part in ["all",k]: await call(k)
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func views():
	var u=put_down("reactor",open_place())
	var b=u.body
	at_hour("day",.5)
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=u.at+Vector2(-1.5,6.2)
		sim.fleet.place(tank[0].m)
	await frames(90)
	check("the painted house stands alone",b.young() and b.moving.has("Clamp5") and b.spares.is_empty() and not b.has_node("Spare"),"crown %.2f tall %.1f"%[b.crown,u.tall])
	# near the blast: the clamps come up, light under them
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,14.)
		b.reset()
		await shot(hour+"_rest",90)
		b.ignite()
		for q in [0.,.5,1.]:
			b.danger(q)
			await shot("%s_danger_%d"%[hour,roundi(q*10)],280)
		check(hour+": the clamps are up near the blast",b.phase=="danger" and b.lifted(0)>.6,"%.2f rad"%b.lifted(0))
		look(u.at,34.)
		await shot(hour+"_danger_34",20)
	b.reset()
	await frames(60)
	var h:Vector2=(u.at+hq().at)*.5
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,24.)
		await shot(hour+"_24",50)
		look(h,45.)
		await shot(hour+"_45",20)
	# the change of the near view for the far one, from one and the same height
	at_hour("day",.5)
	look(u.at,50.)
	for q in [["near",1e6],["far",1.]]:
		b.set_process(false)
		b.merged.visibility_range_end=q[1]
		b.far.visibility_range_begin=q[1]
		for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
		await shot("switch_"+q[0],12)
	b.ranges()
	b.set_process(true)
	look(u.at,70.)
	await shot("day_70",20)
	for i in 4:
		b.set_color(i)
		at_hour("day",.5)
		look(u.at,15.)
		await shot("side_%d"%i,20)
		at_hour("night",.4)
		await shot("side_night_%d"%i,20)
	at_hour("day",.5)
	b.set_color(sim.color(0))

func life():
	var u=put_down("reactor",open_place())
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("day",.5)
	look(u.at,14.)
	await frames(200)
	check("at rest it is lit",b.level==1. and b.core.visible)
	sim.purses[0].reserve("test",999)      # the side is short of energy: rts/works.gd tells the house
	await shot("nopower",220)
	check("without energy it is dark",b.level==0. and not b.core.visible)
	sim.purses[0].release("test")
	await frames(120)
	check("with energy it is lit again",b.level==1.)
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
	u.hp_left=u.full
	# the blast as the rules drive it
	look(u.at,18.)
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
	for i in 5: await shot("blast_%d"%i,[3,8,14,30,70][i])
	check("the ruin stays and nothing of the house",b.phase=="ruin" and b.moving.Ruin.visible and not b.merged.visible and not b.far.visible and b.moving.values().filter(func(n): return n.visible).size()==1)
	await shot("ruin_hot",200)
	look(u.at,14.)
	await shot("ruin_cold",1100)
	at_hour("night",.4)
	await shot("ruin_night",20)
	at_hour("day",.5)

func built():
	at_hour("day",.5)
	var u=await work_("reactor")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.Clamp3.visible and not u.body.moving.Ruin.visible)
	if u:
		look(u.at,14.)
		await shot("build_done",60)
