extends "res://rts/tests/speed.gd"
# Review 98, maps2 1ace24f (brief 181). map_r98lod <map+map..> <swap|price|sweep> : the match as the player has it, with the fog and the floors of the bases.
const Eye=preload("res://rts/camera.gd")
const Fold=preload("res://rts/flora/fold.gd")
var quality=2
func go():
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	OS.set_environment("RTS_PLACE","wood")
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
	Eye.loss=Eye.LOSS[q]
	load("res://rts/ui/graphics.gd").blades(world,q)
# "old": as the engine chose before the brief: so many pixels, nothing folded.
func look(how:String,size:float):
	s.cam.size=size
	s.cam.goal_size=size
	s.cam.place()
	if how=="new": return
	root.mesh_lod_threshold=[4.,2.,1.][quality]
	world.set_meta("folded",-1.)
	for n in world.get_meta("folding"): n.lod_bias=1.
	for k in ["leaf","far_leaf"]: if world.skins.has(k): world.skins[k].set_shader_parameter("fold",0.)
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
	for i in int(seconds*60.):
		await process_frame
		sim.frame(1./60.)
		sight._process(1./60.)
		sight.view._process(1./60.)
	world.set_process(false)
	for n in [sight,sight.view,s.sky]: n.set_process(false)
	s.cam.look_at_point(at,true)
func swap():
	crowd(12)
	for q in [2,1,0]:
		dressed(q)
		await still(middle())
		var bias=Eye.loss/Fold.EVEN
		var list=world.get_meta("folding")
		look("new",32.99)
		var a=await shot(6)
		var a2=await shot()
		var got={"nothing touched":differ(a,a2)}
		for who in ["leaf","copy with the floor","all"]:
			look("new",32.99)
			for n in list: if who=="all" or wears(n)==who: n.lod_bias=bias
			var b=await shot()
			got["swap of "+who]=differ(a,b)
			if q==2: b.save_png("D:/Temp/rts/98/lod_%s_%s.png"%[map_name if world.map_name=="" else world.map_name,who.left(4)])
			for n in list: n.lod_bias=1. if q==2 else bias
		if q==2: a.save_png("D:/Temp/rts/98/lod_%s_before.png"%world.map_name)
		# what the player saw before the brief: the same swap with nothing folded
		look("old",32.)
		var c=await shot()
		look("old",32.)
		for n in list: n.lod_bias=.4
		var d=await shot()
		got["the old blink"]=differ(c,d)
		world.set_meta("folded",-1.)
		print("COST swap ",world.map_name," quality ",q,": ",got)
		ok("%s, quality %d: the swap is not seen"%[world.map_name,q],got["swap of all"][1]<=got["nothing touched"][1]+.03,str(got["swap of all"]))
# The same camera passes 33 m as the wheel does it: the frame before and the frame after, beside the usual step.
func sweep():
	crowd(12)
	dressed(2)
	await still(middle())
	var was=null
	for size in [32.2,32.4,32.6,32.8,32.99,33.01,33.2,33.4,33.6]:
		look("new",size)
		var now=await shot()
		if was: print("COST sweep ",world.map_name," to ",size,": ",differ(was,now))
		was=now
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
	# the frame in which the wood goes over
	dressed(2)
	var usual=[]
	var over=[]
	for i in 40:
		look("new",32.9)
		await process_frame
		var t=Time.get_ticks_usec()
		s.cam.place()
		usual.append((Time.get_ticks_usec()-t)/1000.)
		s.cam.size=33.1
		t=Time.get_ticks_usec()
		s.cam.place()
		over.append((Time.get_ticks_usec()-t)/1000.)
		await process_frame
	print("COST step of the camera ",world.map_name,": usual ms ",middle_of(usual)," over 33 m ",middle_of(over)," pieces ",world.get_meta("folding").size())
