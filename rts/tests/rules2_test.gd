extends "res://rts/tests/economy_test.gd"
# Rules v2 (brief 57), one part per rule: auto/run.ps1 check_rules2 [part,part]
const PARTS=["vulcan","road","height","energy","levels","xp","builder","zone","demolish","drones","cyan","green","yellow","purple"]
const Match=preload("res://rts/match.gd")
const Senses=preload("res://rts/senses.gd")
const Traits=preload("res://rts/traits.gd")
const UiState=preload("res://rts/ui_state.gd")

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		var faced=prepare(name)
		open("duel" if name in ["zone","builder","road","cyan","green","yellow","purple"] else "bare")
		if name in ["builder","zone","demolish","drones","cyan","green","yellow","purple"]:
			Senses.headless(sim)
			rich(0)
			rich(1)
		if arena==Vector2.ZERO: find_arena()
		sim.drones.on=false      # they have their own part
		await call("test_"+name)
		await close()
		if faced: Match.forced=[]
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

# Factions of a part, set before its match is opened; "cyan" opens cyan against green, and so on.
func prepare(name:String)->bool:
	var sides={"road":["green","purple"],"height":["green","purple"],"energy":["green","purple"],"levels":["green","purple"],"xp":["green","purple"],"builder":["green","purple"],"zone":["green","purple"],"demolish":["green","purple"],"drones":["green","purple"],"cyan":["cyan","green"],"green":["green","cyan"],"yellow":["yellow","green"],"purple":["purple","green"]}
	Match.forced=sides.get(name,[])
	return true

# A real machine: no thick skin of the other checks.
func real(team:int,at:Vector2,hull:String,gun:String,level:=0): return tank(team,at,gun,hull,level,false)

# The first point of the map that fits, going outward from the middle.
func spot(fits:Callable)->Vector2:
	for r in range(0,90,2):
		for i in maxi(1,r*3):
			var p=Vector2.from_angle(TAU*i/maxi(1,r*3))*r
			if sim.field.space(p)>3. and fits.call(p): return p
	return Vector2.INF

# ---------- 11: the spinning gun burns at walls too ----------
func test_vulcan():
	var at=works.build.cell_of(arena+Vector2(10,0))
	var plant=put(1,"powerplant",at)
	plant.full=1e6
	plant.hp_left=1e6
	var t=real(0,plant.at+Vector2(-18,0),"mammoth","vulcan")
	issue([t],{"type":"attack","target":plant})
	var top=t.body.hp
	var most=[0.]
	run(30.,func(): return t.body.heat>.2,func(_dt): most[0]=maxf(most[0],t.body.heat))
	ok("vulcan at a wall: it heats up and sets itself on fire",t.body.heat>.2 and t.body.source_id==t.c.get_instance_id() and t.body.burn_rate>0.,"heat %.2f, burn %.0f a second"%[t.body.heat,t.body.burn_rate])
	run(12.)
	var lost=top-t.body.hp
	ok("vulcan at a wall: and loses its own strength by it",lost>20.,"%.0f of %.0f"%[lost,top])
	var done=1e6-plant.hp_left
	ok("its own fire gives no experience",t.xp<=done*.5+.01 and t.xp>0.,"%.1f xp, %.0f done to the wall"%[t.xp,done])

