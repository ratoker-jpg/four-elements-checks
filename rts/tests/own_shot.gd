extends "res://rts/tests/own_paint.gd"
# A real duel of two machines with our guns in the match (brief 220): the order "attack", the flash and the shell as the player sees them. RTS_GUN=smoky RTS_ENGINE='--script rts/tests/own_shot.gd --fixed-fps 60' auto/run.ps1 look
#   RTS_RUN_DIR/shot/<n>_<frames after the shot>.png, near and across the barrel; at the end how many shots there were.
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/shot/"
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
	var p=place("grass",10.,8.,full())
	var hero=sim.spawn_tank(0,["viking",GUN,0,0],p-across*4.,across)
	var foe=sim.spawn_tank(1,["viking",GUN,0,0],p+across*4.,-across)
	for u in [hero,foe]:
		u.body.max_hp*=100.
		u.body.hp=u.body.max_hp
	for i in 30: await process_frame
	issue([hero],{"type":"attack","target":foe})
	issue([foe],{"type":"attack","target":hero},false,1)
	var had=0.
	var shots=0
	var since=99
	for i in 900:
		await process_frame
		var t=hero.body
		var at:Vector3=t.muzzle_seen()
		s.cam.size=3.4
		s.cam.goal_size=3.4
		s.cam.look_at_point(Vector2(at.x,at.z)-ahead*.3,true)
		await RenderingServer.frame_post_draw            # what the shot did in this very frame is on this picture: the first frame of the flash is not missed
		if t.gun_life.y>had+.05:
			shots+=1
			since=0
		had=t.gun_life.y
		if since<=6 and shots<=3:
			root.get_texture().get_image().save_png(folder+"%s%d_%d.png"%[GUN,shots,since])
			if since==0: print("SHOT fired ",shots," tilt ",snappedf(rad_to_deg(t.turret.rotation.x),.1)," mouth on the picture ",world.cam.unproject_position(t.muzzle_seen()).round()," anchor of the flash ",world.cam.unproject_position(t._muzzle_anchor.global_position).round())
		since+=1
	print("END shot ",shots," hurt ",snappedf(foe.body.max_hp-foe.body.hp,.1))
	await preload("res://rts/farewell.gd").leave(self)
