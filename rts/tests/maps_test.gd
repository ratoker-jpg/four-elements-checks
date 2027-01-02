extends "res://rts/tests/kit.gd"
# Every map as the game itself sees it: auto/run.ps1 check_maps [map[,map]|change|seeds|random]
# Without a name run.ps1 runs all the parts. The rules are those of tools/mapgen/check.py, asked here of the baked ground.
#   change: four maps one after another on the same stage, a match on each
#   seeds:  20 random maps for two and 20 for four through the check of the generator: how many are good and why not
#   random: a few of the good ones built by the game, to see that the generator does not flatter itself
const Maps=preload("res://rts/maps.gd")
const LANE=3.2
# The road between neighbours, in metres: 40 to 70 s of the Wasp the maps were drawn for (10.2 m/s on the road). The
# Wasp is faster since brief 289, the maps are the same: the ruler is their length, the seconds of today are told beside.
const ROAD_LOW=408.
const ROAD_HIGH=714.

func _initialize(): go.call_deferred()

func go():
	var parts=OS.get_cmdline_user_args()[0].split(",")
	for part in parts:
		match part:
			"change": await change()
			"seeds": seeds()
			"random": await random()
			_:
				await put_up(part)
				await rules(part)
				await woods_(part)
	print("END PASS ",passed," BAD ",failed)
	quit()

func put_up(title:String):
	if world==null:
		map_name=title
		await stage()
	else: await world.change(title)

func gate(team:int,far:=12.)->Vector2: return hq(team).at+hq(team).get_meta("front")*far
func long(line:PackedVector2Array)->float:
	var sum=0.
	for i in line.size()-1: sum+=line[i].distance_to(line[i+1])
	return sum
func meets(line:PackedVector2Array,to:Vector2,slack:=4.)->bool: return not line.is_empty() and line[-1].distance_to(to)<slack

# A map of bases (tools/mapgen/bases.py): one way leads out of the home and of the second base, the field begins at its foot. There is
# no endless deposit and one object in the middle; its own rules are in floors_test.gd.
func door(team:int)->Vector2:
	if not world.map.data.has("bases"): return gate(team)
	var second:Vector2=Vector2.ZERO
	for q in world.map.data.bases: if int(q.n)==2 and int(q.seat)==team: second=world.map.pt(q.at)
	var out=world.map.ramps.filter(func(r): return r.base==0.)
	out.sort_custom(func(x,y): return x.top.distance_to(second)<y.top.distance_to(second))
	return out[0].top+out[0].down*(out[0].long+6.)

