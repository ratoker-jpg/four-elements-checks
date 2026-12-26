extends "res://rts/tests/kit.gd"
# Trees and bushes of brief 62: auto/run.ps1 check_trees [fall|grow|site|bush|ram|shot|repeat, by commas]
var woods
var events=[]

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var parts=str(args[0]).split(",") if args.size()>0 and args[0]!="" else ["fall","grow","site","bush","ram","shot","repeat"]
	await stage()
	for p in parts:
		if not has_method(p+"_"):
			print("BAD no part ",p)
			failed+=1
			continue
		await call(p+"_")
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin(kind:="bare"):
	open(kind)
	woods=sim.woods
	events.clear()
	woods.changed.connect(func(at,r,stands): events.append([at,r,stands]))
# A living tree on open ground away from the headquarters; its few neighbours are taken away for good.
func lonely()->int:
	for i in woods.list.size():
		var t=woods.list[i]
		if t.kind>=woods.DRY or sim.bases.any(func(b): return b.at.distance_to(t.at)<26.): continue
		if sim.field.bare[sim.works.blocks.node_index(t.at)]<4.: continue
		var close_=t.near.filter(func(j): return woods.list[j].at.distance_to(t.at)<6.5)
		if close_.size()>3: continue
		for j in close_:
			woods.fell(j,Vector2.RIGHT)
			woods.list[j].back=1e9
		run(1.)
		events.clear()
		return i
	ok("a tree on open ground is found",false)
	return 0
func room_at(p:Vector2)->float: return sim.field.room[sim.works.blocks.node_index(p)]

func fall_():
	begin()
	print("  trees ",woods.list.size()," bushes ",woods.bushes.size())
	ok("trees of the map are known",woods.list.size()>300 and woods.bushes.size()>20)
	var i=lonely()
	var t=woods.list[i]
	var space=sim.field.space(t.at)
	ok("a standing tree shuts its place",space<.2 and world.map.solid[world.map.nearest(t.at)]==2,"clearance %.2f"%space)
	var near=t.at+Vector2(3.,0.)
	var foe=sim.spawn_tank(0,["wasp","smoky",0,0],near,Vector2.LEFT)
	woods.blow(i,100.,foe.pos())
	ok("a wounded tree stands",woods.stands(i))
	woods.blow(i,60.,foe.pos())
	ok("the last blow fells it",not woods.stands(i))
	ok("it falls away from the blow",t.way.dot(foe.pos().direction_to(t.at))>.99)
	ok("one event, the place is open",events.size()==1 and events[0][0]==t.at and not events[0][2])
	ok("one may build there at once",world.map.solid[world.map.nearest(t.at)]==0)
	run(.4)
	ok("one may drive there",sim.field.space(t.at)>2.,"clearance %.2f"%sim.field.space(t.at))
	ok("the path grid knows",not sim.field.paths.is_point_solid(Vector2i((t.at*.5).round())))
	issue([foe],{"type":"move","point":t.at})
	run(8.,func(): return foe.idle())
	ok("a light tank stands where the tree was",foe.pos().distance_to(t.at)<2.)
	await close()

func grow_():
	begin()
	var fresh=sim.field.room.duplicate()
	var i=lonely()
	var t=woods.list[i]
	var before:PackedFloat32Array=sim.field.room.duplicate()
	woods.fell(i,Vector2.RIGHT)
	run(.4)
	var u=sim.spawn_tank(0,["wasp","smoky",0,0],t.at,Vector2.LEFT)
	run(1.)
	var opened=sim.field.room.duplicate()
	t.back=sim.clock+float(woods.cfg.grow)+1.      # the test does not wait five minutes
	run(float(woods.cfg.grow)+6.)
	ok("it does not grow under a tank",not woods.stands(i))
	sim.fall(u)
	run(float(woods.cfg.grow)*.5+6.,func(): return t.state==woods.GROWS)
	ok("then a young one is seen",t.state==woods.GROWS)
	run(2.)
	ok("and the way is still open",sim.field.space(t.at)>2.)
	run(40.,func(): return woods.stands(i))
	run(.5)
	ok("it stands again and shuts the place",woods.stands(i) and room_at(t.at)==0. and world.map.solid[world.map.nearest(t.at)]==2)
	ok("the second event",events.size()==2 and events[1][2])
	var worst=0.
	var now:PackedFloat32Array=sim.field.room
	for k in now.size(): if before[k]<5.: worst=maxf(worst,absf(now[k]-before[k]))
	ok("the ground is what it was",worst<.45,"differs by %.2f m at most"%worst)
	# a full circle once more gives exactly the same
	woods.fell(i,Vector2.RIGHT)
	run(.4)
	ok("a second fall opens the same ground",opened==sim.field.room)
	ok("the time to grow is 300 s",absf(t.back-t.since-300.)<.01)
	await close()
	begin()
	ok("the next match has every tree",range(woods.list.size()).all(func(j): return woods.stands(j)) and sim.field.room==fresh)
	await close()

