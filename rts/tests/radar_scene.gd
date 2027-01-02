extends "res://rts/tests/factory_scene.gd"
# The painted radar on the real map, window off the screen (brief 311):
#   auto/run.ps1 radar_shots [all|views|life|build]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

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
	for k in ["build","views","life"]:
		if part in ["all",k]: await call({"build":"built"}.get(k,k))
	print("END PASS %d BAD %d"%[good,bad])
	quit()

# The house in the middle of the picture, its antenna too.
func near(u,size:float): look(u.at+Vector2(-1,-1)*1.7,size)

func built():
	at_hour("day",.5)
	var u=await work_("radar")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.Tilt.visible)
	await shot("build_done",40)

func views():
	var cells=row()
	var g=put_down("powerplant",cells[0])
	var r=put_down("radar",cells[1])
	var b=r.body
	var at:Vector2=(g.at+r.at+hq().at)/3.
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=r.at+Vector2(0,5.)
		sim.fleet.place(tank[0].m)
	check("the painted radar stands, the older one is gone",b.young() and b.spare.is_empty())
	check("what moves stays in sight from afar",b.LIVE.all(func(k): return b.moving[k].visibility_range_end==0.) and b.merged.visibility_range_end>0.)
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		for size in [24,45,62]:
			look(at if size>24 else r.at,float(size))
			await shot("%s_%d"%[hour,size],60)
	at_hour("day",.5)
	near(r,9.)
	for i in 4:
		await frames(230)
		await save("turn_%d"%i,"jpg")
	# the find is to the left of the viewer; the antenna looks at the viewer, then away
	for face in [1.,-1.]:
		var i=0
		while (Basis(Vector3.UP,b.round_())*Vector3(b.rig.out.x,0,b.rig.out.z)).normalized().dot(Vector3(1,0,1).normalized())*face<.93 and i<1200:
			await process_frame
			i+=1
		b.signal_caught(b.global_position+Vector3(-40,0,40))
		for k in 5:
			await shot("wave_%s_%d"%["face" if face>0. else "back",k],10)
			print("WAVE ",snappedf(b.wave,.01)," seen ",b.moving.Wave.is_visible_in_tree()," start ",snappedf(b.from_,.01)," power ",b.moving.Wave.get_instance_shader_parameter("power"))
	look(r.at,24.)
	b.signal_caught(b.global_position+Vector3(-40,0,40))
	for k in 3: await shot("wave_game_%d"%k,12)
	var list=[r]
	for i in 3: list.append(put_down("radar",cells[2]+Vector2i(i*2,2)))
	at=Vector2.ZERO
	for i in 4:
		list[i].body.set_color([1,0,2,3][i])
		at+=list[i].at/4.
	look(at,24.)
	await shot("sides_day",30)
	at_hour("night",.4)
	await shot("sides_night",40)
	at_hour("day",.5)
	for i in 4:
		near(list[i],9.)
		await shot("side_%d"%i,20)

func life():
	var u=put_down("radar",open_place())
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("day",.5)
	near(u,11.)
	await frames(240)
	var t0:float=b.round_()
	var c0:float=b.gone
	await frames(120)
	check("one round in 16 s at full speed",absf((t0-b.round_())/TAU*16./(b.gone-c0)-1.)<.01 and b.pace==1.,"%.3f"%((t0-b.round_())/TAU*16./(b.gone-c0)))
	sim.purses[0].reserve("test",999)      # the side is short of energy: rts/works.gd tells the house
	b.set_process(false)
	var steps=[]
	for i in 180:
		var was:float=b.round_()
		b.advance(1./60.)
		steps.append(was-b.round_())
		await process_frame
	var jump:=0.
	for i in range(1,180): jump=maxf(jump,absf(steps[i]-steps[i-1]))
	check("without energy it slows down softly and stands",steps[0]>.006 and steps[179]==0. and jump<.0003 and b.level==0.,"first %.4f last %.4f jump %.5f"%[steps[0],steps[179],jump])
	await shot("nopower_day",2)
	sim.purses[0].release("test")
	steps=[]
	for i in 180:
		var was:float=b.round_()
		b.advance(1./60.)
		steps.append(was-b.round_())
		await process_frame
	check("it starts softly again",steps[0]<.0005 and steps[179]>.006)
	b.set_process(true)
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
	near(u,15.)
	sim.hurt(u,1e9)
	for i in 6: await shot("death_%d"%i,20)
