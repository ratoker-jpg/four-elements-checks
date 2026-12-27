extends "res://rts/tests/kit.gd"
# The hard bot (brief 95): every part of it is measured with it and without it.
# auto/run.ps1 check_hardbot [rules|eager|focus, comma separated]
# checkseries_hard <map>.<half>: matches against the medium one, only on GitHub ("check.sh <branch> checkseries_hard").
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Focus=preload("res://rts/bot/focus.gd")
const Match=preload("res://rts/match.gd")
const STEP=.04
const PAIRS=[["cyan","green"],["cyan","yellow"],["cyan","purple"],["green","yellow"],["green","purple"],["yellow","purple"]]

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var parts=Array(args[0].split(",")) if args.size()>0 and args[0]!="" else ["rules","eager","focus"]
	if "." in parts[0]: map_name=parts[0].split(".")[0]
	await stage()
	for name in parts:
		print("  ---- ",name)
		if name.begins_with("diag"): await diag(int(name.substr(4)))
		elif name.begins_with("vs-"): await versus(name.split("-")[1],int(name.split("-")[2]))
		elif "." in name: await series(int(name.split(".")[1]))
		else: await call("check_"+name)
	print("END PASS ",passed," BAD ",failed)
	quit()

func begin(seed_:=1):
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)

func go_on(seconds:float,each:=Callable()):
	var until=sim.clock+seconds
	while sim.clock<until and sim.winner<0:
		sim.step(STEP)
		if each.is_valid(): each.call()

func untouchable(team:int):
	var u=hq(team)
	u.full=1e9
	u.hp_left=1e9
	u.seen_hp=1e9

# ---------- the levels ----------
func check_rules():
	begin()
	var parts=func(name:String):
		var b=Bot.new(sim,1,name,1)
		return [b.level,b.eager!=null,b.focus!=null,int(b.cfg.apm),int(b.cfg.get("builders",1))]
	var medium:Array=parts.call("medium")
	var easy:Array=parts.call("easy")
	ok("the medium and the easy one have no part of the hard one",medium==["medium",false,false,120,1] and easy==["easy",false,false,40,1],"%s %s"%[medium,easy])
	var hard:Array=parts.call("hard")
	ok("the hard one is eager and gathers its fire: 180 orders a minute and two builders",hard==["hard",true,true,180,2],str(hard))
	ok("a part is switched off by name",parts.call("hard-eager")==["hard",false,true,120,1] and parts.call("hard-focus")==["hard",true,false,180,2],"%s %s"%[parts.call("hard-eager"),parts.call("hard-focus")])
	ok("the lobby lets the hard one be chosen",not Lobby.soon("hard"))
	# a setting given to the medium one later reaches the hard one too: base.gd asks for some of them without a default
	var levels:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json")).levels
	var missing:Array=levels.medium.keys().filter(func(key): return not levels.hard.has(key))
	ok("the hard one has every setting of the medium one",missing.is_empty(),str(missing))
	await close()

# ---------- money does not lie (item 1) ----------
# Side 0 of the level against the medium one, the headquarters of both out of harm's way, fifteen minutes.
func household(level:String,seed_:int)->Dictionary:
	begin(seed_)
	untouchable(0)
	untouchable(1)
	var bot=Bot.join(sim,0,level,seed_)
	Bot.join(sim,1,"medium",seed_)
	var out={"idle":0.,"time":0.,"banked":[],"at10":0,"apm":0.,"tanks":0,"sped":0,"over":0,"peak":0.}
	var mark=[1.,60.]
	go_on(900.,func():
		if sim.clock<mark[0]: return
		mark[0]+=1.
		for f in of("factory"):
			if f.progress<1.: continue
			out.time+=1.
			if f.job.queue.is_empty(): out.idle+=1.
		if sim.clock>=mark[1]:
			mark[1]+=60.
			out.banked.append(int(purse(0).minerals))
			if absf(sim.clock-600.)<2.: out.at10=int(purse(0).minerals))
	out.tanks=works.stats[0].tanks
	out.apm=bot.count/(sim.clock/60.)
	out.sped=bot.eager.sped if bot.eager else 0
	out.over=bot.over[0]
	out.peak=bot.own_peak/1000.
	await close()
	return out

