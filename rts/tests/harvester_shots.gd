extends "res://rts/tests/factory_scene.gd"
# Pictures of our own harvester in the real match, window off the screen (brief 285):
#   RTS_OWN_TANKS=1 RTS_PART=<part> RTS_ENGINE='--script rts/tests/harvester_shots.gd' auto/run.ps1 look   -> RTS_RUN_DIR/houses/*.jpg
#   part: looks (default) | reel (add --write-movie in RTS_ENGINE; one whole round, then quit) | crowd (cost of a frame with eight of them, standing and digging)
var h
var dep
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

# A match, one harvester beside the ore nearest to the headquarters, everything else out of the way and standing.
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
	var all=of("harvester")
	h=all[0]
	for u in all.slice(1)+of("builder")+of("tank"):
		u.m.p=hq().at-hq().get_meta("front")*14.+Vector2(u.id%5*4.-8.,0); sim.fleet.place(u.m)
		sim.orders.issue(0,[u],{"type":"hold"},false)
	var near=works.deposits.list.filter(func(d): return not d.endless and not d.dead)
	near.sort_custom(func(a,b): return a.at.distance_squared_to(hq().at)<b.at.distance_squared_to(hq().at))
	dep=near[0]
	sim.orders.issue(0,[h],{"type":"stop"},false)
	set_down(sim.field.settle(dep.at+dep.at.direction_to(hq().at)*(dep.r+4.),h.m.keep+.3),dep.at)

func set_down(at:Vector2,towards:Vector2):
	h.m.p=at
	h.m.dir=at.direction_to(towards)
	sim.fleet.place(h.m)

func gather(): sim.orders.issue(0,[h],{"type":"gather","point":dep.at},false)

func until(done:Callable,most:=2400)->bool:
	for i in most:
		if done.call(): return true
		await process_frame
	print("BAD never: ",mark)
	return false

# The next frame where the harvester is `state` and the rig has shown `u` of it.
func at_(state:String,u:float)->bool:
	mark="%s %.2f"%[state,u]
	return await until(func(): return h.job.state==state and h.body.rig.mode==state and h.body.rig.seen>=u)

func looks():
	await match_()
	var out:Vector2=sim.field.settle(hq().at+hq().get_meta("front")*20.,3.)
	set_down(out+Vector2(-7,3),out+Vector2(7,3))
	look(out,9.)
	await frames(60)
	check("our own harvester in the match",h.body.rig.get_script()==preload("res://harvester_own.gd"))
	sim.orders.issue(0,[h],{"type":"move","point":out+Vector2(8,3)},false)
	await frames(80)
	look(h.pos(),9.)
	await shot("drive_1",2)
	look(h.pos(),9.)
	await shot("drive_2",8)
	s.selection.set_units([h])
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	await frames(20)
	look(h.pos(),16.)
	await shot("select",30)
	var over:Vector2=s.cam.project(h.body.global_position+Vector3.UP*1.)
	var pick=load("res://rts/pick.gd").new(sim,s.cam)
	check("a click on the harvester finds it",pick.at(over,0)==h)
	s.selection.set_units([])
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	# the work, close: the camera stays over the machine
	await match_()
	gather()
	await at_("dig",0.)
	look(h.pos(),9.)
	for q in [["dig_1_lower",.25],["dig_2_scoop",.37],["dig_3_carry",.57],["dig_4_top",.74],["dig_5_pour",.86],["dig_6_end",.97]]:
		await at_("dig",q[1])
		await shot(q[0],0)
	await at_("dig",.60)
	look(h.pos(),30.)
	await shot("dig_game",0)
	h.job.load=works.harvest.capacity(h)
	h.body.rig.set_load(100)
	await until(func(): return h.job.state=="home",400)
	await frames(30)
	look(h.pos(),9.)
	await shot("full",0)
	for q in [["dump_1_start",.05],["dump_2_up",.36],["dump_3_out",.50],["dump_4_back",.82]]:
		await at_("dump",q[1])
		look(h.pos(),11.)
		await shot(q[0],0)
	# night, near and from the height of the game
	await match_()
	gather()
	at_hour("night",.4)
	await at_("dig",.57)
	look(h.pos(),9.)
	await shot("night_dig",0)
	look(h.pos(),30.)
	await shot("night_game",2)
	at_hour("day",.5)
	for k in [["night_nose",Vector2(.1,1.)],["night_stern",Vector2(.1,-1.)]]:
		await match_()
		at_hour("night",.4)
		set_down(out,out+k[1]*10.)
		look(out,9.)
		await shot(k[0],60)
	# the four sides
	await match_()
	var four:=[h]
	for i in 3: four.append(sim.spawn_worker(0,"harvester",out,Vector2(.6,.8).normalized()))
	for i in 4:
		four[i].m.p=out+Vector2(i*3.2-4.8,0.); four[i].m.dir=Vector2(.6,.8).normalized(); sim.fleet.place(four[i].m)
		sim.orders.issue(0,[four[i]],{"type":"stop"},false)
		four[i].body.rig.set_color(i)
	look(out,14.)
	await shot("sides",40)
	# killed in the middle of the pour
	await match_()
	gather()
	h.job.load=works.harvest.capacity(h)/3.
	h.body.rig.set_load(33)
	await at_("dig",.84)
	look(h.pos(),11.)
	await shot("lost_0",0)
	sim.hurt(h,1e9)
	await shot("lost_1",8)
	await shot("lost_2",60)
	await shot("lost_3",160)

