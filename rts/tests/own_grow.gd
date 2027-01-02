extends "res://rts/tests/own_paint.gd"
# A wounded burning tank of ours is given its levels in the fight (brief 257), by day and by night: the colour, the share of health, the fire on it and its lamps must stay.
#   RTS_HULL=wasp RTS_GUN=smoky RTS_OWN_TANKS=1 RTS_ENGINE='--script rts/tests/own_grow.gd --fixed-fps 60' auto/run.ps1 look   -> RTS_RUN_DIR/grow/<day|night>_<step>.png, PASS / BAD in the log
var NAME:String={"wasp":"own_reyder","hornet":"own_korsar"}[HULL]
var HOT:float=float(OS.get_environment("RTS_HEAT")) if OS.has_environment("RTS_HEAT") else .9      # 0: wounded but not hot, the colour of the side is seen (283)
func go():
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/grow/"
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
	purse().tier=3
	var p=place("grass",10.,8.,full())
	for mode in ["day","night"]:
		sim.day.mode=mode
		var u=sim.spawn_tank(0,[HULL,GUN,0,0],p,(ahead+across*.7).normalized())
		u.xp=1e5
		u.body.hp=u.body.max_hp*.45
		u.body.turret.rotation.y=.6
		for step in ["","hull","gun","hull","gun"]:
			var t=u.body
			t.heat=HOT
			var share:float=t.hp/t.max_hp
			var warm:float=t.heat
			var seen:Vector3=t.turret.rotation
			if step!="":
				var why:String=works.upgrade(u,step)
				ok("%s: %s goes up to %d,%d"%[mode,step,t.hull_mod,t.turret_mod],why=="",why)
				ok("the share of health and the fire stay",absf(t.hp/t.max_hp-share)<.001 and t.heat==warm and t.turret.rotation==seen,"%.3f %.2f"%[t.hp/t.max_hp,t.heat])
			var painted:=0
			for m in t.meshes:
				for i in m.mesh.get_surface_count():
					var a=m.material_override if m.material_override else m.get_surface_override_material(i)
					var gun_:bool=t.turret.is_ancestor_of(m)
					var file:String=t.turret_file if gun_ else t.hull_file
					if a is ShaderMaterial and a.shader.resource_path.ends_with("own_tank.gdshader"):
						if a.get_shader_parameter("team")==t.OWN_SIDES[t.faction_color] and a.get_shader_parameter("paint").resource_path.ends_with(file+".png"): painted+=1
					elif a!=null and not file.begins_with("own_") or a!=null and a.shader.resource_path.ends_with("own_track.gdshader"): painted+=1
					else: print("BAD paint ",file," surface ",i," ",a)
			print("SHOT ",mode," ",t.hull_file," ",t.turret_file," painted ",painted," lamps ",t.lamps)
			ok("own models at M0 and M1",t.hull_file.begins_with("own_")==ResourceLoader.exists("res://assets/models/hulls/%s_m%d.glb"%[NAME,t.hull_mod]) and (t.turret_file=="own_gvozd_m%d"%t.turret_mod)==(ResourceLoader.exists("res://assets/models/turrets/own_gvozd_m%d.glb"%t.turret_mod)),t.hull_file+" "+t.turret_file)
			ok("its lamps are at the glass",t.lamps.size()==(2 if t.hull_file.begins_with("own_") else 0))
			for i in 50:
				t.heat=HOT
				t.hp=t.max_hp*.45
				await process_frame
			var at:=Vector2(t.global_position.x,t.global_position.z)
			s.cam.size=4.2
			s.cam.goal_size=4.2
			s.cam.look_at_point(at,true)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder+"%s_%d%d.png"%[mode,t.hull_mod,t.turret_mod])
		sim.gone(u.c)
		u.body.visible=false
	print("END PASS ",passed," BAD ",failed)
	await preload("res://rts/farewell.gd").leave(self)
