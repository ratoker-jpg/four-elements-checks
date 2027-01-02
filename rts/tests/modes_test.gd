extends "res://rts/tests/kit.gd"
# Modes: 1x1, 2x2, 1x2, every side for itself. auto/run.ps1 check_modes [part]
#   rules          alliances, shared sight, no harm to friends, defeat and victory
#   fallen         a side whose headquarters fell is out at once, whole base and army, and its ally fights on
#   road           late in a match of many a pack goes round a crowd on the short road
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
	elif part=="fallen": await fallen()
	elif part=="road": await road()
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
	ok("my headquarters down, the ally holds: I am out, the match is not lost",sim.lost[0] and sim.out(0) and not sim.defeated(0) and not sim.out(1) and sim.winner<0 and won[0]<0)
	var r=sim.orders.issue(0,of("tank",0)+of("harvester",0),{"type":"move","point":sim.bases[1].at+Vector2(10,10)},false)
	ok("no order is taken from a side that is out, and it is told why",r.done.is_empty() and r.reason!="",r.reason)
	ok("the energy of the fallen headquarters went with it",purse(0).supply()<supply or supply==0,"%d -> %d"%[supply,purse(0).supply()])
	go_on(20.)
	ok("nothing of it is left, its ally is whole",mine(0).is_empty() and of("harvester",1).size()>0 and sim.winner<0,"%d left"%mine(0).size())
	ok("and it still sees with the ally",sim.vision.sees(0,sim.bases[1].at))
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

# ---------- one of a team is out ----------
# Bots on the seats, a base worth the name and an army for every side.
func four(preset:String,seed_:int,warm:=60.,idle:=[])->Array:
	begin(lobby("four",preset).sides(),"duel",seed_,true)
	var bots=[]
	for team in sim.sides.size():
		bots.append(null if team in idle else Bot.join(sim,team,"medium",seed_+team,"economy"))
	for team in sim.sides.size():
		for type in ["powerplant","separator","factory"]: put(team,type,cell(type,team))
		var front=hq(team).at+hq(team).get_meta("front")*30.
		for i in 6: sim.spawn_tank(team,["hunter","smoky",1,1],sim.field.settle(front+Vector2(i%3*5.,i/3*5.),2.5),Vector2.DOWN)
	go_on(warm)
	return bots

# What the match looks like, to the last digit.
func trace()->Array:
	var out=[snappedf(sim.clock,.01),sim.winner,sim.lost.duplicate()]
	for u in sim.units.values(): out.append([u.id,u.team,u.kind,u.alive,u.pos(),u.hp_left if u.building() else u.hp() if u.combat() else u.hp_left])
	for n in sim.sides.size(): out.append([purse(n).minerals,purse(n).elements])
	return out

func fallen():
	await put_map("four")
	await player_out()
	await ally_out()
	await rival_out()
	await both_out()
	await dead_weight()
	await no_waste()
	await old_way()
	for preset in ["1x1","ffa"]: await untouched(preset)

