extends "res://rts/tests/kit.gd"
# An own tank on a height shoots down at one below: is it seen that the barrel stops at 3 degrees while the shot goes lower?
# RTS_OWN_TANKS=1 auto/run.ps1 own_cliff -> RTS_RUN_DIR/cliff_<size>_<frame>.png
var hero
var foe
static var KIT:=(OS.get_environment("RTS_KIT") if OS.has_environment("RTS_KIT") else "viking,thunder").split(",")      # hull,gun
func _initialize(): go.call_deferred()
func steepest()->Array:
	var rng=RandomNumberGenerator.new()
	rng.seed=4
	var best=[]
	var most=0.
	for i in 40000:
		var a=Vector2(rng.randf_range(-90,90),rng.randf_range(-90,90))
		var d=rng.randf_range(6.,13.)
		var b=a+Vector2.from_angle(rng.randf()*TAU)*d
		if not world.map.open_at(a) or not world.map.open_at(b): continue
		var fall=(world.map.height_at(a)-world.map.height_at(b)+.45)/d      # from the muzzle to the middle of the other
		if fall<=most or fall>tan(deg_to_rad(11.2)): continue             # no lower in a real fight, see blender/own/dip.py
		var flat_=true
		for k in 8: flat_=flat_ and world.map.open_at(a+Vector2.from_angle(k*TAU/8.)*2.2) and absf(world.map.height_at(a+Vector2.from_angle(k*TAU/8.)*1.8)-world.map.height_at(a))<.25
		if not flat_: continue
		most=fall
		best=[a,b]
	print("SHOT place ",best," falls ",snappedf(rad_to_deg(atan(most)),.1)," degrees")
	return best
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	var q=steepest()
	hero=sim.spawn_tank(0,[KIT[0],KIT[1],int(OS.get_environment("RTS_LEVEL")),int(OS.get_environment("RTS_LEVEL"))],q[0],(q[1]-q[0]).normalized())
	foe=sim.spawn_tank(1,[KIT[0],KIT[1],int(OS.get_environment("RTS_LEVEL")),int(OS.get_environment("RTS_LEVEL"))],q[1],(q[0]-q[1]).normalized())
	for u in [hero,foe]:
		u.body.max_hp*=1000.
		u.body.hp=u.body.max_hp
		issue([u],{"type":"stop"},false,u.team)
	issue([hero],{"type":"attack","target":foe})
	var t=hero.body
	var folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")
	for size in [9.,16.,34.]:
		s.cam.size=size
		s.cam.goal_size=size
		var had=t.cooldown
		var waited=0
		while t.cooldown<=had+.5 and waited<700:
			had=t.cooldown
			waited+=1
			s.cam.look_at_point((q[0]+q[1])*.5,waited<3)
			await process_frame
		for k in 7:
			if k in [0,2,6]:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/cliff_%d_%d.png"%[folder,size,k])
			await process_frame
		var cam=s.cam.get_viewport().get_camera_3d()
		var gap=cam.unproject_position(t.muzzle_seen()).distance_to(cam.unproject_position(t.muzzle_position()))
		print("SHOT size ",size," waited ",waited," aim ",snappedf(rad_to_deg(t.turret.rotation.x),.1)," shown -2.5, gap of the mouth ",snappedf(t.muzzle_seen().distance_to(t.muzzle_position()),.01)," m, ",snappedf(gap,.1)," points of the screen")
	print("END cliff")
	quit()