# ---------- 2: the road is faster, water slower ----------
func test_road():
	var water=sim.fleet.water
	var road=spot(func(p): return water.paved(p) and not water.at(p) and sim.stage.map.footing(p)=="road")
	var grass=spot(func(p): return sim.stage.map.footing(p)=="grass" and not water.paved(p))
	var ford=spot(func(p): return water.at(p))
	var on=[road,grass,ford].map(func(p): return real(0,p,"wasp","smoky"))
	run(2.)
	ok("road: a fifth faster",absf(on[0].m.wade-1.2)<.01 and absf(on[0].body.ground-1.2)<.01,"%.2f"%on[0].m.wade)
	ok("grass: as it was",absf(on[1].m.wade-1.)<.01,"%.2f"%on[1].m.wade)
	ok("water: a fifth slower",absf(on[2].m.wade-.8)<.01,"%.2f"%on[2].m.wade)
	var paths:AStarGrid2D=sim.field.paths
	var low={}      # kind of ground -> cheapest node in the open
	for x in range(paths.region.position.x,paths.region.end.x):
		for y in range(paths.region.position.y,paths.region.end.y):
			var c=Vector2i(x,y)
			var p=Vector2(c)*2.
			if paths.is_point_solid(c) or sim.field.space(p)<3.: continue
			var kind="water" if water.at(p) else sim.stage.map.footing(p)
			low[kind]=minf(low.get(kind,1e9),paths.get_point_weight_scale(c))
	ok("a route counts road, grass and water as they cost in time",absf(low.road-1.)<.01 and absf(low.grass-1.2)<.01 and absf(low.water-1.5)<.01,"road %.2f, grass %.2f, water %.2f"%[low.road,low.grass,low.water])
	for u in on:
		u.body.alive=false
		u.body.hp=0.
	run(2.)
	# a column of eight along the whole road to the other side: no queue that never moves
	var from=hq(0).at+hq(0).get_meta("front")*20.
	var to=hq(1).at+hq(1).get_meta("front")*20.
	var line=sim.field.route(from,to)
	var length=0.
	var paved=0.
	for i in range(1,line.size()):
		length+=line[i-1].distance_to(line[i])
		if water.paved(line[i]): paved+=line[i-1].distance_to(line[i])
	var took={}
	var there={}
	for n in [1,8]:
		for on_road in [true,false]:
			water.road.on=on_road
			var group=[]
			for i in n: group.append(real(0,from+Vector2(i%4*4.-6.,i/4*4.-2.),"wasp","smoky"))
			issue(group,{"type":"move","point":to})
			var arrive=[-1.]
			var clock=[0.]
			run(120.,func(): return group.all(func(u): return u.idle()),func(dt):
				clock[0]+=dt
				if arrive[0]<0. and group.filter(func(u): return u.pos().distance_to(to)<14.).size()>=ceili(n*.75): arrive[0]=clock[0])
			var key="%d %s"%[n,"road" if on_road else "bare"]
			took[key]=arrive[0]
			there[key]=group.filter(func(u): return u.pos().distance_to(to)<14.).size()
			for u in group:
				u.body.alive=false
				u.body.hp=0.
			run(5.)
	water.road.on=true
	ok("one machine goes the length of the map quicker by the road",there["1 road"]==1 and took["1 road"]<took["1 bare"]*.95,"%.1f s against %.1f s, %.0f m, %.0f%% of it paved"%[took["1 road"],took["1 bare"],length,100.*paved/length])
	ok("eight go the same way without a jam and not slower than without the road",there["8 road"]==8 and took["8 road"]>0. and took["8 road"]<=took["8 bare"]*1.02,"%.1f s against %.1f s"%[took["8 road"],took["8 bare"]])

# ---------- 3: fire from above and from below ----------
func test_height():
	var map=sim.stage.map
	var high=spot(func(p): return map.ground(p)>3.)
	var low=spot(func(p): return map.ground(p)<.5 and map.ground(p)>-.5 and not sim.fleet.water.at(p))
	var up=real(0,high,"wasp","smoky")
	var down=real(1,low,"wasp","smoky")
	ok("the two stand on different floors",map.ground(up.pos())-map.ground(down.pos())>1.5,"%.1f and %.1f"%[map.ground(up.pos()),map.ground(down.pos())])
	var hit=func(by,to)->float:
		to.body.hp=to.body.max_hp
		sim.fight.damage(to.body,50.,by.c)       # half a blow, told as a whole one: 115 would kill the light Raider M0 (289)
		return (to.body.max_hp-to.body.hp)*2.
	ok("from above 15 % more, from below 15 % less",absf(hit.call(up,down)-115.)<.01 and absf(hit.call(down,up)-85.)<.01,"%.1f and %.1f"%[hit.call(up,down),hit.call(down,up)])
	var level=real(0,low+Vector2(4,0),"wasp","smoky")
	ok("on one floor nothing changes",absf(hit.call(down,level)-100.)<.01,"%.1f"%hit.call(down,level))
	var mate=real(0,low+Vector2(0,4),"wasp","smoky")
	ok("harm to the own side is not sharpened by height",absf(hit.call(up,mate)-100.)<.01,"%.1f"%hit.call(up,mate))
	var plant=put(1,"powerplant",works.build.cell_of(low+Vector2(0,-12)))
	var was=plant.hp_left
	sim.hurt(plant,100.,up.c)
	ok("walls feel it too",absf(was-plant.hp_left-115.)<.01,"%.1f"%(was-plant.hp_left))
	s.selection.set_units([up])
	s.marks.hover=down
	var above=s.marks.height_words()
	s.selection.set_units([])
	ok("the cursor says it in words",above=="Враг ниже: урон +15 %",above)

