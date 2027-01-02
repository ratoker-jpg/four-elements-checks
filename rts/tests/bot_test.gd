extends "res://rts/tests/kit.gd"
# The bot: it cannot see through the fog, keeps to its pace, every style gets to an attack, no dead ends,
# the medium one beats a player who does nothing and the easy one loses to the simplest player.
# "blockade.rift": that part on another map.
# auto/run.ps1 check_bot [fog|limits|styles|deadlocks|standing|novice|surrender|blockade|storm|site|ways, comma separated]
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
var parts=["fog","limits","styles","deadlocks","standing","novice","surrender","blockade","storm","site","tier"]

func _initialize(): go.call_deferred()

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		print("  ---- ",name)
		var q=name.split(".")
		var land=q[1] if q.size()>1 else map_name
		if world.map_name!=land: await world.change(land)
		await call("check_"+q[0])
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin(seed_:=1):
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)

func go_on(seconds:float,done:=Callable(),each:=Callable()):
	var until=sim.clock+seconds
	while sim.clock<until and sim.winner<0:
		sim.step(STEP)
		if each.is_valid(): each.call()
		if done.is_valid() and done.call(): return

func untouchable(team:int):
	var u=hq(team)
	u.full=1e9
	u.hp_left=1e9
	u.seen_hp=1e9

# ---------- the fog ----------
func check_fog():
	var forbidden=["sim.units","units_of(","of_body","unit_of(","sim.fleet","sim.fight","sim.purses","drill.","works.build.place","order_tank","order_worker","order_research",".pay(",".earn(",".refund("]
	var found=[]
	for file in DirAccess.get_files_at("res://rts/bot"):
		if not file.ends_with(".gd"): continue
		var lines=FileAccess.get_file_as_string("res://rts/bot/"+file).split("\n")
		for i in lines.size():
			var line:String=lines[i]
			if line.strip_edges().begins_with("#"): continue
			for word in forbidden:
				if not word in line: continue
				# the one window: own things, others only through the fog
				var allowed=file=="view.gd" and ((word=="units_of(" and "sim.units_of(team)" in line) or (word=="sim.units" and ("sim.units_of(team)" in line or "sim.visible_to(team,u)" in line)) or (word=="sim.purses" and "sim.purses[team]" in line))
				if not allowed: found.append("%s:%d %s"%[file,i+1,word])
	ok("the bot reads other units only in view.gd and only through sight, and changes nothing but by orders",found.is_empty(),str(found))
	# the same match twice, only the places of four enemy tanks the bot cannot see differ
	await watched([Vector2(92,70),Vector2(98,60),Vector2(86,82),Vector2(70,96)])      # the first match of a process differs a little: not compared
	var plain=await watched([Vector2(92,70),Vector2(98,60),Vector2(86,82),Vector2(70,96)])
	var far=await watched([Vector2(60,100),Vector2(100,44),Vector2(76,76),Vector2(96,92)])
	var until=minf(150.,minf(plain.sighted,far.sighted))
	var a=before(plain.log,until)
	var b=before(far.log,until)
	for i in mini(a.size(),b.size()):
		if a[i]!=b[i]:
			print("  DIFF ",i," ",a[i]," | ",b[i])
			break
	ok("where hidden enemy tanks stand changes not one order",a==b and a.size()>=8 and until>=60.,"%d and %d orders in %.0f s"%[a.size(),b.size(),until])
	ok("they are not in the bot's view while hidden",not far.in_view_early and not plain.in_view_early)
	var near=await watched([Vector2(-40,-50),Vector2(-34,-56),Vector2(-46,-44),Vector2(-30,-50)])
	ok("the same tanks in sight do change its orders",before(near.log,until)!=a,"first seen at %.0f s"%near.sighted)

func before(log:Array,until:float)->Array: return log.filter(func(q): return q[0]<until-1.).map(func(q): return str(q))

