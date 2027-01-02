extends "res://rts/tests/kit.gd"
# Three or four bots with no picture (brief 415): godot --headless --script rts/tests/fourwar.gd -- hard 1
# arguments: a level (or four, "hard,medium,hard,easy") and a seed. RTS_MAP: the map. RTS_ALLIES="1,1,2,2": who is with
# whom (none: every side for itself). RTS_LIMIT: seconds of the match, 3600. RTS_RULES as anywhere (profile C:
# res://rts/balance/profile_c.json). RTS_FACTIONS="cyan,yellow,green,purple": the colours by seat, to tell a seat from a
# faction (with RTS_ALLIES only). WHY: how many seconds every side stood at each answer to "send a wave?". RTS_JOURNAL: where the JSON goes. A table of every side at 5, 10, 20 minutes and
# at the end, who fell when, what the others went for after it, and the price of a step at the 15th minute.
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Maps=preload("res://rts/maps.gd")
const Match=preload("res://rts/match.gd")
const STEP=.04
const MARKS=[300.,600.,1200.]

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var told:PackedStringArray=(args[0] if args.size()>0 and args[0]!="" else "hard").split(",")
	var seed_=int(args[1]) if args.size()>1 else 1
	if Rules.fault()!="":
		print("END rules refused: ",Rules.fault())
		quit(1)
		return
	map_name=OS.get_environment("RTS_MAP") if OS.has_environment("RTS_MAP") else "four"
	await stage()
	Economy.lifted=0
	var allies:Array=Array(OS.get_environment("RTS_ALLIES").split(",",false)).map(func(x): return int(x))
	s=Session.new()
	root.add_child(s)
	var seats=[]
	if not allies.is_empty():
		var factions=["green","purple","cyan","yellow"]
		if OS.has_environment("RTS_FACTIONS"): factions=Array(OS.get_environment("RTS_FACTIONS").split(",",false))
		var hqs=Maps.seating(map_name,allies)
		for i in allies.size(): seats.append({"faction":factions[i],"hq":hqs[i],"ally":allies[i],"stance":"hold"})
	s.start(world,"duel",0,seats)
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var n:int=sim.sides.size()
	var bots=[]
	# "none": nobody plays that side, it stands for a person who presses nothing
	for team in n:
		var level:String=told[mini(team,told.size()-1)]
		bots.append(null if level=="none" else Bot.join(sim,team,level,seed_))
	var built=[]
	var tiers=[]
	var fell=[]
	var at_tier=[]
	var went=[]          # team -> the sides its waves and sieges went for: [time, side]
	var after=[]         # team -> damage dealt and waves launched at the moment the first side fell
	for team in n:
		built.append({})
		tiers.append({})
		fell.append(-1)
		at_tier.append(1)
		went.append([])
	works.built.connect(func(u): built[u.team][u.kind]=built[u.team].get(u.kind,0)+1)
	var gave=[]
	sim.surrendered.connect(func(t): gave.append(t))
	var shots={}
	var why_=range(n).map(func(_t): return {})
	var first_fall=-1.
	var limit=float(OS.get_environment("RTS_LIMIT")) if OS.has_environment("RTS_LIMIT") else 3600.
	var next=1.
	var wall=Time.get_ticks_msec()
	var spent15=0
	var steps15=0
	var peak15=0
	while sim.clock<limit and sim.winner<0:
		var t0=Time.get_ticks_usec()
		sim.step(STEP)
		if sim.clock>870. and sim.clock<=930.:
			var d=Time.get_ticks_usec()-t0
			spent15+=d
			steps15+=1
			peak15=maxi(peak15,d)
		if sim.clock<next: continue
		next+=1.
		for team in n:
			if sim.lost[team]:
				if fell[team]<0:
					fell[team]=int(sim.clock)
					print("FALL side ",team," at ",clock_(sim.clock),(" (surrendered)" if team in gave else ""))
					if first_fall<0.:
						first_fall=sim.clock
						for t in n: after.append({"damage":int(works.stats[t].damage),"waves":bots[t].war.waves if bots[t] else 0})
				continue
			var p=sim.purses[team]
			if p.tier>at_tier[team]:
				at_tier[team]=p.tier
				tiers[team][p.tier]=int(sim.clock)
			if bots[team]==null: continue
			var war=bots[team].war
			var said=bots[team].mind.get("k4_plan")
			var word:String=war.state
			if war.state=="hold":
				word="no question asked" if said==null or sim.clock-said[0]>3. else str(said[1][0].get("why",said[1][0]) if said[1][0] is Dictionary else said[1][1])
				var home_n:int=war.tanks().size()
				word+=" n%s"%("0-1" if home_n<2 else ("2-4" if home_n<5 else "5+"))
			why_[team][word]=int(why_[team].get(word,0))+1
			if war.state in ["attack","siege"] and war.chosen>=0:
				if went[team].is_empty() or went[team][-1][1]!=war.chosen: went[team].append([int(sim.clock),war.chosen])
		for m in MARKS:
			if sim.clock>=m and not shots.has(m): shots[m]=table(bots,built,tiers,fell)
	var end_=table(bots,built,tiers,fell)
	wall=(Time.get_ticks_msec()-wall)/1000.
	for m in MARKS:
		if shots.has(m): show_("%d min"%int(m/60.),shots[m])
	show_("end "+clock_(sim.clock),end_)
	for t in n: print("WHY side ",t," ",sim.sides[t].faction," ",why_[t])
	print("WENT ",range(n).map(func(t): return [t,went[t].map(func(q): return "%s>%d"%[clock_(q[0]),q[1]])]))
	if first_fall>=0.:
		for t in n:
			if fell[t]>=0 and fell[t]<=int(first_fall)+1: continue
			print("AFTER first fall (",clock_(first_fall),"): side ",t," damage +",int(works.stats[t].damage)-int(after[t].damage)," waves +",(bots[t].war.waves if bots[t] else 0)-int(after[t].waves),
				" went ",went[t].filter(func(q): return q[0]>=int(first_fall)).map(func(q): return "%s>%d"%[clock_(q[0]),q[1]]))
	var winners=range(n).filter(func(t): return sim.winner>=0 and not sim.hostile(sim.winner,t))
	var why=""
	if sim.winner<0:
		why="time is up: standing "+str(range(n).filter(func(t): return not sim.lost[t]))+", headquarters "+str(range(n).map(func(t): return 0 if sim.lost[t] else int(sim.bases[t].hp_left)))
	print("COST wall ",wall," s for ",int(sim.clock)," s of the match; minute 15: ",snappedf(spent15/1000./maxi(1,steps15),.01)," ms per step of ",STEP," s, peak ",snappedf(peak15/1000.,.1),
		" ms; bots mean/peak ms ",bots.filter(func(b): return b!=null).map(func(b): return [snappedf(b.cost_total/1000./maxi(1,b.cost_steps),.001),snappedf(b.cost_peak/1000.,.1)]))
	var out={"map":map_name,"seed":seed_,"allies":allies,"factions":sim.sides.map(func(q): return q.faction),"levels":bots.map(func(b): return b.level if b else "none"),"winner":sim.winner,"winners":winners,"seconds":int(sim.clock),
		"fell":fell,"surrendered":gave,"why_no_winner":why,"marks":shots,"end":end_,"went":went,"tiers":tiers,"ms_step_15":spent15/1000./maxi(1,steps15)}
	var dir=OS.get_environment("RTS_JOURNAL")
	if dir=="": dir=OS.get_environment("TEMP")
	var file=dir.path_join("four_%s_%s_%d.json"%[map_name,"ffa" if allies.is_empty() else "2x2",seed_])
	FileAccess.open(file,FileAccess.WRITE).store_string(JSON.stringify(out,"\t"))
	print("END four ",map_name," ","ffa" if allies.is_empty() else "2x2"," seed ",seed_,": winners ",winners," at ",clock_(sim.clock)," ",why,"  -> ",file)
	await close()
	quit()