func check_eager():
	var sums={}
	for level in ["hard","hard-eager"]:
		var sum={"idle":0.,"time":0.,"at10":0.,"tanks":0,"money":[],"apm":0.,"sped":0,"over":0,"peak":0.}
		for seed_ in [1,2]:
			var q:Dictionary=await household(level,seed_)
			sum.idle+=q.idle
			sum.time+=q.time
			sum.at10+=q.at10*.5
			sum.tanks+=q.tanks
			sum.money.append(q.banked)
			sum.apm+=q.apm*.5
			sum.sped+=q.sped
			sum.over+=q.over
			sum.peak=maxf(sum.peak,q.peak)
		sums[level]=sum
		print("  %s: gates idle %.1f %%, minerals in hand at 10 min %d, tanks %d, orders/min %.0f, speed orders %d, thinking over 4 ms %d, peak %.1f ms"%[level,100.*sum.idle/maxf(1.,sum.time),sum.at10,sum.tanks,sum.apm,sum.sped,sum.over,sum.peak])
		print("  minerals by minute: ",sum.money)
	var with_:Dictionary=sums["hard"]
	var without:Dictionary=sums["hard-eager"]
	var idle=func(q): return 100.*q.idle/maxf(1.,q.time)
	# two matches: Windows and Linux play the same code into different ones, 6.7 and 8.9 % on the same commit, so the line
	# is above that spread and the part is held to what it does against itself switched off
	ok("with it the gates stand idle less than 11 % of the time and a third less than without",idle.call(with_)<11. and idle.call(with_)<idle.call(without)*.67,"%.1f %% against %.1f %% without"%[idle.call(with_),idle.call(without)])
	ok("with it less than 250 minerals lie in hand at the tenth minute",with_.at10<250.,"%d against %d without"%[with_.at10,without.at10])
	ok("and more tanks are made",with_.tanks>without.tanks,"%d against %d"%[with_.tanks,without.tanks])

# ---------- gathered fire (item 3) ----------
# Two equal squads, one of them gathers its fire; then the same from the other side. What is left tells who won.
func duel(side:int,seed_:int,gathers:bool)->Dictionary:
	begin(seed_)
	untouchable(0)
	untouchable(1)
	var bot=Bot.new(sim,side,"hard",seed_)
	var from:Array=[sim.field.settle(hq(0).at.lerp(hq(1).at,.34),4.),sim.field.settle(hq(0).at.lerp(hq(1).at,.66),4.)]
	for u in sim.units_of(0)+sim.units_of(1): if u.combat(): sim.fight.damage(u.body,1e9,null)      # sim.hurt leaves a tank alone
	for team in 2:
		var dir:Vector2=(from[1-team]-from[team]).normalized()
		for i in 10:
			var kit=[["hunter","smoky",1,1],["viking","smoky",1,1],["hornet","railgun",1,1],["hunter","smoky",1,1],["viking","isida",1,1]][i%5]
			var at:Vector2=from[team]-dir*float(i/5)*6.+dir.orthogonal()*(i%5-2)*6.
			sim.spawn_tank(team,kit,sim.field.settle(at,2.5),dir)
	var think=[0.,0.]
	var until=sim.clock+150.
	while sim.clock<until:
		sim.step(STEP)
		think[0]-=STEP
		think[1]-=STEP
		if think[0]<=0.:
			think[0]=.5
			bot.view.refresh()
		bot.view.seen=bot.view.seen.filter(func(u): return u.alive)
		if gathers: bot.focus.step(STEP)
		if think[1]>0.: continue
		think[1]=1.
		var alive=[0,0]
		for team in 2:
			var tanks=sim.units_of(team).filter(func(u): return u.kind=="tank" and u.alive)
			alive[team]=tanks.size()
			var idle=tanks.filter(func(u): return u.order.type=="idle")
			var foes=sim.units_of(1-team).filter(func(u): return u.kind=="tank" and u.alive)
			if idle and foes: issue(idle,{"type":"attack_move","point":foes[0].pos()},false,team)
		if alive[0]==0 or alive[1]==0: break
	var out={"mine":sim.army_of(side),"theirs":sim.army_of(1-side),"killed":works.stats[1-side].lost,"lost":works.stats[side].lost,"volleys":bot.focus.volleys}
	out.won=int(out.mine>out.theirs)
	await close()
	return out

