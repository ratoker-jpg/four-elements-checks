extends "res://rts/tests/kit.gd"
# Is one corner of a map richer than the others? Bot against bot, one faction and one style on all seats, and only
# what is mined is measured: auto/run.ps1 sides <map> <seconds> <seed> <trace>. RTS_MAP is not used.
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Maps=preload("res://rts/maps.gd")
const STEP=.04

func _initialize(): go.call_deferred()

func go():
	var args=Array(OS.get_cmdline_user_args())
	map_name=args[0] if args.size()>0 and args[0]!="" else "duel"
	var limit=float(args[1]) if args.size()>1 and args[1]!="" else 480.
	var seed_=int(args[2]) if args.size()>2 and args[2]!="" else 571
	await stage()
	preload("res://rts/match.gd").forced=["green","green","green","green"]
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var teams=range(sim.sides.size()).filter(func(t): return sim.bases[t]!=null)
	for t in teams:
		var hq_=sim.bases[t]
		var line="GEO s%d hq (%.0f,%.0f) ore:"%[t,hq_.at.x,hq_.at.y]
		for pair in works.deposits.ranked(t).slice(0,7):
			line+=" %s %dm (%.0f,%.0f)"%[pair[1].klass,int(pair[0]),pair[1].at.x,pair[1].at.y]
		print(line)
	var bots={}
	for t in teams: bots[t]=Bot.join(sim,t,"medium",seed_,"economy")
	var stat={}
	for t in teams: stat[t]={"state":{},"harvesters":0.,"seps":0.,"powered":0.,"short":0.,"trips":0,"there":0.,"back":0.,"n":0}
	var last={}      # harvester id -> [state, since, docked at]
	works.built.connect(func(u): print("BUILT s%d %s %.0f at (%.0f,%.0f)"%[u.team,u.kind,sim.clock,u.at.x,u.at.y]))
	var next=1.
	var minute=60.
	while sim.clock<limit and sim.winner<0:
		sim.step(STEP)
		if sim.clock<next: continue
		next+=1.
		for t in teams:
			var q=stat[t]
			q.n+=1
			for u in of("harvester",t):
				q.harvesters+=1
				var state:String=u.job.state+("" if u.order.type!="idle" else " (idle)")
				q.state[state]=q.state.get(state,0)+1
				if u.job.state=="dump" and u.job.dock: 
					q.there+=u.job.dock.at.distance_to(u.m.p)
				if args.size()>3 and args[3]!="" and int(sim.clock)%int(args[3])==0:
					print("H %d s%d #%d %s at (%.0f,%.0f) load %d dep %s dock %s"%[sim.clock,t,u.id,state,u.m.p.x,u.m.p.y,u.job.load,
						"-" if u.job.dep==null else "(%.0f,%.0f)"%[u.job.dep.at.x,u.job.dep.at.y],"-" if u.job.dock==null else u.job.dock.kind])
			var seps=of("separator",t).filter(func(u): return u.progress>=1.)
			q.seps+=seps.size()
			if not sim.purses[t].deficit(): q.powered+=seps.size()
			else: q.short+=1
		if sim.clock>=minute:
			for t in teams:
				var p=sim.purses[t]
				print("MIN %d s%d mined %d brought %d handed %d income %d bank %d harv %d sep %d en %d/%d T%d"%[roundi(minute/60.),t,p.mined,p.brought,p.handed,p.income,p.minerals,
					of("harvester",t).size(),of("separator",t).size(),p.used(),p.supply(),p.tier])
			minute+=60.
	for t in teams:
		var q=stat[t]
		var total=maxf(1.,q.harvesters)
		var parts=q.state.keys()
		parts.sort_custom(func(a,b): return q.state[a]>q.state[b])
		var p=sim.purses[t]
		print("SIDE s%d mined %d brought %d income %d harvester-s %d separator-s %d powered %d short-s %d"%[t,p.mined,p.brought,p.income,q.harvesters,q.seps,q.powered,q.short])
		print("STYLE s%d "%t,bots[t].styles," scouted ",bots[t].war.scouted," tanks ",works.stats[t].tanks," lost ",works.stats[t].lost)
		print("STATE s%d "%t,parts.map(func(k): return "%s %d%%"%[k,roundi(q.state[k]*100./total)]))
	print("END sides ",map_name," seed ",seed_," mined ",teams.map(func(t): return int(sim.purses[t].mined))," income ",teams.map(func(t): return int(sim.purses[t].income)))
	await close()
	quit()