func site_():
	begin()
	rich(0,5000.,500.)
	# a place for a separator that only trees forbid
	var c=Vector2i(-999,-999)
	var hit=[]
	var build=works.build
	for i in woods.list.size():
		var q=build.cell_of(woods.list[i].at)
		var why=build.ground_reason(build.rect_at(build.centre(q),4.))
		if why!="Мешают деревья": continue
		var r:Rect2=build.rect_at(build.centre(q),4.)
		var inside=range(woods.list.size()).filter(func(j): return r.grow(1.6).has_point(woods.list[j].at))
		if inside.size()>5: continue
		c=q
		hit=inside
		for j in inside: woods.fell(j,Vector2.RIGHT)
		run(1.)
		if build.ground_reason(r)=="": break
		c=Vector2i(-999,-999)
	ok("the ground refuses because of trees and takes the building when they are down",c.x!=-999,"%d trees felled"%hit.size())
	if c.x!=-999:
		var u=put(0,"powerplant",c,0.)
		for j in hit: woods.list[j].back=sim.clock+15.
		run(24.)
		ok("nothing grows through the building",hit.all(func(j): return not build.rect_at(u.at,u.half).grow(.9).has_point(woods.list[j].at) or not woods.stands(j)))
		works.demolish(u)
		run(50.,func(): return hit.all(func(j): return woods.stands(j)))
		ok("without it the wood returns",hit.all(func(j): return woods.stands(j)))
	await close()

func bush_():
	begin()
	var pick=-1
	for i in woods.bushes.size():
		var p=woods.bushes[i].at
		if sim.field.space(p)>2.2 and sim.field.straight(p-Vector2(5,0),p+Vector2(5,0),1.6): pick=i
	ok("a bush stands in the open",pick>=0)
	if pick>=0:
		var b=woods.bushes[pick]
		var before=sim.field.room.duplicate()
		var u=sim.spawn_tank(0,["wasp","smoky",0,0],b.at-Vector2(5,0),Vector2.RIGHT)
		issue([u],{"type":"move","point":b.at+Vector2(4.5,0)})
		run(6.,func(): return b.back>0.)
		ok("a light tank crushes it on the way",b.back>0.)
		run(6.,func(): return u.idle())
		ok("and goes on",u.pos().distance_to(b.at+Vector2(4.5,0))<2.2)
		ok("the way was never shut",before==sim.field.room)
		b.back=sim.clock+1.
		run(2.)
		ok("it is back in its time",b.back==0.)
		rich(0,5000.,500.)
		var site=null
		for i in woods.bushes.size():
			var c=works.build.cell_of(woods.bushes[i].at)
			if site==null and works.build.ground_reason(works.build.rect_at(works.build.centre(c),4.))=="" and works.build.rect_at(works.build.centre(c),4.).has_point(woods.bushes[i].at): site=[i,c]
		ok("a bush on a building plot",site!=null)
		if site:
			put(0,"powerplant",site[1],0.)
			woods.bushes[site[0]].back=minf(woods.bushes[site[0]].back,sim.clock+1.)
			run(3.)
			ok("it goes down under a building and stays down",woods.bushes[site[0]].back>0.)
	await close()

# Two places with a belt of trees between them where the way round is long.
func behind(i:int)->Array:
	for a in 12:
		var d=Vector2.from_angle(a*TAU/12.)
		var from=sim.field.settle(woods.list[i].at-d*7.,1.6)
		var to=sim.field.settle(woods.list[i].at+d*7.,1.6)
		if from.distance_to(to)<9. or from.distance_to(to)>20.: continue
		sim.field.flip()
		var free_=sim.field.straight(from,to,1.6)
		sim.field.flip()
		if not free_ or sim.field.straight(from,to,1.4): continue
		var line=sim.field.route(from,to)
		var long=0.
		for k in line.size()-1: long+=line[k].distance_to(line[k+1])
		if long>from.distance_to(to)*2.4: return [from,to]
	return []

