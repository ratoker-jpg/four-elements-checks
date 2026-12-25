extends "res://rts/tests/speed.gd"
# The plants while the wheel turns (rts/flora/fold.gd), after the probe of review 98. auto/run.ps1 map_fold <map+map..> <swap|price>:
# the match as the player has it, with the fog and the floors of the bases. Only with a picture, so it is no part of the round.
#   swap   time stands still, only the meshes change: nobody may see it        price   the card before brief 181 and now, by turns
const Eye=preload("res://rts/camera.gd")
const Fold=preload("res://rts/flora/fold.gd")
var quality=2
var folder=""
func go():
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	OS.set_environment("RTS_PLACE","wood")
	folder=ProjectSettings.globalize_path("res://results/181/")
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	for title in args[0].split("+"):
		await put_up(title)
		await call(args[1])
		sight.queue_free()
		await close()
	print("END PASS ",passed," BAD ",failed)
	await preload("res://rts/farewell.gd").leave(self)
func put_up(title:String):
	var lobby=Lobby.new()
	lobby.preset("1x1")
	for i in lobby.maps.size(): if lobby.maps[i].id==title: lobby.map=i
	var sides=lobby.sides()
	place_=Vector2.INF
	if world==null:
		map_name=title
		world=World.new()
		world.map_name=title
		world.crew=sides.map(func(q): return q.faction)
		root.add_child(world)
		await world.build()
	else: await world.change(title)
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel",0,sides.duplicate(true))
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	s.set_process(false)
	var by={}
	for n in world.get_meta("folding"): by[wears(n)]=by.get(wears(n),0)+1
	print("T ",title," folding pieces by what they wear ",by," of ",world.pieces().size())
func wears(n)->String:
	var m=n.material_override
	if m==world.leaf: return "leaf"
	if m==world.skins.get("far_leaf"): return "far_leaf"
	return "copy with the floor" if m is ShaderMaterial and m.shader.code.contains("CUSTOM0") else "other"
func dressed(q:int):
	quality=q
	Contact.light(world.sun,world.cam.environment,q)
	root.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][q]
	Eye.fine(q)
	load("res://rts/ui/graphics.gd").blades(world,q)
# "old": as the engine chose before the brief: so many pixels, nothing folded.
func look(how:String,size:float):
	s.cam.size=size
	s.cam.goal_size=size
	s.cam.place()
	load("res://rts/ui/graphics.gd").blades(world,quality)
	if how=="new": return
	for n in world.pieces(): if n is MultiMeshInstance3D and n.visibility_range_end>0.:
		n.visibility_range_end=[40.,90.,190.][quality]
		n.visibility_range_end_margin=0.
		n.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	root.mesh_lod_threshold=[4.,2.,1.][quality]
	world.set_meta("folded",Vector3(-1,0,0))
	for n in world.get_meta("folding"): n.lod_bias=1.
	for m in world.get_meta("fold_wear"): m.set_shader_parameter("fold",Vector3.ZERO)
func shot(frames:=3)->Image:
	for i in frames: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
# share of the picture that changed visibly, in thousandths, and the mean change of a point, of 255
func differ(a:Image,b:Image)->Array:
	var x=a.duplicate()
	var y=b.duplicate()
	for q in [x,y]: q.convert(Image.FORMAT_L8)
	var p=x.get_data()
	var r=y.get_data()
	var many=0
	var sum=0
	for i in p.size():
		var d=absi(p[i]-r[i])
		sum+=d
		if d>10: many+=1
	return [snappedf(1000.*many/p.size(),.01),snappedf(float(sum)/p.size(),.001)]
func still(at:Vector2,seconds:=2.):
	s.cam.look_at_point(at,true)
	Engine.time_scale=1.
	paused=false
	for i in int(seconds*60.):
		await process_frame
		sim.frame(1./60.)
		sight._process(1./60.)
		sight.view._process(1./60.)
	world.set_process(false)
	for n in [sight,sight.view,s.sky]: n.set_process(false)
	s.cam.look_at_point(at,true)
	paused=true                 # nothing but the meshes may change between two pictures
	Engine.time_scale=0.        # the clock of the shaders too
	for i in 5: await process_frame
