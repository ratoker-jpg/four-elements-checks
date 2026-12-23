extends "res://rts/tests/kit.gd"
# Modes: 1x1, 2x2, 1x2, every side for itself. auto/run.ps1 check_modes [part]
#   rules          alliances, shared sight, no harm to friends, defeat and victory
#   orphan         a bot whose own headquarters fell fights on beside its ally
#   game.<map>.<preset>[.<faction>]   bots on every seat, from the start to a victory, no picture
# Without a part: all of them, two at a time.
const Lobby=preload("res://rts/ui/lobby.gd")
const Maps=preload("res://rts/maps.gd")
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
const LIMIT=2700.

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var part=args[0] if args.size()>0 and args[0]!="" else "rules"
	if part=="rules": await rules()
	elif part=="orphan": await orphan()
	else:
		var q=part.split(".")
		await game(q[1],q[2],q[3] if q.size()>3 else "green")
	print("END PASS ",passed," BAD ",failed)
	quit()

func lobby(map:String,preset:String,me:="green")->RefCounted:
	var l=Lobby.new()
	l.set_faction(0,me)
	for i in l.maps.size(): if l.maps[i].id==map: l.map=i
	l.preset(preset)
	for i in l.maps.size(): if l.maps[i].id==map: l.map=i
	return l

var on_stage=""
func put_map(map:String):
	if on_stage==map: return
	map_name=map
	if world==null: await stage()
	else: await world.change(map)
	on_stage=map

func begin(sides:Array,kind:String,seed_:=1,fog:=true):
	s=Session.new()
	root.add_child(s)
	s.start(world,kind,0,sides.duplicate(true))
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	if fog: Senses.headless(sim)

func go_on(seconds:float,done:=Callable()):
	var until=sim.clock+seconds
	while sim.clock<until and sim.winner<0:
		sim.step(STEP)
		if done.is_valid() and done.call(): return

func fell(team:int): sim.hurt(sim.bases[team],1e9)

# ---------- the rules ----------
func rules():
	lobbies()
	await put_map("four")
	await allies()
	await endings()
	await put_map("pass")
	await seats()
	await put_map("duel")
	await seats()

func lobbies():
	var l=Lobby.new()
	ok("the duel of the lobby is as before: green north-west against purple",l.sides().map(func(q): return [q.faction,q.hq])==[["green",1],["purple",3]],str(l.sides()))
	for preset in ["1x1","2x2","1x2","ffa"]:
		for faction in ["cyan","green","yellow","purple"]:
			l=lobby("duel" if preset=="1x1" else "four",preset,faction)
			var sides=l.sides()
			var colours={}
			var places={}
			for q in sides:
				colours[q.faction]=true
				places[q.hq]=true
			ok("%s, I am %s: can start, colours and places differ"%[preset,faction],l.reason()=="" and sides[0].faction==faction and colours.size()==sides.size() and places.size()==sides.size(),"%s %s"%[l.reason(),str(sides)])
	var facts=Maps.info("pass").facts.wasp_s
	var order=Maps.info("pass").places.map(func(p): return int(p.hq))
	l=lobby("pass","2x2")
	var hq=l.sides().map(func(q): return order.find(int(q.hq)))
	var road=func(a,b): return float(facts["%d-%d"%[mini(a,b),maxi(a,b)]])
	ok("on the pass the allies are neighbours, not across the ridge",road.call(hq[0],hq[1])<30. and road.call(hq[2],hq[3])<30.,"%.1f and %.1f s"%[road.call(hq[0],hq[1]),road.call(hq[2],hq[3])])
	l=lobby("four","1x1")
	for i in l.maps.size(): if l.maps[i].id=="four": l.map=i
	var two=l.seating()
	ok("two on a map of four take opposite corners",two.has(1) and two.has(0) or two.has(3) and two.has(2),str(two))
	l=lobby("duel","ffa")
	l.map=0
	ok("four on the map of two cannot start and are told why",l.reason()!="",l.reason())