func watched(places:Array)->Dictionary:
	begin()
	untouchable(1)
	var rng=[sim.rng.state,sim.fleet.rng.state,sim.fight.rng.state]
	var hidden=[]
	for p in places:
		var t=sim.spawn_tank(1,["wasp","smoky",0,0],p,Vector2.DOWN)
		if t:
			sim.drill.start(t,{"type":"hold"})
			hidden.append(t)
	sim.rng.state=rng[0]
	sim.fleet.rng.state=rng[1]
	sim.fight.rng.state=rng[2]
	var bot=Bot.join(sim,0,"medium",1,"tech")
	bot.keep_log=true
	var out={"sighted":INF,"in_view_early":false,"log":bot.log}
	go_on(150.,Callable(),func():
		if out.sighted==INF and hidden.any(func(t): return t.alive and sim.visible_to(0,t)): out.sighted=sim.clock
		if sim.clock<20. and bot.view.seen.any(func(u): return u in hidden): out.in_view_early=true)
	await close()
	return out

# ---------- the pace ----------
func check_limits():
	begin(3)
	var bots=[Bot.join(sim,0,"medium",3,"rush"),Bot.join(sim,1,"easy",3)]
	for b in bots: b.keep_log=true
	go_on(600.)
	for i in 2:
		var most=0
		var log:Array=bots[i].log
		var first=0
		var gap=INF
		for k in log.size():
			while log[k][0]-log[first][0]>60.: first+=1
			most=maxi(most,k-first+1)
			if k: gap=minf(gap,log[k][0]-log[k-1][0])
		var limit=[120,40][i]
		ok("%s gives no more than %d orders in any minute"%[bots[i].level,limit],most<=limit and most>5,"most %d, shortest pause %.2f s"%[most,gap])
	await close()

# ---------- every style ----------
func check_styles():
	for style in ["rush","economy","tech"]:
		begin(5)
		untouchable(1)
		var bot=Bot.join(sim,0,"medium",5,style)
		bot.cfg=bot.cfg.duplicate()
		bot.cfg.smart=false          # the style alone, no changing of mind
		bot.cfg.wave=0
		go_on(720.,func(): return not bot.war.attacks.is_empty())
		var w=works.stats[0]
		ok("style %s: from the start to an attack"%style,not bot.war.attacks.is_empty() and works.log[0].has("factory") and w.tanks>=4,
			"attack %s, tanks %d, buildings %d, tier %d"%[str(bot.war.attacks.slice(0,1)),w.tanks,w.built,purse(0).tier])
		await close()

# ---------- no dead ends ----------
func kill(list:Array):
	for u in list: sim.hurt(u,1e9)
func standing_of(kind:String)->int: return of(kind).filter(func(u): return u.progress>=1.).size()

func check_deadlocks():
	begin(2)
	untouchable(1)
	var bot=Bot.join(sim,0,"medium",2,"economy")
	bot.cfg=bot.cfg.duplicate()
	bot.cfg.all_in=1e9
	go_on(200.)
	ok("a base stands after 200 s",standing_of("separator")>=1 and standing_of("factory")>=1 and standing_of("powerplant")>=1)
	kill(of("separator"))
	go_on(120.,func(): return standing_of("separator")>=1)
	ok("a lost separator is put up again",standing_of("separator")>=1,"clock %d"%sim.clock)
	kill(of("powerplant"))
	go_on(150.,func(): return standing_of("powerplant")>=1)
	ok("lost power plants are put up again",standing_of("powerplant")>=1)
	kill(of("factory"))
	go_on(150.,func(): return standing_of("factory")>=1)
	ok("a lost factory is put up again",standing_of("factory")>=1)
	rich(0,300,0)
	kill(of("factory")+of("harvester"))
	go_on(150.,func(): return of("harvester").size()>=2)
	ok("factory and harvesters lost: the factory comes back and makes new ones",standing_of("factory")>=1 and of("harvester").size()>=2,"%d harvesters"%of("harvester").size())
	rich(0,300,0)
	kill(of("harvester")+of("builder"))
	go_on(90.,func(): return of("harvester").size()>=2 and of("builder").size()>=1)
	ok("all workers lost, money left: new ones are trained",of("harvester").size()>=2 and of("builder").size()>=1,"%d and %d"%[of("harvester").size(),of("builder").size()])
	# money spent ahead on a queue, then everything that brings more is gone
	rich(0,300,0)
	go_on(60.,func(): return of("factory").any(func(u): return u.job.queue.size()>0))
	kill(of("harvester"))
	purse(0).pay(purse(0).minerals)
	# what is queued may be cheap: leave just so much that taking it back pays for a harvester, and not without
	var back=0.
	for b in of("factory"):
		for i in b.job.queue.size(): back+=b.job.queue[i].cost*(float(sim.econ.refund_started) if i==0 else 1.)
	purse(0).earn(maxf(0.,float(sim.econ.price.harvester)-back))
	ok("the money left alone buys no harvester",purse(0).minerals<float(sim.econ.price.harvester),"%d in hand, %d in the queues"%[purse(0).minerals,back])
	go_on(90.,func(): return of("harvester").size()>=1)
	ok("no harvester and no money: the queue is taken back for a harvester",of("harvester").size()>=1,"money %d"%purse(0).minerals)
	# nothing to take back at all: by the rules there is no more income, the army must still go
	for b in of("factory")+of("separator")+of("powerplant"): sim.hurt(b,1e9)
	for u in [hq(0)]: while not u.job.queue.is_empty(): works.produce.cancel(u)
	works.research[0]=null
	kill(of("harvester")+of("builder"))
	while of("tank").size()<6: sim.spawn_tank(0,["wasp","smoky",0,0],hq(0).at+Vector2(20,20),Vector2.DOWN)
	purse(0).pay(purse(0).minerals)
	bot.war.next_wave=0.
	bot.war.since=sim.clock
	go_on(240.,func(): return bot.war.state!="hold")
	ok("nothing left to earn with: the tanks attack",bot.war.state!="hold",bot.war.state)
	ok("books balance",absf(purse(0).minerals-purse(0).balance())<.01,"%.3f"%(purse(0).minerals-purse(0).balance()))
	await close()

