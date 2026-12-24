extends "res://rts/tests/kit.gd"
# Bot against bot with no picture: auto/run.ps1 botwar <left> <right> <seed>. A side is "easy" or "medium",
# optionally with a fixed first style: "medium.rush". Left starts in the north-west. The journal is one JSON file.
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04             # the longest step the match itself takes
const LIMIT=1800.

func _initialize(): go.call_deferred()

# Everything that went at the enemy, in order: [time, machines, "wave" or "after"]. "attacks" are the launches alone: late in
# a match one wave never comes home and packs follow it for many minutes, so a count of launches says next to nothing.
func pushes(war)->Array:
	var out=war.attacks.map(func(q): return [q[0],q[1],"wave"])+war.followed.map(func(q): return [q[0],q[1],"after"])
	out.sort_custom(func(a,b): return a[0]<b[0])
	return out

func go():
	var args=OS.get_cmdline_user_args()
	var levels=[args[0] if args.size()>0 and args[0]!="" else "medium",args[1] if args.size()>1 and args[1]!="" else "medium"]
	var seed_=int(args[2]) if args.size()>2 and args[2]!="" else 1
	await stage()
	# who plays whom: RTS_FACTIONS="cyan,green" (left, right); RTS_DAY="day" or "cycle"
	if OS.has_environment("RTS_FACTIONS"): preload("res://rts/match.gd").forced=Array(OS.get_environment("RTS_FACTIONS").split(","))
	open("duel")          # the map: RTS_MAP
	while levels.size()<sim.sides.size(): levels.append(levels[-1])      # a map for four seats: the last level plays the rest
	if OS.has_environment("RTS_DAY") and "day_mode" in sim and sim.day: sim.day.mode=OS.get_environment("RTS_DAY")
	# the duel is seeded from the rules; another seed moves the whole match
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var bots=[]
	var sides=[]
	for team in levels.size():
		var parts=levels[team].split(".")
		var bot=Bot.join(sim,team,parts[0],seed_,parts[1] if parts.size()>1 else "")
		bots.append(bot)
		sides.append({"level":parts[0],"built":[],"tiers":[],"made":{},"lost":{},"income":[],"factory_idle":0.,"factory_time":0.,"energy_full":0.,"store_peak":0.,"harvesters_lost":0,"banked":[],"first":{}})
	var made=func(u):
		if u.kind=="tank": sides[u.team].made[u.type()]=sides[u.team].made.get(u.type(),0)+1
	var lost=func(u):
		if u.kind=="tank": sides[u.team].lost[u.type()]=sides[u.team].lost.get(u.type(),0)+1
		elif u.kind=="harvester": sides[u.team].harvesters_lost+=1
	for u in sim.units.values(): made.call(u)
	sim.unit_added.connect(made)
	# when the first machine of each kind came on top of the starting ones
	sim.unit_added.connect(func(u): if u.kind in ["tank","harvester","builder"] and not sides[u.team].first.has(u.kind): sides[u.team].first[u.kind]=snappedf(sim.clock,.1))
	sim.unit_gone.connect(lost)
	works.built.connect(func(u): sides[u.team].built.append([u.kind,snappedf(sim.clock,.1)]))
	var gave=[-1]
	sim.surrendered.connect(func(t): gave[0]=t)
	# with several rivals: seconds of the decisive phase by how many attack one and the same side at once, the lowest
	# every headquarters stood at, what the drones mended on it, and when a side fell
	var against=[0,0,0,0]
	var walls=levels.map(func(_l): return {"low":1e9,"mended":0,"fell":-1})
	var had=sim.bases.map(func(b): return b.hp_left if b else 0.)
	var tier=levels.map(func(_l): return 1)
	var earned=levels.map(func(_l): return 0.)
	var next=1.
	var minute=60.
	var wall=Time.get_ticks_msec()
	var limit=float(OS.get_environment("RTS_LIMIT")) if OS.has_environment("RTS_LIMIT") else LIMIT
	while sim.clock<limit and sim.winner<0:
		sim.step(STEP)
		if sim.clock<next: continue
		next+=1.
		var on={}
		for team in sides.size():
			if sim.lost[team]:
				if walls[team].fell<0: walls[team].fell=int(sim.clock)
				continue
			var hp:float=sim.bases[team].hp_left
			walls[team].low=int(minf(walls[team].low,hp))
			walls[team].mended+=int(roundf(maxf(0.,hp-had[team])))
			had[team]=hp
			if bots[team].war.state=="attack" and bots[team].war.chosen>=0 and sim.clock>600.: on[bots[team].war.chosen]=on.get(bots[team].war.chosen,0)+1
		if sim.clock>600.: against[mini(3,on.values().max()) if on else 0]+=1
		for team in sides.size():
			var p=sim.purses[team]
			var s=sides[team]
			if p.tier>tier[team]:
				tier[team]=p.tier
				s.tiers.append([p.tier,int(sim.clock)])
			var store=0.
			for u in sim.units_of(team):
				if u.kind=="separator": store+=u.job.store
				elif u.kind=="factory" and u.progress>=1.:
					s.factory_time+=1.
					if u.job.queue.is_empty(): s.factory_idle+=1.
			s.store_peak=maxf(s.store_peak,store)
			if p.spare()<2 and p.supply()>=p.cap(): s.energy_full+=1.
		if sim.clock>=minute:
			minute+=60.
			for team in sides.size():
				sides[team].income.append(int(sim.purses[team].income-earned[team]))
				sides[team].banked.append(int(sim.purses[team].minerals))
				earned[team]=sim.purses[team].income
		if OS.has_environment("RTS_TRACE") and int(sim.clock)%30==0:
			for team in sides.size():
				var p=sim.purses[team]
				print("T ",int(sim.clock)," s",team," ",bots[team].style," war ",bots[team].war.state," min ",int(p.minerals)," el ",int(p.elements)," en ",p.used(),"/",p.supply()," T",p.tier,
					" own ",sim.units_of(team).map(func(u): return u.kind).reduce(func(a,k): a[k]=a.get(k,0)+1; return a,{})," hq ",int(sim.bases[team].hp_left)," wave ",bots[team].war.wave.size()," near_enemy ",sim.units_of(team).filter(func(u): return u.kind=="tank" and u.pos().distance_to(sim.bases[1-team].at)<60.).size()," study ",works.tech.sides[team].done.keys()," at_home ",sim.units_of(team).filter(func(u): return u.kind=="tank" and u.pos().distance_to(sim.bases[team].at)<60.).size()," ghosts ",int(bots[team].view.known_power())," orders ",bots[team].count," wall ",(Time.get_ticks_msec()-wall)/1000.)
	wall=(Time.get_ticks_msec()-wall)/1000.
	print("COST orders ",bots.map(func(b): return b.by_order))
	print("COST sim us/step ",sim.prof.keys().map(func(k): return [k,sim.prof[k]/maxi(1,sim.ticks)])," peaks ",bots.map(func(b): return b.peaks)," costs ",works.costs)
	var out={"factions":sim.sides.map(func(q): return q.faction),"seed":seed_,"levels":levels,"winner":sim.winner,"seconds":snappedf(sim.clock,.1),"surrendered":gave[0],"wall":wall,"against":against,"walls":walls,"objects":sim.objects.log,"comeback":sim.comeback.log,"sides":sides}
	for team in sides.size():
		var s=sides[team]
		var bot=bots[team]
		var p=sim.purses[team]
		var store=0.
		for u in sim.units_of(team): if u.kind=="separator": store+=u.job.store
		var studies={}
		for k in works.log[team]: if k.begins_with("study ") or k.begins_with("unlocked "): studies[k]=works.log[team][k]
		s.merge({"doctrine":bot.study.title,"studies":studies,"halves":works.tech.sides[team].half,"refits":sim.units_of(team).filter(func(u): return u.building() and works.tech.fit(u)!="").map(func(u): return works.tech.fit(u)),"styles":bot.styles,"attacks":bot.war.attacks,"followed":bot.war.followed,"pushes":pushes(bot.war),"detours":bot.war.detours,"sieges":bot.war.sieges,"orders":bot.count,"apm":snappedf(bot.count/(sim.clock/60.),.1),
			"minerals":int(p.minerals),"elements":int(p.elements),"tier":p.tier,"store_end":int(store),"earned":int(p.income),"spent":int(p.spent),"mined":int(p.mined),
			"energy":[p.used(),p.supply(),p.cap()],"tanks":sim.works.stats[team].tanks,"tanks_lost":sim.works.stats[team].lost,"damage":int(sim.works.stats[team].damage),
			"hq_hp":int(sim.bases[team].hp_left) if sim.bases[team] else 0,"left":sim.units_of(team).filter(func(u): return u.kind=="tank").map(func(u): return u.type()),
			"cost_ms":{"mean":snappedf(bot.cost_total/1000./maxi(1,bot.cost_steps),.001),"peak":snappedf(bot.cost_peak/1000.,.01),
				"thinking_peak":snappedf(bot.own_peak/1000.,.01),"orders_peak":snappedf(bot.issue_peak/1000.,.01),"thinking_over_4ms":bot.over[0],"orders_over_4ms":bot.over[1],"steps":bot.cost_steps}})
	var dir=OS.get_environment("RTS_JOURNAL")
	if dir=="": dir=OS.get_environment("TEMP")
	var file=dir.path_join("war_%s_%s_%d.json"%[levels[0],levels[1],seed_])
	FileAccess.open(file,FileAccess.WRITE).store_string(JSON.stringify(out,"\t"))
	print("END war ",levels[0]," vs ",levels[1]," seed ",seed_,": winner ",sim.winner," at ",int(sim.clock)/60,":","%02d"%(int(sim.clock)%60),
		"  wall ",wall," s  tanks ",sides.map(func(s): return s.tanks),"  pushes ",sides.map(func(s): return s.pushes.size()),"  apm ",sides.map(func(s): return s.apm),"  cost ",sides.map(func(s): return s.cost_ms),"  -> ",file)
	await close()
	quit()
