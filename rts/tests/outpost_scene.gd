extends "res://rts/tests/factory_scene.gd"
# The painted outpost on the real map, window off the screen (brief 337):
#   auto/run.ps1 outpost_shots [views|built|life|trip|turns|pour]   -> RTS_RUN_DIR/houses/*.jpg, END PASS n BAD m

func go():
	var args=OS.get_cmdline_user_args()
	var part:String=args[0] if args else "views"
	folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/houses/"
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
	sim.purses[0].gift+=300      # energy for all the houses of the pictures
	sim.purses[0].tier=3
	await call(part)
	print("END PASS %d BAD %d"%[good,bad])
	quit()

# The house brought to a moment of its work from empty: the load tipped, then seconds go by.
func moment(b,seconds:float,raw:=80.):
	b.leave_young()
	b.pours.clear()
	b.slots.fill(0.)
	b.ahead=b.long-.01
	b.fill(0.,0.)
	b.run=0.
	b.pace=0.
	b.work=0.
	b.level=1.
	b.set_power(true)
	b.set_working(true)
	if raw>0.: b.receive(raw)
	for i in int(seconds*60.): b.advance(1./60.)

func views():
	var u=put_down("outpost",open_place())
	var b=u.body
	at_hour("day",.5)
	var tank=of("tank")
	if tank.size():
		tank[0].m.p=u.at+Vector2(-6.4,4.4)
		sim.fleet.place(tank[0].m)
	await frames(90)
	check("the painted house stands alone",b.young() and b.moving.has("Flag") and b.spares.is_empty() and not b.has_node("Spare"),"crown %.2f tall %.1f"%[b.crown,u.tall])
	b.set_process(false)
	var states={"empty":[0.,0.],"tip":[1.6,80.],"run":[4.6,80.],"cross":[6.4,80.],"late":[14.,80.]}
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,14.)
		for k in states:
			if hour=="night" and not k in ["empty","cross"]: continue
			moment(b,states[k][0],states[k][1])
			await shot("%s_%s"%[hour,k],8)
		look(u.at,34.)
		moment(b,6.4)
		await shot(hour+"_34",10)
	check("ore on the belts and a portion on the hose",b.slots.filter(func(q): return q>0.).size()>=4 and b.moving.BeltUp.get_instance_shader_parameter("run")>1.,"run %.2f"%b.run)
	at_hour("day",.5)
	moment(b,6.4)
	b.fill(20.,120.)
	b.advance(.01)
	look(u.at,9.)
	await shot("close",20)
	moment(b,6.4)
	for i in 6:
		for k in 14: b.advance(1./60.)
		await shot("seq_%d"%i,3)
	b.set_process(true)
	var h:Vector2=(u.at+hq().at)*.5
	for hour in ["day","night"]:
		at_hour(hour,.5 if hour=="day" else .4)
		look(u.at,24.)
		await shot(hour+"_24",50)
		look(h,45.)
		await shot(hour+"_45",20)
	at_hour("day",.5)
	b.set_process(false)
	moment(b,6.4)
	look(u.at,50.)
	for q in [["near",1e6],["far",1.]]:
		b.merged.visibility_range_end=q[1]
		b.far.visibility_range_begin=q[1]
		for k in b.moving: b.moving[k].visibility_range_end=0. if b.keeps_moving(k) else q[1]
		await shot("switch_"+q[0],12)
	b.ranges()
	look(u.at,70.)
	await shot("day_70",20)
	moment(b,6.4)
	for i in 4:
		b.set_color(i)
		at_hour("day",.5)
		look(u.at,15.)
		await shot("side_%d"%i,20)
		at_hour("night",.4)
		await shot("side_night_%d"%i,20)
	at_hour("day",.5)
	b.set_color(sim.color(0))
	b.set_process(true)

# A harvester with a full load, ordered home to the outpost.
func truck(u,from:float)->Object:
	var f:Vector2=works.build.front(u.job.yaw)
	var h=sim.spawn_worker(0,"harvester",u.at+f*from+Vector2(f.y,-f.x)*1.6,f)
	h.job.load=80.
	# as after the digging: the hopper of the model shows what the match counts
	h.body.rig.set_load(h.job.load/works.harvest.capacity(h)*100.)
	return h