# ---------- giving up (brief 67) ----------
func army(team:int,n:int,at:Vector2,gun:="smoky",hull:="hunter")->Array:
	var out=[]
	for i in n: out.append(sim.spawn_tank(team,[hull,gun,1,1],sim.field.settle(at+Vector2(i%4*5.-8.,i/4*5.-5.),2.5),Vector2.DOWN))
	return out

func check_surrender():
	# nothing to rebuild with and nothing to fight with: after a minute the base goes up
	for side in [["gives up","broke and weak",false,0],["a builder left","has a builder",true,0],["a strong army left","has an army",false,6]]:
		begin(7)
		var bot=Bot.join(sim,1,"medium",7,"economy")
		works.produce.rescued=[true,true]          # the one free builder of a lifetime has been spent
		if not side[2]: kill(of("builder",1))
		army(0,8,hq(0).at+hq(0).get_meta("front")*30.)
		if side[3]: army(1,side[3],hq(1).at+hq(1).get_meta("front")*30.)
		for u in sim.units_of(0): u.order={"type":"hold"}
		go_on(50.)
		var early=sim.winner>=0 or not hq(1).alive
		go_on(40.)
		if side[1]=="broke and weak":
			ok("no factory, no builder, a weak army: the base blows up after a minute, not at once",not early and sim.winner==0 and not sim.units_of(1).any(func(u): return u.building() and u.alive),"winner %d at %.0f s"%[sim.winner,sim.clock])
		else: ok("a side that %s fights on"%side[1],sim.winner<0 and hq(1).alive,"winner %d"%sim.winner)
		await close()

# ---------- the ways out of the bases, map by map ----------
# What the bot knew before the second way of a flat base was looked for: the feet of the ramps, else one point of the road.
func old_ways(war,a:Vector2,b:Vector2)->Array:
	var out=[]
	for q in sim.stage.map.data.get("ramps",[]):
		var c:Vector2=sim.stage.map.pt([float(q.cell[0])+float(q.size[0])*.5,float(q.cell[1])+float(q.size[1])*.5])
		if c.distance_to(a)>war.NEAR: continue
		var down:Vector2={"+x":Vector2.RIGHT,"-x":Vector2.LEFT,"+z":Vector2.DOWN,"-z":Vector2.UP}[q.down]
		var foot:Vector2=sim.field.settle(c+down*(float(q.size[0] if down.x!=0. else q.size[1])*2.+8.),2.5)
		if foot.distance_to(a)>=c.distance_to(a) and not out.any(func(o): return o.distance_to(foot)<25.): out.append(foot)
	if out.is_empty():
		var one=war.way_out(a,b,[])
		if one: out.append(one[0])
	return out

