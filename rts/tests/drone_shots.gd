extends "res://rts/tests/house_scene.gd"
# The painted repair drone (brief 260), window off the screen: auto/run.ps1 drone_shots look | work | turret
#   look   as on the drawing, from behind, the four sides in a row, close and as in the game, day and night
#   turret at a turret of T2 and of T3 that turns: close and as in the game, the gun aside, at the camera and away from it
#   work   at the headquarters beside a Raider: welding close and as in the game, day and night, shot down
const Drone=preload("res://rts/drone.gd")

func go():
	var args=OS.get_cmdline_user_args()
	Tank.own_models=true
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/drone/"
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
	await frames(30)
	sim.paused=true
	sim.drones.on=false
	for d in sim.drones.list: d.body.queue_free()
	sim.drones.list.clear()
	await call("work_" if args.has("work") else "turret_" if args.has("turret") else "look_")
	print("END drone_shots ",shots_)
	quit()

func hang(side:int,at:Vector2,heading:float):
	var d=Drone.new()
	d.lift=float(sim.drones.cfg.lift)
	d.at=at
	d.heading=heading
	d.clock=.4
	sim.add_child(d.build(side))
	for k in 30: d.show(1./30.,world.place(at))
	return d

func aim(d,size:float): look(Vector2(d.body.position.x,d.body.position.z)+Vector2(-1.,-1.)*(d.body.position.y-world.place(d.at).y)*.62,size)

func look_():
	# of the four free places the one farthest from every machine: nothing else in the picture
	var c=Vector2.ZERO
	var most=-1.
	for q in row():
		var at=works.build.centre(q)
		var gap=INF
		for u in sim.units_of(0): gap=minf(gap,u.pos().distance_to(at))
		if gap>most:
			most=gap
			c=at
	var d=hang(1,c,deg_to_rad(71.5))
	var more=[]
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for q in [["draw",71.5],["back",251.5],["side",150.]]:
			d.heading=deg_to_rad(q[1])
			for k in 6: d.show(1./30.,world.place(c))
			aim(d,3.3)
			await frames(12)
			await save("one_%s_%s"%[q[0],hour])
			# where the axes of the model are in the picture: tone.py lays the numbers of the drawing beside those of the game
			var eye=root.get_camera_3d()
			var axes=[Vector3.ZERO,Vector3.RIGHT,Vector3.UP,Vector3.BACK].map(func(v): return eye.unproject_position(d.body.global_transform*v))
			var dir=d.body.global_basis.inverse()*eye.global_basis.z
			print("AXES one_%s_%s "%[q[0],hour],axes," ",dir)
	for i in 4:
		var side=[0,1,2,3][i]
		more.append(hang(side,c+Vector2(1.,-1.)*(i-1.5)*2.3+Vector2(2.,2.),deg_to_rad(60.+i*14.)))
	d.body.hide()
	for hour in ["day","night"]:
		at_hour(hour,.5)
		look(c+Vector2(2.,2.)-Vector2(1.,1.)*1.6,7.5)
		await frames(12)
		await save("four_"+hour)
		look(c,34.)
		await frames(12)
		await save("four_game_"+hour)

func work_():
	var u=hq()
	var way=Vector2(.25,1.).normalized()
	var d=Drone.new()
	d.lift=float(sim.drones.cfg.lift)
	d.at=u.at+way*sim.drones.beside(u)
	sim.add_child(d.build(sim.color(0)))
	d.target=u
	d.mending=true
	d.clock=.1
	at_hour("day",.5)
	for k in 90: d.show(1./30.,world.place(d.at))
	var spot=Vector2(d.body.position.x,d.body.position.z)
	var t=sim.spawn_tank(0,["wasp","smoky",0,0],spot+Vector2(3.6,1.6),Vector2(.35,1.).normalized())
	if t: sim.drill.start(t,{"type":"hold"})
	var live=func(n:int):
		for k in n:
			d.show(1./60.,world.place(d.at))
			await process_frame
	for hour in ["day","night"]:
		at_hour(hour,.5)
		for q in [["near",4.6,0.],["pair",9.,1.],["game",34.,0.]]:
			look(spot+Vector2(-1.4,-1.4)+Vector2(1.6,1.)*q[2],q[1])
			await live.call(30)
			await save("work_%s_%s"%[q[0],hour])
	print("weld heat ",d.heat," ",d.heat2," at ",d.body.position)
	at_hour("day",.5)
	# the stings from the side, level with the wall
	if not d.goal.is_empty(): await cut(d,"work_cut")
	d.mending=false
	var ground=world.place(d.at).y
	for k in 26:
		d.tumble(1./60.,ground)
		await process_frame
	look(Vector2(d.body.position.x,d.body.position.z)-Vector2.ONE*.9,5.)
	await frames(2)
	await save("fall_air")
	for k in 90:
		d.tumble(1./60.,ground)
		await process_frame
	look(Vector2(d.body.position.x,d.body.position.z)-Vector2.ONE*.3,5.)
	await frames(6)
	await save("fall_down")

func turret_():
	# one at a time on the same open place
	for tier in [2,3]:
		var u=put_down("turret",row()[1])
		var t=u.body
		t.set_process(false)
		t.set_tier(tier)
		t.set_level(2)
		t.set_working(true)
		var d=Drone.new()
		d.lift=float(sim.drones.cfg.lift)
		d.at=u.at+Vector2(.6,1.).normalized()*sim.drones.beside(u)
		sim.add_child(d.build(sim.color(0)))
		d.target=u
		d.mending=true
		d.clock=.1
		at_hour("day",.5)
		for q in [["side",-.75],["front",.8],["back",-2.4]]:
			d.clock=.1      # a point is just taken: it welds when the picture is made
			t.aim(Vector2(q[1],.12))
			for k in 90:
				t.advance(1./30.)
				d.show(1./30.,world.place(d.at))
			for size in [["near",9.],["game",34.]]:
				look(u.at+Vector2(-1.,-1.),size[1])
				for k in 24:
					t.advance(1./60.)
					d.show(1./60.,world.place(d.at))
					await process_frame
				await save("t%d_%s_%s"%[tier,q[0],size[0]])
			print("TURRET t%d %s heat %.2f %.2f at "%[tier,q[0],d.heat,d.heat2],d.body.position-t.global_position)
		# in the middle of a fast turn
		t.aim(Vector2(.8,.12))
		look(u.at+Vector2(-1.,-1.),9.)
		for k in 50:
			t.advance(1./60.)
			d.show(1./60.,world.place(d.at))
			await process_frame
		await save("t%d_turning"%tier)
		d.body.queue_free()
		sim.hurt(u,1e9)
		await frames(5)
