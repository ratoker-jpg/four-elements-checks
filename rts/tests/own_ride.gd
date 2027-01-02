extends "res://rts/tests/own_paint.gd"
# A machine of ours rides, turns, goes at full speed and dies in the real match (brief 283): do the belt, the wheels and the springs move, what is left of it. RTS_HULL=hornet RTS_LEVELS=1,1 RTS_GUN=smoky
# RTS_ENGINE='--script rts/tests/own_ride.gd --fixed-fps 60' auto/run.ps1 look -> RTS_RUN_DIR/ride/<ride|die>_<frame>.png, PASS / BAD in the log
func snap(name_:String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name_+".png")
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/ride/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel")
	s.text.get_parent().visible=false
	Contact.light(world.sun,world.cam.environment,Contact.HIGH)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	var b=Basis(Vector3.UP,deg_to_rad(world.YAW))
	across=Vector2(b.x.x,b.x.z)
	ahead=Vector2(b.z.x,b.z.z)
	var p=place("grass",12.,8.,full())
	var u=sim.spawn_tank(0,kit_(),p-across*6.,across)
	var t=u.body
	ok("own model",t.hull_file=="own_korsar_m%d"%t.hull_mod or not HULL=="hornet",t.hull_file+" "+t.turret_file)
	for i in 20: await process_frame
	issue([u],{"type":"move","point":p+across*6.})
	var from:Vector2=u.m.p
	var phase:Vector2=t.belt_phase
	var turned:=0.
	for i in 240:
		await process_frame
		var step:float=fposmod(t.belt_phase.x-phase.x+32.,64.)-32.
		turned+=step
		phase=t.belt_phase
		s.cam.size=3.6
		s.cam.goal_size=3.6
		s.cam.look_at_point(Vector2(t.global_position.x,t.global_position.z),true)
		if i in [40,41,42,43,100,160]: await snap("ride_%03d"%i)
	var gone:float=from.distance_to(u.m.p)
	var links:float=gone*t.belt_cycles_per_m
	ok("it has gone",gone>3.,"%.2f m"%gone)
	ok("the belt goes with the ground",absf(turned)>links*.9 and absf(turned)<links*1.1,"belt %.1f links, ground %.1f links"%[turned,links])
	for i in 30: await process_frame
	var at:=Vector2(t.global_position.x,t.global_position.z)
	sim.fall(u)
	ok("it is a wreck",t.has_meta("wreck"))
	for i in 330:
		await process_frame
		s.cam.size=5.
		s.cam.goal_size=5.
		s.cam.look_at_point(at,true)
		if i in [2,8,20,60,150,300]: await snap("die_%03d"%i)
	print("END ride PASS ",passed," BAD ",failed)
	await preload("res://rts/farewell.gd").leave(self)