func rules(title:String):
	open("bare")
	var land=world.map.data
	var seats=Maps.info(title).seats
	var n=sim.sides.size()
	ok(title+": a headquarters for every seat",n==int(seats) and sim.bases.all(func(b): return b!=null),"%d of %d"%[n-sim.bases.count(null),seats])
	# 1. two wide ways between any two bases
	var narrow=[]
	var times={}
	for a in n:
		for b in range(a+1,n):
			var w=two_ways(door(a),door(b))
			if w.size()<2: narrow.append("%d-%d"%[a,b])
			times[[a,b]]=w
	ok(title+": two ways for a column between all bases",narrow.is_empty(),str(times.values().map(func(w): return w.map(func(v): return int(v)))) if narrow.is_empty() else str(narrow))
	# 2. raw material and 3. the common deposit
	var share=[]
	for t in n: share.append(0.)
	var locked=[]
	var heart=[]             # of every seat: the ways to the endless ones, the nearest first
	for t in n: heart.append([])
	var gates=[]             # deposits that shut a short cut (brief 64)
	for d in works.deposits.list:
		var far=[]
		for t in n: far.append(way(t,d))
		var plug=land.ores.any(func(q): return q.get("plug",false) and world.map.pt(q.at).distance_to(d.at)<.2)
		if plug: gates.append(d)
		if far.min()>=10000.: locked.append("%s at %s"%[d.klass,str((d.at/4.).snappedf(.1))])
		elif d.endless:
			for t in n: heart[t].append(far[t])
		elif plug: continue
		else:
			# whoever has the shorter way owns it; nearly equal ways share, without a hard border
			var near=far.map(func(v): return maxf(0.,1.-(v/far.min()-1.)*5.))
			for t in n: share[t]+=d.full*near[t]/near.reduce(func(a,b): return a+b)
	ok(title+": every deposit can be reached",locked.is_empty(),str(locked))
	ok(title+": raw material shared within 3 %",share.max()-share.min()<=share.max()*.03,str(share.map(func(v): return int(v))))
	for h in heart: h.sort()
	var based:bool=land.has("bases")
	var same=heart[0].is_empty()==based
	for i in heart[0].size():
		var line=heart.map(func(h): return h[i])
		same=same and line.max()-line.min()<=line.max()*.03+3.
	ok(title+": the endless deposits are equally far for all",same,str(heart.map(func(h): return h.map(func(v): return int(v)))))
	# every deposit has a twin at each seat: the ways to them must be the same, or somebody meets a wall there
	var uneven=[]
	for d in works.deposits.list:
		if d.endless: continue
		var ways=[]
		for t in world.map.sym:
			for e in works.deposits.list:
				if e.at.distance_to(t*d.at)>.2: continue
				for side in n: if hq(side).at.distance_to(t*hq(0).at)<.2: ways.append(way(side,e))
		if ways.max()-ways.min()>ways.min()*.05+3.: uneven.append("%s at %s: %s"%[d.klass,str((d.at/4.).snappedf(.1)),str(ways.map(func(v): return int(v)))])
	ok(title+": the way to a deposit is the same from every seat",uneven.is_empty(),str(uneven.slice(0,3)))
	# the objects with buffs: two for two, four for four, on open ground, away from raw material, the same road from every base
	var pads=sim.objects.pads.map(func(q): return q.at)
	ok(title+": two objects on a map for two, four on a map for four",pads.size()==(1 if based else (2 if n==2 else 4)),str(pads.map(func(p): return (p/4.).snappedf(.5))))
	var tight=pads.filter(func(p): return sim.field.space(p)<5. or works.deposits.list.any(func(d): return d.at.distance_to(p)<d.r+9.))
	ok(title+": every object has room around it",tight.is_empty(),str(tight.map(func(p): return (p/4.).snappedf(.5))))
	var roads=[]
	for t in n:
		var row=pads.map(func(p):
			var from=gate(t,10.)
			var line=sim.field.route(from,p)
			return long(line) if meets(line,p,6.) else INF)
		row.sort()
		roads.append(row)
	var off=[]
	for k in pads.size():
		var col=roads.map(func(row): return row[k])
		if INF in col or col.max()-col.min()>col.min()*.06+3.: off.append(col.map(func(v): return int(minf(v,9999.))))
	ok(title+": the road to the objects is the same from every base",not pads.is_empty() and off.is_empty(),str(roads.map(func(row): return row.map(func(v): return int(minf(v,9999.))))))
	if not based: outposts(title)
	ok(title+": the map bears a name the engine cannot give away",String(world.scenery.name)=="scenery" and not world.scenery.get_children().any(func(n): return String(n.name).begins_with("@")),world.scenery.name)
	landmark(title)
	if gates: short_cuts(title,gates)
	# 4. room for eight buildings
	var room=[]
	for t in n:
		var got=0
		var made=[]
		rich(t,5000.,500.)
		for i in 8:
			var type=["powerplant","separator","factory","powerplant","separator","powerplant","factory","powerplant"][i]
			var c=cell(type,t)
			if c.x==-999: break
			made.append(put(t,type,c))
			got+=1
			if t==0 and got==4: heights(title,made)
		room.append(got)
		for u in made: sim.hurt(u,1e9)
	ok(title+": room for eight buildings at every base",room.min()>=8,str(room))
	await close()
	# 5. a squad drives from every base to every other and to the middle; builders put up the first four buildings
	open("bare")
	drives(title)
	await close()
	open("bare")
	into(title)
	await close()
	open("duel")
	builds(title)
	await close()

