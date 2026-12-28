extends "res://rts/tests/own_paint.gd"
# The light of a gun that gathers its shot (brief 233), in a real duel of the match: RTS_GUN=railgun RTS_LEVELS=0,1 RTS_NIGHT=1 RTS_ENGINE='--script rts/tests/own_charge.gd --fixed-fps 60' auto/run.ps1 look
#   RTS_RUN_DIR/charge/<n>_<what>.png: the charge at 0, 10, 35, 60, 85, 98 %, the shot on its frames 0, 2, 5, 12, 25, the accumulators at 20, 45, 70, 95 % of the reload. Prints what the tank tells the shader.
const CHARGE:=[.0,.1,.35,.6,.85,.98]
const AFTER:=[0,2,5,12,25]
const FILL:=[.2,.45,.7,.95]
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/charge/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	world=World.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
	s=Session.new()
	s.day_mode="night" if OS.get_environment("RTS_NIGHT")=="1" else "day"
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
	var way=(across+ahead*.55).normalized()
	var hero=sim.spawn_tank(0,kit_(),p-way*5.,way)
	var foe=sim.spawn_tank(1,kit_(),p+way*5.,-way)
	for u in [hero,foe]:
		u.body.max_hp*=100.
		u.body.hp=u.body.max_hp
	for i in 30: await process_frame
	var size=float(OS.get_environment("RTS_SIZE")) if OS.has_environment("RTS_SIZE") else 3.6
	var t=hero.body
	var step=0
	var since=-1
	var first=false          # the tank may have begun its first shot before the stand looked: that one is let go, the next is watched from the start
	var list=CHARGE.map(func(q): return "charge_%02d"%roundi(q*100.))+AFTER.map(func(q): return "shot_%02d"%q)+FILL.map(func(q): return "fill_%02d"%roundi(q*100.))
	issue([hero],{"type":"attack","target":foe})
	for i in 2600:
		await process_frame
		var c:Vector3=t.global_position-t.turret.global_transform.basis.z.normalized()*.75
		s.cam.size=size
		s.cam.goal_size=size
		s.cam.look_at_point(Vector2(c.x,c.z)-ahead*1.1,true)
		await RenderingServer.frame_post_draw
		if not first:
			first=t.gun_life.y>.05
			continue
		if since>=0: since+=1
		elif step>0 and t.gun_life.y>.05: since=0
		var now=false
		if step==0: now=t.charge<0. and t.power.x>=.97
		elif step<6: now=t.charge>=0. and t.power.y>=CHARGE[step]
		elif step<11: now=since>=AFTER[step-6]
		elif step<15: now=t.power.x>=FILL[step-11]
		else: break
		if now:
			root.get_texture().get_image().save_png(folder+"%02d_%s.png"%[step,list[step]])
			print("SHOT ",list[step]," frame ",i," accumulators ",snappedf(t.power.x,.01)," charge ",snappedf(t.power.y,.01)," flash ",snappedf(t.gun_life.y,.01)," on ",t.turret_file)
			step+=1
	print("END charge ",step)
	await preload("res://rts/farewell.gd").leave(self)
