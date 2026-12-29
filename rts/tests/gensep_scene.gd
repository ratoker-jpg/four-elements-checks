extends "res://rts/tests/factory_scene.gd"
# The generator and the separator of T1 on the real map, window off the screen (brief 274):
#   auto/run.ps1 gensep_shots [views|life|build]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "views"
	part={"build":"built","sides":"four_sides","switch":"switching"}.get(part,part)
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
	await call(part)
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func house(type:String,c:Vector2i)->Object:
	var u=put_down(type,c)
	if type=="separator": u.job.store=4000.
	return u

func pair_up()->Array:
	var cells=row()
	return [house("powerplant",cells[0]),house("separator",cells[1]),house("factory",cells[2])]

func seen_from(u)->float: return root.get_camera_3d().global_position.distance_to(u.body.get_node("Model").global_transform*u.body.common.get_center())

func views():
	var list=pair_up()
	var g=list[0]
	var p=list[1]
	var at:Vector2=(g.at+p.at+list[2].at+hq().at)/4.
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=(g.at+p.at)*.5+Vector2(0,5.)
		sim.fleet.place(tank[0].m)
	check("both painted houses stand in T1",g.body.young() and p.body.young() and g.body.has_node("Spare") and p.body.has_node("Spare"),"crown %.2f low %.2f"%[g.body.crown,p.body.low])
	check("the generator has its clear glass and no steam",g.body.moving.Glass.material_override!=g.body.paint and g.body.mist.all(func(n): return not n.visible))
	check("drum and comb stay from afar",p.body.moving.Drum.visibility_range_end==0. and p.body.moving.Comb.visibility_range_end==0. and p.body.moving.CellL.visibility_range_end>0.)
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		for size in [24,45,62]:
			look(at,float(size))
			await shot("%s_%d"%[hour,size],60)
			print("COST dist size ",size," gen ",snappedf(seen_from(g),.1)," sep ",snappedf(seen_from(p),.1))
		look((g.at+p.at)*.5,15.)
		await shot(hour+"_close",40)

# Eight houses, a pair of each side, in one frame.
func four_sides():
	var from:Array=[]
	at_hour("day",.5)
	var at:=Vector2.ZERO
	var list=[]
	for i in 4:
		for type in ["powerplant","separator"]:
			var u=house(type,open_place())
			u.body.set_color(i)
			list.append(u)
	for u in list: at+=u.at/8.
	var far:=0.
	for u in list: far=maxf(far,(u.at-at).length())
	look(at,clampf(far*1.9,24.,58.))
	await shot("sides_day",90)
	at_hour("night",.4)
	await shot("sides_night",60)

# How far a moving part turned between two frames.
func life():
	var list=pair_up()
	var g=list[0]
	var p=list[1]
	var at:Vector2=(g.at+p.at)*.5
	at_hour("day",.5)
	look(at,15.)
	await frames(90)
	var coil:float=g.body.moving.Coils.rotation.y
	var clock:float=g.body.clock
	var range_=Vector2(99,-99)
	var drum:float=p.body.moving.Drum.rotation.z
	for i in 240:
		await process_frame
		var c:float=rad_to_deg(p.body.moving.Comb.rotation.x)
		range_=Vector2(minf(range_.x,c),maxf(range_.y,c))
		if i%30==0: await save("move_%d"%(i/30),"jpg")
	var turned:float=wrapf(g.body.moving.Coils.rotation.y-coil,0.,TAU)/TAU*12./(g.body.clock-clock)
	check("the coils: one turn in 12 s",absf(turned-1.)<.02,"%.3f"%turned)
	check("the drum turns, the comb rocks in its range",absf(p.body.moving.Drum.rotation.z-drum)>.1 and range_.x<-30. and range_.y>3. and range_.x>=-32.01 and range_.y<=5.01,"comb %.1f..%.1f"%[range_.x,range_.y])
	for size in [32,36,40,44,48]:
		look(at,float(size))
		await shot("switch_%d"%size,10)
		print("COST dist size ",size," gen ",snappedf(seen_from(g),.1)," sep ",snappedf(seen_from(p),.1))
	look(at,15.)
	sim.purses[0].reserve("test",999)
	await shot("nopower_day",150)
	at_hour("night",.4)
	await shot("nopower_night",10)
	check("short of energy the separator goes dark, the generator works on",g.body.powered and g.body.level>.95 and not p.body.powered and p.body.level<.05,"%.2f %.2f"%[g.body.level,p.body.level])
	sim.purses[0].release("test")
	at_hour("day",.5)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([g,p])
	look(at,22.)
	await frames(60)
	for u in [g,p]: sim.hurt(u,u.full*.35)
	await shot("hurt_1",90)
	for u in [g,p]: sim.hurt(u,u.full*.5)
	await shot("hurt_2",150)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	for u in [g,p]: u.hp_left=u.full
	s.selection.set_units([])
	sim.purses[0].tier=2
	await frames(60)
	check("T2: the older houses stand",not g.body.young() and not p.body.young() and g.body.bay.position.z>3.3 and p.body.moving.Glass.material_override!=p.body.paint)
	look(at,15.)
	await shot("tier2",120)
	g.body.renew()
	p.body.renew()
	check("renew brings the painted ones back",g.body.young() and p.body.young())
	sim.purses[0].tier=1
	await shot("renew",30)

func built():
	at_hour("day",.5)
	for type in ["powerplant","separator"]:
		var u=await work_(type)
		if u==null:
			check("built "+type,false)
			continue
		check("built by the builder: "+type,u.body.young() and u.body.merged.visible)
		for q in DirAccess.get_files_at(folder):
			if q.begins_with("build_"): DirAccess.rename_absolute(folder+q,folder+type+"_"+q)
		await shot("done_"+type,40)

# The step from the near view to the distant one (64 m from the camera).
func switching():
	var list=pair_up()
	var g=list[0]
	var p=list[1]
	var at:Vector2=(g.at+p.at)*.5
	at_hour("day",.5)
	for size in [50,52,54,56]:
		look(at,float(size))
		await shot("switch_%d"%size,30)
		print("COST dist size ",size," gen ",snappedf(seen_from(g),.1)," sep ",snappedf(seen_from(p),.1))
