extends "res://rts/tests/kit.gd"
# Trees hide what is behind them (brief 65): auto/run.ps1 check_sight_trees [rule|fight|bot|ambush|repeat, by commas]
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
var woods
var eye=null

func _initialize(): go.call_deferred()
func go():
	var args=OS.get_cmdline_user_args()
	var parts=str(args[0]).split(",") if args.size()>0 and args[0]!="" else ["rule","fight","bot","ambush","repeat"]
	await stage()
	for p in parts:
		if not has_method(p+"_"):
			print("BAD no part ",p)
			failed+=1
			continue
		await call(p+"_")
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin(kind:="bare",hour:="day"):
	open(kind)
	woods=sim.woods
	sim.day.mode=hour
	sim.daylight=sim.day.daylight()
	Senses.headless(sim)

# A living tree with open ground for ten metres round it: its neighbours are taken away for good.
func lonely(ground:=10.)->Dictionary:
	for i in woods.list.size():
		var t=woods.list[i]
		if t.kind>=woods.DRY or sim.bases.any(func(b): return b.at.distance_to(t.at)<45.): continue
		if world.map.ground(t.at)>1.: continue
		sim.field.flip()
		var flat=0
		for a in 8:
			var q:Vector2=t.at+Vector2.from_angle(a*TAU/8.)*ground
			if sim.field.straight(t.at,q,1.6) and absf(world.map.ground(q)-world.map.ground(t.at))<.5: flat+=1
		sim.field.flip()
		if flat<8: continue
		for j in t.near: if woods.list[j].at.distance_to(t.at)<ground+4.:
			woods.fell(j,Vector2.RIGHT)
			woods.list[j].back=1e9
		run(1.5)
		return {"i":i,"at":t.at}
	return {}
func sees(p:Vector2,team:=0)->bool: return sim.vision.sees(team,p)

