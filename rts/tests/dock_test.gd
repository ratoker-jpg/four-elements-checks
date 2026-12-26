extends "res://rts/tests/kit.gd"
# The way to a separator's gate: a place whose approach is shut is refused, and a shut approach never
# leaves the harvesters waiting for ever. auto/run.ps1 check_dock

func _initialize(): go.call_deferred()

func go():
	await stage()
	for name in (OS.get_cmdline_user_args()[0].split(",") if OS.get_cmdline_user_args().size() and OS.get_cmdline_user_args()[0]!="" else ["refused_ground","refused_cover","wall","tanks","pocket"]):
		open("bare")
		# these are about the way to a gate; where one may build at all has its own check (check_rules2)
		sim.traits.rule("build_zone").on=name=="pocket"
		print("  ---- ",name)
		await call("test_"+name)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit()

func harvester(at:Vector2,team:=0): return sim.spawn_worker(team,"harvester",at,Vector2.RIGHT)
func tank(at:Vector2,gun:="smoky",hull:="mammoth"):
	var u=sim.spawn_tank(0,[hull,gun,3,3],at,Vector2.RIGHT)
	u.body.max_hp=100000.
	u.body.hp=100000.
	u.seen_hp=100000.
	return u

# Where a harvester lines up before backing in (the same numbers as rts/harvest.gd).
func line_of(c:Vector2,yaw:float)->Vector2:
	var f:Vector2=works.build.front(yaw)
	return c+f*(6.34+6.2)+Vector2(f.y,-f.x)*.18

# Everything but the approach: the ground, the neighbours, the apron.
func buildable(type:String,cell:Vector2i,yaw:float)->bool:
	var b=works.build
	var c:Vector2=b.centre(cell)
	var r=b.rect_at(c,float(sim.econ.size[type][0]))
	var others=b.taken()
	for q in others:
		if r.grow(1.95).intersects(q[0]) or (q[1].size!=Vector2.ZERO and r.intersects(q[1])): return false
	return b.ground_reason(r)=="" and b.open_for_gate(b.apron(type,c,yaw),others)

func places()->Array:
	var out=[]
	var home=works.build.cell_of(hq().at)
	for x in range(-19,20):
		for y in range(-19,20):
			var cell=home+Vector2i(x,y)
			if works.build.centre(cell).distance_to(hq().at)<=80.: out.append(cell)
	return out

# A separator the player could order: the place and the side.
func good_place(want:=Vector2.INF)->Array:
	if not want.is_finite(): want=hq().at
	var best=INF
	var pick=[]
	for cell in places():
		var d=works.build.centre(cell).distance_to(want)
		if d>=best: continue
		for yaw in [0.,90.,180.,270.]:
			if works.build.can_build(0,"separator",cell,yaw,false)=="" and sim.field.space(line_of(works.build.centre(cell),yaw))>3.5:
				best=d
				pick=[cell,yaw]
				break
	return pick

# Places where the apron is free and the point to line up at is not.
func shut_places()->Array:
	var out=[]
	for cell in places():
		for yaw in [0.,90.,180.,270.]:
			if sim.field.space(line_of(works.build.centre(cell),yaw))<1.2 and buildable("separator",cell,yaw): out.append([cell,yaw])
	return out

func test_refused_ground():
	rich()
	var shut=shut_places()
	var taken=shut.filter(func(s): return works.build.can_build(0,"separator",s[0],s[1],false)=="")
	ok("the map has places with a shut approach",shut.size()>0,str(shut.size()))
	ok("none of them is allowed",taken.is_empty(),"%d of %d allowed"%[taken.size(),shut.size()])
	if shut.is_empty(): return
	var said=works.build.can_build(0,"separator",shut[0][0],shut[0][1],false)
	ok("the refusal says why",said.contains("подъех"),said)
	var auto=shut.filter(func(s):
		var y=works.build.auto_yaw(0,"separator",s[0])
		return y>=0. and sim.field.space(line_of(works.build.centre(s[0]),y))<1.2)
	ok("the side chosen by itself is never a shut one",auto.is_empty(),str(auto.size()))

func test_refused_cover():
	rich()
	var at=good_place()
	put(0,"separator",at[0],at[1])
	var line=line_of(works.build.centre(at[0]),at[1])
	var over=places().filter(func(cell):
		return works.build.rect_at(works.build.centre(cell),4.).grow(1.2).has_point(line) and buildable("powerplant",cell,0.))
	var taken=over.filter(func(cell): return works.build.can_build(0,"powerplant",cell,-1.,false)=="")
	ok("there is room to cover the approach",over.size()>0,str(over.size()))
	ok("a building over the approach is refused",taken.is_empty(),"%d of %d allowed"%[taken.size(),over.size()])

