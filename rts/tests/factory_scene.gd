extends "res://rts/tests/house_scene.gd"
# The factory of T1 on the real map, window off the screen (brief 234, stage B):
#   auto/run.ps1 factory_shots [work|life|build]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m
var good=0
var bad=0

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "work"
	part={"work":"gate_work","build":"built"}.get(part,part)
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

func check(name:String,yes:bool,note:=""):
	if yes: good+=1
	else: bad+=1
	print(("PASS " if yes else "BAD ")+name+" "+note)

func shot(name:String,n:=3):
	await frames(n)
	await save(name,"jpg")

func make()->Object:
	var u=put_down("factory",open_place())
	return u

func gate_work():
	var u=make()
	var b=u.body
	var at:Vector2=u.at+Vector2(0,.6)
	at_hour("day",.5)
	sim.rate=1.
	check("the painted factory stands in T1",b.young() and b.has_node("Spare"),"tall %.1f crown %.2f"%[u.tall,b.crown])
	look(at,11.)
	await shot("day_close",40)
	for i in 4:
		b.set_color(i)
		await shot("side_%d"%i,4)
	b.set_color(sim.color(0))
	look(at,30.)
	await shot("day_game")
	look(at,95.)
	await shot("day_far",10)
	at_hour("night",.4)
	await shot("night_far",10)
	look(at,30.)
	await shot("night_game",60)
	look(at,11.)
	await shot("night_close")
	# a tank from the order to the road: the widest and tallest of the game, T1 makes smaller ones
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(at+Vector2(0,1.),13.)
		u.job.queue.append({"id":9000+int(hour=="night"),"hull":"mammoth" if hour=="day" else "dictator","gun":"thunder" if hour=="day" else "railgun","mod":0,"cost":0.,"time":9.})
		var i=0
		var seen=[]
		var low=9.
		var deep=0.
		var car=Vector2(9,-9)
		while i<1500 and (i<10 or not u.job.queue.is_empty() or b.gate<1.):
			await process_frame
			var j=u.job
			if j.mover!=null and deep==0.: deep=(j.mover.p-u.at).length()
			low=minf(low,b.dip*-1.)
			car=Vector2(minf(car.x,b.car),maxf(car.y,b.car))
			if j.phase=="exit" and j.mover!=null and (j.mover.p-u.at).length()<4.: seen.append(b.dip)
			if i%24==0: await save("%s_work_%03d"%[hour,i/24],"jpg")
			if b.gate<=0. and b.dip>.7 and not seen.has("x"):
				seen.append("x")
				await save("%s_crane"%hour,"jpg")
			i+=1
		var under=seen.filter(func(q): return q is float and q>0.)
		check("%s: the tank stands deep in the hall"%hour,absf(deep-.75)<.05,"%.2f m"%deep)
		var reach:float=.7 if b.plan.moves.car.get("axis","x")=="z" else 1.1      # the crane of T3 has a shorter way back
		check("%s: the crane went along the beam and let the claw down"%hour,car.x<-.6 and car.y>reach and low<-.75,"car %.2f..%.2f claw %.2f"%[car.x,car.y,-low])
		check("%s: the claw is up while the tank drives out"%hour,under.is_empty() and u.job.queue.is_empty(),"%d frames"%under.size())
	# gate open, close, for the light of the hall
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at+Vector2(0,1.5),6.5)
		await shot("%s_hall"%hour,60)
	at_hour("day",.5)

func life():
	var u=make()
	var b=u.body
	var at:Vector2=u.at+Vector2(0,.6)
	at_hour("day",.5)
	look(at,13.)
	await frames(40)
	sim.purses[0].reserve("test",999)      # the side is short of energy
	await shot("nopower_day",120)
	at_hour("night",.4)
	await shot("nopower_night",10)
	check("without energy the hall goes dark",not b.powered and b.glow<.05 and not b.hall.visible,"glow %.2f"%b.glow)
	sim.purses[0].release("test")
	at_hour("day",.5)
	# hurt, with the bar of health and the pick
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	look(at,22.)
	await frames(60)
	sim.hurt(u,u.full*.35)
	await shot("hurt_1",90)
	sim.hurt(u,u.full*.5)
	await shot("hurt_2",120)
	var over:Vector2=s.cam.project(u.body.global_position+Vector3.UP*2.)
	var pick=load("res://rts/pick.gd").new(sim,s.cam)
	check("a click on the house finds it",pick.at(over,0)==u)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	# T2 changes nothing while there is no assets/factory_t2_fine
	u.hp_left=u.full
	s.selection.set_units([])
	sim.purses[0].tier=2
	await frames(60)
	check("T2: the painted factory stays",b.young() and b.merged.visible,"crown %.1f"%b.crown)
	look(at,13.)
	await shot("tier2",90)
	u.job.queue.append({"id":9100,"hull":"mammoth","gun":"thunder","mod":0,"cost":0.,"time":6.})
	await frames(200)
	await shot("tier2_work")
	var w=make()
	check("a factory ordered in T2 is the painted one",w.body.young())
	b.renew()
	check("renew leaves the painted one",b.young())
	sim.purses[0].tier=1
	await shot("renew",30)
	b.set_color(sim.color(0))
	look(at,15.)
	sim.hurt(u,1e9)
	for i in 8:
		await shot("death_%d"%i,18)

func plan(type:String,c:Vector2i):
	var p=super.plan(type,c)
	p.elements=0.
	return p

# The headquarters and the factory side by side from the height of the game, for their shadows.
func pair():
	var u=make()
	at_hour("day",.6)
	look((u.at+hq().at)*.5,30.)
	await shot("pair_day",90)
	look((u.at+hq().at)*.5,20.)
	await shot("pair_close",40)
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at+Vector2(0,1.5),6.5)
		await shot("%s_hall"%hour,60)

# What four factories add to a frame of the camera of the game: draw calls and the time of a frame.
func price():
	at_hour("day",.5)
	var at:Vector2=Vector2.ZERO
	var list=[]
	for i in 4: list.append(make())
	for u in list: at+=u.at/4.
	look(at,34.)
	await frames(120)
	var t=Time.get_ticks_usec()
	await frames(600)
	print("COST new=",list[0].body.young()," frame_ms ",snappedf((Time.get_ticks_usec()-t)/600000.,.01)," draws ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)," tris ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

func built():
	at_hour("day",.5)
	var u=await work_("factory")
	check("built by the builder, the crane stays",u.body.young() and u.body.moving.Claw.visible and u.body.merged.visible)
	await shot("build_done",40)

func work_(type:String):
	var c=open_place()
	var at=works.build.centre(c)
	var b=of("builder")[0]
	b.m.p=at+Vector2(-1.5,13.)
	b.m.dir=Vector2.DOWN
	sim.fleet.place(b.m)
	s.selection.set_units([])
	look(at+Vector2(.6,1.2),14.)
	await frames(30)
	sim.drill.start(b,{"type":"build","plan":plan(type,c),"what":type})
	var wait=0
	while b.job.state!="build":
		await process_frame
		wait+=1
		if wait>1800:
			check("the builder got there",false,str(b.job.state))
			return null
	sim.rate=2.5
	var n=0
	while of(type).is_empty() or of(type)[0].progress<1.:
		await process_frame
		if n%20==0 and not of(type).is_empty(): await save("build_%02d_%03d"%[int(of(type)[0].progress*100),n/20],"jpg")
		n+=1
	sim.rate=1.
	return of(type)[0]
