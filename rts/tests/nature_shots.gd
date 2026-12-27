extends "res://rts/tests/kit.gd"
# The look of the land beside our own tank (brief 106): auto/run.ps1 nature <tag> [day|night|day,night] [near,game,far,...] [x:z]
#   -> RTS_RUN_DIR/nature/<tag>_<hour>_<height>.png. The place and the tanks are the same in every run, so pictures can be laid side by side.
# RTS_OWN_TANKS=1 in a copy of the game that has them; without it the present tank stands there.
const HEIGHTS={"close":9.,"near":14.,"game":34.,"far":62.}
const Nature=preload("res://rts/nature/nature.gd")
var folder=OS.get_environment("RTS_RUN_DIR").replace("\\","/")+"/nature/"
var spot=Vector2(-20,-38)

func _initialize(): go.call_deferred()
func shot(file:String):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+file)
	print("SHOT ",file)

func go():
	var args=Array(OS.get_cmdline_user_args())
	while args.size()<4: args.append("")
	if ":" in args[3] and args[3].get_slice(":",0).is_valid_float():
		var v=args[3].split_floats(":")
		spot=Vector2(v[0],v[1])
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d=Viewport.MSAA_4X
	await stage()
	if OS.has_environment("RTS_SPOT") and OS.get_environment("RTS_SPOT")!="":       # "x:z", a minus is no trouble here
		var v=OS.get_environment("RTS_SPOT").split_floats(":")
		spot=Vector2(v[0],v[1])
	elif map_name!="duel" and spot==Vector2(-20,-38): spot=telling()
	for hour in (args[1] if args[1] else "day").split(","):
		s=Session.new()
		s.day_mode=hour
		root.add_child(s)
		s.start(world,"duel")
		s.cam.edge_scroll=false
		s.text.get_parent().visible=false
		s.marks.visible=false
		sim=s.sim
		# two tanks: one on the grass, one on the road
		var put=[]
		for q in stands():
			put.append(sim.spawn_tank(0,["viking","thunder",0,0],q[0],q[1]))
		print("  args ",args," spot ",spot)
		for i in 50: await process_frame
		for u in put: print("  tank at ",u.body.position," surface ",world.map.surface_at(Vector2(u.body.position.x,u.body.position.z)))
		if args[2]=="bench":
			await bench()
			args[2]=""
			s.finish()
			break
		for h in (args[2] if args[2] else "near,game").split(","):
			var size=HEIGHTS.get(h.get_slice("@",0),34.)
			var at=spot
			if "@" in h: at+=Vector2(float(h.get_slice("@",1).get_slice("_",0)),float(h.get_slice("@",1).get_slice("_",1)))
			s.cam.size=size
			s.cam.goal_size=size
			if h.begins_with("tank") or h.begins_with("road"):          # close to one of the two tanks
				var u=put[0 if h.begins_with("tank") or put.size()<2 else 1]
				at=Vector2(u.body.position.x,u.body.position.z)+Vector2(-1.,-1.)
				size=13.
				s.cam.size=size
				s.cam.goal_size=size
			if h=="base": at=sim.bases[0].at                     # plates of a base over the live grass
			if h=="bridge" and world.map.bridges.is_empty(): continue
			if h=="bridge":
				var line=range(world.map.gx*world.map.gz).filter(func(i): return i%37==0 and world.map.bridge_at(world.map.org+Vector2(i%world.map.gx,i/world.map.gx)*.5))
				at=world.map.org+Vector2(line[0]%world.map.gx,line[0]/world.map.gx)*.5
				size=22.
				s.cam.size=size
				s.cam.goal_size=size
			if h=="crumble":                                     # a nest that goes under: nothing may hang in the air
				for q in world.find_children("*","Node3D",true,false):
					if q.get_script()==preload("res://deposit.gd") and Vector2(q.global_position.x,q.global_position.z).distance_to(spot)<26. and q.klass in ["small","medium"] and q.dying<0.:
						at=Vector2(q.global_position.x,q.global_position.z)
						size=11.
						s.cam.size=size
						s.cam.goal_size=size
						s.cam.look_at_point(at,true)
						Nature.dress(world)
						q.set_amount(.45)
						await shot("%s_%s_mined.png"%[args[0],hour])
						q.set_amount(0.)
						for i in 45: await process_frame
						await shot("%s_%s_crumble.png"%[args[0],hour])
						for i in 90: await process_frame
						await shot("%s_%s_gone.png"%[args[0],hour])
						break
				continue
			s.cam.look_at_point(at,true)
			for look in ["off","on"]:       # the same frame as it was and as it is
				OS.set_environment("RTS_NATURE",look)
				Nature.dress(world)
				await shot("%s_%s_%s_%s.png"%[args[0],hour,h.replace("@","_at_"),look])
		s.finish()
		await process_frame
		await process_frame
	await preload("res://rts/farewell.gd").leave(self)