# Three loaded harvesters sent home: every one has to get rid of its load.
func deliver_all(seconds:float,from:=Vector2.INF)->String:
	var list=[]
	for i in 3:
		var u=harvester(sim.field.settle((hq().at+hq().get_meta("front")*(14.+i*5.)) if not from.is_finite() else from+Vector2((i-1)*5.,0.),2.))
		u.job.load=80.
		u.job.auto=false
		issue([u],{"type":"return_cargo"})
		list.append(u)
	var done={}
	var t=run(seconds,func(): return done.size()==3,func(_dt):
		for u in list:
			if u.job.load<1.: done[u.id]=true)
	return "%d of 3 in %d s"%[done.size(),int(t)]

func test_wall():
	rich()
	var shut=shut_places()
	shut.sort_custom(func(a,b): return works.build.centre(a[0]).distance_to(hq().at)<works.build.centre(b[0]).distance_to(hq().at))
	# a separator whose approach is covered after it has been built
	var at=good_place()
	put(0,"separator",at[0],at[1])
	var line=line_of(works.build.centre(at[0]),at[1])
	var cover=places().filter(func(cell): return works.build.rect_at(works.build.centre(cell),4.).grow(-.5).has_point(line) and buildable("powerplant",cell,0.))
	ok("the approach can be covered",cover.size()>0,str(cover.size()))
	if cover.is_empty(): return
	put(0,"powerplant",cover[0],0.)
	var said=deliver_all(90.)
	ok("a building over the approach: the loads still get home",said.begins_with("3 of 3"),said)

func test_tanks():
	rich()
	# far enough from the headquarters for a harvester beside it to choose the separator
	var at=good_place(hq().at+hq().get_meta("front")*55.)
	var sep=put(0,"separator",at[0],at[1])
	# heavy tanks eat energy, and in a deficit the separator is not used at all
	for i in 2: put(0,"powerplant",cell("powerplant"))
	var line=line_of(works.build.centre(at[0]),at[1])
	var f:Vector2=works.build.front(at[1])
	var tanks=[]
	var side=Vector2(-f.y,f.x)
	for off in [Vector2.ZERO,side*3.4,-side*3.4,f*3.6]:
		var u=tank(line+off)
		issue([u],{"type":"hold"})
		tanks.append(u)
	run(1.)
	var held=tanks.map(func(u): return u.pos())
	# (they come from the side of the headquarters: the ways home stay open)
	var said=deliver_all(150.,line+line.direction_to(hq().at)*14.)
	var moved=range(tanks.size()).map(func(i): return snappedf(tanks[i].pos().distance_to(held[i]),.1))
	print("  tanks moved ",moved,"  to the separator ",int(sep.job.store),"  by hand ",int(purse().handed))
	ok("tanks standing on the approach: the loads still get home",said.begins_with("3 of 3"),said)
	# the tanks leave: the separator is used again
	for u in tanks: issue([u],{"type":"move","point":sim.field.settle(hq().at-hq().get_meta("front")*14.,3.)})
	run(40.)
	sep.job.store=0.
	var before=0.
	var stored=[0.]
	var h=harvester(sim.field.settle(line+f*3.,2.))
	h.job.load=80.
	h.job.auto=false
	issue([h],{"type":"return_cargo"})
	run(40.,func(): return h.job.load<1.,func(_dt): stored[0]=maxf(stored[0],sep.job.store-before))
	ok("once the way is free the separator takes loads again",h.job.load<1. and stored[0]>40.,"load %d, stored %d"%[int(h.job.load),int(stored[0])])

# A place by a pocket of the rocks, the builder circled below it for ever. Either the order is refused with the
# reason, or the builder gets there.
func test_pocket():
	rich()
	var cell=Vector2i(20,2)
	var u=sim.spawn_worker(0,"builder",Vector2(-42,-101),Vector2.RIGHT)      # beside it, or the place is not his to build on
	var said=works.build.can_build(0,"powerplant",cell,-1.,false)
	if said!="":
		ok("the pocket is refused before the order, with the reason",said.contains("подъех"),said)
		return
	issue([u],{"type":"build","what":"powerplant","cell":cell})
	# round the rocks and backing in: the whole way, through nothing
	var inside=[0]
	var t=run(75.,func(): return u.job.state=="build" or u.order.type!="build",func(_dt):
		if sim.field.space(u.pos())<.6: inside[0]+=1)
	ok("the builder gets to the pocket and starts the work within 25 s",u.job.state=="build" and t<=25.,"%.1f s, %s at %s"%[t,u.job.state,u.pos().snappedf(.1)])
	ok("and drives through nothing",inside[0]==0,"%d steps inside a wall"%inside[0])