# ---------- 10: energy ----------
func test_energy():
	var p=purse()
	var caps=[]
	for t in [1,2,3]:
		p.tier=t
		caps.append(p.cap())
	p.tier=1
	ok("ceilings 65 / 110 / 180",caps==[65,110,180],str(caps))
	var before=p.supply()
	var was=p.plants
	put(0,"powerplant",cell("powerplant"))
	ok("a power plant gives 20",p.plants==was+1 and p.supply()-before==20,"%d to %d"%[before,p.supply()])

# ---------- 8: levels M by tier ----------
func test_levels():
	var u=real(0,arena,"wasp","smoky")
	u.xp=100000.
	run(.2)
	var steps=sim.econ.xp.steps
	ok("T1: experience past M1 burns",u.xp==float(steps[1]) and works.pending(u)==2,"%.0f xp, %d waiting"%[u.xp,works.pending(u)])
	var hint=UiState.gain(u,"hull")
	var gun=UiState.gain(u,"gun")
	ok("the choice says what it gives, in numbers",hint.begins_with("M0 → M1: прочность") and gun.begins_with("M0 → M1: урон"),hint+" / "+gun)
	issue([u],{"type":"upgrade","part":"hull"})
	issue([u],{"type":"upgrade","part":"gun"})
	var r=issue([u],{"type":"upgrade","part":"hull"})
	ok("T1: M1 is the ceiling",u.body.hull_mod==1 and u.body.turret_mod==1 and r.reason=="M2 только на T2",r.reason)
	u.xp=100000.
	run(.2)
	ok("and nothing is saved for later",u.xp==float(steps[1]) and works.pending(u)==0,"%.0f"%u.xp)
	purse().tier=2
	u.xp=100000.
	run(.2)
	for i in 3:
		issue([u],{"type":"upgrade","part":"hull"})
		issue([u],{"type":"upgrade","part":"gun"})
	ok("T2: M2 is the ceiling",u.body.hull_mod==2 and u.body.turret_mod==2,"%d %d"%[u.body.hull_mod,u.body.turret_mod])
	purse().tier=3
	u.xp=100000.
	run(.2)
	for i in 3:
		issue([u],{"type":"upgrade","part":"hull"})
		issue([u],{"type":"upgrade","part":"gun"})
	ok("T3: M3",u.body.hull_mod==3 and u.body.turret_mod==3 and works.pending(u)==0,"%d %d"%[u.body.hull_mod,u.body.turret_mod])
	purse().tier=1

# ---------- 1: the factions, pluses only ----------
func words(faction:String):
	var a=Traits.about(faction)
	ok(faction+": a plus for the lobby and nothing against",a.get("style","")!="" and a.get("plus","")!="" and not a.has("minus"),a.get("plus",""))
func front(team:=0,far:=14.)->Vector2: return hq(team).at+hq(team).get_meta("front")*far
func build(type:String,team:=0): return put(team,type,cell(type,team))

# Nothing of the old faction rules is left, whoever plays.
func plain(faction:String):
	var p=purse()
	var q=purse(1)
	var wall=build("powerplant")
	ok(faction+": prices, walls and tanks are as everybody's",p.price("powerplant")==q.price("powerplant") and p.price("harvester")==q.price("harvester") and hq().full==hq(1).full and wall.full==800. and hq().full==3000.,"%.0f, %.0f"%[p.price("powerplant"),wall.full])

