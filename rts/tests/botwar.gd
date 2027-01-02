extends "res://rts/tests/kit.gd"
# Bot against bot with no picture: auto/run.ps1 botwar <left> <right> <seed>. A side is "easy" or "medium",
# optionally with a fixed first style: "medium.rush". Left starts in the north-west. The journal is one JSON file.
# A series on GitHub takes no settings, so a branch names them in rts/tests/force.json (brief 434): "profile" the rules
# of the match (rts/rules_mode.gd), "level" the level every side plays, whatever was asked (a style stays).
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Diagnostics=preload("res://rts/tests/bot_diagnostics.gd")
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
	var forced=JSON.parse_string(FileAccess.get_file_as_string("res://rts/tests/force.json"))
	if str(forced.get("profile",""))!="": preload("res://rts/rules_mode.gd").use(str(forced.profile))
	# the journal keeps the names and the seed it was asked by, the series looks it up by them
	var asked=levels.duplicate()
	var asked_seed=seed_
	if str(forced.get("level",""))!="":
		# the games of a series that differ only in the levels asked must not become one and the same game
		if not "." in asked[0]+asked[1]: seed_+=(asked[0]+"-"+asked[1]).hash()%500+1
		for i in levels.size(): levels[i]=str(forced.level)+("."+levels[i].get_slice(".",1) if "." in levels[i] else "")
	if Rules.fault()!="":
		print("END rules refused: ",Rules.fault())
		quit(1)
		return
	await stage()
	Economy.lifted=0      # the matches are played by the rules of the game, the ceiling of the wave with them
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
	var pair=OS.get_environment("RTS_PAIR")
	if pair=="": pair=str(forced.pair)
	var diag=null
	var diag_path=OS.get_environment("RTS_DIAG_FILE")
	var full_diag=OS.get_environment("RTS_DIAG_MODE")=="full" and diag_path!=""
	if full_diag: diag=Diagnostics.new(sim,bots,diag_path,{"sha":OS.get_environment("RTS_DIAG_SHA"),"seed":seed_,"levels":levels,"map":map_name,"factions":sim.sides.map(func(q): return q.faction),"engine":Engine.get_version_info(),"os":OS.get_name(),"overlay":Rules.used.get("data",{}),"effective_rules":Rules.all(),"forced":{"pair":pair,"halves":OS.get_environment("RTS_HALVES"),"fit":OS.get_environment("RTS_FIT")}})
	for team in levels.size():
		var parts=levels[team].split(".")
		var bot=Bot.join(sim,team,parts[0],seed_,parts[1] if parts.size()>1 else "")
		# RTS_HALVES="separator_elements,separator_minerals": which half the side takes when it comes to that pair
		if OS.has_environment("RTS_HALVES"):
			var h=OS.get_environment("RTS_HALVES").split(",")[team%2]
			bot.study.told[h.get_slice("_",0)]=h
		bots.append(bot)
		if full_diag and sim.diagnostic_full.is_valid(): diag.attach_bot(bot)
		sides.append({"level":parts[0],"built":[],"tiers":[],"made":{},"lost":{},"income":[],"factory_idle":0.,"factory_time":0.,"energy_full":0.,"store_peak":0.,"harvesters_lost":0,"banked":[],"rich":{},"stall":{},"minutes":[],"first":{},"share_by_minute":[],"worth_by_minute":[],"ups_by_minute":[],"m3":[],"waves":[],"around":[]})
	# A forced series (brief 102): one pair, each side gets one of its halves for nothing at the start, the halves change
	# seats with the seed. Named in rts/tests/force.json (a run on GitHub takes no settings) or in RTS_PAIR. Empty: nothing.
	if pair!="":
		var halves:Array=works.tech.cfg.pair[pair].keys()
		for team in levels.size(): works.tech.learn(team,halves[(team+seed_)%2])
		print("FORCED ",pair,": ",range(levels.size()).map(func(team): return halves[(team+seed_)%2]))
	if diag_path!="" and not full_diag: diag=Diagnostics.new(sim,bots,diag_path,{"sha":OS.get_environment("RTS_DIAG_SHA"),"seed":seed_,"levels":levels,"map":map_name,"factions":sim.sides.map(func(q): return q.faction),"engine":Engine.get_version_info(),"os":OS.get_name(),"overlay":Rules.used.get("data",{}),"effective_rules":Rules.all(),"forced":{"pair":pair,"halves":OS.get_environment("RTS_HALVES"),"fit":OS.get_environment("RTS_FIT")}})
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
	# every part of a tank that reached M3
	works.late.event.connect(func(team,what,_u): if what=="m3": sides[team].m3.append(snappedf(sim.clock,.1)))
	# the own machines in the circle of a reactor as it blows up: [time, [kind, metres from it, an enemy tank or turret is near]]
	works.late.event.connect(func(team,what,r):
		if what!="blast": return
		var foes=sim.units.values().filter(func(e): return e.alive and sim.hostile(team,e.team) and (e.combat() or e.kind=="turret") and sim.visible_to(team,e))
		var near=sim.units_of(team).filter(func(u): return u.alive and not u.building() and u.pos().distance_to(r.at)<=float(works.late.cfg.reactor.blast.radius))
		sides[team].around.append([snappedf(sim.clock,.1),near.map(func(u): return [u.kind,snappedf(u.pos().distance_to(r.at),.1),foes.any(func(e): return e.pos().distance_to(u.pos())<=25.)])]))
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
	var homes=sim.bases.map(func(b): return b.at)
	var wall=Time.get_ticks_msec()
	var limit=float(OS.get_environment("RTS_LIMIT")) if OS.has_environment("RTS_LIMIT") else LIMIT
	while sim.clock<limit and sim.winner<0:
		sim.step(STEP)
		if diag!=null: diag.step()
		if sim.clock<next: continue
		next+=1.
		# RTS_FIT, as RTS_HALVES, but given for nothing with T2: what the half itself is worth, whenever a bot would come to it
		if OS.has_environment("RTS_FIT"):
			for team in sides.size():
				var h=OS.get_environment("RTS_FIT").split(",")[team%2]
				if sim.purses[team].tier<2: continue
				works.tech.sides[team].half[h.get_slice("_",0)]=h
				works.tech.sides[team].done[h]=true
				for u in sim.units_of(team): if u.kind==h.get_slice("_",0) and u.progress>=1.: u.job.fit=h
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
			follow(s.waves,bots[team].war,sim.units_of(team),homes)
			var store=0.
			var gates=0
			var busy=0
			for u in sim.units_of(team):
				if u.kind=="separator": store+=u.job.store
				elif u.kind=="factory" and u.progress>=1.:
					gates+=1
					if not u.job.queue.is_empty(): busy+=1
					s.factory_time+=1.
					if u.job.queue.is_empty(): s.factory_idle+=1.
			s.store_peak=maxf(s.store_peak,store)
			# why do 600 minerals lie there: no grid, all gates at work, or a gate stands empty with money in the purse
			if p.minerals>=600.:
				var why="no_factory" if gates==0 else "deficit" if p.deficit() else "energy_ceiling" if p.spare()<3 and p.supply()>=p.cap() else "energy_plant" if p.spare()<3 else "gates_busy" if busy==gates else "gate_empty"
				s.rich[why]=s.rich.get(why,0)+1
				if why=="energy_plant":
					var at=bots[team].base.stage
					if at=="builder": at+=" "+str(sim.units_of(team).filter(func(u): return u.kind=="builder").map(func(u): return u.order.type+("+site" if u.order.get("target")!=null else "+plan" if u.order.has("plan") else "")))
					s.stall[at]=s.stall.get(at,0)+1
			if int(sim.clock)%60==0: s.minutes.append([int(p.minerals),int(p.elements),p.used(),p.supply(),p.cap(),gates,busy,sim.units_of(team).filter(func(u): return u.kind=="tank").size()])
			if p.spare()<2 and p.supply()>=p.cap(): s.energy_full+=1.
		if sim.clock>=minute:
			minute+=60.
			for team in sides.size():
				sides[team].income.append(int(sim.purses[team].income-earned[team]))
				sides[team].banked.append(int(sim.purses[team].minerals))
				sides[team].share_by_minute.append(snappedf(sim.comeback.share[team],.01))
				sides[team].worth_by_minute.append(0 if sim.out(team) else int(sim.comeback.worth(team)))
				sides[team].ups_by_minute.append(sim.works.stats[team].ups)
				earned[team]=sim.purses[team].income
		if OS.has_environment("RTS_TRACE") and int(sim.clock)%30==0:
			for team in sides.size():
				var p=sim.purses[team]
				print("T ",int(sim.clock)," s",team," ",bots[team].style," war ",bots[team].war.state," min ",int(p.minerals)," el ",int(p.elements)," en ",p.used(),"/",p.supply()," T",p.tier,
					" own ",sim.units_of(team).map(func(u): return u.kind).reduce(func(a,k): a[k]=a.get(k,0)+1; return a,{})," hq ",int(sim.bases[team].hp_left)," wave ",bots[team].war.wave.size()," near_enemy ",sim.units_of(team).filter(func(u): return u.kind=="tank" and u.pos().distance_to(sim.bases[1-team].at)<60.).size()," study ",works.tech.sides[team].done.keys()," at_home ",sim.units_of(team).filter(func(u): return u.kind=="tank" and u.pos().distance_to(sim.bases[team].at)<60.).size()," ghosts ",int(bots[team].view.known_power())," orders ",bots[team].count," wall ",(Time.get_ticks_msec()-wall)/1000.)
	if full_diag and sim.diagnostic_full.is_valid():
		sim.diagnostic_event("live_gameplay_end",-1,"botwar",{"winner":sim.winner})
		sim.diagnostic_policy_live=false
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
		for q in s.waves: tidy(q)
		s.merge({"blasts":works.late.drive.blasts.filter(func(q): return q.team==team),"m3_left":sim.units_of(team).filter(func(u): return u.kind=="tank" and maxi(u.body.hull_mod,u.body.turret_mod)>=3).size(),"doctrine":bot.study.title,"studies":studies,"halves":works.tech.sides[team].half,"late":works.log[team].keys().filter(func(k): return k in works.late.KINDS+["ignited"]).reduce(func(a,k): a[k]=works.log[team][k]; return a,{}),"reactor_why":bot.late.why,"cleared":{"led":bot.clear.led,"stayed":bot.clear.stayed,"peak_ms":snappedf(bot.peaks.get("clear",0)/1000.,.01)},"refits":sim.units_of(team).filter(func(u): return u.building() and works.tech.fit(u)!="").map(func(u): return works.tech.fit(u)),"styles":bot.styles,"attacks":bot.war.attacks,"followed":bot.war.followed,"pushes":pushes(bot.war),"detours":bot.war.detours,"sieges":bot.war.sieges,"orders":bot.count,"apm":snappedf(bot.count/(sim.clock/60.),.1),
			"minerals":int(p.minerals),"elements":int(p.elements),"tier":p.tier,"store_end":int(store),"earned":int(p.income),"spent":int(p.spent),"mined":int(p.mined),
			"energy":[p.used(),p.supply(),p.cap()],"tanks":sim.works.stats[team].tanks,"tanks_lost":sim.works.stats[team].lost,"ups":sim.works.stats[team].ups,"recruits":sim.comeback.recruits[team],"damage":int(sim.works.stats[team].damage),
			"hq_hp":int(sim.bases[team].hp_left) if sim.bases[team] else 0,"left":sim.units_of(team).filter(func(u): return u.kind=="tank").map(func(u): return u.type()),
			"cost_ms":{"mean":snappedf(bot.cost_total/1000./maxi(1,bot.cost_steps),.001),"peak":snappedf(bot.cost_peak/1000.,.01),
				"thinking_peak":snappedf(bot.own_peak/1000.,.01),"orders_peak":snappedf(bot.issue_peak/1000.,.01),"thinking_over_4ms":bot.over[0],"orders_over_4ms":bot.over[1],"steps":bot.cost_steps}})
		if bot.war.finish_enabled():
			if bot.war.finish_target!=null and not bot.war.finish_ending: bot.war.finish_log("end","match_end")
			s.finish_hq=bot.war.finish_events
	# the numbers of the economy for the summary of the match (balance/README.md); what stands above is not counted again
	out.balance=range(sides.size()).map(func(team): return tally(team,sides[team].tiers))
	if Rules.used: out.rules=Rules.used
	var dir=OS.get_environment("RTS_JOURNAL")
	if dir=="": dir=OS.get_environment("TEMP")
	var file=dir.path_join("war_%s_%s_%d.json"%[asked[0],asked[1],asked_seed])
	FileAccess.open(file,FileAccess.WRITE).store_string(JSON.stringify(out,"\t"))
	print("END war ",levels[0]," vs ",levels[1]," seed ",seed_,": winner ",sim.winner," at ",int(sim.clock)/60,":","%02d"%(int(sim.clock)%60),
		"  wall ",wall," s  tanks ",sides.map(func(s): return s.tanks),"  pushes ",sides.map(func(s): return s.pushes.size()),"  apm ",sides.map(func(s): return s.apm),"  cost ",sides.map(func(s): return s.cost_ms),"  -> ",file)
	if diag!=null: diag.finish()
	await close()
	quit()