func check_ways():
	var was=map_name
	for q in JSON.parse_string(FileAccess.get_file_as_string("res://maps/index.json")).maps:
		map_name=q.id
		if world.map_name!=map_name: await world.change(map_name)
		begin(1)
		var war=Bot.join(sim,0,"medium",1).war
		var n:int=sim.sides.size()
		var gone=[]          # a way known before that is no longer there
		var walled=[]        # a way nobody can stand at or drive to
		var many=[]          # seat by seat: how many ways, to every rival seat
		var before=0
		var added=0
		for a in n:
			var row=[]
			for b in n:
				if a==b: continue
				var from:Vector2=hq(a).at
				var ways=war.exits(from,hq(b).at)
				var old=old_ways(war,from,hq(b).at)
				before+=old.size()
				added+=ways.size()-old.size()
				row.append(ways.size())
				for w in old: if not ways.any(func(v): return v.distance_to(w)<4.): gone.append([a,b,w.round()])
				for w in ways:
					var road=sim.field.route(from+from.direction_to(hq(b).at)*14.,w)
					if sim.field.space(w)<2. or road.is_empty() or road[-1].distance_to(w)>6.: walled.append([a,b,w.round()])
			row.sort()
			many.append(row)
		ok("%s: every way known before is still there"%map_name,gone.is_empty(),"%d before, %d added %s"%[before,added,str(gone)])
		ok("%s: every way can be stood at and driven to"%map_name,walled.is_empty(),str(walled))
		ok("%s: the bases are equal in ways"%map_name,many.all(func(r): return r==many[0]),str(many))
		await close()
	map_name=was

# ---------- the blockade and the way out of it ----------
func check_blockade():
	begin(9)
	var bot=Bot.join(sim,0,"medium",9,"economy")
	var war=bot.war
	var ways=war.exits(hq(1).at,hq(0).at)
	ok("the ways down from the other base are found by the bot",ways.size()>=2 and ways.all(func(w): return w.distance_to(hq(1).at)<90. and sim.field.space(w)>=2.),str(ways))
	untouchable(1)
	for u in sim.units_of(1): if u.combat(): sim.hurt(u,1e9)
	bot.cfg=bot.cfg.duplicate()
	bot.cfg.all_in=1e9
	bot.cfg.first=1.
	bot.cfg.big_after=0      # this match is asked about the blockade, not about when the first wave may go
	army(0,16,war.gather_point())
	war.next_wave=0.
	go_on(150.,func(): return war.state=="siege")
	ok("much stronger than the other side, the army goes to hold its ways down first",war.state=="siege" and war.sieges==1,war.state)
	var best=[0]
	go_on(60.,Callable(),func():
		var held=ways.filter(func(w): return sim.units_of(0).filter(func(u): return u.kind=="tank" and u.pos().distance_to(w)<22.).size()>=2).size()
		best[0]=maxi(best[0],held))
	if best[0]<2:
		print("  ways ",ways," theirs ",hq(1).at," mine ",hq(0).at," state ",war.state," for ",snappedf(war.view.now()-war.since,.1))
		for u in sim.units_of(0): if u.kind=="tank": print("  ",u.id," post ",war.posts.get(u.id,-1)," wave ",war.wave.has(u.id)," at ",u.pos().round()," order ",u.order.get("type")," to ",u.order.get("point",Vector2.ZERO).round()," why ",u.m.why)
	ok("there are machines at two ways down at once",best[0]>=2,"%d held"%best[0])
	go_on(180.,func(): return war.state!="siege")
	ok("the blockade ends by itself and everything goes in",war.state!="siege",war.state)
	await close()
	# shut in: the enemy stands at a way down
	begin(9)
	bot=Bot.join(sim,0,"medium",9,"economy")
	war=bot.war
	bot.cfg=bot.cfg.duplicate()
	bot.cfg.all_in=1e9
	var way:Vector2=war.exits(hq(0).at,Vector2.ZERO)[0]
	var foes=army(1,7,way,"smoky","titan")
	for u in foes: u.order={"type":"hold"}
	var mine=army(0,3,war.gather_point())
	go_on(20.)
	# who has seen them and is already on the way home is not fed to them
	var home:Vector2=war.gather_point()
	var out=sim.units_of(0).filter(func(u): return u.kind=="tank" and u.pos().distance_to(way)<28. and u.pos().distance_to(home)>12. and not (u.order.type=="move" and u.order.point.distance_to(home)<8.)).size()
	if out:
		var known=war.view.foe_tanks()
		print("  sees ",known.size()," of ",foes.size(),", power mine ",int(war.power(war.view.of("tank")))," theirs ",int(war.power(known))," at ",known.map(func(f): return f.pos().round()))
		for u in sim.units_of(0): if u.kind=="tank" and u.pos().distance_to(way)<28.: print("  near the way down: ",u.type()," ",u.pos()," order ",u.order.get("type")," to ",u.order.get("point")," why ",u.m.why," scout ",war.scout==u.id," raider ",war.raiders.has(u.id)," grab ",war.grab.has(u.id)," wave ",war.wave.has(u.id)," way ",way," gather ",war.gather_point())
	ok("outgunned at its own way down, the bot does not feed its machines into it one by one",out==0,"%d at the enemy"%out)
	army(0,14,war.gather_point(),"thunder","titan")
	go_on(60.,func(): return sim.units_of(0).filter(func(u): return u.kind=="tank" and u.pos().distance_to(way)<35.).size()>=6)      # titans, and on some maps a longer road
	var burst=sim.units_of(0).filter(func(u): return u.kind=="tank" and u.pos().distance_to(way)<35.).size()
	if burst<6: for u in sim.units_of(0): if u.kind=="tank": print("  ",u.type()," at ",u.pos().round()," order ",u.order.get("type")," to ",u.order.get("point",Vector2.ZERO).round()," way ",way.round())
	ok("with enough gathered they all break out at once",burst>=6,"%d at the enemy"%burst)
	await close()

