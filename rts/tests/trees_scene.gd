extends "res://rts/tests/day_scene.gd"
# The corner of the wood of brief 62: auto/run.ps1 trees corner|close
#   ram     a Mammoth goes through a grove, a Wasp over a bush, the trees grow again: frames ram_*.png
#   price   the card at the thickest woods of the map, day: compare with an older copy of the project
#   kinds   every plant and stone of a country in rows: trees kinds green|snow|ash|sand
# Painted plants beside the headquarters and a tank of the Duel, usual game camera -> RTS_RUN_DIR/shots/trees_*.png
const Flora=preload("res://rts/flora/flora.gd")
var paint:ShaderMaterial
var right:Vector2          # of the screen, on the ground
var down:Vector2
var spot:Vector2

func go():
	var args=OS.get_cmdline_user_args()
	var what=args[0] if args.size()>0 and args[0]!="" else "corner"
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/shots/"
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	if what=="kinds":
		await kinds(args[1])
		return
	map_name="duel"
	await stage()
	preload("res://rts/contact.gd").light(world.sun,world.cam.environment,2)
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	works=sim.works
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	paint=Flora.material()
	if what in ["ram","price"]:
		await call(what)
		print("END trees")
		quit()
		return
	right=Vector2(cos(deg_to_rad(world.YAW)),-sin(deg_to_rad(world.YAW)))
	down=Vector2(-right.y,right.x)
	paint=Flora.material()
	spot=find_spot()
	spot=spot+right*-14.5+down*-1.5      # off the floor of the base, onto the grass
	print("T spot ",spot," hq ",hq().at)
	if what!="old":
		clear(spot,15.)
		plant()
	rich(0,4000.,300.)
	put(0,"powerplant",cell("powerplant",0,at(13.,-14.)))
	sim.spawn_tank(0,["hunter","smoky",1,1],at(2.4,3.8),(right*-.75+down*.65).normalized())
	run(4.)
	for name in ["day","night"]:
		at_hour(name,.5)
		for q in [["game",34.,Vector2(8.,-3.)],["near",18.,Vector2(1.,-2.5)]]:
			look(at(q[2].x,q[2].y),q[1])
			await frames(14)
			await shot("trees_%s_%s_%s"%[what,q[0],name])
	if what=="close": await closer()
	print("END trees")
	quit()

func look(p:Vector2,size:float):
	s.cam.look_at_point(p,true)
	s.cam.size=size
	s.cam.goal_size=size
# x: metres to the right of the screen, y: towards the viewer
func at(x:float,y:float)->Vector2: return spot+right*x+down*y

# Level dry ground with the headquarters at its right.
func find_spot()->Vector2:
	var best=-INF
	var pick=hq().at
	for i in 600:
		var p=hq().at+Vector2.from_angle(i*2.39996)*lerpf(9.,20.,i/600.)
		var score=-absf((p-hq().at).dot(right)+13.)*.6-absf((p-hq().at).dot(down))*.25
		for j in 40:
			var q=p+Vector2.from_angle(j*2.39996)*sqrt(j/40.)*8.
			if absf(world.map.height_at(q)-world.map.height_at(hq().at))>.2: score-=1.2
			elif world.map.solid[world.map.nearest(q)] in [1,3,4]: score-=1.
			elif world.map.sample(world.map.dirt,q)<.4: score-=.25
		if score>best:
			best=score
			pick=p
	return pick

# The present plants leave the place.
func clear(c:Vector2,r:float):
	for n in world.scenery.get_children():
		if not n is MultiMeshInstance3D: continue
		var mm:MultiMesh=n.multimesh
		for i in mm.instance_count:
			var xf=mm.get_instance_transform(i)
			if Vector2(xf.origin.x,xf.origin.z).distance_to(c)<r and world.map.solid[world.map.nearest(Vector2(xf.origin.x,xf.origin.z))]!=1: mm.set_instance_transform(i,Transform3D(Basis().scaled(Vector3.ONE*.001),Vector3(0,-50,0)))

func put_plant(sheaf,x:float,y:float,size:=1.,turn:=0.,k:=1.):
	var n=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=sheaf.mesh()
	mm.instance_count=1
	var p=at(x,y)
	mm.set_instance_transform(0,Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*size),world.place(p)))
	mm.set_instance_color(0,Color(k,k,k))
	n.multimesh=mm
	n.material_override=paint
	world.add_child(n)

func plant():
	for q in [["tree",0],["tree",1],["spruce",0],["spruce",1],["bush",0],["bush",1],["stone",0],["stone",1],["stone",2],["tuft",0]]:
		print("T triangles ",q," ",Flora.new().call(q[0],q[1]).triangles())
	put_plant(Flora.tree(0),-6.2,1.6,1.,.4)
	put_plant(Flora.tree(1),-2.6,-4.2,1.,.0)
	put_plant(Flora.spruce(0),3.4,-4.6,1.,.2)
	put_plant(Flora.spruce(1),.6,-8.4,1.,1.2)
	put_plant(Flora.spruce(1),4.9,-9.2,.92,2.2)
	put_plant(Flora.bush(0),-3.8,3.0,1.,.3)
	put_plant(Flora.bush(1),-.1,-2.6,1.,.0)
	put_plant(Flora.bush(0),-6.9,-3.8,.85,2.)
	put_plant(Flora.stone(0),-2.3,2.2,.8,.4)
	put_plant(Flora.stone(1),1.6,-1.6,.85,.2)
	put_plant(Flora.stone(2),-5.0,4.6,.8,.9)
	var rng=Flora.dice(500)
	for q in [[-7.5,3.2],[-4.9,2.7],[-2.8,4.1],[-1.3,2.6],[-1.0,-2.6],[-4.3,-2.4],[2.1,-2.5],[3.6,-3.0],[6.2,-3.6],[-5.9,4.9],[5.6,-4.3],[-8.,-2.8]]:
		put_plant(Flora.tuft(rng.randi()%2),q[0],q[1],rng.randf_range(.8,1.2),rng.randf()*TAU)