# The seat of the player: nobody plays it here, the ally is a bot.
func player_out():
	var bots=four("2x2",3,60.,[0])
	rich(0)
	# a tank in the line, a site begun, a line of study, an object taken and what it gave
	var works_=of("factory",0)
	issue(works_,{"type":"produce","hull":"wasp","gun":"smoky"})
	issue(of("hq",0),{"type":"research"})
	works.raise_building(0,"powerplant",works.build.centre(cell("powerplant",0)),0.,35.)
	var things=sim.objects
	var pads:bool=things.pads.size()>1
	if pads:
		things.pads[0].owner=0
		things.pads[0].wait=60.
		things.pads[1].holder=0
		things.pads[1].hold=1.
	var ids=things.cfg.buffs.keys().filter(func(k): return things.cfg.buffs[k].has("effect"))
	var good=ids.filter(func(k): return not things.cfg.buffs[k].get("enemy",false))
	var bad=ids.filter(func(k): return things.cfg.buffs[k].get("enemy",false))
	things.give(0,good[0])
	things.give(1,good[0])
	if bad: things.give(0,bad[0])
	var running:int=things.effects.size()
	var notes=[]
	sim.note.connect(func(team,t): if team==0: notes.append(t))
	var over=[false]
	sim.over.connect(func(_w): over[0]=true)
	var mate:int=mine(1).size()
	var had:int=mine(0).size()
	var orders:int=bots[1].count
	var blows=[]
	var began:float=sim.clock
	sim.unit_gone.connect(func(u): if u.team==0: blows.append(snappedf(sim.clock-began,.01)))
	fell(0)
	ok("the player is out, the alliance is not: no end of the match",sim.out(0) and not sim.defeated(0) and sim.winner<0 and not over[0])
	ok("in plain words",notes.has(sim.ALONE) and s.ui.state.message==sim.ALONE,str(notes))
	ok("no order for what still stands, no tank, no building",issue(of("tank",0),{"type":"stop"}).done.is_empty() and issue(of("factory",0),{"type":"train","what":"harvester"}).done.is_empty() and issue(of("builder",0),{"type":"build","what":"separator","cell":cell("separator",0)}).done.is_empty())
	ok("what it held and what it had set going is gone, the ally's stays",things.pads.all(func(p): return p.owner!=0 and p.holder!=0) and things.effects.size()>0 and things.effects.all(func(e): return e.team==1 and e.by==1),"%d effects of %d, objects %s"%[things.effects.size(),running,str(pads)])
	things.paint()             # an object that is shut and nobody's
	go_on(1.)
	ok("the blasts go one after another",blows.size()>0 and mine(0).size()>0,"%d gone, %d wait"%[blows.size(),mine(0).size()])
	go_on(4.)
	ok("five seconds later nothing of the player is left",mine(0).is_empty() and sim.doomed.is_empty() and blows[-1]<=4.,"%d units, %d blasts, the last at %.2f s"%[had,blows.size(),blows[-1]])
	ok("the ally's base stands",mine(1).size()>=mate-2 and sim.bases[1].alive,"%d -> %d"%[mate,mine(1).size()])
	go_on(60.)
	s.ui.refresh()
	ok("the ally plays on",bots[1].count>orders and sim.winner<0 and mine(0).is_empty(),"%d orders"%(bots[1].count-orders))
	ok("the words stay on the screen and the end of the match is not shown",s.ui.state.message==sim.ALONE and not s.ui.state.defeated and s.ui.state.summary=="",s.ui.state.message)
	ok("the player looks with the ally's eyes",mine(1).all(func(u): return sim.visible_to(0,u)))
	# the ally wins: so does the player
	fell(2)
	fell(3)
	ok("the ally won: both won",over[0] and sim.won(0) and sim.won(1) and not sim.won(2),str(sim.winner))
	await close()

func ally_out():
	var bots=four("2x2",4,60.,[0])
	var own:int=mine(0).size()
	fell(1)
	var orders:int=bots[1].count
	go_on(30.)
	ok("the ally of the player is out: its things are gone, the player's stand",sim.out(1) and not sim.out(0) and not sim.defeated(1) and mine(1).is_empty() and mine(0).size()>=own-2,"%d and %d of %d"%[mine(1).size(),mine(0).size(),own])
	ok("its bot is silent",bots[1].count==orders,"%d orders"%(bots[1].count-orders))
	ok("the player still commands and nothing is written on the screen for good",not issue(of("tank",0),{"type":"stop"}).done.is_empty() and s.ui.words()!=sim.ALONE)
	fell(0)
	ok("then the player's falls: lost",sim.defeated(0) and sim.defeated(1) and sim.won(2) and sim.won(3) and not sim.won(0),str(sim.winner))
	await close()

func rival_out():
	var bots=four("2x2",5,60.,[0])
	var mate:int=mine(3).size()
	fell(2)
	go_on(30.)
	ok("one of the rivals is out: its things are gone, the other one fights on",sim.out(2) and not sim.defeated(2) and mine(2).is_empty() and mine(3).size()>=mate-2 and sim.winner<0,"%d and %d of %d"%[mine(2).size(),mine(3).size(),mate])
	ok("the bots of the others go on, and none aims at what is gone",bots[1].count>0 and bots[3].count>0 and bots[1].war.chosen!=2 and bots[1].view.ghosts.values().all(func(g): return g.team!=2))
	ok("a side that is out holds nobody from giving up",sim.outmatched(3,1e6))
	fell(3)
	ok("the second falls: victory",sim.won(0) and sim.won(1),str(sim.winner))
	await close()