# ---------- T2 against the clock (check of brief 226, finding 2; brief 240) ----------
# An enemy that does not go away from the base must not keep the headquarters on T1: past "latest" the deadline wins
# when there is money for the research and the defence both, and past "latest" + "storm" in any case.
# The intruder stands 38 m from the headquarters, lasts and does not shoot. The bot builds for 150 s, the clock is
# then set forward and the purse is held at `money`.
func besieged(style:String,money:float,from:float,until:float)->float:
	begin(3)
	var bot=Bot.join(sim,0,"medium",3,style)
	untouchable(0)
	untouchable(1)
	var at:Vector2=hq(0).at+hq(0).get_meta("front")*38.
	var foe=sim.spawn_tank(1,["hunter","smoky",0,0],sim.field.settle(at,2.5),Vector2.DOWN)
	foe.order={"type":"hold"}
	foe.body.max_hp=1e9
	foe.body.hp=1e9
	var mute=func(): foe.body.cooldown=100.
	go_on(150.,Callable(),mute)
	ok("%s: the intruder is seen at the base"%style,not bot.war.threats().is_empty())
	ok("%s: T1 when the clock is set forward"%style,purse().tier==1 and works.research[0]==null)
	sim.clock=from
	var started=[INF]
	go_on(until-from,func(): return started[0]<INF,func():
		foe.body.cooldown=100.
		if works.research[0]!=null:
			started[0]=sim.clock
			return
		purse().minerals=money
		purse().elements=100.)
	await close()
	return started[0]