func closer():
	at_hour("day",.5)
	for q in [["trees",Vector2(-4.2,-2.),10.],["spruces",Vector2(3.6,-6.5),10.],["bushes",Vector2(-3.4,2.4),6.]]:
		look(at(q[1].x,q[1].y),q[2])
		await frames(10)
		await shot("trees_close_"+q[0])

func snap(name:String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+name+".png")
	print("SHOT ",folder+name)

func ram():
	var woods=sim.woods
	# a place where the way round is long (found by check_trees ram), so the heavy one goes straight
	var from=Vector2(-24.63,-41.78)
	var to=Vector2(-12.51,-34.78)
	var c=(from+to)*.5
	var way=from.direction_to(to)
	for k in 3: sim.spawn_tank(0,["hornet","railgun",0,0],from-way*(5.+k*4.),way)
	var u=sim.spawn_tank(0,["mammoth","smoky",2,2],from,way)
	look(c,22.)
	at_hour("day",.5)
	await frames(20)
	await snap("ram_0")
	sim.orders.issue(0,[u],{"type":"move","point":to},false)
	for i in 9:
		await frames(24)
		await snap("ram_%d"%(i+1))
	print("T felled ",woods.felled," rammed ",woods.rammed)
	await frames(200)
	await snap("ram_open")
	for i in woods.lying: woods.list[i].back=sim.clock+float(woods.cfg.grow)
	for i in 3:
		await frames(200)
		await snap("ram_grow%d"%i)
	await frames(330)
	await snap("ram_back")
	# a bush
	var order=range(woods.bushes.size())
	var lone=func(i):
		var q=woods.bushes[i].at
		var near=99.
		for j in woods.around(woods.tree_cells,q,12.): near=minf(near,woods.list[j].at.distance_to(q))
		return near
	order.sort_custom(func(a,b): return lone.call(a)>lone.call(b))
	for i in order:
		var p=woods.bushes[i].at
		if sim.field.space(p)<2.2 or not sim.field.straight(p-Vector2(6,0),p+Vector2(6,0),1.6): continue
		var w=sim.spawn_tank(0,["wasp","smoky",0,0],p-Vector2(6,0),Vector2.RIGHT)
		look(p,14.)
		await frames(20)
		sim.orders.issue(0,[w],{"type":"move","point":p+Vector2(5,0)},false)
		for k in 6:
			await frames(12)
			await snap("bush_%d"%k)
		break

func price():
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var woods=sim.woods
	var top=range(woods.list.size())
	top.sort_custom(func(a,b): return woods.list[a].near.size()>woods.list[b].near.size())
	at_hour("day",.5)
	sim.paused=true
	for q in [[woods.list[top[0]].at,34.],[woods.list[top[0]].at,62.],[woods.list[top[0]].at,18.],[hq().at,46.]]:
		look(q[0],q[1])
		await frames(40)
		var card=[]
		var from=Time.get_ticks_usec()
		for i in 240:
			await process_frame
			card.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		var ms=(Time.get_ticks_usec()-from)/240000.
		card.sort()
		print("COST woods zoom ",q[1]," card median ms ",snappedf(card[120],.01)," frame ms ",snappedf(ms,.01)," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		await snap("price_%d"%q[1])

func kinds(land:String):
	world=World.new()
	root.add_child(world)
	world.setup()
	world.mode="fly"
	world.Biomes.dress(world,land)
	world.meshes()
	preload("res://rts/contact.gd").light(world.sun,world.cam.environment,2)
	var floor_=MeshInstance3D.new()
	floor_.mesh=PlaneMesh.new()
	floor_.mesh.size=Vector2(300,300)
	var m=StandardMaterial3D.new()
	m.albedo_color={"green":Color("7f9440"),"snow":Color("c3ccd6"),"ash":Color("5a504c"),"sand":Color("c9ab74")}[land]
	m.roughness=1.
	m.specular_mode=BaseMaterial3D.SPECULAR_DISABLED
	floor_.material_override=m
	world.add_child(floor_)
	right=Vector2(cos(deg_to_rad(world.YAW)),-sin(deg_to_rad(world.YAW)))
	down=Vector2(-right.y,right.x)
	var rows=[[world.woods.slice(0,6),6.6,-13.5,1.],[world.pines+world.woods.slice(6,8),6.6,-1.,1.],[world.woods.slice(8,14),6.6,6.5,1.7],[world.stones,5.,13.5,1.5]]
	for r in rows:
		for i in r[0].size():
			var n=MeshInstance3D.new()
			n.mesh=r[0][i]
			n.material_override=world.solid if r[0]==world.stones else world.leaf
			world.add_child(n)
			var p:Vector2=right*(i-(r[0].size()-1)*.5)*r[1]+down*r[2]
			n.transform=Transform3D(Basis(Vector3.UP,.6+i).scaled(Vector3.ONE*r[3]),Vector3(p.x,0,p.y))
			var a=n.mesh.surface_get_arrays(0)
			print("T kind ",land," row ",r[2]," ",i," triangles ",(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size())/3)
	world.view(Vector3(0,1.,0),29.)
	for i in 12: await process_frame
	await snap("kinds_"+land)
	print("END trees")
	quit()
