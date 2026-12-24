extends "res://rts/tests/kit.gd"
# Bot against bot with no picture: auto/run.ps1 botwar <left> <right> <seed>. A side is "easy" or "medium",
# optionally with a fixed first style: "medium.rush". Left starts in the north-west. The journal is one JSON file.
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04             # the longest step the match itself takes
const LIMIT=1800.

func _initialize(): go.call_deferred()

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
		# RTS_HALVES="separator_elements,separator_minerals": which half the side takes when it comes to that pair
		if OS.has_environment("RTS_HALVES"):
			var h=OS.get_environment("RTS_HALVES").split(",")[team%2]
			bot.study.told[h.get_slice("_",0)]=h
		bots.append(bot)
		sides.append({"level":parts[0],"built":[],"tiers":[],"made":{},"lost":{},"income":[],"factory_idle":0.,"factory_time":0.,"energy_full":0.,"store_peak":0.,"harvesters_lost":0,"banked":[],"rich":{},"minutes":[],"first":{}})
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
	var tier=levels.map(func(_l): return 1)
	var earned=levels.map(func(_l): return 0.)
	var next=1.
	var minute=60.
	var wall=Time.get_ticks_msec()
	var limit=float(OS.get_environment("RTS_LIMIT")) if OS.has_environment("RTS_LIMIT") else LIMIT
	trace_start(bots)
	while sim.clock<limit and sim.winner<0:
		sim.step(STEP)
		if sim.clock<next: continue
		next+=1.
		trace_second(bots)
		# RTS_FIT, as RTS_HALVES, but given for nothing with T2: what the half itself is worth, whenever a bot would come to it
		if OS.has_environment("RTS_FIT"):
			for team in sides.size():
				var h=OS.get_environment("RTS_FIT").split(",")[team%2]
				if sim.purses[team].tier<2: continue
				works.tech.sides[team].half[h.get_slice("_",0)]=h
				works.tech.sides[team].done[h]=true
				for u in sim.units_of(team): if u.kind==h.get_slice("_",0) and u.progress>=1.: u.job.fit=h
		for team in sides.size():
			var p=sim.purses[team]
			var s=sides[team]
			if p.tier>tier[team]:
				tier[team]=p.tier
				s.tiers.append([p.tier,int(sim.clock)])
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
			if int(sim.clock)%60==0: s.minutes.append([int(p.minerals),int(p.elements),p.used(),p.supply(),p.cap(),gates,busy,sim.units_of(team).filter(func(u): return u.kind=="tank").size()])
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
	var out={"factions":sim.sides.map(func(q): return q.faction),"seed":seed_,"levels":levels,"winner":sim.winner,"seconds":snappedf(sim.clock,.1),"surrendered":gave[0],"wall":wall,"objects":sim.objects.log,"comeback":sim.comeback.log,"trace":trace,"detail":detail,"sides":sides}
	for team in sides.size():
		var s=sides[team]
		var bot=bots[team]
		var p=sim.purses[team]
		var store=0.
		for u in sim.units_of(team): if u.kind=="separator": store+=u.job.store
		var studies={}
		for k in works.log[team]: if k.begins_with("study ") or k.begins_with("unlocked "): studies[k]=works.log[team][k]
		s.merge({"doctrine":bot.study.title,"studies":studies,"halves":works.tech.sides[team].half,"refits":sim.units_of(team).filter(func(u): return u.building() and works.tech.fit(u)!="").map(func(u): return works.tech.fit(u)),"styles":bot.styles,"attacks":bot.war.attacks,"sieges":bot.war.sieges,"orders":bot.count,"apm":snappedf(bot.count/(sim.clock/60.),.1),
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
		"  wall ",wall," s  tanks ",sides.map(func(s): return s.tanks),"  apm ",sides.map(func(s): return s.apm),"  cost ",sides.map(func(s): return s.cost_ms),"  -> ",file)
	await close()
	quit()

# ---------- where everybody is, minute by minute; only looks ----------
var detail=[]
var trace=[]             # one row a minute, for every side that is alive
var row=[]
var hp=[]
func blank()->Dictionary: return {"road":0,"home":0,"there":0,"by_aim":0,"by_third":0,"by_house":0,"frac":[0,0,0,0,0],"hq_lost":0,"hq_mended":0,"near_s":0,"near_max":0,"at_wall_s":0,"wall_max":0,"front":0.,"hits":0}
func trace_start(bots:Array):
	hp=sim.bases.map(func(b): return b.hp_left)
	for t in sim.sides.size(): row.append(blank())
	sim.unit_gone.connect(func(u):
		if u.kind!="tank" or sim.lost[u.team]: return
		var q=row[u.team]
		var a:int=bots[u.team].war.aim
		var own:Vector2=sim.bases[u.team].at
		var p:Vector2=u.pos()
		if a>=0:
			var far:Vector2=sim.bases[a].at
			q["home" if p.distance_to(own)<65. else ("there" if p.distance_to(far)<65. else "road")]+=1
			q.frac[clampi(int(clampf((p-own).dot(far-own)/(far-own).length_squared(),0.,.999)*5.),0,4)]+=1
		else: q["home" if p.distance_to(own)<65. else "road"]+=1
		var by=u.c.last_hit if u.c else null
		if by==null or not is_instance_valid(by): q.by_house+=1
		else: q["by_aim" if by.team==a else "by_third"]+=1)
func trace_second(bots:Array):
	for t in sim.sides.size():
		if sim.lost[t]: continue
		var q=row[t]
		var now:float=sim.bases[t].hp_left
		if now<hp[t]: q.hq_lost+=int(hp[t]-now)
		else: q.hq_mended+=int(now-hp[t])
		hp[t]=now
		var a:int=bots[t].war.aim
		if a<0 or sim.lost[a]: continue
		var far=sim.bases[a]
		var own:Vector2=sim.bases[t].at
		var near=0
		var wall=0
		for u in sim.units_of(t):
			if u.kind!="tank": continue
			var d:float=u.pos().distance_to(far.at)
			if d<65.: near+=1
			if u.order.type=="attack" and u.order.get("target")==far or sim.fight.aims.get(u.c)==far: wall+=1
			q.front=maxf(q.front,snappedf((u.pos()-own).dot(far.at-own)/(far.at-own).length_squared(),.01))
		if near: q.near_s+=1
		if near and sim.clock>960.: detail.append([int(sim.clock),t,int(far.hp_left),int(bots[t].view.seen.any(func(v): return v==far)),bots[t].war.state,bots[t].given.size(),sim.units_of(t).filter(func(u): return u.kind=="tank" and u.pos().distance_to(far.at)<65.).map(func(u):
			var foe=u.c.foe
			return [u.id,int(u.pos().distance_to(far.at)),u.order.type,"hq" if u.order.get("target")==far else ("" if u.order.get("target")==null else u.order.target.kind),int(u.order.get("click",u.order.get("point",Vector2.INF)).distance_to(far.at)) if u.order.has("point") else -1,int(foe!=null),"" if sim.fight.aims.get(u.c)==null else sim.fight.aims.get(u.c).kind,str(u.m.why),u.body.turret_type,int(bots[t].war.wave.has(u.id)),int(u.hp())]),
			sim.units_of(a).filter(func(u): return u.kind=="tank" and u.pos().distance_to(far.at)<65.).size()])
		if wall: q.at_wall_s+=1
		q.near_max=maxi(q.near_max,near)
		q.wall_max=maxi(q.wall_max,wall)
	if int(sim.clock)%60!=0 or sim.clock<600.: return
	var line=[]
	for t in sim.sides.size():
		if sim.lost[t]: continue
		var w=bots[t].war
		var q=row[t]
		var own=sim.units_of(t).filter(func(u): return u.kind=="tank")
		q.merge({"side":t,"state":w.state,"aim":w.aim,"tanks":own.size(),"wave":own.filter(func(u): return w.wave.has(u.id)).size(),"at_home":own.filter(func(u): return u.pos().distance_to(sim.bases[t].at)<65.).size(),
			"idle_out":own.filter(func(u): return u.order.type=="idle" and u.pos().distance_to(sim.bases[t].at)>=65.).size(),"army":int(sim.army_of(t)),"hq":int(sim.bases[t].hp_left),
			"turrets":sim.units_of(t).filter(func(u): return u.kind=="turret" and u.progress>=1.).size(),"made":works.stats[t].tanks,"known":int(bots[t].view.known_power())})
		line.append(q)
		row[t]=blank()
	trace.append([int(sim.clock/60.),line])
