extends "res://rts/tests/factory_scene.gd"
# The painted trade centre on the real map, window off the screen (brief 335):
#   auto/run.ps1 market_shots [all|built|views|life]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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

# The trip stopped at a share of it: stepped there from the start, as the game would have gone.
func to(b,way:int,share:float):
	b.leave_young()
	b.trade(way)
	b.level=1.
	b.pace=1.
	var n=0
	while b.t<share and n<1000:
		b.advance(1./60.)
		n+=1

func views():
	var u=put_down("market",open_place())
	var b=u.body
	at_hour("day",.5)
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=u.at+Vector2(-1.5,6.2)
		sim.fleet.place(tank[0].m)
	await frames(90)
	check("the painted house stands alone",b.young() and b.moving.has("PulseL") and b.spares.is_empty() and not b.has_node("Spare"),"crown %.2f tall %.1f"%[b.crown,u.tall])
	b.set_process(false)
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,14.)
		for way in [1,-1]:
			for q in [0.,.12,.25,.36,.46,.62,.72,.9]:
				if hour=="night" and not q in [.25,.46,.72]: continue
				to(b,way,q)
				await shot("%s_%s_%02d"%[hour,"ab" if way>0 else "ba",roundi(q*100)],6)
		look(u.at,34.)
		to(b,1,.3)
		await shot(hour+"_34",10)
	at_hour("day",.5)
	to(b,1,.25)
	look(u.at,9.)
	await shot("close",20)
	b.set_process(true)
	b.leave_young()
	var h:Vector2=(u.at+hq().at)*.5
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,24.)
		await shot(hour+"_24",50)
		look(h,45.)
		await shot(hour+"_45",20)
	# the change of the near view for the far one, from one and the same height
	at_hour("day",.5)
	b.set_process(false)
	to(b,1,0.)
	look(u.at,50.)
	for q in [["near",1e6],["far",1.]]:
		b.merged.visibility_range_end=q[1]
		b.far.visibility_range_begin=q[1]
		for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
		await shot("switch_"+q[0],12)
	b.ranges()
	b.set_process(true)
	look(u.at,70.)
	await shot("day_70",20)
	b.set_process(false)
	to(b,1,.25)
	for i in 4:
		b.set_color(i)
		at_hour("day",.5)
		look(u.at,15.)
		await shot("side_%d"%i,20)
		at_hour("night",.4)
		await shot("side_night_%d"%i,20)
	at_hour("day",.5)
	b.set_color(sim.color(0))
	b.set_process(true)

func life():
	var u=put_down("market",open_place())
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("day",.5)
	look(u.at,14.)
	await frames(200)
	check("at work it is lit",b.level==1. and b.glow.visible)
	sim.purses[0].reserve("test",999)      # the side is short of energy: rts/works.gd tells the house
	await frames(60)
	var stood:float=b.t
	await shot("nopower",160)
	check("without energy it is dark and still",b.level==0. and not b.glow.visible and b.t==stood and not b.moving.PulseL.visible and not b.moving.PulseR.visible,"t %.2f %.2f"%[stood,b.t])
	sim.purses[0].release("test")
	await frames(120)
	check("with energy it is lit again",b.level==1.)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	look(u.at,24.)
	await frames(60)
	await shot("card",1)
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
	var u=await work_("market")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.Ore.visible)
	if u:
		look(u.at,14.)
		await shot("build_done",60)