func test_cyan():
	var t=sim.traits
	words("cyan")
	run(2.)
	var home=front(0,11.)
	var water=sim.fleet.water
	ok("cyan: a tenth faster on the own floor, workers not",t.pace(0,home,true,false,.8)==1.1 and t.pace(0,home,false,false,.8)==1. and t.pace(1,front(1,11.),true,false,.8)==1. and t.pace(0,Vector2.ZERO,true,false,.8)==1.)
	ok("cyan: water hardly slows",t.pace(0,home,true,true,.8)==.95 and t.pace(0,home,false,true,.8)==.95 and t.pace(1,home,true,true,.8)==.8)
	var u=real(0,home,"wasp","smoky")
	run(1.5)
	var want=1.1*(1.2 if water.paved(u.pos()) else 1.)
	ok("cyan: the machine really drives with that share, the road on top of it",absf(u.m.wade-want)<.01,"%.2f, wanted %.2f"%[u.m.wade,want])
	plain("cyan")
func test_green():
	words("green")
	var a=build("powerplant")
	var b=build("powerplant",1)
	sim.parts.filter(func(q): return q.has_method("eyes"))[0].eyes()
	run(10.)
	var mine=sim.territory.sources[a.id].age
	var other=sim.territory.sources[b.id].age
	ok("green: the floor creeps out a tenth faster",absf(mine/other-1.1)<.02,"%.1f against %.1f s of the wave"%[mine,other])
	sim.hurt(a,300.)
	var was=a.hp_left
	run(20.)
	ok("green: nothing heals by itself",a.hp_left==was,"%.0f"%a.hp_left)
	plain("green")

func test_yellow():
	words("yellow")
	ok("yellow: 25 minerals more at the start",sim.purses[0].start_minerals==float(sim.book.minerals)+25. and sim.purses[1].start_minerals==float(sim.book.minerals),"%.0f and %.0f"%[sim.purses[0].start_minerals,sim.purses[1].start_minerals])
	ok("yellow: the books still balance",absf(purse().minerals-purse().balance())<.01)
	plain("yellow")

func test_purple():
	words("purple")
	var tanks=func(team:int): return of("tank",team).size()
	var start=[tanks.call(0),tanks.call(1)]
	ok("purple: no second tank at the start",start[0]==start[1],str(start))
	var had=of("tank").map(func(u): return u.id)
	var first=build("factory")
	build("factory",1)
	run(.5)
	var added=of("tank").filter(func(u): return not u.id in had and u.body.hull_type=="wasp" and u.body.turret_type=="smoky" and u.pos().distance_to(first.at)<20.)
	ok("purple: a Wasp with Smoky comes with the first factory, to them alone",tanks.call(0)==start[0]+1 and tanks.call(1)==start[1] and added.size()==1 and added[0].body.hull_mod==0,"%d and %d"%[tanks.call(0),tanks.call(1)])
	build("factory")
	sim.hurt(first,1e9)
	build("factory")
	run(.5)
	ok("purple: once a match",tanks.call(0)==start[0]+1,str(tanks.call(0)))
	var mine=real(0,front(0,30.),"wasp","smoky")
	var theirs=real(1,front(1,30.),"wasp","smoky")
	var up=[]
	for u in [mine,theirs]:
		u.body.down=true
		u.body.roll=PI
		u.body.down_time=0.
		up.append(-1.)
	var clock=[0.]
	run(20.,func(): return not mine.body.down and not theirs.body.down,func(dt):
		clock[0]+=dt
		for i in 2: if up[i]<0. and not [mine,theirs][i].body.down: up[i]=clock[0])
	ok("purple: an overturned tank gets up a quarter faster",up[0]>0. and absf(up[1]/up[0]-1.25)<.08,"%.2f s against %.2f s"%[up[0],up[1]])
	plain("purple")