func allies():
	var l=lobby("four","2x2")
	begin(l.sides(),"bare",1,true)
	ok("two camps of two",sim.allies(0)==[0,1] and sim.allies(2)==[2,3] and sim.hostile(0,2) and not sim.hostile(0,1),str(sim.camps))
	var away:Vector2=sim.bases[1].at.lerp(Vector2.ZERO,.35)
	var mate=sim.spawn_tank(1,["wasp","smoky",0,0],away,Vector2.DOWN)
	go_on(1.)
	var v=sim.vision
	ok("what the ally's tank sees, I see and have explored",v.sees(0,mate.pos()) and v.explored_at(0,mate.pos()) and v.sees(0,sim.bases[1].at))
	ok("a rival sees neither",not v.sees(2,mate.pos()) and not v.sees(2,sim.bases[0].at))
	ok("one pair of eyes for an alliance, another for the other",v.sides[0]==v.sides[1] and v.sides[2]==v.sides[3] and v.sides[0]!=v.sides[2])
	var mine=sim.spawn_tank(0,["hunter","thunder",0,0],mate.pos()+Vector2(9,0),Vector2.LEFT)
	var r=sim.orders.issue(0,[mine],{"type":"attack","target":mate},false)
	ok("an ally cannot be ordered to be shot",r.done.is_empty() and r.reason!="",r.reason)
	# side by side for twenty seconds: nobody of an alliance is hurt
	var house=sim.bases[1].hp_left
	var near=sim.spawn_tank(0,["hunter","railgun",0,0],sim.bases[1].at+sim.bases[1].get_meta("front")*14.,Vector2.UP)
	go_on(20.)
	ok("allies side by side do not shoot each other",mate.hp()==mate.max_hp() and mine.hp()==mine.max_hp() and near.hp()==near.max_hp() and sim.bases[1].hp_left==house)
	# a shell among friends and a rival: only the rival suffers
	var foe=sim.spawn_tank(2,["mammoth","smoky",0,0],mate.pos()+Vector2(-7,0),Vector2.RIGHT)
	var had=foe.hp()
	var friends=mate.hp()+mine.hp()
	go_on(20.,func(): return not foe.alive)
	ok("a rival among them is shot by both, the splash spares friends",foe.hp()<had and (mate.hp()+mine.hp())<=friends,"rival %d -> %d"%[had,foe.hp()])
	await close()

func endings():
	var l=lobby("four","2x2")
	begin(l.sides(),"duel",1,true)
	var won=[-1]
	sim.over.connect(func(w): won[0]=w)
	var supply=purse(0).supply()
	fell(0)
	go_on(1.)
	ok("my headquarters down, the ally holds: the match goes on and I am not out",sim.lost[0] and not sim.defeated(0) and sim.winner<0 and won[0]<0)
	var tanks=of("tank",0)
	var r=sim.orders.issue(0,tanks,{"type":"move","point":sim.bases[1].at+Vector2(10,10)},false)
	ok("I still command what is left",r.done.size()==tanks.size() and tanks.size()>0,r.reason)
	ok("the energy of the fallen headquarters went with it",purse(0).supply()<supply or supply==0,"%d -> %d"%[supply,purse(0).supply()])
	go_on(20.)
	ok("a side without a headquarters lives on",of("harvester",0).size()>0 and sim.winner<0)
	ok("and still sees with the ally",sim.vision.sees(0,sim.bases[1].at))
	fell(1)
	ok("both headquarters of the team down: out, and the others have not won yet only if two camps stand",sim.defeated(0) and sim.defeated(1) and sim.winner>=2 and sim.won(2) and sim.won(3) and not sim.won(0),str(sim.winner))
	ok("the signal names a winner of the other team",won[0]==sim.winner)
	ok("the fallen take no orders",sim.orders.issue(0,of("tank",0),{"type":"stop"},false).done.is_empty())
	await close()
	l=lobby("four","ffa")
	begin(l.sides(),"duel",1,true)
	fell(2)
	ok("every side for itself: a fallen one is out at once, the rest fight on",sim.defeated(2) and sim.winner<0 and not sim.defeated(0))
	fell(3)
	ok("two left: no winner",sim.winner<0)
	fell(1)
	ok("one left: the winner",sim.winner==0 and sim.won(0) and not sim.won(1),str(sim.winner))
	await close()
	l=lobby("four","1x2")
	begin(l.sides(),"duel",1,true)
	ok("one against two",sim.allies(0)==[0] and sim.allies(1)==[1,2] and sim.sides.size()==3)
	fell(1)
	ok("one of the two falls: nothing is decided",sim.winner<0 and not sim.defeated(1))
	fell(2)
	ok("both fall: the one wins",sim.won(0),str(sim.winner))
	await close()
	await leftovers()

