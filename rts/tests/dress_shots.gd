extends "res://rts/tests/kit.gd"
# The country close by, for whoever dresses it: auto/run.ps1 dress <map> <tag> [at,x:z:size[,..]|ends|ramps|woods|ford|yards|scenes|all] [mode]
#   plain    as it was        bench    what it costs        night, dawn    at that hour
#   floor    a factory with its plates on every scene: nothing may stick out        film    a tank drives over every scene (avi)
#   crush    what a light and a heavy tank leave of the things
# -> results/107/<tag>_<map>_<spot>_g.png from the height of the game, _n.png nearer. "plain": without the dressing, as it was.
# No sides, no fog, no interface: only the land. The places are the same in every run, so the pictures can be laid side by side.
var folder="res://results/107/"
var names=["?"]

func _initialize(): go.call_deferred()
func shot(file:String):
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(folder+file))
	print("SHOT ",file)

func places(what:String)->Array:
	var map=world.map
	var out=[]
	if ":" in what:
		for q in what.trim_prefix("at,").split(","):
			var v=q.split_floats(":")
			out.append(["p%d_%d"%[int(v[0]),int(v[1])],Vector2(v[0],v[1]),v[2] if v.size()>2 else 30.])
		return out
	if what in ["ramps","all"]:
		for i in map.ramps.size()/2: out.append(["ramp%d"%i,map.ramps[i].top+map.ramps[i].down*map.ramps[i].long*.6,34.])
	if what in ["ends","all"]:
		var dressing=preload("res://rts/dressing/dressing.gd").new()
		dressing.map=map
		var n=0
		for q in dressing.firsts(dressing.loose(map)):
			out.append(["end%d"%n,q[0]+q[1]*3.,34.])
			n+=1
	if what=="props":
		for q in world.get_meta("scenes",[]): if String(q[0]).begins_with("p_"): out.append([q[0],q[1],30.,q[2]])
		return out
	if what in ["mark","tour"]:
		for q in world.get_meta("scenes",[]): if q[0]==world.get_meta("landmark",""): out.append(["mark",q[1]+Vector2(1.5,1.5),36.])
		if what=="tour":
			# the middle of the map and the first two scenes: does a whole map hold together
			out.append(["middle",Vector2.ZERO,46.])
			for q in world.get_meta("scenes",[]).slice(0,2): out.append([q[0],q[1],34.])
		return out
	if what=="scenes":
		for q in world.get_meta("scenes",[]): out.append([q[0],q[1],24.,q[2]])
	if what in ["yards","all"]:
		var n=0
		for y in map.data.get("yards",[]):
			var p=map.pt(y.at)
			if p.y>.5: continue
			out.append(["yard%d"%n,p,34.])
			n+=1
	if what in ["woods","all"]:
		var n=0
		for g in map.data.get("groups",[]):
			if not g.kind in ["grove","pines","dead"] or map.pt(g.at).y>.5 or n>3: continue
			out.append(["wood%d"%n,map.pt(g.at)+Vector2(.5,.8)*g.radius*3.2,34.])
			n+=1
	if what in ["ford","all"]:
		for i in map.fords.size():
			var f=map.fords[i]
			out.append(["ford%d"%i,f.at+f.dir*(f.shore+2.),34.])
	return out

# A finished factory over every scene, its plates grown.
func floors():
	var view=preload("res://rts/fog_view.gd").new()
	root.add_child(view)
	view.setup(world,0,sim.sides.map(func(q): return sim.book.factions.find(q.faction)))
	world.cam.compositor=null
	rich(0)
	var k=0
	for q in world.get_meta("scenes",[]):
		var c=works.build.cell_of(q[1])
		var u=put(0,"factory",c)
		var cells=[]
		for x in int(u.half/2.): for y in int(u.half/2.): cells.append(Vector2i(((u.at-Vector2.ONE*u.half)/4.).round())+Vector2i(x,y))
		view.territory.add("b%d"%k,0,cells,view.plate_radius("factory"),true)
		k+=1
	run(4.)
	for i in 420:
		await process_frame
		sim.frame(1./60.)