func check_tier():
	var q=JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json")).t2
	var latest=float(q.latest)
	var limit=latest+float(q.get("storm",60.))
	var t=await besieged("tech",1300.,latest-60.,latest+20.)
	ok("enemy at the base, money for both: T2 is not begun before its latest time",t>=latest,"%.0f s"%t)
	ok("enemy at the base, money for both: T2 is begun at its latest time",t<=latest+10.,"%.0f s, latest %.0f"%[t,latest])
	t=await besieged("economy",150.,latest-5.,limit+30.)
	ok("enemy at the base, money for the research only: the storm puts T2 off",t>=limit,"%.0f s, limit %.0f"%[t,limit])
	ok("enemy at the base, money for the research only: but not past the limit",t<=limit+10.,"%.0f s, limit %.0f"%[t,limit])
	# the two rules of the bot that the other checks switch off (brief 240, finding 5 of the check of 226)
	# T2 by how things stand: before the latest time it waits for the army of its character and not against the stronger
	begin(3)
	var bot=Bot.join(sim,0,"medium",3,"tech")
	var want:int=bot.book.styles.tech.t2_army
	sim.clock=200.
	army(0,want-1-of("tank").size(),bot.war.gather_point())      # the match itself starts it with some
	bot.view.refresh()
	ok("T2 by how things stand: not before the army of its character is there",not bot.t2_ready(),"%d of %d tanks"%[bot.view.of("tank").size(),want])
	army(0,1,bot.war.gather_point()+Vector2(0,8))
	bot.view.refresh()
	ok("T2 by how things stand: at once when it is there, long before the latest time",bot.t2_ready(),"%d tanks at %.0f s"%[bot.view.of("tank").size(),sim.clock])
	bot.view.ghosts[-1]={"value":1e4,"pos":hq(1).at,"kind":"tank","team":1,"time":sim.clock}
	ok("T2 by how things stand: not while the enemy known of is much stronger",not bot.t2_ready())
	await close()
	# the medium one sends no big wave before "big_after"
	begin(3)
	bot=Bot.join(sim,0,"medium",3,"rush")
	var from=float(bot.cfg.big_after)
	army(0,14,bot.war.gather_point())
	sim.clock=from-1.
	bot.war.next_wave=0.
	bot.view.refresh()
	ok("the medium one: no big wave before 4:00",from>=240. and not bot.war.launch_now(bot.war.tanks()),"%d tanks at %.0f s"%[bot.war.tanks().size(),sim.clock])
	sim.clock=from+1.
	ok("and the same army goes right after it",bot.war.launch_now(bot.war.tanks()),"%.0f s"%sim.clock)
	await close()

# ---------- the storm ----------
# Past the guards to the walls means past them: one order, not "drive in" and "stand and fight" by turns.
func check_storm():
	begin(9)
	var bot=Bot.join(sim,0,"medium",9,"economy")
	var war=bot.war
	go_on(2.)
	untouchable(1)
	for u in sim.units.values(): if u.combat(): sim.fall(u)
	sim.clock=700.
	var walls:Vector2=hq(1).at
	var front:Vector2=hq(1).get_meta("front")
	var guards=army(1,3,sim.field.settle(walls+front*34.,3.),"smoky","mammoth")
	var wave=army(0,6,sim.field.settle(walls+front*58.,3.),"smoky","hunter")
	for u in guards+wave:
		u.body.max_hp=1e6
		u.body.hp=1e6
	for u in guards: sim.drill.start(u,{"type":"hold"})
	for u in wave: war.wave[u.id]=true
	war.state="attack"
	war.since=sim.clock
	var last={}
	var turns=[0]
	var at=[-1.]
	var from=sim.clock
	go_on(40.,func(): return at[0]>=0.,func():
		for u in wave:
			if last.has(u.id) and last[u.id]=="move" and u.order.type=="attack_move": turns[0]+=1
			last[u.id]=u.order.type
		if at[0]<0. and wave.filter(func(u): return u.order.type=="attack" and u.order.get("target")==hq(1)).size()>=4: at[0]=sim.clock-from)
	ok("on the way to the walls nobody is told to stop and fight",turns[0]==0,"%d orders taken back"%turns[0])
	ok("four of six are at the walls in half a minute, guards or no guards",at[0]>=0. and at[0]<30.,"%.1f s, distances %s"%[at[0],str(wave.map(func(u): return int(u.pos().distance_to(walls))))])
	await close()

# ---------- a site nobody can reach ----------
func check_site():
	begin(3)
	untouchable(1)
	var bot=Bot.join(sim,0,"medium",3,"economy")
	go_on(60.)
	var build=works.build
	var land=Rect2(world.map.org+Vector2.ONE*4.,Vector2(world.map.cells)*4.-Vector2.ONE*8.)
	var home=build.cell_of(hq(0).at)
	var site=null
	for x in range(-20,21):
		for y in range(-20,21):
			if site: break
			var c=home+Vector2i(x,y)
			var r=build.rect_at(build.centre(c),4.)
			if not land.encloses(r) or build.taken().any(func(q): return r.grow(4.).intersects(q[0]) or r.intersects(q[1])): continue
			if build.approachable(0,build.centre(c),4.): continue
			works.raise_building(0,"powerplant",build.centre(c),0.,35.)
			site=of("powerplant").filter(func(u): return u.at==build.centre(c))[0]
	ok("there is a place no builder can drive up to",site!=null)
	if site:
		var built:int=works.stats[0].built
		var orders:int=bot.count
		go_on(240.)
		ok("the bot cancels a begun site it cannot reach",not site.alive,"alive %s, orders %d"%[site.alive,bot.count-orders])
		ok("and goes on with the rest of the base",works.stats[0].built-built>=2,"%d buildings finished in 240 s"%(works.stats[0].built-built))
	await close()