# The one thing the map is known by (rts/dressing/landmarks.gd) is only a picture, so it has to stand where nobody drives: every corner
# of it up to 3 m over the ground against all the nodes a machine can come to, those behind trees too.
func landmark(title:String):
	const Landmarks=preload("res://rts/dressing/landmarks.gd")
	if not Landmarks.PLACES.has(title): return
	var f=sim.field
	var reach={}
	f.flip()
	var edge=[]
	for t in sim.sides.size(): edge.append(f.node_near(gate(t)))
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
	var hands=preload("res://rts/dressing/dressing.gd").new()
	hands.main=world
	hands.map=world.map
	hands.lot.seed=1
	Landmarks.lay(hands,title)
	world.batches.clear()
	var hit={}
	for q in Landmarks.stood:
		for v in q[0].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p:Vector3=q[1]*v
			var g=Vector2(p.x,p.z)
			var over=p.y-world.map.height_at(g)
			if over>3. or over<.15: continue
			var n=f.node_near(g)
			if reach.has(n) and g.distance_to(Vector2(n)*2.)<1.45: hit[n*2]=true
	ok(title+": nobody drives through the landmark",hit.is_empty() and not Landmarks.stood.is_empty(),"%s, %d nodes in the way %s"%[Landmarks.PLACES[title][0],hit.size(),str(hit.keys().slice(0,4))])

# The nodes are two metres apart and a tank goes on between them, up to where it was sent: so a live one is told to drive right into the
# landmark, from the nearest ground it can start on, to every side where the way seems open (finding 55 of session 98: the root of the stump
# on the Thicket). A rule by points alone cries wolf on 22 maps.
func into(title:String):
	const Landmarks=preload("res://rts/dressing/landmarks.gd")
	if not Landmarks.PLACES.has(title): return
	var f=sim.field
	var reach={}
	var edge=[]
	for t in sim.sides.size(): edge.append(f.node_near(gate(t)))
	for n in edge: reach[n]=true
	while edge:
		var next=[]
		for n in edge: for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var q=n+d
			if reach.has(q) or not f.paths.is_in_boundsv(q) or f.paths.is_point_solid(q): continue
			reach[q]=true
			next.append(q)
		edge=next
	var low={}               # what a hull would run into: from half a metre up to the top of a turret
	for q in Landmarks.stood: for v in q[0].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p:Vector3=q[1]*v
		var over=p.y-world.map.height_at(Vector2(p.x,p.z))
		if over>.5 and over<2.4: low[Vector2i(Vector2(p.x,p.z).round())]=over
	var goals=[]
	for g in low: if f.space(Vector2(g))>=1. and reach.has(f.node_near(Vector2(g))) and not goals.any(func(o): return Vector2(o).distance_to(g)<3.): goals.append(g)
	var inside=[]
	var nearest=INF
	var tried=0
	for g in goals:
		var from=Vector2.INF
		for n in reach:
			var at=Vector2(n)*2.
			if at.distance_to(g)>9. and at.distance_to(g)<from.distance_to(g) and f.space(at)>2.: from=at
		if from==Vector2.INF: continue
		var u=sim.spawn_tank(0,["wasp","smoky",0,0],from,from.direction_to(g))
		if u==null: continue
		tried+=1
		sim.orders.issue(0,[u],{"type":"move","point":Vector2(g)},false)
		var near=INF
		for i in int(16./DT):
			sim.step(DT)
			for q in low: near=minf(near,u.m.p.distance_to(Vector2(q)))
		nearest=minf(nearest,near)
		if near<.7: inside.append("%s, a point %.1f high at %.1f m"%[g,low[g],near])
		sim.fight.damage(u.body,1e9,null)
		run(5.)
	ok(title+": a tank sent into the landmark does not get into it",inside.is_empty() and tried==goals.size(),"%d of %d sent, the nearest came to %.1f m %s"%[tried,goals.size(),nearest,str(inside.slice(0,3))])