# ---------- 9: experience ----------
func test_xp():
	purse(0).tier=3
	var at=arena
	var me=real(0,at,"mammoth","isida")
	var friend=real(0,at+Vector2(6,0),"mammoth","smoky")
	var foe=real(1,at+Vector2(12,0),"wasp","smoky")
	var keep=func(u): sim.drill.start(u,{"type":"stop"})
	friend.body.hp=friend.body.max_hp-200.
	me.c.earned=0.
	sim.fight.stream(me.c,friend.body,true,10.)
	ok("mending what nobody hurt is worth nothing",me.c.earned==0.,"%.0f"%me.c.earned)
	friend.body.hp=friend.body.max_hp
	sim.fight.damage(friend.body,120.,foe.c)
	sim.fight.stream(me.c,friend.body,true,10.)
	ok("mending pays as much as harm, up to what enemies did",absf(me.c.earned-120.)<.01,"%.1f"%me.c.earned)
	sim.fight.damage(friend.body,50.,friend.c)      # his own fire
	sim.fight.stream(me.c,friend.body,true,10.)
	ok("harm he did to himself does not count",absf(me.c.earned-120.)<.01 and friend.c.earned==0.,"%.1f"%me.c.earned)
	foe.c.earned=0.
	var full:float=friend.body.max_hp
	for i in 4:
		friend.body.hp=full
		sim.fight.damage(friend.body,full*.6,foe.c)
	ok("one machine gives no more than its full strength",absf(foe.c.earned-full+120.)<.01,"%.0f of %.0f, 120 given before"%[foe.c.earned,full])
	run(.1)
	ok("and the tank gets exactly that",absf(foe.xp-foe.c.earned)<.01 and absf(me.xp-me.c.earned)<.01 and me.xp>=120.,"%.0f and %.0f"%[foe.xp,me.xp])
	purse(0).tier=1

# ---------- 4: the Builder ----------
func test_builder():
	run(1.)
	var works_=sim.works
	var home=of("builder")[0]
	run(1.)
	ok("builder: full speed on the own floor",home.m.floor_far==0. and sim.traits.builder_pace(home.m)==1.,"%.1f m from it"%home.m.floor_far)
	var far=spot(func(p): return sim.traits.from_floor(0,p,40.)>=40. and not sim.fleet.water.at(p) and not sim.fleet.water.paved(p))
	var near=spot(func(p): return absf(sim.traits.from_floor(0,p,40.)-20.)<3. and not sim.fleet.water.at(p) and not sim.fleet.water.paved(p))
	var a=sim.spawn_worker(0,"builder",far,Vector2.RIGHT)
	var b=sim.spawn_worker(0,"builder",near,Vector2.RIGHT)
	var h=sim.spawn_worker(0,"harvester",spot(func(p): return p.distance_to(far)>6. and p.distance_to(far)<20. and not sim.fleet.water.at(p) and not sim.fleet.water.paved(p)),Vector2.RIGHT)
	h.job.auto=false
	run(3.)
	ok("builder: half speed far from the floor",absf(a.m.wade-.5)<.01,"%.2f"%a.m.wade)
	ok("builder: slower by the distance",b.m.wade>.65 and b.m.wade<.85,"%.2f at %.0f m"%[b.m.wade,b.m.floor_far])
	ok("other machines do not care",h.m.wade==1.,"%.2f"%h.m.wade)
	var f=build("factory")
	build("powerplant")
	var no=works_.produce.can_worker(0,"builder",f)
	ok("builder: no more than three of a side",of("builder").size()==3 and no=="Не больше 3 строителей",no)
	sim.fall(a)
	var wait=works_.produce.can_worker(0,"builder",f)
	ok("builder: a pause after a loss",wait.begins_with("Новый строитель через"),wait)
	run(21.)
	ok("builder: twenty seconds later it may be ordered",works_.produce.can_worker(0,"builder",f)=="",works_.produce.can_worker(0,"builder",f))
	sim.hurt(f,500.)
	var was=f.hp_left
	var r=issue([home],{"type":"repair","target":f})
	run(10.)
	ok("builder: repairs nothing",not sim.orders.can("builder","repair") and r.done.is_empty() and f.hp_left<=was,r.reason)