# Every scene for four seconds: a tank comes, goes over the middle of it and away.
func film():
	s.cam.set_process(false)
	s.text.get_parent().visible=false
	s.marks.visible=false
	var kits=[["viking","thunder",1,1],["mammoth","twins",2,2],["wasp","smoky",0,0]]
	var n=0
	for q in world.get_meta("scenes",[]):
		var p:Vector2=q[1]
		var way:Vector2=q[2]
		# along the line that is open on both sides
		var best=INF
		for i in 12:
			var d=Vector2.from_angle(i*TAU/12.)
			var bad=0.
			for s_ in range(-13,14): if sim.field.space(p+d*s_)<1.6: bad+=1.
			bad+=absf(d.dot(way))*.2+absf(d.y)*.3
			if bad<best:
				best=bad
				way=d
		var u=sim.spawn_tank(0,kits[n%3],p-way*11.,way)
		sim.orders.issue(0,[u],{"type":"move","point":p+way*.5},false)
		sim.orders.issue(0,[u],{"type":"move","point":p+way*12.},true)
		world.view(world.place(p),23.)
		print("  FILM %.1f s: %s, blocked %.1f"%[Engine.get_process_frames()/60.,q[0],best])
		var near=INF
		for i in 270:
			await process_frame
			sim.frame(1./60.)
			near=minf(near,u.pos().distance_to(p))
		ok("%s: the tank went over the middle"%q[0],near<1.6,"%.1f m from it"%near)
		sim.forget(u)
		sim.fight.remove(u.c)
		sim.fleet.remove(u.m)
		u.body.queue_free()
		n+=1

# The landmarks of this land one after another on a bare stand high over the map, a tank beside each.
func marks(tag:String,which:String):
	const Marks=preload("res://rts/dressing/marks.gd")
	const Landmarks=preload("res://rts/dressing/landmarks.gd")
	s.cam.set_process(false)
	s.text.get_parent().visible=false
	s.marks.visible=false
	var up=Vector3(0,60,0)
	var stand=MeshInstance3D.new()
	stand.mesh=PlaneMesh.new()
	stand.mesh.size=Vector2(160,160)
	stand.material_override=StandardMaterial3D.new()
	stand.material_override.albedo_color=preload("res://rts/dressing/models.gd").of_ground("land")
	stand.material_override.roughness=1.
	stand.position=up
	world.add_child(stand)
	var u=sim.spawn_tank(0,["hunter","smoky",0,0],Vector2.ZERO,Vector2(1,0))
	await process_frame
	var tank=u.body
	sim.fleet.remove(u.m)
	tank.set_physics_process(false)
	tank.set_process(false)
	for kind in which.trim_prefix("marks,").split(","):
		var node=Node3D.new()
		node.position=up
		world.add_child(node)
		Landmarks.show(world,node,kind)
		for id in Landmarks.PLACES:
			var q=Landmarks.PLACES[id]
			if q[0]==kind: node.rotation.y=atan2(-q[2].y,q[2].x)
		tank.global_transform=Transform3D(Basis(Vector3.UP,.6),up+Vector3(8.5,0,3.))
		world.view(up+Vector3(0,3.,0),20.)
		await shot("%s_mark_%s.png"%[tag,kind])
		node.free()
	stand.free()

# What stays after a light and after a heavy machine, and that the next match finds it whole.
func crush(tag:String):
	s.cam.set_process(false)
	s.text.get_parent().visible=false
	s.marks.visible=false
	var layer=world.get_meta("crush")
	ok("things to run over are known",layer.list.size()>0,str(layer.list.size()))
	var shown={}
	var only=OS.get_cmdline_user_args()[2]=="props"
	for q in world.get_meta("scenes",[]):
		if shown.has(q[0]) or only!=String(q[0]).begins_with("p_"): continue
		shown[q[0]]=true
		var near=layer.list.filter(func(o): return o.at.distance_to(q[1])<9.)
		if near.is_empty(): continue
		world.view(world.place(q[1]),13.)
		await shot("%s_%s_%s_whole.png"%[tag,map_name,q[0]])
		for hull in ["wasp","mammoth"]:
			# over every one of them, one after another
			for o in near:
				if o.state: continue
				var way=Vector2.from_angle(o.at.x*3.7)
				var u=sim.spawn_tank(0,[hull,"smoky",0,0],o.at-way*9.,way)
				sim.orders.issue(0,[u],{"type":"move","point":o.at+way*1.5},false)
				sim.orders.issue(0,[u],{"type":"move","point":o.at+way.rotated(.55)*11.},true)
				for i in 190:
					await process_frame
					sim.frame(1./60.)
				sim.forget(u)
				sim.fight.remove(u.c)
				sim.fleet.remove(u.m)
				u.body.queue_free()
			for i in 70:
				await process_frame
				sim.frame(1./60.)
			var said={}
			for o in near: if o.state: said[o.kind]=said.get(o.kind,0)+1
			print("  after ",hull," at ",q[0],": broken ",said," of ",near.size())
			ok("%s: a light tank leaves the hulk"%q[0],hull!="wasp" or not said.has("hulk"))
			await shot("%s_%s_%s_%s.png"%[tag,map_name,q[0],hull])
	ok("something broke",layer.broken_total>0,str(layer.broken_total))
	layer.follow(sim)
	ok("a new match finds all of it whole",layer.list.all(func(o): return o.state==0 and o.whole.get_instance_transform(o.i).is_equal_approx(o.xf)))