func turned(c:Vector2i,yaw:float)->Object:
	var u=put_down("outpost",c)
	if yaw!=0.:
		u.job.yaw=yaw
		u.body.rotation.y=deg_to_rad(yaw)
		u.set_meta("front",works.build.front(yaw))
	return u

# What the harvester takes up, in the frame of the house: the lowest z of every mesh of it that is seen.
func reach_of(h,b)->Array:
	var low=99.
	var who=""
	var into:Transform3D=b.global_transform.affine_inverse()
	for n in h.body.find_children("*","MeshInstance3D",true,false):
		if not n.is_visible_in_tree() or n.mesh==null or n.mesh is QuadMesh or n.mesh is PlaneMesh: continue
		var box:AABB=into*n.global_transform*n.mesh.get_aabb()
		if box.size.y<.05: continue      # flat on the ground: a shade, a ring
		if box.position.z<low:
			low=box.position.z
			who=String(n.name)
	return [low,who]

func drive(u,h,each:Callable)->Array:
	var b=u.body
	var front_line=b.common.end.z
	var seen={"state":[],"low":99.,"who":"","side":0.,"dist":0.}
	issue([h],{"type":"return_cargo","dock":u.id})
	var n=0
	while n<60*60 and not (seen.state.has("leave") and h.job.state!="leave"):
		await process_frame
		var st:String=h.job.state
		if not seen.state.has(st): seen.state.append(st)
		var p:Vector3=b.global_transform.affine_inverse()*h.body.global_position
		if st in ["dump","line"] and p.z<9.: seen.side=maxf(seen.side,absf(p.x-.18))
		if st=="dump": seen.dist=p.z
		if p.z<10.:
			var q=reach_of(h,b)
			if q[0]<seen.low:
				seen.low=q[0]
				seen.who=q[1]+" "+st
		await each.call(st,n)
		n+=1
	return [seen,n]

# A place where the house may be turned this way and the way to its tray is free.
func place_for(yaw:float)->Vector2i:
	var near=hq().at+hq().get_meta("front")*16.
	var from=works.build.cell_of(near)
	var f:Vector2=works.build.front(yaw)
	var side=Vector2(f.y,-f.x)
	var best=INF
	var pick=open_place()
	for x in range(-16,17):
		for y in range(-16,17):
			var q=from+Vector2i(x,y)
			var at=works.build.centre(q)
			if at.distance_to(near)>=best or works.build.can_build(0,"outpost",q,yaw,false)!="": continue
			if [8.,12.5,17.].all(func(d): return sim.field.space(at+f*d+side*.18)>3.2):
				best=at.distance_to(near)
				pick=q
	check("yaw %d: there is a place with a free way to the tray"%yaw,best<INF)
	return pick

func turns():
	at_hour("day",.5)
	for yaw in [0.,90.,180.,270.]:
		var u=turned(place_for(yaw),yaw)
		await frames(10)
		var h=truck(u,17.)
		var got=await drive(u,h,func(_a,_b): pass)
		var q:Dictionary=got[0]
		check("yaw %d: backs up, tips and leaves"%yaw,q.state.has("dump") and q.state.has("leave") and h.job.load==0.,"%s load %.0f frames %d"%[str(q.state),h.job.load,got[1]])
		check("yaw %d: stops at the dock, nothing into the house"%yaw,absf(q.dist-6.34)<.35 and q.low>=3.965 and q.side<.45,"centre z %.2f, nearest z %.3f (%s), sideways %.2f"%[q.dist,q.low,q.who,q.side])
		sim.fall(h)
		sim.hurt(u,1e9)
		await frames(120)

