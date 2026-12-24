extends "res://rts/tests/kit.gd"
# The medium bot against itself on every map named, two games on a map for two and one on a map for four:
# auto/run.ps1 check_mapwar <map[,map]> [seeds]      map@5000: that much raw at every base; map=3@5000: three games of it
# One line "  WAR {...}" a game for reports/64_map_builder.md. A game has to end or last to the limit without an error;
# a draw is no failure.
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
const LIMIT=1800.
const Deposits=preload("res://rts/deposits.gd")

func _initialize(): go.call_deferred()
func go():
	var args=Array(OS.get_cmdline_user_args())
	var asked=int(args[1]) if args.size()>1 and args[1]!="" else 0
	# with no map named it is only a look whether the test itself is alive
	if args.is_empty() or args[0]=="":
		args=["fords"]
		asked=1
	for word in args[0].split(","):
		var title:String=word.get_slice("@",0).get_slice("=",0)
		var home=float(word.get_slice("@",1)) if "@" in word else 0.
		Deposits.trial=home
		if world==null:
			map_name=title
			await stage()
		else: await world.change(title)
		# four bots take as long as two games of two
		var seeds=int(word.get_slice("@",0).get_slice("=",1)) if "=" in word else asked if asked>0 else (2 if world.map.data.buildings.filter(func(b): return b.type=="hq").size()==2 else 1)
		for seed_ in range(1,seeds+1): await play(title,seed_)
	print("END PASS ",passed," BAD ",failed)
	quit()

func play(title:String,seed_:int):
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var n=sim.sides.size()
	var bots=[]
	for team in n: bots.append(Bot.join(sim,team,"medium",seed_))
	var guns={}
	var posts=[0]
	var taken=[0]
	var seen={}
	var early=[-1]           # second of the first outpost
	works.built.connect(func(u):
		if u.kind!="outpost": return
		posts[0]+=1
		if early[0]<0: early[0]=int(sim.clock))
	var near=works.deposits.list.filter(func(d): return not d.endless and d.at.distance_to(hq().at)<Deposits.HOME_ORE)
	var lay=int(near.reduce(func(a,d): return a+d.full,0.))
	var dry=[-1]             # second when the first base had dug out nine tenths of its ore
	sim.objects.taken.connect(func(_i,_t,_b): taken[0]+=1)
	var homes=Vector2.ZERO
	for t in n: homes+=hq(t).at
	var mirror=world.map.data.get("symmetry","")=="mirror"
	var far=0.
	var all=0.
	var next=1.
	while sim.clock<LIMIT and sim.winner<0:
		sim.step(STEP)
		if sim.clock<next: continue
		next+=1.
		if dry[0]<0 and near.reduce(func(a,d): return a+d.left,0.)<lay*.1: dry[0]=int(sim.clock)
		for u in sim.units.values():
			if u.kind!="tank": continue
			if not seen.has(u.id):
				seen[u.id]=true
				var gun=str(u.body.turret_type)
				guns[gun]=guns.get(gun,0)+1
			all+=1.
			# the half of a mirrored map away from the bases; anywhere else: more than half way from the middle and from every base
			if mirror: far+=float(u.pos().y>world.map.gz*.125*.2)
			else: far+=float(range(n).all(func(t): return sim.bases[t]==null or u.pos().distance_to(sim.bases[t].at)>75.) and u.pos().length()>45.)
	var top=guns.keys()
	top.sort_custom(func(a,b): return guns[a]>guns[b])
	var out={"map":title,"seed":seed_,"time":"%d:%02d"%[int(sim.clock)/60,int(sim.clock)%60],"winner":sim.winner,
		"first":bots.map(func(b): return int(b.war.attacks[0][0]) if b.war.attacks else -1),"attacks":bots.map(func(b): return b.war.attacks.size()),
		"guns":top.slice(0,4).map(func(g): return "%s %d%%"%[g,roundi(guns[g]*100./seen.size())]),"tanks":seen.size(),"home":lay,"dry":dry[0],"outposts":posts[0],"outpost_at":early[0],"mined":range(n).map(func(t): return int(sim.purses[t].mined)),"objects":taken[0],"far":roundi(far*100./maxf(1.,all))}
	print("  WAR ",JSON.stringify(out))
	ok("%s seed %d: played to the end, everybody attacked"%[title,seed_],bots.all(func(b): return not b.war.attacks.is_empty()) or sim.winner>=0,out.time)
	await close()