# ---------- 5: where one may build ----------
func test_zone():
	run(1.)
	var build_=works.build
	var home=of("builder")[0]
	var near=cell("powerplant")
	ok("zone: beside the headquarters as before",build_.can_build(0,"powerplant",near,-1.,false)=="")
	var far=Vector2i(-999,0)
	for r in range(8,30):
		for k in 32:
			var c=build_.cell_of(hq().at+Vector2.from_angle(TAU*k/32.)*r*4.)
			if far.x==-999 and build_.centre(c).distance_to(home.pos())>60. and not build_.in_zone(0,build_.centre(c),4.) and build_.ground_reason(build_.rect_at(build_.centre(c),6.))=="" and sim.field.space(build_.centre(c))>6.: far=c
	var seen:Callable=sim.explored
	sim.explored=Callable()
	var said=build_.can_build(0,"powerplant",far,-1.,false)
	ok("zone: away from the floor and the builders, no",said=="Только у своей земли или рядом со строителем",said)
	var b=sim.spawn_worker(0,"builder",build_.centre(far)+Vector2(12,0),Vector2.RIGHT)
	said=build_.can_build(0,"powerplant",far,-1.,false)
	ok("zone: beside a builder, yes",said=="",said)
	sim.explored=func(_team,_p): return false
	ok("zone: but only on explored ground",build_.can_build(0,"powerplant",far,-1.,false)=="Эта земля ещё не разведана")
	sim.explored=seen
	# the order at a taken place: the builder finds a free one beside it
	var first=build("powerplant")
	var at=build_.cell_of(first.at)
	ok("zone: that place is taken",build_.can_build(0,"powerplant",at,-1.,false)!="")
	var r=issue([home],{"type":"build","what":"powerplant","cell":at})
	var p=build_.plans[0] if build_.plans.size() else null
	ok("zone: the builder finds a free place beside it",r.done==[home] and p!=null and p.cell!=at and Vector2(p.cell-at).length()<=6.5,r.reason+(" %s to %s"%[at,p.cell] if p else ""))

# ---------- 6: taking down ----------
func test_demolish():
	var f=build("factory")
	var plant=build("powerplant")
	var p=purse()
	var price=p.price("factory")
	var money=p.minerals
	var used=p.used()
	ok("demolish: not the headquarters",issue([hq()],{"type":"demolish"}).done.is_empty() and hq().alive)
	s.controls.command("demolish_start")
	s.controls.tick(.6)
	s.controls.command("demolish_stop")
	s.controls.tick(1.)
	ok("demolish: letting go before the second is over keeps it",f.alive and s.controls.demolishing<0.)
	s.selection.set_units([f])
	s.controls.command("demolish_start")
	s.controls.tick(.5)
	s.controls.tick(.6)
	ok("demolish: held for a second it goes, half of the price comes back",not f.alive and absf(p.minerals-money-price*.5)<.01,"%.0f back of %.0f"%[p.minerals-money,price])
	ok("demolish: the energy too",p.used()==used-int(sim.econ.energy.factory),"%d to %d"%[used,p.used()])
	# held on one building, another is selected meanwhile: neither goes, the key has to be pressed anew
	var delete=func(down:bool):
		var e=InputEventKey.new()
		e.physical_keycode=s.controls.keys.demolish
		e.pressed=down
		s.controls._unhandled_input(e)
	var other=build("factory")
	s.selection.set_units([other])
	delete.call(true)
	s.controls.tick(.3)
	ok("demolish: the key is being held",s.controls.demolishing>.2)
	s.selection.set_units([plant])
	for i in 3: s.controls.tick(.5)
	ok("demolish: another selection stops it, both stand",other.alive and plant.alive and s.controls.demolishing<0.)
	s.selection.set_units([other])
	s.controls.tick(1.5)
	ok("demolish: back at the first one it does not go on by itself",other.alive)
	delete.call(false)
	# one more building joins the selection: it was not there when the key went down
	delete.call(true)
	s.controls.tick(.3)
	s.selection.set_units([other,plant])
	for i in 3: s.controls.tick(.5)
	ok("demolish: what joins later does not go down with it",other.alive and plant.alive)
	delete.call(false)
	# the window loses the focus, the key comes up somewhere else
	s.selection.set_units([other])
	delete.call(true)
	s.controls.tick(.2)
	s._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	for i in 3: s.controls.tick(.5)
	ok("demolish: without the window nothing is held",other.alive and s.controls.demolishing<0.)
	delete.call(true)
	for i in 3: s.controls.tick(.5)
	ok("demolish: pressed anew it goes, the other stays",not other.alive and plant.alive)
	delete.call(false)
	s.selection.set_units([hq()])
	s.controls.command("demolish_start")
	ok("demolish: nothing to hold on the headquarters",s.controls.demolishing<0.)
	var plants=p.plants
	issue([plant],{"type":"demolish"})
	ok("demolish: a power plant stops giving",p.plants==plants-1,"%d"%p.plants)
	books("demolish")