# Not one step of the match between the two.
func both_out():
	four("2x2",6,20.)
	var over=[]
	sim.over.connect(func(w): over.append(w))
	var had:int=mine(2).size()+mine(3).size()-2
	fell(2)
	fell(3)
	ok("both headquarters of a team in one tick: one end of the match, the others won",over.size()==1 and sim.won(0) and sim.won(1) and sim.defeated(2) and sim.defeated(3),str(over))
	ok("everything of both waits for its blast once",sim.doomed.size()==had and sim.doomed.map(func(q): return q[1]).all(func(id): return sim.doomed.filter(func(q): return q[1]==id).size()==1),"%d of %d"%[sim.doomed.size(),had])
	await close()
	# one from either team
	four("2x2",7,20.)
	fell(0)
	fell(2)
	go_on(6.)
	ok("one of each team in one tick: both are gone, the other two play on",mine(0).is_empty() and mine(2).is_empty() and mine(1).size()>0 and mine(3).size()>0 and sim.winner<0)
	await close()

# Nothing of a side that is out acts in the seconds before its blast, and nobody reckons with it. The ally lives.
func dead_weight():
	var asks=[]
	var dirs=["res://rts/"]
	while dirs:
		var dir:String=dirs.pop_back()
		for d in DirAccess.get_directories_at(dir): if d!="tests": dirs.append(dir+d+"/")
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and not f in ["match.gd","shell.gd","ui_state.gd"] and "defeated(" in FileAccess.get_file_as_string(dir+f): asks.append(f)
	ok("only the end of the match asks for the whole alliance",asks.is_empty(),str(asks))
	four("2x2",10,5.,[0,1,2,3])
	for n in 4:
		rich(n)
		purse(n).tier=3
		for i in 2: put(n,"powerplant",cell("powerplant",n))
	var gun=put(0,"turret",cell("turret",0))
	var ear=put(0,"radar",cell("radar",0))
	var foe_gun=put(2,"turret",cell("turret",2))
	var foe=sim.spawn_tank(2,["wasp","smoky",0,0],sim.field.settle(gun.at+hq(0).get_meta("front")*10.,2.5),Vector2.DOWN)
	var mine_=sim.spawn_tank(0,["wasp","smoky",0,0],sim.field.settle(foe_gun.at+hq(2).get_meta("front")*10.,2.5),Vector2.DOWN)
	go_on(1.)
	ok("before: the turrets see their prey",sim.posts.prey(gun,foe) and sim.posts.prey(foe_gun,mine_))
	var fire=null
	var mate=null
	var had=0.
	# a centre with a spent charge: thirty seconds are left of it
	var charge=func()->float:
		works.late.trade.waiting[0]=[30.]
		works.late.trade.step(1.)
		return works.late.trade.waiting[0][0]
	if works.get("late"):
		put(0,"market",cell("market",0))
		ok("before: a charge comes back",charge.call()<30.)
		fire=put(0,"reactor",cell("reactor",0))
		mate=sim.spawn_tank(1,["mammoth","smoky",0,0],sim.field.settle(fire.at+hq(0).get_meta("front")*8.,2.5),Vector2.DOWN)
		sim.drill.start(mate,{"type":"hold"})
		had=mate.hp()
		works.late.drive.ignite(fire)
	ok("before: neither post is dumb",not sim.posts.dumb(gun) and not sim.posts.dumb(ear))
	fell(0)
	ok("out: its turret and its radar are dumb",sim.posts.dumb(gun) and sim.posts.dumb(ear))
	ok("out: nobody's turret wastes a shell on it",not sim.posts.prey(foe_gun,mine_))
	if works.get("late"):
		ok("out: its charges do not come back",charge.call()==30.,"%.0f"%charge.call())
		go_on(5.)
		ok("out: its burning reactor harms nobody",not fire.alive and mate.alive and mate.hp()==had,"the ally's tank %d -> %d"%[int(had),int(mate.hp())])
	if sim.get("comeback"):
		var help=sim.comeback
		help.level[0]=1
		help.weigh()
		ok("out: no help for it",help.level[0]==0)
		# the richest rival of side 2 was side 0; side 1 is what is left to be measured against
		purse(0).mined=1e6
		help.weigh()
		ok("out: its riches are nobody's measure",is_equal_approx(help.share[2],help.worth(2)/help.worth(1)),"%.2f"%help.share[2])
	await close()