# What the dressing costs: the same frame with it and without, turn about, on the card's own clock.
func bench(list:Array):
	var port=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port,true)
	var layer=world.scenery.get_children().filter(func(n): return String(n.name).contains("plants_1000"))
	var box=world.ground.get_shader_parameter("wear_box")
	var tris=0
	for n in layer: tris+=n.multimesh.instance_count
	print("  batches ",layer.size()," things ",tris)
	var sum=[0.,0.,0.,0.]
	for q in list:
		world.view(world.place(q[1]),q[2])
		var got=[[],[],[],[]]
		for turn in 6:
			for on in 2:
				for n in layer: n.visible=on==1
				world.ground.set_shader_parameter("wear_box",box if on else Vector4.ZERO)
				for i in 30:
					await process_frame
					if i<8: continue
					got[on].append(RenderingServer.viewport_get_measured_render_time_gpu(port))
					got[2+on].append(RenderingServer.viewport_get_measured_render_time_cpu(port))
		for a in got: a.sort()
		var m=got.map(func(a): return a[a.size()/2])
		for i in 4: sum[i]+=m[i]/list.size()
		print("  BENCH %s: card %.2f -> %.2f ms, processor %.2f -> %.2f ms, triangles %d"%[q[0],m[0],m[1],m[2],m[3],RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("  BENCH mean: card %.2f -> %.2f ms, processor %.2f -> %.2f ms"%sum)

func go():
	var args=Array(OS.get_cmdline_user_args())
	while args.size()<4: args.append("")
	var maps=args[0].split(",")          # several one after another on the same stage: one turn at the screen for all
	map_name=maps[0]
	var plain=args[3]=="plain"
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	if plain: OS.set_environment("RTS_DRESS","off")
	var t=Time.get_ticks_msec()
	await stage()
	print("FPS loading ms ",Time.get_ticks_msec()-t)
	print("  scenes ",world.get_meta("scenes",[]).map(func(q): return [q[0],(q[1] as Vector2).round()]))
	open("duel")
	for i in maps.size():
		if i:
			await close()
			var old=root.find_children("*","GeometryInstance3D",true,false).map(func(n): return [n.get_instance_id(),str(n.get_path())])
			map_name=maps[i]
			await world.change(map_name)
			var left=old.filter(func(q): return is_instance_id_valid(q[0]))
			ok("%s: nothing of the map before is left"%map_name,left.is_empty(),"%d of %d %s"%[left.size(),old.size(),str(left.slice(0,4).map(func(q): return [q[1],instance_from_id(q[0]).is_inside_tree()]))])
			print("  drawn on %s: instances %d, video memory %d MB, left without a parent %d"%[map_name,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576,Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
			open("duel")
		await look(args,i==maps.size()-1)
func hour(phase:String):
	if phase in ["night","dawn"]:
		var d=sim.day
		d.mode="cycle"
		var from=0.
		for p in d.PHASES:
			if p==phase: break
			from+=float(d.rules.length[p])
		d.clock=from+float(d.rules.length[phase])*.5-float(d.rules.start)
		while d.clock<0.: d.clock+=d.round_
		sim.daylight=d.daylight()
		for i in 60: await process_frame
func look(args:Array,last:bool):
	await hour(args[3])
	if args[3]=="floor": await floors()
	if args[2].begins_with("marks,"):
		await marks(args[1],args[2])
		await preload("res://rts/farewell.gd").leave(self)
		return
	if args[3]=="crush":
		await crush(args[1])
		await preload("res://rts/farewell.gd").leave(self)
		return
	if args[3]=="film":
		await film()
		await preload("res://rts/farewell.gd").leave(self)
		return
	s.cam.set_process(false)
	s.text.get_parent().visible=false
	s.marks.visible=false
	if args[3]=="bench":
		await bench(places(args[2] if args[2] else "all"))
		await preload("res://rts/farewell.gd").leave(self)
		return
	# how much the card is asked for with the middle of the map and with the landmark in sight: which maps are the heavy ones
	for q in places("tour").slice(0,2):
		world.view(world.place(q[1]),46.)
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		print("  HEAVY %s %s %s: calls %d, triangles %d"%[world.biome,map_name,q[0],RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	for q in places(args[2] if args[2] else "all"):
		var at:Vector3=world.place(q[1])
		world.view(at,q[2])
		await shot("%s_%s_%s_g.png"%[args[1],map_name,q[0]])
		world.view(at,q[2]*.40)
		await shot("%s_%s_%s_n.png"%[args[1],map_name,q[0]])
	if last: await preload("res://rts/farewell.gd").leave(self)