func rule_():
	# the farthest eyes with trees at the very rim, on every side: one half metre too far used to fall out of the table
	var rim=Shade.new({})
	for i in 720: rim.add(Vector2.from_angle(TAU*i/720.)*(31.+i%5*.24),0.)
	var bare=Shade.new({})
	for r in [30.5,31.]:
		var rows=rim.dark(Vector2.ZERO,r,0.)
		ok("eyes of %.1f m with trees at the rim"%r,rows is PackedInt64Array and rows.size()==Shade.SIDE and rows[Shade.R]==bare.dark(Vector2.ZERO,r,0.)[Shade.R])
	begin()
	var q=lonely()
	ok("a tree in the open",not q.is_empty())
	if q.is_empty(): return
	var d=Vector2.RIGHT
	var u=sim.spawn_tank(0,["hunter","smoky",0,0],q.at-d*5.,d)
	issue([u],{"type":"hold"})
	run(.6)
	ok("what is behind the tree is hidden",not sees(q.at+d*5.) and not sees(q.at+d*9.))
	ok("what is beside it is not",sees(q.at+d*5.+Vector2(0,5.)) and sees(q.at+d*5.-Vector2(0,5.)))
	ok("the tree itself and what is before it are seen",sees(q.at) and sees(q.at-d*2.))
	var dark=0
	for y in range(-9,10): dark+=int(not sees(q.at+d*7.+Vector2(0,y)))
	ok("one tree gives a narrow shadow",dark>=2 and dark<=8,"%d m wide 12 m from the eyes"%dark)
	var side=sim.spawn_tank(0,["hunter","smoky",0,0],q.at+Vector2(0,7.),d)
	issue([side],{"type":"hold"})
	run(.6)
	ok("a neighbour at the side sees the place for the whole team",sees(q.at+d*5.))
	sim.fall(side)
	run(.6)
	ok("without him it is hidden again",not sees(q.at+d*5.))
	ok("the other team has its own eyes",not sees(q.at-d*3.,1))
	# height
	var v=sim.vision
	var from=q.at-d*5.
	var low=world.map.ground(from)
	var saw=func(h:float)->bool:
		var hid=v.shade.dark(from,20.,h)
		var c=Vector2i((from-v.org).floor())
		var to=Vector2i((q.at+d*6.-v.org).floor())
		return (hid[to.y-c.y+Shade.R]>>(to.x-c.x+Shade.R))&1==0
	ok("eyes on a plateau look over the wood below",not saw.call(low) and saw.call(low+LandMap.TOP))
	# falls and grows
	woods.fell(q.i,d)
	run(.5)
	ok("a fallen tree hides nothing",sees(q.at+d*5.))
	woods.list[q.i].back=sim.clock+float(woods.cfg.grow)
	run(float(woods.cfg.grow)*.5)
	ok("a young one hides nothing yet",sees(q.at+d*5.) and not woods.stands(q.i))
	run(20.,func(): return woods.stands(q.i))
	run(.5)
	ok("a grown one hides again",woods.stands(q.i) and not sees(q.at+d*5.))
	# a building looks over the trees
	var b=works.raise_building(0,"powerplant",q.at-d*12.,0.,10.)
	b.progress=1.
	sim.vision.building(b.id,0,b.at,4.)
	run(.6)
	ok("a house looks over the trees",sees(q.at+d*5.))
	await close()
	# groves and bushes
	begin()
	# eyes sharper than the shadows are cut for: the same circle without trees, the same shadow with them
	var far_=sim.vision
	var trees_=far_.shade
	var heart=lonely()
	var count=func()->int:
		var n=0
		for m in far_.sides[0].visible: while m!=0:
			m&=m-1
			n+=1
		return n
	var lots=[]
	for r in [28.,39.2]:
		for with_ in [false,true]:
			far_.shade=trees_ if with_ else null
			far_.set_sources(0,PackedVector4Array([Vector4(heart.at.x-5.,heart.at.y,r,world.map.ground(heart.at)+(0. if with_ else 0.))]))
			far_.refresh()
			lots.append(count.call())
			if with_: ok("eyes of %.0f m: hidden right behind the tree and far behind it"%r,not far_.sees(0,heart.at+d*6.) and not far_.sees(0,heart.at+d*(r-7.)),"%d squares of %d"%[lots[-1],lots[-2]])
	var none=Shade.new(sim.vision.cfg)
	far_.shade=none
	far_.refresh()
	ok("with no trees the far circle is whole",count.call()==lots[2],"%d and %d"%[count.call(),lots[2]])
	far_.shade=trees_
	var wall=0
	var open_=0
	var thick=range(woods.list.size()).filter(func(i): return woods.list[i].kind<woods.DRY and woods.list[i].near.size()>14 and world.map.ground(woods.list[i].at)<1.)
	for n in 12:
		var t=woods.list[thick[n*thick.size()/12]]
		var hid=sim.vision.shade.dark(t.at-d*7.,20.,world.map.ground(t.at))
		for y in range(-6,7):
			if (hid[y+Shade.R]>>(18+Shade.R))&1: wall+=1
			else: open_+=1
	ok("a grove is a wall",wall>open_*2,"%d of %d squares 18 m away are hidden"%[wall,wall+open_])
	var alone=woods.bushes.filter(func(w): return woods.around(woods.tree_cells,w.at,16.).all(func(j): return woods.list[j].at.distance_to(w.at)>12.))
	if alone.is_empty(): alone=woods.bushes.filter(func(w): return woods.around(woods.tree_cells,w.at,12.).all(func(j): return woods.list[j].at.distance_to(w.at)>7.5))
	ok("a bush hides nothing",not alone.is_empty() and not sim.vision.shade.between(alone[0].at-d*3.,alone[0].at+d*3.))
	ok("neither does a dry tree or a stump",woods.list.any(func(t): return t.kind>=woods.DRY) and woods.list.all(func(t): return (t.kind<woods.DRY)==sim.vision.shade._ids.has(t.at)))
	await close()

func fight_():
	begin()
	var q=lonely()
	var d=Vector2.RIGHT
	var u=sim.spawn_tank(0,["hunter","smoky",1,1],q.at-d*6.,d)
	var foe=sim.spawn_tank(1,["hunter","smoky",1,1],q.at+d*6.,-d)
	for x in [u,foe]: issue([x],{"type":"hold"},false,x.team)
	var full=[u.hp(),foe.hp()]
	run(6.)
	ok("two tanks on both sides of a tree do not know of each other",not sim.visible_to(0,foe) and not sim.visible_to(1,u))
	ok("and do not shoot",u.hp()==full[0] and foe.hp()==full[1])
	ok("an order to attack the unseen is refused",issue([u],{"type":"attack","target":foe}).done.is_empty())
	var third=sim.spawn_tank(0,["hunter","smoky",1,1],q.at+Vector2(0,9.),d)
	issue([third],{"type":"hold"})
	run(5.)
	ok("a friend at the side shows him to all: fire",sim.visible_to(0,foe) and foe.hp()<full[1],"%.0f of %.0f left"%[foe.hp(),full[1]])
	await close()
	# the moment after
	begin()
	q=lonely()
	u=sim.spawn_tank(0,["hunter","smoky",0,0],q.at-d*6.,d)
	issue([u],{"type":"hold"})
	var w=works.sim.spawn_worker(1,"harvester",q.at+d*6.+Vector2(0,7.),Vector2.UP)
	run(.5)
	var near_=sim.visible_to(0,w)
	w.m.p=q.at+d*6.
	sim.drill.start(w,{"type":"hold"})
	var lost=run(3.,func(): return not sim.visible_to(0,w))
	ok("who slips behind a trunk is lost after a moment, not at once",near_ and lost>.15 and lost<.9,"%.2f s"%lost)
	await close()
	# a flash at night is seen as before, trees or no trees
	begin("bare","night")
	q=lonely()
	u=sim.spawn_tank(0,["hunter","smoky",0,0],q.at-d*8.,d)
	issue([u],{"type":"hold"})
	run(.6)
	var before=sees(q.at+d*8.)
	sim.vision.reveal(0,q.at+d*8.,2.,4.)
	run(.6)
	ok("a flash by night shows its place over the trees",not before and sees(q.at+d*8.))
	await close()