# A gun with a tank of a side that is out near by and one of its living ally farther off.
func no_waste():
	four("2x2",11,2.,[0,1,2,3])
	var at:Vector2=sim.field.settle(hq(2).at+hq(2).get_meta("front")*34.,4.)
	# it looks at the near one: with "aim" (rules.json) a gun counts the time its turret needs, and one in front of it may come first
	var gun=sim.spawn_tank(2,["mammoth","smoky",0,0],at,Vector2.RIGHT)
	var living=sim.spawn_tank(1,["mammoth","smoky",0,0],sim.field.settle(at+Vector2(0,15),2.5),Vector2.UP)
	var near=sim.spawn_tank(0,["mammoth","smoky",0,0],sim.field.settle(at+Vector2(7,0),2.5),Vector2.UP)
	for u in [gun,living,near]:
		u.body.max_hp=1e6
		u.body.hp=1e6
		sim.drill.start(u,{"type":"hold"})
	# nobody else has a say in it
	for u in sim.units.values(): if u.combat() and not u in [gun,living,near]: sim.fall(u)
	go_on(1.5)
	ok("before: the gun is on the nearest one",gun.c.foe==near.body)
	fell(0)
	go_on(.6)
	var on=[0,0,0]
	for i in 40:
		sim.step(STEP)
		if not near.alive: break
		on[0]+=1
		if gun.c.foe==near.body: on[1]+=1
		if gun.c.foe==living.body: on[2]+=1
	ok("no gun wastes its shells on what waits for the blast: it turns to the living",on[0]>10 and on[1]==0 and on[2]>0,"%d steps, %d at the fallen, %d at the living"%on)
	await close()

func old_way():
	four("2x2",8,5.)
	sim.book.out.each=false
	fell(0)
	go_on(5.)
	ok("the switch off: a side with an ally keeps what it has, as before",mine(0).size()>0 and sim.doomed.is_empty() and not sim.out(0) and not issue(of("tank",0),{"type":"stop"}).done.is_empty())
	sim.book.out.each=true
	await close()

# A duel and every side for itself: the same match to the last digit, the rule on or off.
func untouched(preset:String):
	var runs=[]
	for each in [true,true,false]:            # the first match of a process differs a little: not compared
		four(preset,9,40.)
		sim.book.out.each=each
		var last:int=sim.sides.size()-1
		sim.hurt(sim.bases[last],1e9)
		for i in 50: sim.step(STEP)           # in a duel this is the end, the blasts go on after it
		var at=trace()
		for i in (1500 if sim.winner<0 else 100): sim.step(STEP)
		runs.append([at,trace()])
		sim.book.out.each=true
		await close()
	ok("%s: the rule changes nothing"%preset,runs[1]==runs[2],"%d units"%runs[1][0].size())

