extends "res://rts/tests/kit.gd"
# Briefs 215 and 217: how long T1 lasts in matches of bots. Arg: "<easy|medium|hard>.<map>.<block>[.<2|3>]": the foe is
# always medium. A match goes until both sides have T2 (".3": until both have T3), or one has won, or 30 minutes (".3":
# 40). One DATA line a match; changes no number.
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
const LIMIT=1800.
const GAMES=8                   # in one job
var goal=2
const SEATS=[["cyan","green"],["green","cyan"],["yellow","purple"],["purple","yellow"],["cyan","yellow"],["yellow","cyan"],["green","purple"],["purple","green"],
	["cyan","purple"],["purple","cyan"],["green","yellow"],["yellow","green"],["green","cyan"],["cyan","green"],["purple","yellow"],["yellow","purple"]]

func _initialize(): go.call_deferred()

func go():
	var q=OS.get_cmdline_user_args()[0].split(".")
	var level=q[0]
	map_name=q[1]
	var block=int(q[2])
	if q.size()>3: goal=int(q[3])
	for k in GAMES: await game(level,block*GAMES+k)
	print("END PASS 1 BAD 0")
	quit()

func game(level:String,i:int):
	var seed_=200+i+["duel","canyon","delta"].find(map_name)*40+int({"hard":500,"easy":1000}.get(level,0))
	preload("res://rts/match.gd").forced=Array(SEATS[i%SEATS.size()])
	await stage()
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	# the easy and the hard one take the seats in turn
	var levels=["medium","medium"]
	if level!="medium": levels[i%2]=level
	var bots=[]
	var sides=[]
	for team in 2:
		bots.append(Bot.join(sim,team,levels[team],seed_,""))
		sides.append({"level":levels[team],"faction":sim.sides[team].faction,"style":bots[team].style,"first_tank":-1.,"made":0,"t2_start":-1.,"t2_end":-1.,
			"made_start":-1,"alive_start":-1,"made_end":-1,"alive_end":-1,"t3_end":-1.,"ups":-1,"m1_alive":-1,"first_up":-1.,"zhila":[],"opyt":[],"style_start":""})
	for u in sim.units.values(): if u.kind=="tank": sides[u.team].made+=1
	sim.unit_added.connect(func(u):
		if u.kind!="tank": return
		sides[u.team].made+=1
		if sides[u.team].first_tank<0.: sides[u.team].first_tank=snappedf(sim.clock,.1))
	var blood=-1.
	var blood_tank=-1.
	var lay=[]
	var next=0.
	while sim.clock<(2400. if goal==3 else LIMIT) and sim.winner<0:
		sim.step(STEP)
		if blood_tank<0. and not sim.fight.harm.is_empty(): blood_tank=snappedf(sim.clock,.1)
		if sim.clock<next: continue
		next+=.2
		if lay.is_empty(): lay=sim.objects.pads.map(func(p): return p.buff)
		if blood<0. and (blood_tank>=0. or works.stats[0].damage>0. or works.stats[1].damage>0.): blood=snappedf(sim.clock,.1)
		var done=true
		for team in 2:
			var s=sides[team]
			var alive=sim.units_of(team).filter(func(u): return u.kind=="tank" and u.alive)
			if s.first_up<0. and works.stats[team].ups>0: s.first_up=snappedf(sim.clock,.1)
			var r=works.research[team]
			if s.t2_start<0. and r!=null and r.tier==2:
				s.t2_start=snappedf(sim.clock,.1)
				s.made_start=s.made
				s.alive_start=alive.size()
				s.style_start=bots[team].style
			if s.t2_end<0. and sim.purses[team].tier>=2:
				s.t2_end=snappedf(sim.clock,.1)
				s.made_end=s.made
				s.alive_end=alive.size()
				s.ups=works.stats[team].ups
				s.m1_alive=alive.filter(func(u): return u.body.hull_mod>0 or u.body.turret_mod>0).size()
			if s.t3_end<0. and sim.purses[team].tier>=3: s.t3_end=snappedf(sim.clock,.1)
			if (s.t2_end if goal==2 else s.t3_end)<0. and not sim.out(team): done=false
		if done: break
	for team in 2:
		sides[team].attacks=bots[team].war.attacks.duplicate()
		sides[team].styles=bots[team].styles.duplicate()
	for e in sim.objects.log:
		if e[2]=="zhila" or e[2]=="opyt": sides[e[1]][e[2]].append(e[0])
	for team in 2:
		var s=sides[team]
		if s.t2_end<0.:        # ended before T2: what it had then
			s.ups=works.stats[team].ups
	print("  DATA ",JSON.stringify({"kind":level,"map":map_name,"i":i,"seed":seed_,"winner":sim.winner,"over":snappedf(sim.clock,.1) if sim.winner>=0 else -1.,
		"stop":snappedf(sim.clock,.1),"blood":blood,"blood_tank":blood_tank,"pads":lay,"sides":sides}))
	await close()
	world.queue_free()
	await process_frame
	await process_frame