func stands()->Array:
	var out=[]
	# the first free places by the spot: grass, then road
	if spot==Vector2(-20,-38): return [[Vector2(-20.5,-30.),Vector2(.95,-.1).normalized()],[Vector2(-29,-24),Vector2(1,.15).normalized()]]
	for want in ["grass","road"]:
		var best=null
		var least=1e9
		for x in range(-14,15):
			for z in range(-14,15):
				var p=spot+Vector2(x,z)
				if not world.map.open_at(p) or world.map.surface_at(p)!=want: continue
				# nothing tall between the tank and the camera, which looks from +x +z
				if range(1,7).any(func(k): return [-2.5,0.,2.5].any(func(d): return not world.map.open_at(p+Vector2(.707,.707)*k*1.5+Vector2(.707,-.707)*d))): continue
				if world.map.near_ore(p,1.5): continue
				if out.any(func(q): return q[0].distance_to(p)<7.): continue
				if not [Vector2(2,0),Vector2(-2,0),Vector2(0,2),Vector2(0,-2)].all(func(d): return world.map.open_at(p+d)): continue
				if p.distance_to(spot)<least:
					least=p.distance_to(spot)
					best=p
		if best!=null: out.append([best,Vector2(.6,.8) if want=="grass" else Vector2(1,.15).normalized()])
	return out

# The same frame without and with it, turn about, on the card's own clock: the load of the PC falls on both alike.
func bench():
	var port=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port,true)
	for h in ["near","game","far"]:
		s.cam.size=HEIGHTS[h]
		s.cam.goal_size=HEIGHTS[h]
		s.cam.look_at_point(spot,true)
		var got=[[],[],[],[]]
		var tris=[0,0]
		var calls=[0,0]
		for turn in 8:
			for on in 2:
				OS.set_environment("RTS_NATURE",["off","on"][on])
				Nature.dress(world)
				for i in 34:
					await process_frame
					if i<10: continue
					got[on].append(RenderingServer.viewport_get_measured_render_time_gpu(port))
					got[2+on].append(RenderingServer.viewport_get_measured_render_time_cpu(port))
				tris[on]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
				calls[on]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		for q in got: q.sort()
		var low=got.map(func(q): return q[q.size()/10])
		var mid=got.map(func(q): return q[q.size()/2])
		print("COST %s: card, best tenth %.2f -> %.2f ms, middle %.2f -> %.2f; processor %.2f -> %.2f; triangles %d -> %d, calls %d -> %d"%[h,low[0],low[1],mid[0],mid[1],mid[2],mid[3],tris[0],tris[1],calls[0],calls[1]])

# A place that tells the most of any map: within a screen a road, a deposit, rocks, trees and open ground, water if there is any.
func telling()->Vector2:
	var map=world.map
	var ores=[]
	for q in world.find_children("*","Node3D",true,false): if q.get_script()==preload("res://deposit.gd") and q.klass in ["medium","large"]: ores.append(Vector2(q.global_position.x,q.global_position.z))
	var near=func(list:Array,p:Vector2,r:float,most:int)->int:
		var n=0
		for q in list:
			if q.distance_squared_to(p)<r*r: n+=1
			if n>=most: break
		return n
	var stones=map.stones.filter(func(q): return q[3]>.9 and q[1]>-.2).map(func(q): return Vector2(q[0],q[2]))
	var trees=map.trees.map(func(q): return Vector2(q[0],q[1]))
	var rng=RandomNumberGenerator.new()
	rng.seed=116
	var best=Vector2.ZERO
	var most=-1.
	for i in 1500:
		var p:Vector2=map.org+Vector2(map.gx,map.gz)*.5*Vector2(rng.randf_range(.12,.88),rng.randf_range(.12,.88))
		if not map.open_at(p) or map.height_at(p)>1.: continue
		var road=0
		for k in 10: if map.surface_at(p+Vector2.from_angle(k*TAU/10.)*7.)=="road": road+=1
		var wet=0
		for k in 8: if map.sample(map.wet,p+Vector2.from_angle(k*TAU/8.)*15.)<0.: wet+=1
		var score=3.*minf(road,3)/3.+2.5*near.call(ores,p,13.,2)+.35*near.call(stones,p,13.,8)+.12*near.call(trees,p,15.,16)+(1.2 if wet>0 else 0.)-(1.5 if wet>3 else 0.)
		if near.call(trees,p,5.,1)>0: score-=1.5
		if score>most:
			most=score
			best=p
	print("  telling place ",best," score ",most)
	return best
