extends "res://rts/tests/factory_scene.gd"
# Pictures of our own builder in the real match, window off the screen (brief 281):
#   RTS_OWN_TANKS=1 RTS_PART=<part> RTS_ENGINE='--script rts/tests/builder_shots.gd' auto/run.ps1 look   -> RTS_RUN_DIR/houses/*.jpg
#   part: looks (default) | news | tiny | reel (add --write-movie in RTS_ENGINE; one whole build, then quit)
var b
var mark:=""

func go():
	var part:String=OS.get_environment("RTS_PART") if OS.has_environment("RTS_PART") else "looks"
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/houses/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	Contact.light(world.sun,world.cam.environment,2)
	await call(part)
	print("END PASS %d BAD %d"%[good,bad])
	quit()

func match_():
	if s:
		s.finish()
		for i in 5: await process_frame
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	sim=s.sim
	works=sim.works
	rich(0,4000.,300.)
	at_hour("day",.5)
	for u in of("harvester")+of("tank"):
		u.m.p=hq().at-hq().get_meta("front")*14.+Vector2(u.id%5*4.-8.,0); sim.fleet.place(u.m)
		sim.orders.issue(0,[u],{"type":"hold"},false)
	b=of("builder")[0]

# The builder is set before the place of a house and told to put it up there. The middle of the house.
func build_(type:String)->Vector2:
	var cell:Vector2i
	var near:Vector2=hq().at+hq().get_meta("front")*18.
	var from:Vector2i=works.build.cell_of(near)
	var best:=INF
	for x in range(-10,11):
		for y in range(-10,11):
			var c:Vector2i=from+Vector2i(x,y)
			var d:float=Vector2(x,y).length()
			if d<best and works.build.can_build(0,type,c)=="" and open_round(works.build.centre(c)):
				best=d
				cell=c
	var at:Vector2=works.build.centre(cell)
	b.m.p=at+Vector2(-1.5,12.); b.m.dir=Vector2.UP; sim.fleet.place(b.m)
	var r=sim.orders.issue(0,[b],{"type":"build","what":type,"cell":cell},false)
	if r.done.is_empty(): print("BAD ",type,": ",r.reason)
	return at

# Open ground all round: nothing grows in front of the camera.
func open_round(at:Vector2)->bool:
	return [Vector2.ZERO,Vector2(9,0),Vector2(-9,0),Vector2(0,9),Vector2(0,-9),Vector2(7,7),Vector2(-7,-7),Vector2(7,-7),Vector2(-7,7),Vector2(0,13)].all(func(d): return sim.field.space(at+d)>2.5)

func until(done:Callable,most:=4000)->bool:
	for i in most:
		if done.call(): return true
		await process_frame
	print("BAD never: ",mark)
	return false

func house_of(type:String):
	var all=of(type)
	return all.back() if all else null

func q_(type:String)->float:
	var h=house_of(type)
	if h==null: return 0.
	return h.body.build_progress if "build_progress" in h.body else h.body.progress

func looks():
	await match_()
	var out:Vector2=hq().at+hq().get_meta("front")*20.
	b.m.p=out+Vector2(-8,3); b.m.dir=Vector2.RIGHT; sim.fleet.place(b.m)
	look(out,9.)
	await frames(60)
	sim.orders.issue(0,[b],{"type":"move","point":out+Vector2(8,3)},false)
	await frames(100)
	look(b.pos(),9.)
	await shot("drive_1",2)
	await shot("drive_2",12)
	sim.orders.issue(0,[b],{"type":"move","point":out+Vector2(-8,-4)},false)
	await frames(25)
	look(b.pos(),9.)
	await shot("turn_1",2)
	await shot("turn_2",14)
	s.selection.set_units([b])
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	await frames(20)
	look(b.pos(),16.)
	await shot("select",30)
	var over:Vector2=s.cam.project(b.body.global_position+Vector3.UP*1.)
	var pick=load("res://rts/pick.gd").new(sim,s.cam)
	check("a click on the builder finds it",pick.at(over,0)==b)
	s.selection.set_units([])
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	for type in ["separator","factory","turret"]:
		await match_()
		var at=build_(type)
		var tool=b.body.rig.tool
		var view:Vector2=at+Vector2(-.5,3.)
		look(view,17.)
		mark=type+" legs"
		await until(func(): return tool.u>.17)
		if type=="separator": await shot("legs",0)
		if type=="separator":
			mark="mid"
			await until(func(): return tool.u>.45)
			await shot("mid",0)
		mark=type+" open"
		await until(func(): return tool.u>.99 and q_(type)>.45)
		await shot("open_"+type,1)
		if type=="separator":
			look(view,34.)
			await shot("open_game",10)
			look(view,17.)
			at_hour("night",.4)
			await shot("open_night",40)
			look(view,34.)
			await shot("night_game",10)
			at_hour("day",.5)
			look(view,17.)
			sim.hurt(b,1e9)
			await shot("lost_1",8)
			await shot("lost_2",70)
			await shot("lost_3",150)
	# the machine at night on the road
	await match_()
	b.m.p=out; b.m.dir=Vector2(.6,.8).normalized(); sim.fleet.place(b.m)
	at_hour("night",.4)
	look(out,9.)
	await shot("night_road",60)
	for k in [["night_nose",Vector2(.1,1.)],["night_stern",Vector2(.1,-1.)]]:
		b.m.dir=(k[1] as Vector2).normalized(); sim.fleet.place(b.m)
		await shot(k[0],20)

# The frame over the smallest house of the game, 4 x 4 m.
func tiny():
	load("res://rts/economy.gd").lifted=3      # a turret is a house of T2
	await match_()
	sim.purses[0].tier=2
	var at=build_("turret")
	var tool=b.body.rig.tool
	look(at+Vector2(-.3,.9),13.5)
	mark="small"
	await until(func(): return tool.u>.99 and q_("turret")>.5)
	await shot("open_turret",0)

# The frames of the news card: the frame opened over a house being printed, close.
func news():
	await match_()
	var at=build_("separator")
	var tool=b.body.rig.tool
	look(at+Vector2(-.3,.9),13.5)
	mark="news"
	await until(func(): return tool.u>.99 and q_("separator")>.42)
	await shot("news_1",0)
	await until(func(): return q_("separator")>.60)
	await shot("news_2",0)
	# what is still old on sight: the Corsair of the second level and the harvester
	await match_()
	var out:Vector2=hq().at+hq().get_meta("front")*24.
	for u in of("harvester")+of("builder"): u.m.p=out+Vector2(60,60); sim.fleet.place(u.m)
	var face:=Vector2(1,.55).normalized()
	hq().body.hide()
	sim.spawn_tank(0,["hornet","smoky",1,1],out+Vector2(-2.6,.8),face)
	var w=of("harvester")
	w[0].m.p=out+Vector2(2.6,-.8); w[0].m.dir=face; sim.fleet.place(w[0].m)
	look(out,9.)
	await shot("old",12)

# One whole build from the last metres of the drive to the machine going away.
func reel():
	await match_()
	var type:="separator"
	var at=build_(type)
	b.m.p=at+Vector2(-1.5,9.6); sim.fleet.place(b.m)
	look(at+Vector2(-.3,3.2),18.)
	var tail:=0
	var n:=0
	while tail<150 and n<2400:
		await process_frame
		n+=1
		if q_(type)>=1.: tail+=1
	print("film frames ",n)
