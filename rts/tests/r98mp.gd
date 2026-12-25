extends "res://rts/tests/kit.gd"
# Review 98, maps2 f835f55. "maps.<a>.<b>..." what the layer covers on every map; "war.<map>.<on|off>.<seconds>" a match with it and the crushing
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const Dressing=preload("res://rts/dressing/dressing.gd")
const Landmarks=preload("res://rts/dressing/landmarks.gd")
class Told extends "res://rts/world.gd":
	var places={}          # MultiMesh -> where its things were put: without a window the card gives nothing back
	func flush_region(region):
		var home=parent_for()
		var n:int=home.get_child_count()
		super.flush_region(region)
		var k=0
		for mesh in region:
			places[home.get_child(n+k).multimesh]=region[mesh][1].map(func(q): return q[0])
			k+=1
func _initialize(): go.call_deferred()
func stage():
	world=Told.new()
	world.map_name=map_name
	root.add_child(world)
	await world.build()
func state_of()->Dictionary:
	var out={}
	for o in [["map",world.map],["main",world]]:
		for q in o[1].get_property_list():
			if not q.usage&PROPERTY_USAGE_SCRIPT_VARIABLE or q.name in ["places","batches"]: continue
			var v=o[1].get(q.name)
			if v is Object or v is Callable: continue
			out[o[0]+"."+q.name]=hash(var_to_str(v)) if not (v is Array or v is Dictionary) else hash(str(v))
	out["map.rng"]=world.map.rng.state
	return out
func cover(title:String,ms:int,off:Array,crush):
	open("bare")
	var f=sim.field
	var map=world.map
	var reach={}
	f.flip()
	var edge=[]
	for t in sim.sides.size(): edge.append(f.node_near(hq(t).at+hq(t).get_meta("front")*12.))
	for n in edge: reach[n]=true
	while edge:
		var next=[]
		for n in edge: for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var q=n+d
			if reach.has(q) or not f.paths.is_in_boundsv(q) or f.paths.is_point_solid(q): continue
			reach[q]=true
			next.append(q)
		edge=next
	f.flip()
	var way={}
	var ore={}
	var cells={}
	var points=0
	for q in Landmarks.stood:
		for s_ in q[0].get_surface_count(): for v in q[0].surface_get_arrays(s_)[Mesh.ARRAY_VERTEX]:
			var p:Vector3=q[1]*v
			var g=Vector2(p.x,p.z)
			var over=p.y-map.height_at(g)
			if over>2.4 or over<.2 or not map.inside(g,1.): continue
			points+=1
			var n=f.node_near(g)
			if reach.has(n) and f.space(g)>=1.: way[Vector2i(g.round())]=snappedf(over,.1)
			if map.near_ore(g,1.6): ore[Vector2i(g.round())]=true
			cells[works.build.cell_of(g)]=true
	var build=[]
	for c in cells: for t in sim.sides.size():
		if works.build.can_build(t,"turret",c,-1.,false)=="":
			build.append(c)
			break
	var near=INF
	for o in map.ores: for q in Landmarks.stood: near=minf(near,o.at.distance_to(Vector2(q[1].origin.x,q[1].origin.z)))
	var kinds={}
	for q in crush.list: kinds[q.kind]=kinds.get(q.kind,0)+1
	print("  MP %s %s lay %d ms, touched %s, points %d, in the way %d %s, on ore %d, cells %d of them for a house %d %s, nearest ore %.0f m, crushable %s batches %d"%[title,world.get_meta("landmark","-"),ms,off,points,way.size(),way.keys().slice(0,3),ore.size(),cells.size(),build.size(),build.slice(0,3),near,kinds,world.scenery.get_child_count()])
	ok(title+": the layer leaves the map and its lots alone",off.is_empty() or off==["main.flushed"],str(off))
	ok(title+": nobody drives through the landmark, no ore under it",way.is_empty() and ore.is_empty(),"%d and %d"%[way.size(),ore.size()])
	ok(title+": no house can be asked for on its place",build.is_empty(),"%d cells"%build.size())
	await close()