func swap():
	crowd(12)
	for q in [2,1,0]:
		dressed(q)
		await still(middle())
		var list=world.get_meta("folding")
		for n in 2:
			var at:float=Fold.OVER[q][n]
			if at<14. or at>62.: continue
			var got={}
			look("new",at+.001)
			var after:int=int(world.get_meta("folded").x)
			look("new",at-.001)
			var before:int=int(world.get_meta("folded").x)
			for who in ["nobody","leaf","far_leaf","copy with the floor","all"]:
				for m in list: m.lod_bias=Fold.bias(m,before,Eye.loss,q)
				var a=await shot(4)
				for m in list: if who=="all" or wears(m)==who: m.lod_bias=Fold.bias(m,after,Eye.loss,q)
				var b=await shot(4)
				got[who]=differ(a,b)
			for m in list: m.lod_bias=Fold.bias(m,before,Eye.loss,q)
			# half way: what the folding looks like
			for part in [1.,.9,.8,.7]:
				look("new",at*part-.001)
				(await shot(4)).save_png(folder+"fold_%s_%d_%d_%d.png"%[world.map_name,q,at,part*100])
			# what the player saw before the brief: the same swap with nothing folded
			look("old",at-.001)
			for m in list: m.lod_bias=1.2
			var c=await shot(4)
			for m in list: m.lod_bias=.8
			got["the old blink"]=differ(c,await shot(4))
			for k in got: print("COST swap ",world.map_name," quality ",q," at ",at," ",k,": ",got[k])
			ok("%s, quality %d, %.1f m: the swap is not seen"%[world.map_name,q,at],got["all"][0]<=got["nobody"][0]+.3 and got["the old blink"][0]>got["all"][0]*50.+1.,str(got["all"]))
	paused=false
	Engine.time_scale=1.
func card()->float: return RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
func price():
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for team in 2:
		rich(team,60000.,6000.)
		for type in ["powerplant","separator","factory","powerplant","separator","factory","lab","turret","radar","powerplant","turret","turret","factory"]:
			var c=cell(type,team)
			if c.x!=-999: put(team,type,c)
	crowd(100)
	await still(middle(),4.)
	var places={"100 tanks in the wood":middle(),"base":sim.bases[0].at+sim.bases[0].get_meta("front")*8.}
	print("T ",world.map_name," tanks ",sim.units.values().filter(func(u): return u.combat()).size()," houses ",sim.units_of(0).filter(func(u): return u.building()).size())
	# half of the tanks go to the base for the second place
	for title in places:
		if title=="base":
			var at=places[title]
			var i=0
			for u in sim.units.values(): if u.combat():
				u.m.p=sim.field.settle(at+Vector2((i%10)-4.5,floori(i/10.)-4.5)*5.,1.8)
				i+=1
		s.day_mode="day"
		await still(places[title],2.)
		for q in [2,1,0]:
			dressed(q)
			for size in [30.,46.,62.]:
				var times={"old":[],"new":[]}
				var tri={}
				for round_ in 8:
					for how in (["old","new"] if round_%2 else ["new","old"]):
						look(how,size)
						for i in 12: await process_frame
						for i in 40:
							await process_frame
							times[how].append(card())
						tri[how]=[RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)/1000,RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)/1000]
				print("COST price %s, %s, quality %d, %d m: card %.2f -> %.2f ms (%+.2f), thousand triangles in the picture %d -> %d, in the shadows %d -> %d"%[world.map_name,title,q,size,middle_of(times.old),middle_of(times.new),middle_of(times.new)-middle_of(times.old),tri.old[0],tri.new[0],tri.old[1],tri.new[1]])
	paused=false
	Engine.time_scale=1.
