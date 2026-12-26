extends "res://rts/tests/kit.gd"
# The hard bot (brief 95): every part of it is measured with it and without it.
# auto/run.ps1 check_hardbot [rules|eager|care|focus, comma separated]
# checkseries_hard raid: the measurement of item 4 (switched off), twelve matches.
# checkseries_hard <map>.<half>: matches against the medium one, only on GitHub ("check.sh <branch> checkseries_hard").
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Care=preload("res://rts/bot/care.gd")
const Focus=preload("res://rts/bot/focus.gd")
const Raid=preload("res://rts/bot/raid.gd")
const Match=preload("res://rts/match.gd")
const STEP=.04
const PAIRS=[["cyan","green"],["cyan","yellow"],["cyan","purple"],["green","yellow"],["green","purple"],["yellow","purple"]]

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var parts=Array(args[0].split(",")) if args.size()>0 and args[0]!="" else ["rules","eager","care","focus"]
	if "." in parts[0]: map_name=parts[0].split(".")[0]
	await stage()
	for name in parts:
		print("  ---- ",name)
		if "." in name: await series(int(name.split(".")[1]))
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
		return [b.level,b.eager!=null,b.care!=null,b.focus!=null,b.raid!=null,int(b.cfg.apm),int(b.cfg.get("builders",1))]
	var medium:Array=parts.call("medium")
	var easy:Array=parts.call("easy")
	ok("the medium and the easy one have no part of the hard one",medium==["medium",false,false,false,false,120,1] and easy==["easy",false,false,false,false,40,1],"%s %s"%[medium,easy])
	var hard:Array=parts.call("hard")
	ok("the hard one is eager and gathers its fire: 180 orders a minute and two builders; the care of the wounded and the raids are off",hard==["hard",true,false,true,false,180,2],str(hard))
	ok("a part is switched off by name",parts.call("hard-eager")==["hard",false,false,true,false,120,1] and parts.call("hard-focus")==["hard",true,false,false,false,180,2],"%s %s"%[parts.call("hard-eager"),parts.call("hard-focus")])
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
	for level in ["hard-care","hard-eager-care"]:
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
	var with_:Dictionary=sums["hard-care"]
	var without:Dictionary=sums["hard-eager-care"]
	var idle=func(q): return 100.*q.idle/maxf(1.,q.time)
	# two matches: Windows and Linux play the same code into different ones, 6.7 and 8.9 % on the same commit, so the line
	# is above that spread and the part is held to what it does against itself switched off
	ok("with it the gates stand idle less than 11 % of the time and a third less than without",idle.call(with_)<11. and idle.call(with_)<idle.call(without)*.67,"%.1f %% against %.1f %% without"%[idle.call(with_),idle.call(without)])
	ok("with it less than 250 minerals lie in hand at the tenth minute",with_.at10<250.,"%d against %d without"%[with_.at10,without.at10])
	ok("and more tanks are made",with_.tanks>without.tanks,"%d against %d"%[with_.tanks,without.tanks])

# ---------- the wounded (item 2) ----------
# The item is off: it did not do better in the arena. The check holds the switch and prints both measurements.
# Two equal squads meet in the open; side 0 is the bot's, only its care of the wounded is at work (or nothing of it).
func arena(care:bool,seed_:int,medics:int,numbers:={})->Dictionary:
	begin(seed_)
	untouchable(0)
	untouchable(1)
	var bot=Bot.new(sim,0,"hard",seed_)
	bot.cfg=bot.cfg.duplicate()
	bot.cfg.care=bot.cfg.care.merged(numbers,true)
	if care: bot.care=Care.new(bot)
	var mid=Vector2.ZERO
	var from:Array=[sim.field.settle(hq(0).at.lerp(hq(1).at,.34),4.),sim.field.settle(hq(0).at.lerp(hq(1).at,.66),4.)]
	for u in sim.units_of(0)+sim.units_of(1): if u.combat(): sim.fight.damage(u.body,1e9,null)      # sim.hurt leaves a tank alone
	for team in 2:
		var dir:Vector2=(from[1-team]-from[team]).normalized()
		for i in 10:
			var kit=["viking","isida",1,1] if i<medics else ["hunter","smoky",1,1]
			var at:Vector2=from[team]-dir*float(i/5)*6.+dir.orthogonal()*(i%5-2)*6.
			sim.spawn_tank(team,kit,sim.field.settle(at,2.5),dir)
	var goal:Array=[from[1],from[0]]
	var think=[0.,0.]
	go_on(150.,func():
		think[0]-=STEP
		think[1]-=STEP
		if care:
			if think[0]<=0.:
				think[0]=.5
				bot.view.refresh()
			bot.view.seen=bot.view.seen.filter(func(u): return u.alive)
			bot.care.step(STEP)
		if think[1]>0.: return
		think[1]=1.
		for team in 2:
			var idle=sim.units_of(team).filter(func(u): return u.kind=="tank" and u.alive and u.order.type=="idle" and not (team==0 and care and bot.care.away(u.id)))
			var foes=sim.units_of(1-team).filter(func(u): return u.kind=="tank" and u.alive)
			if idle and foes: issue(idle,{"type":"attack_move","point":foes[0].pos()},false,team))
	var w=works.stats
	var out={"damage":[w[0].damage,w[1].damage],"lost":[w[0].lost,w[1].lost],"pulled":bot.care.pulled if care else 0}
	await close()
	return out