func clock_(t:float)->String: return "%d:%02d"%[int(t)/60,int(t)%60]

func table(bots:Array,built:Array,tiers:Array,fell:Array)->Array:
	var out=[]
	for team in bots.size():
		var p=sim.purses[team]
		var own=sim.units_of(team).filter(func(u): return u.alive)
		var houses={}
		for u in own:
			if u.building() and u.progress>=1.: houses[u.kind]=houses.get(u.kind,0)+1
		var st=works.stats[team]
		out.append({"team":team,"faction":sim.sides[team].faction,"out":fell[team],"mined":int(p.mined),"brought":int(p.brought),"minerals_income":int(p.income),"elements":int(p.made_elements),
			"tier":p.tier,"t2":tiers[team].get(2,-1),"t3":tiers[team].get(3,-1),"built":built[team].values().reduce(func(a,b): return a+b,0),"houses":houses,
			"tanks":own.filter(func(u): return u.kind=="tank").size(),"made":st.tanks,"lost":st.lost,"damage":int(st.damage),"waves":bots[team].war.waves if bots[team] else 0,"spent":int(p.spent),"orders":bots[team].count if bots[team] else 0,
			"hq":0 if sim.lost[team] or sim.bases[team]==null else int(sim.bases[team].hp_left),
			"harvesters":own.filter(func(u): return u.kind=="harvester").size(),"outposts":houses.get("outpost",0)})
	return out

func show_(title:String,rows:Array):
	print("TABLE ",title)
	for r in rows:
		print("  s",r.team," ",r.faction,(" OUT "+clock_(r.out)) if r.out>=0 else "","  mined ",r.mined," brought ",r.brought," min+ ",r.minerals_income," el+ ",r.elements,
			"  T",r.tier,"  built ",r.built," outposts ",r.outposts," harv ",r.harvesters,"  tanks ",r.tanks," made ",r.made," lost ",r.lost,"  dmg ",r.damage," waves ",r.waves," hq ",r.hq," spent ",r.spent)