# Every side for itself: what a side out of the game leaves behind blows up, and hurts nobody.
func mine(team:int)->Array: return sim.units_of(team).filter(func(u): return u.alive)
func leftovers():
	var runs=[]
	for again in 2:
		begin(lobby("four","ffa").sides(),"duel",3,true)
		go_on(2.)
		# tanks of side 1 and a tank of side 0 face to face, a worker of side 0 beside them
		var h=of("harvester",0)[0]
		var at:Vector2=hq(0).at+hq(0).get_meta("front")*30.
		var three=[]
		for i in 3: three.append(sim.spawn_tank(1,["hunter","smoky",1,1],sim.field.settle(at+Vector2(i*5-5,14),2.),Vector2.UP))
		for i in 40: sim.spawn_tank(1,["wasp","smoky",0,0],sim.field.settle(hq(1).at+hq(1).get_meta("front")*(22.+i/8*4.)+Vector2(i%8*4.-14.,0),2.),Vector2.UP)
		# a base of side 1: two finished buildings and one begun
		for type in ["powerplant","separator"]: put(1,type,cell(type,1))
		works.raise_building(1,"powerplant",works.build.centre(cell("powerplant",1)),0.,35.)
		var had:int=mine(1).size()
		var kills:int=works.stats[0].killed
		var lost_tanks:int=works.stats[0].lost
		var taken:float=h.hp_left
		var watcher=sim.spawn_tank(0,["mammoth","smoky",0,0],sim.field.settle(at,3.),Vector2.DOWN)
		var whole:float=watcher.hp()
		var xp:float=watcher.xp
		fell(1)
		var buildings:int=mine(1).filter(func(u): return u.building()).size()
		var blows=[]
		var began:float=sim.clock
		var gone_at=func(u): if u.team==1: blows.append(snappedf(sim.clock-began,.01))
		sim.unit_gone.connect(gone_at)
		go_on(5.)
		var left=mine(1).size()
		var crews=sim.fight.crews.filter(func(c): return c.team==1 and c.tank.alive).size()
		if again==0:
			ok("five seconds after a side is out it has no machine and no building left",buildings==3 and left==0 and crews==0,"of %d (%d buildings besides the headquarters): %d units, %d crews"%[had,buildings,left,crews])
			ok("they blow up one after another, not all at once",blows.size()>=40 and blows[-1]-blows[0]>2.5 and blows[-1]<=4.,"%d blasts from %.2f to %.2f s"%[blows.size(),blows[0] if blows else 0.,blows[-1] if blows else 0.])
			ok("nobody else is hurt by it and nobody earns by it",watcher.hp()==whole and h.hp_left==taken and watcher.xp==xp and works.stats[0].killed==kills and works.stats[0].lost==lost_tanks,"the tank %d -> %d, experience %.1f -> %.1f"%[int(whole),int(watcher.hp()),xp,watcher.xp])
			ok("the other three play on",sim.winner<0 and [0,2,3].all(func(n): return mine(n).size()>0 and not sim.defeated(n)))
		go_on(20.)
		runs.append([snappedf(sim.clock,.01),blows,mine(0).size(),mine(2).size(),mine(3).size(),int(watcher.hp())])
		await close()
	ok("and the match stays repeatable",runs[0]==runs[1],str(runs[0].slice(2)))
	# a team with one headquarters left keeps everything
	begin(lobby("four","2x2").sides(),"duel",1,true)
	go_on(2.)
	var before=mine(0).size()+mine(1).size()
	var own=mine(0).filter(func(u): return not u.building()).size()
	fell(0)
	go_on(5.)
	ok("with the ally's headquarters standing nothing of the side blows up",mine(0).size()>=own and mine(1).size()>0 and sim.doomed.is_empty(),"%d units before, %d after"%[before,mine(0).size()+mine(1).size()])
	await close()