func ram_():
	begin()
	var pair=[]
	for i in range(0,woods.list.size(),3):
		pair=behind(i)
		if pair: break
	ok("a belt of trees with a long way round",not pair.is_empty(),str(pair))
	if pair:
		var times={}
		for hull in ["wasp","hunter","viking","dictator","titan","mammoth"]:
			var was=woods.felled
			var u=sim.spawn_tank(0,[hull,"smoky",0,0],pair[0],pair[0].direction_to(pair[1]))
			issue([u],{"type":"move","point":pair[1]})
			var t=run(60.,func(): return u.idle())
			var n=woods.felled-was
			times[hull]="%.1f s, %d trees"%[t,n]
			var there=u.pos().distance_to(pair[1])<2.6
			if hull in ["wasp","hunter","viking"]: ok(hull+" goes round, the wood stands",there and n==0,times[hull])
			else: ok(hull+" goes through",there and n>0,times[hull])
			sim.fall(u)
			for j in woods.lying: woods.list[j].back=sim.clock+float(woods.cfg.grow)+.5
			run(22.,func(): return woods.lying.is_empty())
	# a light one uses the gap a heavy one has made
	if pair:
		var u=sim.spawn_tank(0,["mammoth","smoky",0,0],pair[0],pair[0].direction_to(pair[1]))
		issue([u],{"type":"move","point":pair[1]})
		run(60.,func(): return u.idle())
		sim.fall(u)
		run(.5)
		var w=sim.spawn_tank(0,["wasp","smoky",0,0],pair[0],pair[0].direction_to(pair[1]))
		var line=sim.field.route(pair[0],pair[1])
		var long=0.
		for k in line.size()-1: long+=line[k].distance_to(line[k+1])
		ok("the new gap is the way for all",long<pair[0].distance_to(pair[1])*1.8,"%.0f m by path, %.0f m straight"%[long,pair[0].distance_to(pair[1])])
		issue([w],{"type":"move","point":pair[1]})
		var t=run(30.,func(): return w.idle())
		ok("a light tank takes it",w.pos().distance_to(pair[1])<2.6,"%.1f s"%t)
	await close()

func shot_():
	begin()
	var i=lonely()
	var t=woods.list[i]
	var p=sim.field.settle(t.at+Vector2(7.,0.),1.6)
	var all=[]
	for gun in ["smoky","railgun","thunder","flamethrower","vulcan","twins"]:
		if not woods.stands(i):
			t.back=sim.clock+float(woods.cfg.grow)+.5
			run(30.,func(): return woods.stands(i))
		var u=sim.spawn_tank(0,["hunter",gun,1,1],p,p.direction_to(t.at))
		var r=issue([u],{"type":"fell","point":t.at})
		var s=run(40.,func(): return not woods.stands(i))
		all.append("%s %.1f s"%[gun,s])
		if r.done.is_empty() or woods.stands(i): ok(gun+" fells a tree by order",false,"%.0f of strength left"%t.hp)
		run(1.)
		if not u.idle(): ok(gun+" stops after that",false,u.order.type)
		sim.fall(u)
	ok("six guns fell a tree by order",not woods.stands(i),", ".join(all))
	ok("no tree there, no order",issue([sim.spawn_tank(0,["hunter","smoky",1,1],p,Vector2.LEFT)],{"type":"fell","point":t.at}).reason!="")
	t.back=sim.clock+float(woods.cfg.grow)+.5
	run(30.,func(): return woods.stands(i))
	woods.blast(t.at+Vector2(1.,0.),120.)
	ok("one blast beside it does not fell it",woods.stands(i) and t.hp<150.,"%.0f of 150 left"%t.hp)
	# nobody shoots at trees unasked
	var was=woods.list.map(func(q): return q.hp)
	run(20.)
	ok("without an order nobody shoots at trees",was==woods.list.map(func(q): return q.hp))
	await close()

# The same match twice, heavy machines sent through woods: the same places at the end.
func repeat_():
	var ends=[]
	for n in 2:
		begin("duel")
		var picks=range(7,woods.list.size(),maxi(1,woods.list.size()/8)).slice(0,8)
		var units=[]
		for k in picks.size():
			var goal=woods.list[picks[k]].at
			var u=sim.spawn_tank(k%2,[["mammoth","titan","dictator","wasp"][k%4],"smoky",1,1],sim.bases[k%2].at+sim.bases[k%2].get_meta("front")*(16.+k*3.),Vector2.RIGHT)
			if u==null: continue
			units.append(u)
			issue([u],{"type":"move","point":goal},false,k%2)
		run(45.)
		var line=[woods.felled,woods.crushed]
		for u in sim.units.values(): if u.m: line.append(u.pos().snappedf(.0001))
		ends.append(line)
		if n==0: print("  felled ",woods.felled," rammed ",woods.rammed," bushes ",woods.crushed," jams ",sim.fleet.jams)
		await close()
	print("  the end of it: ",str(ends[0]).md5_text())      # the same in every run of the program
	ok("the same match twice ends the same",ends[0]==ends[1] and ends[0][0]>0,"felled %d and %d"%[ends[0][0],ends[1][0]])