# As deposits.gd measures it, but from ten metres before the gate and not nine: nine lies exactly between two nodes of the
# path grid and is rounded north for one seat and south for another.
func way(team:int,d)->float:
	var from:Vector2=gate(team,10.)
	var to:Vector2=d.at+d.at.direction_to(works.deposits.open_side(d,from))*(d.r+2.2)
	var line=sim.field.route(from,to)
	if line.is_empty() or line[-1].distance_to(to)>d.r+7.: return 10000.+from.distance_to(d.at)
	return long(line)

# Where the ore of the base runs out: a rich deposit of its own for every side, equally far, no rival near it, and a place
# for an outpost beside it that the game itself accepts, gate and backing harvester included.
const FAR=60.            # nearer is the ore of the base, as rts/bot/posts.gd counts
const FAR_ROAD=170.
const FAR_STOCK=2500.
func outposts(title:String):
	var n=sim.sides.size()
	var found=[]
	for t in n:
		purse(t).tier=2
		var best={}
		for d in works.deposits.list:
			if d.endless or d.full<FAR_STOCK or d.at.distance_to(hq(t).at)<FAR: continue
			if world.map.data.ores.any(func(q): return q.get("plug",false) and world.map.pt(q.at).distance_to(d.at)<.2): continue
			var mine=way(t,d)
			if mine>FAR_ROAD: continue
			if range(n).any(func(e): return e!=t and (way(e,d)<mine*1.2 or hq(e).at.distance_to(d.at)<70.)): continue
			if best.has(d.klass) and best[d.klass][0]<=mine: continue
			var c=cell("outpost",t,d.at+d.at.direction_to(hq(t).at)*(d.r+9.))
			if c.x==-999 or works.build.centre(c).distance_to(d.at)>d.r+20.: continue
			best[d.klass]=[mine,d.full]
		found.append(best)
	var both=found[0].keys().filter(func(k): return found.all(func(b): return b.has(k)))
	both.sort_custom(func(a,b): return found[0][a][0]<found[0][b][0])
	var ways=found.map(func(b): return b[both[0]][0]) if both else [0.]
	ok(title+": every base has its far deposit with a place for an outpost, equally far",not both.is_empty() and ways.max()-ways.min()<=ways.min()*.05+3.,
		"%s of %d, %s m"%[both[0],int(found[0][both[0]][1]),str(ways.map(func(v): return int(v)))] if both else str(found))

# The first four buildings and the headquarters of side 0 against a railgun of the first level on any height it can drive to
# that is not the table of the base itself.
func heights(title:String,houses:Array):
	var map=world.map
	var levels=map.data.levels
	var size=levels.size()
	var at=func(p:Vector2)->Vector2i: return Vector2i(((p-map.org)/4.).floor())
	var up=func(c:Vector2i)->bool: return c.x>=0 and c.y>=0 and c.x<size and c.y<size and levels[c.y][c.x]>="1"
	var own={}
	var next=[at.call(hq().at)]
	while next:
		var c=next.pop_back()
		if own.has(c) or not up.call(c): continue
		own[c]=true
		for v in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]: next.append(c+v)
	var gun=sim.make_tank(0,["wasp","railgun",0,0])
	var reach:float=gun.weapon_range
	gun.queue_free()
	var hit={}
	var near=INF
	for x in range(-30,31): for y in range(-30,31):
		var p=(hq().at*.5).round()*2.+Vector2(x,y)*2.
		var c=at.call(p)
		if not up.call(c) or own.has(c) or sim.field.space(p)<1.35: continue
		if p.distance_to(hq().at)>75. or not meets(sim.field.route(gate(0),p),p): continue
		near=minf(near,p.distance_to(hq().at))
		var eye=Vector3(p.x,map.ground(p)+2.2,p.y)
		for u in [hq()]+houses:
			var half=Vector2.ONE*u.half
			var q=p.clamp(u.at-half,u.at+half)
			if p.distance_to(q)>reach: continue
			var aim=q.move_toward(u.at,.6)
			var stop=sim.field.blocked(eye,Vector3(aim.x,map.ground(u.at)+2.,aim.y))
			if stop.is_finite() and Vector2(stop.x,stop.z).distance_to(aim)>1.6: continue
			hit[u.kind]=minf(hit.get(u.kind,INF),p.distance_to(q))
	ok(title+": no height lets a T1 railgun shoot at the headquarters and the first four houses",hit.is_empty(),"nearest height %s, in reach %s"%["%d m"%int(near) if near<INF else "none",str(hit)])