func tally(team:int,tiers:Array)->Dictionary:
	var p=sim.purses[team]
	var minutes:float=maxf(sim.clock,1.)/60.
	var store:float=p.stock
	var seps:=0
	for u in sim.units_of(team):
		if u.kind=="separator" and u.progress>=1.:
			store+=u.job.store
			seps+=1
	var at=func(n:int)->Variant:
		for q in tiers: if q[0]>=n: return q[1]
		return ""
	var st=works.stats[team]
	return {"minerals_per_min":snappedf(p.income/minutes,.1),"elements_per_min":snappedf(p.made_elements/minutes,.1),
		"raw_mined":int(p.mined),"raw_delivered":int(p.brought),"raw_stock_end":int(store),
		"dock_wait_s":int(p.dock_wait),"separator_wait_s":int(p.sep_wait),"tanks_made":st.tanks,"tanks_lost":st.lost,
		"t2_s":at.call(2),"t3_s":at.call(3),"emergency_s":int(p.emergency_s),
		"mode_minerals_s":int(p.mode_s[0]),"mode_elements_s":int(p.mode_s[1]),"separators_end":seps}

# ---------- the waves ----------
# Once a second: who is in the wave, how near the headquarters it was sent to it came. "there": within THERE of it.
const THERE=60.
func follow(list:Array,war,units:Array,homes:Array):
	if war.waves>list.size():
		if list:
			if list[-1].till==0.: list[-1].till=snappedf(sim.clock,.1)
			tidy(list[-1])
		list.append({"at":snappedf(sim.clock,.1),"till":0.,"aim":-1,"went":{},"there":{},"nearest":9999.,"hq":0.,"alive":0})
	if list.is_empty(): return
	var q=list[-1]
	if q.till>0.: return
	if war.wave.is_empty():
		q.till=snappedf(sim.clock,.1)
		return
	if war.aim>=0 and war.aim!=q.aim:
		q.aim=war.aim
		q.nearest=9999.          # sent elsewhere: counted anew
	var alive=0
	for u in units:
		if u.kind!="tank": continue
		if war.wave.has(u.id): q.went[u.id]=true
		if not q.went.has(u.id): continue
		alive+=1
		if q.aim<0: continue
		var d=u.pos().distance_to(homes[q.aim])
		q.nearest=minf(q.nearest,d)
		if d<THERE: q.there[u.id]=true
	q.alive=alive
	var goal=sim.bases[q.aim] if q.aim>=0 else null
	if goal: q.hq=goal.hp_left/goal.full
# The numbers of a finished wave instead of the lists of machines.
func tidy(q:Dictionary):
	for k in ["went","there"]: if q[k] is Dictionary: q[k]=q[k].size()
	q.nearest=int(q.nearest)
	q.hq=snappedf(q.hq,.01)