# ---------- the other road ----------
func road():
	for map in ["crater","four","pass"]:
		await put_map(map)
		begin(lobby(map,"ffa").sides(),"duel",1,true)
		var war=Bot.join(sim,0,"medium",1).war
		var said=[]
		var far=true
		for b in range(1,4):
			var two=war.roads(hq(0).at,hq(b).at)
			if two[1].is_empty(): said.append("%d: %d m, no other"%[b,two[0].size()*8])
			else:
				var gap=two[1].map(func(q): return q.distance_to(war.middle(two[0]))).min()
				if gap<war.ASIDE-6.: far=false
				said.append("%d: %d and %d m, %d m apart"%[b,two[0].size()*8,two[1].size()*8,gap])
		ok("%s: the other road keeps clear of the middle of the short one"%map,far,", ".join(said))
		if map=="crater": ok("crater: there is one to every neighbour",said.all(func(q): return not "no other" in q))
		await close()
	await put_map("crater")
	begin(lobby("crater","ffa").sides(),"duel",1,true)
	var bot=Bot.join(sim,0,"medium",1,"economy")
	go_on(2.)
	sim.parts.erase(bot)          # it is asked by hand here
	bot.cfg=bot.cfg.duplicate()
	bot.cfg.other_road=true       # whatever bot.json says now
	var war=bot.war
	sim.clock=700.
	var g:Vector2=war.gather_point()
	for u in of("tank",0): u.body.alive=false          # those of the start have no say in it
	var pack=[]
	var send=func(n:int,seen:={}):
		var list=[]
		for i in n: list.append(sim.spawn_tank(0,["hunter","smoky",1,1],sim.field.settle(g+Vector2(i%2*5.-3.,i/2*5.-3.),2.5),Vector2.DOWN))
		pack.append_array(list)
		war.state="attack"
		for u in list: war.wave[u.id]=true
		bot.view.refresh()
		bot.view.ghosts.merge(seen)
		bot.last=-9.
		war.attack()
	send.call(4)
	var p:Vector2=war.target()
	var two=war.roads(hq(0).at,p)
	var goes=func(u): return u.order.get("click",u.order.point)
	ok("nobody known on the short road: straight there",pack.slice(0,4).all(func(u): return u.order.type=="attack_move" and goes.call(u).distance_to(p)<12.) and war.detours==0)
	# of a third side: of the one it goes for they would make it change its mind about the goal
	var third:int=range(1,4).filter(func(n): return n!=war.aim)[0]
	# eight tanks seen in the middle of it
	for i in 8: bot.view.ghosts[-1-i]={"value":20.,"pos":war.middle(two[0])+Vector2(i%4*3.,i/4*3.),"kind":"tank","team":third,"time":sim.clock}
	send.call(4)
	var via:Vector2=war.middle(two[1])
	ok("a crowd there: the next pack takes the other road",war.detours==1 and pack.slice(4,8).all(func(u): return u.order.type=="move" and goes.call(u).distance_to(via)<8.),str(pack.slice(4,8).map(func(u): return u.order.type)))
	ok("and goes on to the same headquarters after it",pack.slice(4,8).all(func(u): return u.queue.size()==1 and u.queue[0].type=="attack_move" and u.queue[0].click.distance_to(p)<5.))
	send.call(0)
	ok("it is not turned back on the way",pack.slice(4,8).all(func(u): return u.order.type=="move") and war.detours==1)
	ok("those already under way are left alone",pack.slice(0,4).all(func(u): return u.order.type=="attack_move"))
	# the same crowd on the other road too
	for i in 8: bot.view.ghosts[-20-i]={"value":20.,"pos":via+Vector2(i%4*3.,i/4*3.),"kind":"tank","team":third,"time":sim.clock}
	send.call(2)
	ok("both roads are full: the short one",war.detours==1 and pack.slice(8,10).all(func(u): return u.order.type=="attack_move"))
	for i in 8: bot.view.ghosts.erase(-20-i)
	bot.view.ghosts.clear()
	var near=[INF]
	go_on(90.,func():
		for u in pack.slice(4,8): if u.alive: near[0]=minf(near[0],u.pos().distance_to(via))
		return pack.slice(4,8).all(func(u): return not u.alive or u.order.type!="move"))
	ok("it drives by the other road and turns to the headquarters there",near[0]<12. and pack.slice(4,8).any(func(u): return u.alive and u.order.type=="attack_move"),"%.0f m from its middle"%near[0])
	sim.clock=500.
	send.call(2)
	ok("before the tenth minute as it was",war.detours==1 and pack.slice(10,12).all(func(u): return u.order.type!="move" or goes.call(u).distance_to(via)>20.))
	sim.clock=800.
	bot.cfg.other_road=false
	# its own tanks stand there by now and see that it is empty: the crowd is told of after the look round
	var crowd={}
	for i in 8: crowd[-1-i]={"value":20.,"pos":war.middle(two[0])+Vector2(i%4*3.,i/4*3.),"kind":"tank","team":third,"time":sim.clock}
	send.call(4,crowd)
	ok("switched off: straight into the crowd, as it was",war.crowd(two[0])>=war.CROWDED and war.detours==1 and pack.slice(12,16).all(func(u): return u.order.type=="attack_move"),str(pack.slice(12,16).map(func(u): return u.order.type)))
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