# What one tank on the road sees through the trees, against the same tank without them; and the way along the glades once
# every tree beside a road was felled and has grown again.
const Senses=preload("res://rts/senses.gd")
const SEES=.45           # share of its circle at least, on the average of the roads
func woods_(title:String):
	open("bare")
	var eyes_=Senses.headless(sim)
	var vision=eyes_.vision
	var count=func(tall:int,p:Vector2)->int:
		# tall below zero: no eyes at all, what is left is the ground round the headquarters, seen always
		var list=PackedVector4Array([Vector4(p.x,p.y,sim.day.cells_of("tank")*LandMap.CELL,world.map.ground(p))] if tall>=0 else [])
		vision.set_sources(0,list,PackedByteArray([tall] if tall>=0 else []))
		vision.refresh()
		var got=0
		for word in vision.sides[0].visible:
			var v:int=word
			while v!=0:
				v&=v-1
				got+=1
		return got
	for t in range(1,sim.sides.size()): vision.set_sources(t,PackedVector4Array(),PackedByteArray())
	var always=count.call(-1,Vector2.ZERO)
	var parts=[]
	for r in world.map.roads:
		for i in range(6,r.line.size()-6,24):
			var p:Vector2=r.line[i]
			if sim.field.space(p)<2.: continue
			if p.distance_to(hq().at)<60.: continue
			var open_=count.call(1,p)-always
			if open_>0: parts.append((count.call(0,p)-always)/float(open_))
	parts.sort()
	var mean=parts.reduce(func(a,b): return a+b,0.)/maxi(1,parts.size())
	ok(title+": the woods do not blind a tank on the road",mean>=SEES,"sees %d %% of its circle, the worst tenth %d %%, %d places"%[roundi(mean*100.),roundi(parts[parts.size()/10]*100.) if parts else 0,parts.size()])
	await close()
	open("duel")
	var w=sim.woods
	drawn_woods(title,w)
	var before=two_ways(door(0),door(1))
	var near={}
	for r in world.map.roads: for p in r.line: for i in w.around(w.tree_cells,p,9.): near[i]=true
	for i in near: w.fell(i,Vector2.RIGHT)
	run(1.)
	for i in near: w.list[i].back=sim.clock+.5
	run(12.,func(): return w.lying.is_empty() and works.blocks.jobs.is_empty())
	run(3.)
	var after=two_ways(door(0),door(1))
	ok(title+": the glades stay open for a column after the wood has grown again",w.lying.is_empty() and before.size()==2 and after.size()==2,"%d trees, ways %s then %s, still lying %d"%[near.size(),str(before.map(func(v): return int(v))),str(after.map(func(v): return int(v))),w.lying.size()])
	await close()