func check_focus():
	var sums={}
	for gathers in [true,false]:
		var sum={"won":0,"mine":0.,"theirs":0.,"killed":0,"lost":0,"volleys":0}
		for side in 2:
			for seed_ in range(1,11):
				var q:Dictionary=await duel(side,seed_,gathers)
				for k in sum: sum[k]+=q[k]
		sums[gathers]=sum
		print("  gathered fire %s: won %d of 20, value left %d against %d, destroyed %d, lost %d, volleys %d"%[gathers,sum.won,sum.mine,sum.theirs,sum.killed,sum.lost,sum.volleys])
	var a:Dictionary=sums[true]
	ok("with it the side gets the better of an equal squad: more is left and more is destroyed than lost",a.mine>a.theirs and a.killed>a.lost and a.volleys>0,"%d against %d, %d for %d"%[a.mine,a.theirs,a.killed,a.lost])
	ok("and more than the same side gets without it",a.mine-a.theirs>sums[false].mine-sums[false].theirs,"%d against %d without"%[a.mine-a.theirs,sums[false].mine-sums[false].theirs])

# ---------- matches against the medium one ----------
# One half of the six pairs of factions; the hard one takes each side in turn.
func series(half:int):
	for i in range(half*3,half*3+3):
		var pair:Array=PAIRS[i]
		var side=i%2
		var seed_=95+i
		Match.forced=pair if side==0 else [pair[1],pair[0]]
		begin(seed_)
		var levels=["medium","medium"]
		levels[side]="hard"+(OS.get_environment("RTS_HARD_OFF") if OS.has_environment("RTS_HARD_OFF") else "")
		var bots=[Bot.join(sim,0,levels[0],seed_),Bot.join(sim,1,levels[1],seed_)]
		var started=Time.get_ticks_msec()
		var dug=[0,0]
		sim.unit_gone.connect(func(u): if u.kind=="harvester": dug[u.team]+=1)
		go_on(1800.)
		var who="hard" if sim.winner==side else ("medium" if sim.winner==1-side else "nobody")
		var h=bots[side]
		print("  GAME map=%s hard=%s medium=%s side=%d winner=%s at=%d tanks=%d/%d lost=%d/%d damage=%d/%d harvesters_lost=%d/%d thinking_peak=%.1f over4ms=%d wall=%d"%[map_name,pair[0],pair[1],side,who,sim.clock,
			works.stats[side].tanks,works.stats[1-side].tanks,works.stats[side].lost,works.stats[1-side].lost,works.stats[side].damage,works.stats[1-side].damage,
			dug[side],dug[1-side],h.own_peak/1000.,h.over[0],(Time.get_ticks_msec()-started)/1000])
		ok("match %d is played out"%i,sim.clock>0.,who)
		await close()

# ---------- probe: where the money of the hard one goes ----------
const WarOld=preload("res://rts/bot/war_old.gd")
func why_not(bot)->String:
	var p=bot.view.purse
	var gates=of("factory").filter(func(f): return f.progress>=1.)
	if gates.is_empty(): return "no_factory"
	var free=gates.filter(func(f): return f.job.queue.size()<int(bot.cfg.queue))
	if free.is_empty(): return "gates_full"
	if p.deficit(): return "deficit"
	var reserve=bot.base.saving if bot.view.of("tank").size()>=3 else 0.
	var said=""
	for k in bot.army.wanted():
		if bot.view.of("tank").size()>=4 and p.spare()-p.energy_of(k[0])<bot.base.energy_hold: return "energy_hold"
		var no:String=works.produce.can_tank(bot.team,k[0],k[1],free[0])
		if no=="":
			if p.minerals-works.produce.tank_offer(free[0],k[0],k[1]).minerals<reserve: return "saving"
			return "could_order"
		if said=="": said=no.split(":")[0]
	return "cannot "+said