# As endings(), but with bots on every seat: the match keeps the side in the game, so must the one who plays it.
func orphan():
	await put_map("four")
	begin(lobby("four","2x2").sides(),"duel",3,true)
	var bots=[]
	for team in 4: bots.append(Bot.join(sim,team,"medium",3+team,"economy"))
	go_on(150.)
	# money, energy and machines enough: nothing but the bot itself can be the reason to stand still
	for i in 3: put(2,"powerplant",cell("powerplant",2))
	rich(2)
	var front=hq(2).at+hq(2).get_meta("front")*30.
	for i in 6: sim.spawn_tank(2,["hunter","smoky",1,1],sim.field.settle(front+Vector2(i%3*5.,i/3*5.),2.5),Vector2.DOWN)
	go_on(2.)
	fell(2)
	ok("the side stays in the match: the ally holds",sim.lost[2] and not sim.defeated(2) and sim.winner<0 and sim.bases[3].alive)
	var orders=bots.map(func(b): return b.count)
	var made:int=works.stats[2].tanks
	var at={}
	for u in of("tank",2): at[u.id]=u.pos()
	go_on(120.)
	var moved=of("tank",2).filter(func(u): return at.has(u.id) and at[u.id].distance_to(u.pos())>12.).size()+at.keys().filter(func(id): return not sim.units.has(id)).size()
	ok("its bot goes on giving orders",bots[2].count-orders[2]>=5,"%d in two minutes, the others %s"%[bots[2].count-orders[2],str([0,1,3].map(func(n): return bots[n].count-orders[n]))])
	ok("its factories go on",works.stats[2].tanks>made,"%d tanks more, %d minerals"%[works.stats[2].tanks-made,purse(2).minerals])
	ok("its tanks do not stand where they stood",moved>=at.size()/2,"%d of %d"%[moved,at.size()])
	ok("no order goes against the ally",not of("tank",2).any(func(u): return u.order.type=="attack" and not sim.hostile(2,u.order.target.team)))
	await close()

# Seats nobody took are free ground, the taken ones stay walls.
func seats():
	var l=lobby(on_stage,"1x1")
	for i in l.maps.size(): if l.maps[i].id==on_stage: l.map=i
	begin(l.sides(),"duel",1,false)
	var used=l.seating()
	var bad=[]
	for q in world.map.data.buildings:
		if q.type!="hq": continue
		var room=sim.field.space(world.map.pt(q.at))
		if (int(q.team) in used)!=(room<.5): bad.append([q.team,room])
	ok("%s for two: the empty places are open ground, the taken ones are walls"%on_stage,bad.is_empty(),"%s used %s"%[str(bad),str(used)])
	await close()
	if on_stage=="pass":
		begin(lobby("pass","2x2").sides(),"duel",1,false)
		var closed=world.map.data.buildings.filter(func(q): return q.type=="hq" and sim.field.space(world.map.pt(q.at))<.5).size()
		ok("a match after it with all four seats: walls again",closed==4,str(closed))
		await close()

# ---------- a whole game of bots ----------
func game(map:String,preset:String,faction:String):
	await put_map(map)
	var l=lobby(map,preset,faction)
	var sides=l.sides()
	begin(sides,"duel",7,true)
	# the first camp plays medium, the others easy: a game that ends
	var bots=[]
	for team in sides.size():
		bots.append(Bot.join(sim,team,"medium" if not sim.hostile(0,team) else "easy",7+team))
	var friendly=[0]
	var helped=[]
	var won=[-1]
	sim.over.connect(func(w): won[0]=w)
	for b in bots: b.keep_log=true
	var wall=Time.get_ticks_msec()
	var mark=120.
	while sim.clock<LIMIT and sim.winner<0:
		sim.step(STEP)
		for b in bots:
			if b.war.chosen>=0 and not sim.hostile(b.team,b.war.chosen): friendly[0]+=1
		if sim.clock>=mark:
			mark+=120.
			print("  t ",int(sim.clock)," hq ",range(sides.size()).map(func(n): return int(sim.bases[n].hp_left))," tanks ",range(sides.size()).map(func(n): return of("tank",n).size())," wall ",(Time.get_ticks_msec()-wall)/1000)
	wall=(Time.get_ticks_msec()-wall)/1000.
	var down=range(sides.size()).filter(func(n): return sim.lost[n])
	print("  ",map," ",preset," as ",faction,": winner ",sim.winner," (",sides[maxi(0,sim.winner)].faction,") at ",int(sim.clock)," s, wall ",wall," s, headquarters down ",down,", attacks ",bots.map(func(b): return b.war.attacks.size()))
	ok("%s %s: played to a victory"%[map,preset],sim.winner>=0 and won[0]==sim.winner,"clock %d"%sim.clock)
	if sim.winner>=0:
		ok("%s %s: every rival headquarters is down, one of the winners' stands"%[map,preset],range(sides.size()).all(func(n): return sim.lost[n] if sim.hostile(sim.winner,n) else true) and not sim.lost[sim.winner],str(down))
	ok("%s %s: every side built an army and the winners attacked"%[map,preset],range(sides.size()).all(func(n): return works.stats[n].tanks>=1) and bots.any(func(b): return b.war.attacks.size()>0),str(range(sides.size()).map(func(n): return works.stats[n].tanks)))
	ok("%s %s: no bot aimed at a friend"%[map,preset],friendly[0]==0,str(friendly[0]))
	await close()