# The map in the corner shows the trees of this match and not those the objects had taken away (woods.gd, clear).
func drawn_woods(title:String,w):
	const MapImage=preload("res://rts/ui/map_image.gd")
	var im:Image=MapImage.of(world.map).get_image()
	var count=[0,0,0,0]          # standing, of them drawn; taken away, of them still drawn
	for t in w.list:
		var at=Vector2i((t.at-world.map.org).floor())
		if not Rect2i(Vector2i.ZERO,Vector2i(im.get_width(),im.get_height())).has_point(at): continue
		var p:Vector2=world.map.org+Vector2(at)+Vector2.ONE*.5
		var stands:bool=t.state==w.STANDS
		if not stands and w.around(w.tree_cells,p,3.).any(func(j): return w.stands(j) and p.distance_to(w.list[j].at)<w.list[j].r): continue
		var c=im.get_pixelv(at)
		var wood:bool=absf(c.r-MapImage.WOOD.r)+absf(c.g-MapImage.WOOD.g)+absf(c.b-MapImage.WOOD.b)<.02
		count[0 if stands else 2]+=1
		if wood: count[1 if stands else 3]+=1
	ok(title+": the small map shows the trees that stand and none of those taken away",count[1]>=count[0]*.9 and count[3]==0,"standing %d, drawn %d; taken away %d, still drawn %d"%count)

# A gate of crystal: shut while it stands, a shorter way once it is dug out, and the path search knows it at once.
func short_cuts(title:String,gates:Array):
	var out=[]
	for d in gates:
		var best=[0.,INF]
		var ends=[]
		for v in [Vector2(26,0),Vector2(0,26)]:
			var line=sim.field.route(sim.field.settle(d.at-v,2.),sim.field.settle(d.at+v,2.))
			ends.append([sim.field.settle(d.at-v,2.),sim.field.settle(d.at+v,2.),long(line) if meets(line,sim.field.settle(d.at+v,2.)) else INF])
		works.deposits.take(d,1e9)
		run(3.)                    # the ground opens piece by piece, a little every step
		for e in ends:
			var line=sim.field.route(e[0],e[1])
			if meets(line,e[1]) and long(line)<e[0].distance_to(e[1])*2. and e[2]-long(line)>best[0]-best[1]: best=[e[2],long(line)]
		out.append(best)
	ok(title+": every gate of crystal is a short cut and never the only way",out.all(func(b): return b[0]<INF and b[0]-b[1]>20.),str(out.map(func(b): return "%d -> %d m"%[int(b[0]) if b[0]<INF else -1,int(b[1]) if b[1]<INF else -1])))

# Two routes that share nothing outside the bases, wide enough for two abreast.
func two_ways(a:Vector2,b:Vector2)->Array:
	var f=sim.field
	var net=AStarGrid2D.new()
	net.region=f.paths.region
	net.cell_size=f.paths.cell_size
	net.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	net.update()
	var shut={}
	for x in range(-f.span,f.span+1):
		for y in range(-f.span,f.span+1):
			var c=Vector2i(x,y)
			if f.space(Vector2(c)*2.)<LANE:
				net.set_point_solid(c)
				shut[c]=true
	var dice=RandomNumberGenerator.new()
	dice.seed=5
	var hills=FastNoiseLite.new()
	hills.frequency=.02
	var start=open_node(net,a)
	var end=open_node(net,b)
	var least=[]
	for turn in 36:
		if turn>0:
			hills.seed=turn
			for x in range(-f.span,f.span+1):
				for y in range(-f.span,f.span+1): net.set_point_weight_scale(Vector2i(x,y),exp(hills.get_noise_2d(x*2.,y*2.)*2.6)+.2)
		var one=net.get_point_path(start,end)
		if one.is_empty(): return []
		if turn==0: least=[long(one)]
		var closed=[]
		for p in one:
			if p.distance_to(a)<34. or p.distance_to(b)<34.: continue
			var c=Vector2i((p*.5).round())
			for x in range(-3,4):
				for y in range(-3,4):
					var k=c+Vector2i(x,y)
					if x*x+y*y<=12 and net.is_in_boundsv(k) and not net.is_point_solid(k):
						net.set_point_solid(k)
						closed.append(k)
		var two=net.get_point_path(start,end)
		for k in closed: net.set_point_solid(k,false)
		if not two.is_empty(): return [long(one),long(two)]
	return least
