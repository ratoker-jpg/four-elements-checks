extends "res://rts/tests/factory_scene.gd"
# The painted laboratory on the real map, window off the screen (brief 320):
#   auto/run.ps1 lab_shots [all|views|life|build]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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
	for k in ["views","life","build"]:
		if part in ["all",k]: await call({"build":"built"}.get(k,k))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func built():
	at_hour("day",.5)
	var u=await work_("laboratory")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.Head.visible)
	await shot("build_done",40)

func lit(type:String,c:Vector2i,section:String):
	var u=put_down(type,c)
	u.body.set_process(true)
	u.body.set_working(true)
	study(u,section)
	return u

# The rules (rts/works.gd) let it work only over a study: one of this section that never ends, "" - none.
func study(u,section:String):
	u.job.queue.clear()
	var book:Dictionary=works.tech.book
	for id in book:
		if book[id].section!=section: continue
		u.job.queue.append({"id":works.produce.next_item,"study":id,"cost":0.,"elements":0.,"time":1e9,"left":1e9})
		works.produce.next_item+=1
		break
	u.body.set_section(section,true)

func views():
	var cells=row()
	var r=lit("laboratory",cells[1],"guns")
	var b=r.body
	var at:Vector2=(r.at*2.+hq().at)/3.
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=r.at+Vector2(-1.5,7.)
		sim.fleet.place(tank[0].m)
	check("the painted laboratory stands",b.young() and b.look=="laboratory_t2_fine" and b.low>5.,"bar at %.2f"%b.low)
	check("the arm and the lens stay in sight from afar",["Head","Beam","Lamp"].all(func(k): return b.moving[k].visibility_range_end==0.) and b.merged.visibility_range_end>0.)
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		for size in [24,34,62]:
			look(at if size>24 else r.at,float(size))
			b.set_working(true)
			await shot("%s_%d"%[hour,size],70)
		look(r.at,11.)
		await shot("%s_close"%hour,30)
	at_hour("day",.5)
	look(r.at,11.)
	for i in 4:
		await frames(150)
		await save("arm_%d"%i,"jpg")
	var i_=0
	for name in b.SECTIONS:
		study(r,name)
		await shot("section_%d"%i_,40)
		i_+=1
	study(r,"")
	await shot("section_none",60)
	study(r,"guns")
	await frames(60)
	b.rotation.y=PI*.75
	await shot("back",20)
	b.rotation.y=0.
	var list=[r]
	for i in 3: list.append(lit("laboratory",cells[2]+Vector2i(i*3-3,3),"guns"))
	at=Vector2.ZERO
	for i in 4:
		list[i].body.set_color([1,0,2,3][i])
		at+=list[i].at/4.
	look(at,34.)
	await shot("sides_day",60)
	at_hour("night",.4)
	await shot("sides_night",60)
	at_hour("day",.5)
	for i in 4:
		look(list[i].at,12.)
		await shot("side_%d"%i,12)

func life():
	var u=lit("laboratory",open_place(),"guns")
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("day",.5)
	look(u.at,14.)
	await frames(120)
	b.set_power(false)
	b.set_process(false)
	for i in 60: b.advance(1./60.)
	var still:Transform3D=b.moving.Head.transform
	for i in 60: b.advance(1./60.)
	check("without energy the arm stands and all is dark",b.level==0. and still==b.moving.Head.transform and b.moving.Beam.get_instance_shader_parameter("glow")==0. and b.moving.SampleHull.get_instance_shader_parameter("glow")==0. and b.moving.Lamp.get_instance_shader_parameter("glow")==0.)
	await shot("nopower_day",3)
	at_hour("night",.4)
	await shot("nopower_night",20)
	at_hour("day",.5)
	b.set_power(true)
	b.set_process(true)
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
	for i in 6: await shot("death_%d"%i,20)