# One whole round: the last scoop, the lift and the pour, the way home, the unloading, away again.
func reel():
	await match_()
	var cap:float=works.harvest.capacity(h)
	h.job.load=cap*2./3.
	h.body.rig.set_load(67)
	var eye:Vector2=h.pos()
	look(eye,13.)
	await frames(20)
	gather()
	var tail:=0
	var n:=0
	var left:=false
	while tail<75 and n<1500:
		await process_frame
		n+=1
		eye=eye.lerp(h.pos(),.06)
		look(eye,13.)
		if h.job.state=="leave": left=true
		if left: tail+=1
	print("film frames ",n)
	check("the round is whole",left,h.job.state)

# Eight harvesters in one view (own, and old ones without RTS_OWN_TANKS): first all standing, then all really mining with the match running
# (it goes the same with either look, check_harvester sees to that, so both cameras see the same work).
func crowd():
	await match_()
	var at:Vector2=sim.field.settle(hq().at.lerp(dep.at,.5),3.)
	var list:=[h]
	for i in 7: list.append(sim.spawn_worker(0,"harvester",at,Vector2.DOWN))
	for i in 8:
		list[i].m.p=sim.field.settle(at+Vector2(i%4*4.-6.,-2.5 if i<4 else 2.5),2.); list[i].m.dir=Vector2(.5,.85).normalized(); sim.fleet.place(list[i].m)
		sim.orders.issue(0,[list[i]],{"type":"stop"},false)
	look(at,34.)
	for work in [false,true]:
		if work: sim.orders.issue(0,list,{"type":"gather","point":dep.at},false)
		var n:=0
		var from:=0
		var digs:=0
		var dumps:=0
		for f in 1800:
			await process_frame
			if f<300: continue
			if n==0: from=Time.get_ticks_usec()
			n+=1
			for u in list:
				if u.job.state=="dig": digs+=1
				elif u.job.state=="dump": dumps+=1
		var fps:float=(n-1)*1e6/(Time.get_ticks_usec()-from)
		print("FPS harvesters ","own" if h.body.rig.get_script()==preload("res://harvester_own.gd") else "old",(" mining " if work else " standing "),snappedf(fps,.1)," digging on average ",snappedf(float(digs)/n,.1)," unloading ",snappedf(float(dumps)/n,.1)," calls ",int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))," triangles ",int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		await shot("crowd_"+("mine" if work else "stand"),2)