func open_node(net,p:Vector2)->Vector2i:
	var best=INF
	var pick=Vector2i.ZERO
	var c=Vector2i((p*.5).round())
	for x in range(-7,8):
		for y in range(-7,8):
			var k=c+Vector2i(x,y)
			if net.is_in_boundsv(k) and not net.is_point_solid(k) and Vector2(x,y).length()<best:
				best=Vector2(x,y).length()
				pick=k
	return pick

# Four machines of each kind of width go round all the bases; one Wasp alone shows the time on the road.
func drives(title:String):
	var n=sim.sides.size()
	var squads=[]
	for t in n:
		var front:Vector2=hq(t).get_meta("front")
		var side=Vector2(-front.y,front.x)
		var units=[]
		for i in 4: units.append(sim.spawn_tank(0,[["wasp","smoky",0,0],["hunter","smoky",0,0],["titan","smoky",0,0],["mammoth","smoky",0,0]][i],gate(t,15.)+side*(i*5.-7.5),front))
		squads.append(units)
	var stuck=[0.,""]
	var still={}
	var late=[]
	var stops=[]
	for k in range(1,n): stops.append(func(t): return gate((t+k)%n,15.))
	stops.append(func(t): return world.map.images(sim.field.settle(Vector2(13,13),3.))[t%world.map.sym.size()])
	for goal in stops:
		for t in n: issue(squads[t],{"type":"move","point":sim.field.settle(goal.call(t),3.)})
		var spent=run(170.,func(): return squads.all(func(q): return q.all(func(u): return u.idle())),func(dt):
			for q in squads:
				for u in q:
					var m=u.m
					still[u.id]=still.get(u.id,0.)+dt if not m.arrived and not m.pinned and m.v.length()<.3 and absf(m.spin)<.1 else 0.
					if still[u.id]>stuck[0]: stuck=[still[u.id],"%s at %s"%[u.body.hull_type,str(m.p.round())]])
		for t in n: for u in squads[t]:
			if not u.idle() or u.pos().distance_to(goal.call(t))>22.: late.append("%s of base %d at %s"%[u.body.hull_type,t,str(u.pos().round())])
		if spent>=170.: late.append("out of time")
	ok(title+": squads reach every base and the middle",late.is_empty(),str(late.slice(0,4)))
	ok(title+": nobody stands on the way longer than 10 s",stuck[0]<=10.,"%.1f s %s"%stuck)
	for q in squads: for u in q: sim.fight.remove(u.c) if sim.fight.has_method("remove") else u.body.hide()
	# the road between neighbours, driven by one Wasp each
	if n<4: return
	var wasps=[]
	var plan=[]
	for a in n:
		for b in n:
			var pa:Vector2=hq(a).at
			var pb:Vector2=hq(b).at
			if a==b or pa.x*pb.x<0. and pa.y*pb.y<0.: continue
			if world.map.data.modes==["2x2"] and pa.x*pb.x>0.: continue      # allies live next door on purpose
			if b>a: plan.append([a,b])
	var clock=[]
	for q in plan:
		var line=sim.field.route(gate(q[0]),gate(q[1]))
		clock.append(long(line))
	var top:float=Tank.cfg.hulls.wasp["0"].maxSpeed
	ok(title+": neighbours 408 to 714 m of road apart",clock.min()>=ROAD_LOW-5. and clock.max()<=ROAD_HIGH,"%s m, a Wasp M0 now %s s"%[clock.map(func(v): return roundi(v)),clock.map(func(v): return roundi(v/top))])