# ---------- against people ----------
func check_standing():
	for team in [1,0]:
		for seed_ in [1,2]:
			begin(seed_+team*10)
			var bot=Bot.join(sim,team,"medium",seed_)
			go_on(540.)
			ok("medium (side %d, seed %d, %s) destroys a player who does nothing within 9 minutes"%[team,seed_,bot.styles[0][1]],sim.winner==team,
				"winner %d at %.0f s, their headquarters %d"%[sim.winner,sim.clock,sim.bases[1-team].hp_left if sim.bases[1-team].alive else 0])
			await close()

# The simplest sensible player: one of everything, harvesters, tanks, at eleven tanks all go.
var think=0.
var attacked=false
func count(type:String)->int:
	return of(type).size()+works.build.plans.filter(func(p): return p.team==0 and p.type==type).size()
func build(type:String):
	var b=of("builder")
	if b.is_empty() or b[0].order.type=="build": return
	var c=cell(type)
	if c.x!=-999: issue(b,{"type":"build","what":type,"cell":c})
func play():
	var p=purse()
	if count("powerplant")<1: build("powerplant")
	elif count("separator")<1: build("separator")
	elif count("factory")<1: build("factory")
	elif p.spare()<4 and p.supply()<p.cap() and count("powerplant")<3: build("powerplant")
	var f=of("factory").filter(func(u): return u.progress>=1.)
	var army=of("tank")
	if f:
		# workers are made at the factory and share its line with the tanks
		var queued:Array=f[0].job.queue
		var coming=queued.filter(func(q): return q.get("kind","")=="").size()
		if of("harvester").size()+queued.size()-coming<4 and queued.size()<2: issue(f,{"type":"train","what":"harvester"})
		if army.size()+coming<12 and queued.size()<2:
			var n=works.stats[0].tanks+coming
			var kit=[["wasp","smoky"],["hornet","smoky"],["wasp","railgun"]][n%3]
			issue(f,{"type":"produce","hull":kit[0],"gun":kit[1]})
	if f and f[0].job.rally==Vector2.INF:
		issue(f,{"type":"rally","point":sim.field.settle(hq().at+hq().get_meta("front")*26.,2.5)})
	for u in army:
		if works.pending(u)>0: issue([u],{"type":"upgrade","part":"gun" if u.body.turret_mod<=u.body.hull_mod else "hull"})
	if not attacked and army.size()>=11: attacked=true
	if not attacked: return
	var goal=hq(1).at+hq(1).get_meta("front")*12.
	var near=army.filter(func(u): return u.idle() and u.pos().distance_to(hq(1).at)<60.)
	if near and sim.visible_to(0,hq(1)): issue(near,{"type":"attack","target":hq(1)})
	var back=army.filter(func(u): return u.idle() and (u.pos().distance_to(hq(1).at)>=60. or not sim.visible_to(0,hq(1))))
	if back: issue(back,{"type":"attack_move","point":goal})

# Six games at least (RTS_SEEDS asks for more), and three ends of a game are told apart: won, lost, not over in a quarter
# of an hour. Bad is a game lost, or fewer than two won: a game that only ran out of time says little.
func check_novice():
	var won=0
	var lost=0
	var games:=maxi(6,int(OS.get_environment("RTS_SEEDS")))
	for seed_ in range(1,games+1):
		begin(seed_)
		var bot=Bot.join(sim,1,"easy",seed_)
		think=0.
		attacked=false
		go_on(900.,Callable(),func():
			think-=STEP
			if think<=0.:
				think=1.
				play())
		print("  easy (",bot.styles[0][1],") against the simplest player: winner ",sim.winner," at ",int(sim.clock)," s, bot attacks ",bot.war.attacks)
		won+=int(sim.winner==0)
		lost+=int(sim.winner==1)
		await close()
	ok("the simplest player never loses to the easy bot and beats it",lost==0 and won>=2,"won %d, lost %d, not over %d"%[won,lost,games-won-lost])