func watch_one(seed_:int,old:bool):
	begin(seed_)
	untouchable(0)
	untouchable(1)
	var bot=Bot.join(sim,0,"hard",seed_)
	if old: bot.war=WarOld.new(bot)
	Bot.join(sim,1,"medium",seed_)
	var tag="%s s%d"%["OLD" if old else "V1",seed_]
	var mark=[1.]
	var why={}
	var held=[0,0,INF]
	go_on(600.5,func():
		if sim.clock<mark[0]: return
		mark[0]+=1.
		var p=purse(0)
		var t=int(roundf(sim.clock))
		if bot.war.shut!=INF:
			held[0]+=1
		if p.minerals>=250. and t>=240:
			var w:String=why_not(bot)
			why[w]=why.get(w,0)+1
		if t%15==0 and t>=195:
			var gates=of("factory")
			var tanks=of("tank")
			var away=0
			for u in tanks: if u.pos().distance_to(bot.war.gather_point())>35.: away+=1
			var st=works.stats[0]
			print("  T %s t=%d min=%d el=%d tier=%d energy=%d/%d/%d fac=%d q=%s pp=%d tanks=%d away=%d made=%d lost=%d wave=%d state=%s shut=%s want=%s stage=%s save=%d hold=%d research=%s why=%s"%[tag,t,int(p.minerals),int(p.elements),p.tier,p.used(),p.supply(),p.cap(),gates.size(),str(gates.map(func(f): return f.job.queue.size() if f.progress>=1. else -1)),of("powerplant").size(),tanks.size(),away,st.tanks,st.lost,bot.war.wave.size(),bot.war.state,str(bot.war.shut!=INF),bot.style,bot.base.stage,int(bot.base.saving),bot.base.energy_hold,str(works.research[0]!=null),why_not(bot)]))
	print("  END10 %s at10=%d tanks=%d lost=%d held_s=%d waves=%d why=%s attacks=%s"%[tag,int(purse(0).minerals),works.stats[0].tanks,works.stats[0].lost,held[0],bot.war.waves,str(why),str(bot.war.attacks)])
	await close()

func diag(seed_:int):
	await watch_one(seed_,false)
	await watch_one(seed_,true)
	ok("diag played",true)

# ---------- probe: the hard one with the edit against the hard one without ----------
func versus(map_:String,half:int):
	map_name=map_
	world.queue_free()
	await process_frame
	await process_frame
	await stage()
	for i in range(half*3,half*3+3):
		var pair:Array=PAIRS[i]
		var seed_=95+i
		for side in 2:
			world.queue_free()
			await process_frame
			await process_frame
			await stage()
			Match.forced=pair
			begin(seed_)
			var bots=[Bot.join(sim,0,"hard",seed_),Bot.join(sim,1,"hard",seed_)]
			bots[1-side].war=WarOld.new(bots[1-side])
			var shut=[0,0]      # seconds each of the two stood back from a ramp: the new one, the old one
			var mark=[1.]
			go_on(1800.,func():
				if sim.clock<mark[0]: return
				mark[0]+=1.
				if bots[side].war.shut!=INF: shut[0]+=1
				if bots[1-side].war.shut!=INF: shut[1]+=1)
			var who="new" if sim.winner==side else ("old" if sim.winner==1-side else "nobody")
			print("  GAME map=%s pair=%s-%s seed=%d newside=%d winner=%s seat=%d at=%d tanks=%d/%d lost=%d/%d damage=%d/%d value=%d/%d shut=%d/%d"%[map_name,pair[0],pair[1],seed_,side,who,sim.winner,sim.clock,
				works.stats[side].tanks,works.stats[1-side].tanks,works.stats[side].lost,works.stats[1-side].lost,works.stats[side].damage,works.stats[1-side].damage,sim.army_of(side),sim.army_of(1-side),shut[0],shut[1]])
			ok("match %d.%d is played out"%[i,side],sim.clock>0.,who)
			await close()