# A tank is told to drive right into the landmark: from the nearest ground it can reach. How deep does it get?
func ram(title:String):
	open("bare")
	var f=sim.field
	var map=world.map
	var reach={}
	var edge=[]
	for t in sim.sides.size(): edge.append(f.node_near(hq(t).at+hq(t).get_meta("front")*12.))
	for n in edge: reach[n]=true
	while edge:
		var next=[]
		for n in edge: for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var q=n+d
			if reach.has(q) or not f.paths.is_in_boundsv(q) or f.paths.is_point_solid(q): continue
			reach[q]=true
			next.append(q)
		edge=next
	var low={}
	for q in Landmarks.stood:
		for s_ in q[0].get_surface_count(): for v in q[0].surface_get_arrays(s_)[Mesh.ARRAY_VERTEX]:
			var p:Vector3=q[1]*v
			var over=p.y-map.height_at(Vector2(p.x,p.z))
			if over<2.4 and over>.5: low[Vector2i(Vector2(p.x,p.z).round())]=snappedf(over,.1)
	var goals=[]
	for g in low:
		if f.space(Vector2(g))<1. or not reach.has(f.node_near(Vector2(g))): continue
		if goals.any(func(o): return Vector2(o).distance_to(g)<3.): continue
		goals.append(g)
	var deep=[]
	var worst=INF
	for g in goals.slice(0,8):
		var best=INF
		var from=Vector2.INF
		for n in reach:
			var d=(Vector2(n)*2.).distance_to(g)
			if d>9. and d<best and f.space(Vector2(n)*2.)>2.: 
				best=d
				from=Vector2(n)*2.
		if from==Vector2.INF: continue
		var u=sim.spawn_tank(0,["wasp","smoky",0,0],from,from.direction_to(g))
		if u==null: continue
		sim.orders.issue(0,[u],{"type":"move","point":Vector2(g)},false)
		var t=0.
		var close_=INF
		while t<16.:
			sim.step(.04)
			t+=.04
			var here=INF
			for q in low: here=minf(here,u.m.p.distance_to(Vector2(q)))
			close_=minf(close_,here)
		worst=minf(worst,close_)
		if close_<.7: deep.append("%s from %s height %.1f/%.1f, came to %.1f m of a point %.1f high"%[g,from.round(),map.height_at(Vector2(g)),map.height_at(from),close_,low[g]])
		sim.fight.damage(u.body,1e9,null)
		run(5.)
	print("  RAM %s %s goals %d tried %d, inside %d, nearest %.1f: %s"%[title,world.get_meta("landmark","-"),goals.size(),mini(8,goals.size()),deep.size(),worst,deep.slice(0,3)])
	ok(title+": a tank told to go into the landmark does not get into it",deep.is_empty(),"%d of %d"%[deep.size(),mini(8,goals.size())])
	await close()
# Harvesters dig at every deposit near the landmark: do they stand in it?
func dig(title:String):
	open("bare")
	var map=world.map
	var low={}
	for q in Landmarks.stood:
		for s_ in q[0].get_surface_count(): for v in q[0].surface_get_arrays(s_)[Mesh.ARRAY_VERTEX]:
			var p:Vector3=q[1]*v
			var over=p.y-map.height_at(Vector2(p.x,p.z))
			if over<2.4 and over>.5: low[Vector2i(Vector2(p.x,p.z).round())]=snappedf(over,.1)
	var bad=[]
	var asked=0
	var f=sim.field
	var reach={}
	var edge=[]
	for t in sim.sides.size(): edge.append(f.node_near(hq(t).at+hq(t).get_meta("front")*12.))
	for n in edge: reach[n]=true
	while edge:
		var next=[]
		for n in edge: for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var q=n+d
			if reach.has(q) or not f.paths.is_in_boundsv(q) or f.paths.is_point_solid(q): continue
			reach[q]=true
			next.append(q)
		edge=next
	for o in map.ores:
		var near=INF
		for q in low: near=minf(near,o.at.distance_to(Vector2(q)))
		if near>12.: continue
		asked+=1
		var list=[]
		for i in 3:
			# from ground that is joined to the headquarters
			var from=Vector2.INF
			var want:Vector2=o.at+Vector2.from_angle(i*TAU/3.+.4)*(o.r+7.)
			for n in reach: 
				var g=Vector2(n)*2.
				if sim.field.space(g)>2. and g.distance_to(o.at)>o.r+4. and g.distance_to(want)<from.distance_to(want): from=g
			var u=sim.spawn_worker(0,"harvester",from,Vector2.RIGHT)
			if u: list.append(u)
		sim.orders.issue(0,list,{"type":"gather","point":o.at},false)
		var close_=INF
		var loads=0.
		for i in 750:
			sim.step(.04)
			for u in list: for q in low: close_=minf(close_,u.m.p.distance_to(Vector2(q)))
		for u in list: loads+=u.job.load
		print("  DIG %s ore at %s radius %.1f, landmark %.1f m from its middle, harvesters came to %.1f m, loads %.0f"%[title,o.at.round(),o.r,near,close_,loads])
		if close_<1.: bad.append("%s %.1f"%[o.at.round(),close_])
		for u in list: sim.hurt(u,1e9)
		for u in list: if u.alive: sim.forget(u)
		run(2.)
	ok(title+": harvesters do not stand in the landmark",bad.is_empty() and asked>0,"%d deposits near, %s"%[asked,bad])
	await close()