func trip():
	at_hour("day",.5)
	var u=turned(open_place(),0.)
	var b=u.body
	await frames(20)
	var h=truck(u,16.)
	var side:Vector2=u.at+Vector2(.2,4.6)
	var taken={}
	var flown={}      # crystal of the pour -> where it was last seen, in the frame of the house
	var each=func(st:String,_n:int):
		var t:float=h.job.t
		if st=="dump":
			for i in h.body.rig.grains.size():
				var g=h.body.rig.grains[i]
				if g.visible: flown[i]=b.global_transform.affine_inverse()*g.global_position
		var key=""
		if st=="line" and (b.global_transform.affine_inverse()*h.body.global_position).z<8.: key="a_backing"
		elif st=="dump" and t>2.5: key="c_tipped"
		elif st=="dump" and t>1.5: key="b_tipping"
		elif st=="leave" and (b.global_transform.affine_inverse()*h.body.global_position).z>7.6: key="d_leaving"
		if key=="" or taken.has(key): return
		taken[key]=true
		if key=="a_backing": check("he comes with a full hopper",h.body.rig.load_level==100 and h.body.rig.cargo.filter(func(c): return c.visible).size()>=30,"load %d, crystals seen %d"%[h.body.rig.load_level,h.body.rig.cargo.filter(func(c): return c.visible).size()])
		look(u.at+Vector2(0,2.),15.)
		await shot("trip_"+key,2)
		check("the lamps of the tray burn brighter while he is there: "+key,key=="d_leaving" or b.near_>.2 or key=="a_backing","near %.2f"%b.near_)
		await side_shot(u,"side_"+key)
	await drive(u,h,each)
	check("four moments taken",taken.size()==4,str(taken.keys()))
	var s0:Array=b.plan.hopper.slope
	var in_tray=0
	var ends=[]
	for p in flown.values():
		var floor_y=lerpf(s0[0][1],s0[1][1],clampf((s0[0][0]-p.z)/(s0[0][0]-s0[1][0]),0.,1.))
		if p.z<=s0[0][0] and p.z>=s0[1][0] and absf(p.x-.18)<=.72 and p.y-floor_y<.3: in_tray+=1
		ends.append(p)
	var lo=ends.reduce(func(a,p): return a.min(p),Vector3.ONE*99.)
	var hi=ends.reduce(func(a,p): return a.max(p),Vector3.ONE*-99.)
	check("the pour comes down on the tray",flown.size()==h.body.rig.grains.size() and in_tray==flown.size(),"%d of %d in the tray (poured %d), last seen %s .. %s"%[in_tray,flown.size(),h.body.rig.grains.size(),str(lo),str(hi)])
	print("POUR in the tray %d of %d, last seen %s .. %s"%[in_tray,h.body.rig.grains.size(),str(lo),str(hi)])
	await frames(300)
	look(u.at,14.)
	await shot("trip_after",5)

# The same trip to the painted separator: where the pour of a harvester comes down, in the frame of the house.
# The tray of the model: the lip 3.90 from the centre at height .58, down to 3.12 at .33, then the floor of the bowl, .31.
func floor_at(z:float)->float: return .31 if z<3.12 else lerpf(.33,.58,clampf((z-3.12)/.78,0.,1.))

func pour():
	at_hour("day",.5)
	var u=put_down("separator",open_place())
	u.job.store=4000.
	var b=u.body
	await frames(20)
	var h=truck(u,16.)
	var side:Vector2=u.at+Vector2(.2,4.6)
	var taken={}
	var ways={}      # crystal of the pour -> every place it was seen at
	var each=func(st:String,_n:int):
		var t:float=h.job.t
		if st=="dump":
			for i in h.body.rig.grains.size():
				var g=h.body.rig.grains[i]
				if g.visible: ways.get_or_add(i,[]).append(b.global_transform.affine_inverse()*g.global_position)
		var key=""
		if st=="dump" and t>2.5: key="c_tipped"
		elif st=="dump" and t>1.5: key="b_tipping"
		elif st=="leave" and (b.global_transform.affine_inverse()*h.body.global_position).z>7.6: key="d_leaving"
		if key=="" or taken.has(key): return
		taken[key]=true
		look(u.at+Vector2(0,2.),15.)
		await shot("pour_"+key,2)
		await side_shot(u,"pourside_"+key)
	await drive(u,h,each)
	var inside=0
	var edge=0
	var lie=0
	for i in ways:
		var w:Array=ways[i]
		# the height at which it came over the lip of the tray
		var over=-9.
		for k in range(1,w.size()):
			if w[k-1].z>3.90 and w[k].z<=3.90: over=lerpf(w[k-1].y,w[k].y,(w[k-1].z-3.90)/(w[k-1].z-w[k].z))
		var e:Vector3=w[-1]
		if over>=.58 and absf(e.x-.18)<=.80: inside+=1
		elif over>=.46: edge+=1
		if e.z<=3.90 and e.z>=1.6 and absf(e.y-floor_at(e.z))<.12: lie+=1
		print("GRAIN %2d over the lip at %.2f, last seen z %.2f y %.2f x %.2f"%[i,over,e.z,e.y,e.x])
	var all:int=h.body.rig.grains.size()
	check("the pour comes into the bowl",inside==all,"%d of %d into the bowl, %d on the edge, %d short"%[inside,all,edge,all-inside-edge])
	check("and stays on the tray or the floor of the bowl",lie==all,"%d of %d"%[lie,all])
	print("POUR bowl %d edge %d short %d lies %d of %d"%[inside,edge,all-inside-edge,lie,all])
	await frames(300)
	look(u.at,14.)
	await shot("pour_after",5)