# ---------- 7: the drones ----------
func test_drones():
	sim.drones.on=true
	run(1.)
	ok("drones: two for every headquarters",sim.drones.of(0).size()==2 and sim.drones.of(1).size()==2)
	var close=put(0,"powerplant",cell("powerplant"))
	var far=put(0,"powerplant",works.build.cell_of(hq().at+hq().get_meta("front")*52.))
	sim.hurt(close,400.)
	sim.hurt(far,400.)
	var was=close.hp_left
	run(5.)
	ok("drones: nothing under fire",close.hp_left==was,"%.0f"%close.hp_left)
	run(4.)
	was=close.hp_left
	run(10.)
	ok("drones: one percent of the strength a second in peace",absf(close.hp_left-was-close.full*.1)<close.full*.012,"%.0f in 10 s of %.0f"%[close.hp_left-was,close.full])
	ok("drones: only within eight cells of the headquarters",far.at.distance_to(hq().at)>32. and absf(far.hp_left-(far.full-400.))<.01,"%.0f m, %.0f"%[far.at.distance_to(hq().at),far.hp_left])
	# the headquarters goes by numbers of its own
	var book=sim.drones.cfg
	var home=hq()
	close.hp_left=close.full
	far.hp_left=far.full
	sim.hurt(home,home.full*.5)
	var low:float=home.hp_left
	run(float(book.hq_calm)-1.)
	ok("drones: the headquarters waits for a peace of its own length",home.hp_left==low,"%.0f after %.0f s"%[home.hp_left-low,float(book.hq_calm)-1.])
	run(12.)          # the way there and the welding under way
	low=home.hp_left
	run(10.)
	ok("drones: then it is mended at its own pace",absf(home.hp_left-low-home.full*float(book.hq_repair)*10.)<home.full*float(book.hq_repair)*1.2,"%.0f in 10 s of %.0f"%[home.hp_left-low,home.full])
	home.hp_left=home.full
	var mine=sim.drones.of(0)[0]
	var long_=real(1,mine.pos()+Vector2(9,0),"mammoth","railgun")
	run(8.)
	ok("drones: a long gun leaves them alone",sim.drones.of(0).size()==2 and mine.hp_left==float(sim.drones.cfg.hp))
	long_.body.alive=false
	long_.body.hp=0.
	run(2.)
	var gun=real(1,sim.drones.of(0)[0].pos()+Vector2(7,0),"mammoth","flamethrower")
	run(20.,func(): return sim.drones.of(0).size()<2)
	ok("drones: a short gun brings one down",sim.drones.of(0).size()<2,"%d left"%sim.drones.of(0).size())
	gun.body.alive=false
	gun.body.hp=0.
	run(3.)
	var n=sim.drones.of(0).size()
	run(30.)
	var early=sim.drones.of(0).size()
	run(12.)
	ok("drones: a new one after forty seconds",early==n and sim.drones.of(0).size()==2,"%d, %d, %d"%[n,early,sim.drones.of(0).size()])