func check_care():
	for medics in [2,0]:
		var sums={}
		for care in [true,false]:
			var sum={"damage":0.,"lost":0.,"taken":0.,"their_lost":0.,"pulled":0}
			for seed_ in [1,2,3,4]:
				var q:Dictionary=await arena(care,seed_,medics)
				sum.damage+=q.damage[0]
				sum.taken+=q.damage[1]
				sum.lost+=q.lost[0]
				sum.their_lost+=q.lost[1]
				sum.pulled+=q.pulled
			sums[care]=sum
			print("  medics %d, care %s: dealt %d, taken %d, lost %d, destroyed %d, pulled out %d"%[medics,care,sum.damage,sum.taken,sum.lost,sum.their_lost,sum.pulled])
		var a:Dictionary=sums[true]
		var b:Dictionary=sums[false]
		var title="with two medics" if medics else "without a medic"
		ok("%s: switched on, the wounded are pulled out; switched off, nobody is"%title,a.pulled>0 and b.pulled==0,"%d times"%a.pulled)
		print("  damage for every tank lost: %.0f with it, %.0f without"%[a.damage/maxf(1.,a.lost),b.damage/maxf(1.,b.lost)])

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

# ---------- the workers (item 4) ----------
# Matches against the medium one, with the raids and without them: how many harvesters each side loses. The item is
# switched off, so this is a measurement by hand, not a part of the checks.
func check_raid():
	var sums={}
	for raids in [true,false]:
		var sum={"theirs":0,"mine":0,"won":0,"sent":0,"called":0,"games":0}
		for seed_ in [1,2,3]:
			for side in 2:
				begin(seed_)
				var lost=[0,0]
				sim.unit_gone.connect(func(u): if u.kind=="harvester": lost[u.team]+=1)
				var levels=["medium","medium"]
				levels[side]="hard"
				var bots=[Bot.join(sim,0,levels[0],seed_),Bot.join(sim,1,levels[1],seed_)]
				if raids: bots[side].raid=Raid.new(bots[side])
				go_on(900.)
				sum.games+=1
				sum.theirs+=lost[1-side]
				sum.mine+=lost[side]
				sum.won+=int(sim.winner==side)
				if raids:
					sum.sent+=bots[side].raid.sent
					sum.called+=bots[side].raid.called
				await close()
		sums[raids]=sum
		print("  raids %s: harvesters the medium one lost %d, the hard one lost %d, over %d games; won %d; pairs sent %d, harvesters called away %d"%[raids,sum.theirs,sum.mine,sum.games,sum.won,sum.sent,sum.called])
	ok("measured with the raids and without them",sums[true].games==6 and sums[false].games==6 and sums[true].sent>0,
		"the other side lost %d against %d, the own %d against %d"%[sums[true].theirs,sums[false].theirs,sums[true].mine,sums[false].mine])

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
		print("  GAME map=%s hard=%s medium=%s side=%d winner=%s at=%d tanks=%d/%d lost=%d/%d damage=%d/%d pulled=%d harvesters_lost=%d/%d thinking_peak=%.1f over4ms=%d wall=%d"%[map_name,pair[0],pair[1],side,who,sim.clock,
			works.stats[side].tanks,works.stats[1-side].tanks,works.stats[side].lost,works.stats[1-side].lost,works.stats[side].damage,works.stats[1-side].damage,
			h.care.pulled if h.care else 0,dug[side],dug[1-side],h.own_peak/1000.,h.over[0],(Time.get_ticks_msec()-started)/1000])
		ok("match %d is played out"%i,sim.clock>0.,who)
		await close()