func bot_():
	begin("duel")
	var bot=Bot.join(sim,0,"medium",3,"tech")
	var q=lonely()
	var d=Vector2.RIGHT
	var u=sim.spawn_tank(0,["hunter","smoky",0,0],q.at-d*6.,d)
	u.body.max_hp=1e6
	u.body.hp=1e6
	sim.drill.start(u,{"type":"hold"})
	var foe=sim.spawn_tank(1,["hunter","smoky",0,0],q.at+d*6.,-d)
	sim.drill.start(foe,{"type":"hold"})
	run(1.)
	bot.view.refresh()
	ok("the bot does not know who stands behind a tree",not foe in bot.view.seen and not bot.view.ghosts.has(foe.id))
	woods.fell(q.i,d)
	run(.6)
	bot.view.refresh()
	ok("the tree falls and it knows",foe in bot.view.seen)
	await close()

# The clever bot finds a hiding place by its road, lies in wait there and is not seen from afar; a raid may go round.
func ambush_():
	begin("duel")
	var bot=Bot.join(sim,0,"medium",3,"economy")
	rich(0,3000.,100.)
	for i in 6: sim.spawn_tank(0,["hunter","smoky",0,0],bot.war.gather_point()+Vector2(i%3*4.,i/3*4.),Vector2.UP)
	run(60.,func(): return bot.cover.looked>=bot.cover.way.size()*3 and bot.cover.looked>0)
	var c=bot.cover
	ok("a hiding place by the road to the base",c.hideout.is_finite(),"%s, %.0f %% of the road before it does not see it"%[c.hideout.snappedf(.1),c.best*100.])
	run(40.,func(): return bot.war.ambush.size()>0 and sim.units.values().filter(func(u): return bot.war.ambush.has(u.id) and u.pos().distance_to(c.hideout)<7.).size()==bot.war.ambush.size())
	var men=sim.units.values().filter(func(u): return bot.war.ambush.has(u.id))
	ok("some of the tanks stand there",men.size()>=2 and men.all(func(u): return u.pos().distance_to(c.hideout)<9.),"%d"%men.size())
	print("  the search at most ",bot.peaks.get("cover",0)/1000.," ms a step")
	ok("the search for places makes no long frame",bot.peaks.get("cover",0)<6000)
	# a raid: known eyes on the straight road make it go round behind trees
	var from=bot.war.gather_point()
	var to:Vector2=bot.war.rivals()[0].pos
	bot.view.ghosts[-5]={"team":1,"kind":"tank","pos":from.lerp(to,.6),"time":sim.clock,"value":10.}
	var got=null
	for i in 40:
		got=c.round_(from,to)
		if got!=null: break
		c.work()
	ok("a way round is found or refused in a few steps",got!=null,str(got))
	await close()

# Two bots, a minute and a half, twice: the same end.
func repeat_():
	var ends=[]
	for n in 2:
		begin("duel")
		for team in 2: Bot.join(sim,team,"medium",5+team,"rush")
		run(150.)
		var line=[woods.felled,snappedf(sim.clock,.01)]
		for u in sim.units.values(): line.append([u.kind,u.pos().snappedf(.0001),snappedf(u.hp(),.001)])
		ends.append(str(line).md5_text())
		if n==0: print("  units ",sim.units.size()," felled ",woods.felled," jams ",sim.fleet.jams)
		await close()
	print("  the end of it: ",ends[0])
	ok("a match of bots repeats itself",ends[0]==ends[1])