# From the side of the tray, low: the way the camera of the game never looks, to see what cuts what.
func side_shot(u,name:String):
	var was:Camera3D=root.get_viewport().get_camera_3d()
	var cam=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.environment=was.environment
	cam.attributes=was.attributes
	cam.size=7.
	cam.far=200.
	was.get_parent().add_child(cam)
	var mid:Vector3=u.body.global_transform*Vector3(.2,1.0,4.6)
	cam.look_at_from_position(mid+u.body.global_basis*Vector3(-18.,3.,0.),mid,Vector3.UP)
	cam.make_current()
	await shot(name,2)
	was.make_current()
	cam.queue_free()

func life():
	var u=put_down("outpost",open_place())
	var b=u.body
	b.set_color(sim.color(0))
	at_hour("day",.5)
	look(u.at,14.)
	await frames(60)
	b.receive(80.)
	await frames(360)
	check("at work it is lit and the belts run",b.level==1. and b.run>1. and b.crown>6.,"run %.2f crown %.2f"%[b.run,b.crown])
	u.job.refit={"id":"outpost_fast","left":1e6,"time":1e6}
	await frames(90)
	var stood:float=b.run
	await shot("refit",90)
	check("being rebuilt: the tray is dark, the belts stand",b.level==0. and b.run==stood and b.near_==0. and not b.moving.Pulse.visible,"level %.2f run %.2f"%[b.level,b.run-stood])
	at_hour("night",.4)
	await shot("refit_night",5)
	at_hour("day",.5)
	u.job.erase("refit")
	await frames(120)
	check("after it lights up again",b.level==1.)
	b.set_process(false)
	b.receive(80.)
	for i in 200: b.advance(1./60.)
	b.set_power(false)
	for i in 90: b.advance(1./60.)
	stood=b.run
	await shot("nopower",10)
	check("without energy it is dark and still",b.level==0. and b.run==stood and not b.moving.Pulse.visible)
	at_hour("night",.4)
	await shot("nopower_night",5)
	at_hour("day",.5)
	b.set_power(true)
	b.set_process(true)
	for n in s.find_children("*","CanvasLayer",true,false): n.show()
	s.selection.set_units([u])
	look(u.at,24.)
	await frames(60)
	await shot("card",1)
	sim.hurt(u,u.full*.35)
	await shot("hurt_1",90)
	sim.hurt(u,u.full*.45)
	await shot("hurt_2",150)
	var over:Vector2=s.cam.project(b.global_position+Vector3.UP*2.)
	var pick=load("res://rts/pick.gd").new(sim,s.cam)
	check("a click on the house finds it",pick.at(over,0)==u)
	for n in s.find_children("*","CanvasLayer",true,false): n.hide()
	s.selection.set_units([])
	look(u.at,16.)
	sim.hurt(u,1e9)
	for i in 5: await shot("death_%d"%i,22)

func built():
	at_hour("day",.5)
	var u=await work_("outpost")
	check("built by the builder",u!=null and u.body.young() and u.body.merged.visible and u.body.moving.Flag.visible)
	if u:
		look(u.at,14.)
		await shot("build_done",60)