func builds(title:String):
	var n=sim.sides.size()
	var want=["powerplant","separator","factory","powerplant"]
	var bad=[]
	var next=[]
	for t in n:
		rich(t,1000.,100.)
		next.append(0)
	var up=func(t): return sim.units_of(t).filter(func(u): return u.building() and u.kind!="hq" and u.progress>=1.).size()
	# one after another: a factory needs the energy of the plant before it
	var spent=run(260.,func(): return range(n).all(func(t): return up.call(t)>=4),func(_dt):
		for t in n:
			if next[t]>=4 or up.call(t)<next[t]: continue
			var c=cell(want[next[t]],t)
			if c.x==-999 or issue(of("builder",t),{"type":"build","what":want[next[t]],"cell":c},false,t).done.is_empty(): bad.append("%s of side %d has no place"%[want[next[t]],t])
			next[t]+=1)
	for t in n:
		var got=sim.units_of(t).filter(func(u): return u.building() and u.kind!="hq" and u.progress>=1.).size()
		if got<4: bad.append("side %d has %d of 4"%[t,got])
	ok(title+": the first four buildings stand at every base",bad.is_empty(),"%.0f s %s"%[spent,str(bad)])

func change():
	var seen=[]
	for title in ["duel","crater","canyon","duel"]:
		var t=Time.get_ticks_msec()
		await put_up(title)
		var ms=Time.get_ticks_msec()-t
		open("duel")
		run(6.)
		seen.append([title,sim.sides.size(),sim.units.size(),world.map.cells.x,ms])
		await close()
	ok("maps change without a restart, each with its own seats and size",seen.map(func(q): return q[1])==[2,4,2,2] and seen.map(func(q): return q[3])==[56,90,60,56] and seen[0].slice(0,4)==seen[3].slice(0,4),str(seen))
	ok("nothing of the old maps is left on the stage",world.works.size()==world.map.data.buildings.size() and world.map.ores.size()==world.map.data.ores.size(),"houses %d, deposits %d"%[world.works.size(),world.map.ores.size()])

func python(args:Array)->String:
	var out=[]
	OS.execute("python",["-B","-X","utf8","-c","import os,sys;os.chdir(sys.argv[1]);sys.path.insert(0,'.');from tools.mapgen.__main__ import main;main(sys.argv[2:])",ProjectSettings.globalize_path("res://")]+args,out,true)
	return "\n".join(out)
func seeds():
	for seats in [2,4]:
		var text=python(["seeds",str(seats),"20"])
		var last=""
		for line in text.split("\n"):
			if line.begins_with("SEED") and "refused" in line: print("  ",line.strip_edges())
			if line.begins_with("SHARE"): last=line.strip_edges()
		var good=int(last.get_slice(" ",1)) if last else 0
		ok("random maps for %d: the generator works and refuses the bad ones"%seats,good>=8,last if last else text.right(300))
	var text=python(["spoil"])
	for line in text.split("\n"): if line.begins_with("SPOIL"): print("  ",line.strip_edges())
	ok("maps broken on purpose are all refused","MISSED 0" in text and text.count("SPOIL")==9,"" if "MISSED 0" in text else text.right(300))
func random():
	var folder=OS.get_environment("RTS_RUN_DIR")+"/seeds"
	for seats in [2,4]:
		var good=[]
		for line in python(["seeds",str(seats),"6","2000",folder]).split("\n"):
			if line.begins_with("SEED") and " ok" in line: good.append(line.get_slice(" ",1)+"_"+line.get_slice(" ",2))
		for title in good.slice(0,2):
			var file=folder+"/"+title+".json"
			if world==null:
				map_name=file
				await stage()
			else: await world.change(file)
			open("bare")
			var n=sim.sides.size()
			var narrow=0
			for a in n: for b in range(a+1,n): if two_ways(gate(a),gate(b)).size()<2: narrow+=1
			var far=works.deposits.list.map(func(d): return range(n).map(func(t): return way(t,d)).min())
			ok("random %s built by the game: two ways everywhere, nothing locked"%title,narrow==0 and far.max()<10000.,"pairs with one way %d, locked %d"%[narrow,far.filter(func(v): return v>=10000.).size()])
			await close()