func whole_places(crush):
	crush.cells.clear()
	for q in crush.list:
		q.xf=world.places[q.whole][q.i]
		q.at=Vector2(q.xf.origin.x,q.xf.origin.z)
	for n in crush.list.size():
		var c=Vector2i((crush.list[n].at/crush.CELL).floor())
		if not crush.cells.has(c): crush.cells[c]=[]
		crush.cells[c].append(n)
func fight(long:float,crush,lap:int)->Array:
	open("duel")
	Senses.headless(sim)
	for k in sim.sides.size(): Bot.join(sim,k,"medium",70+k)
	if crush:
		crush.set_process(false)
		Dressing.follow(world,sim)
		ok("match %d begins with everything whole"%lap,crush.list.all(func(q): return q.state==0 and not q.late),"%d things"%crush.list.size())
	var h=0
	var marks=[]
	var next=60.
	var us=0
	var top=0
	var calls=0
	while sim.clock<long:
		sim.step(.04)
		if crush:
			var t=Time.get_ticks_usec()
			crush._process(.04)
			t=Time.get_ticks_usec()-t
			us+=t
			top=maxi(top,t)
			calls+=1
		var row=[]
		for u in sim.units.values(): row.append([u.id,u.kind,u.pos(),u.hp()])
		h=hash([h,row,sim.rng.state,sim.fight.rng.state,sim.fleet.rng.state])
		if sim.clock>=next:
			next+=60.
			marks.append(h)
	if crush: print("  WR match %d: broken %d, waiting to be seen %d, crushing %.1f us a step, worst %d us, units %d"%[lap,crush.broken_total,crush.list.filter(func(q): return q.late).size(),us/float(calls),top,sim.units.size()])
	await close()
	return marks
func go():
	var a=OS.get_cmdline_user_args()[0].split(".")
	if a[0]=="maps":
		for i in range(1,a.size()):
			map_name=a[i]
			await stage()
			var before=state_of()
			var t=Time.get_ticks_msec()
			Dressing.clean(world)
			await Dressing.new().lay(world)
			t=Time.get_ticks_msec()-t
			var after=state_of()
			await cover(a[i],t,before.keys().filter(func(k): return before[k]!=after[k]),world.get_meta("crush"))
			world.queue_free()
			for j in 3: await process_frame
	elif a[0] in ["ram","dig"]:
		for i in range(1,a.size()):
			map_name=a[i]
			await stage()
			Dressing.clean(world)
			await Dressing.new().lay(world)
			await call(a[0],a[i])
			world.queue_free()
			for j in 3: await process_frame
	elif a[0]=="war":
		var got=[]
		var crush=null
		for with_ in [false,true]:
			map_name=a[1]
			await stage()
			crush=null
			if with_:
				await Dressing.new().lay(world)
				crush=world.get_meta("crush")
				whole_places(crush)
			got.append(await fight(float(a[2]),crush,1))
			if with_:
				var broken=crush.list.filter(func(q): return q.state==1).size()
				ok(a[1]+": something was run over",broken+crush.list.filter(func(q): return q.late).size()>0,str(broken))
				await fight(60.,crush,2)
			world.queue_free()
			for j in 3: await process_frame
		ok(a[1]+": the match is the same with the layer and without",got[0]==got[1] and got[0].size()>2,"%s %s"%[got[0].slice(-1),got[1].slice(-1)])
	else:
		map_name=a[1]
		await stage()
		var seen_={}
		for i in range(1,a.size()):
			if i>1: await world.change(a[i])
			Dressing.clean(world)
			await Dressing.new().lay(world)
			whole_places(world.get_meta("crush"))
			world.places.clear()
			await fight(20.,world.get_meta("crush"),1)
			for j in 4: await process_frame
			var m=OS.get_static_memory_usage()/1048576.
			print("  MEM %d %s %.1f MB objects %d nodes %d orphans %d"%[i,a[i],m,Performance.get_monitor(Performance.OBJECT_COUNT),get_node_count(),Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
			if not seen_.has(a[i]): seen_[a[i]]=[]
			seen_[a[i]].append(m)
		var grown=seen_.keys().filter(func(k): return seen_[k].size()>2 and seen_[k][-1]-seen_[k][-2]>6.)
		ok("the memory does not grow from lap to lap",grown.is_empty(),str(seen_))
	print("END PASS ",passed," BAD ",failed)
	quit()
