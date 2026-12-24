extends "res://rts/tests/economy_test.gd"
# How long guns that are ready keep silent with an enemy in range and in sight: auto/run.ps1 mute <kit> <seeds> [size]
# Ten against ten on open ground. Every tenth of a second each tank is asked: is there somebody to shoot at, is the gun
# loaded, and if it is, what it waits for.
const KITS={
	"mixed":[["hornet","smoky"],["hornet","railgun"],["hunter","smoky"],["viking","twins"],["hornet","smoky"]],
	"smoky":[["hornet","smoky"]],
	"railgun":[["hornet","railgun"]],
	"heavy":[["titan","thunder"],["dictator","twins"],["mammoth","vulcan"],["viking","smoky"],["hunter","railgun"]],
}
const GUNS=["smoky","railgun","thunder","flamethrower","freeze","isida","twins","ricochet","shotgun","vulcan"]
func go():
	var args=OS.get_cmdline_user_args()
	var kit:String=args[0] if args.size()>0 and args[0]!="" else "mixed"
	var seeds:=int(args[1]) if args.size()>1 and args[1]!="" else 12
	var size:=int(args[2]) if args.size()>2 and args[2]!="" else 10
	await stage()
	if kit=="all":             # every gun against every other; PART=0,2: only every second pair, from the first
		var part=OS.get_environment("PART").split(",") if OS.has_environment("PART") else ["0","1"]
		var only=OS.get_environment("GUNS").split(",") if OS.has_environment("GUNS") else []      # only pairs with one of these
		var n:=0
		var all=[]
		for i in GUNS.size(): for k in range(i+1,GUNS.size()):
			if only and not GUNS[i] in only and not GUNS[k] in only: continue
			if n%int(part[1])==int(part[0]): all.append("%s=%s"%[GUNS[i],GUNS[k]])
			n+=1
		kit="+".join(all)
	for of in kit.split("+"):
		if of=="role": await roles(seeds)
		elif of=="spin": await spinning(seeds,size)
		elif "=" in of: await duel(of.get_slice("=",0),of.get_slice("=",1),seeds,size)
		else: await series(of,seeds,size)
	print("END PASS 1 BAD 0")
	quit()

# One gun against another on the same hull, the places swapped for every seed: who wins, and does it change with the laying.
# PRICE=240: both sides for this money instead of `size` tanks each.
func count(hull:String,gun:String,size:int)->int:
	if not OS.has_environment("PRICE"): return size
	var p=sim.econ.price
	return roundi(float(OS.get_environment("PRICE"))/(p.hull[hull]+p.gun[gun]))

# What a gun is taken for: how fast an army of the same price brings a headquarters down, and how it does against heavy machines.
func roles(seeds:int):
	for gun in GUNS:
		var fell:=0.
		var won:=0
		var left:=0.
		for i in seeds:
			open("bare")
			if arena==Vector2.ZERO: find_arena()
			for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=i*1009+pair[1]+77
			lay()
			var goal=hq(1)
			var way:Vector2=goal.get_meta("front")
			var n:=count("hunter",gun,10)
			for k in n: sim.spawn_tank(0,["hunter",gun,0,0],sim.field.settle(goal.at+way*(22.+k/5*4.)+way.orthogonal()*(k%5-2)*3.6,3.),-way)
			issue(of_tanks(0),{"type":"attack","target":goal})
			var began=sim.clock
			run(300.,func(): return not goal.alive)
			fell+=sim.clock-began
			await close()
			open("bare")
			for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=i*1009+pair[1]+77
			lay()
			var first=i%2
			var had=[0,0]
			for team in 2:
				var q=["hunter",gun,0,0] if team==first else ["mammoth","smoky",0,0]
				had[team]=count(q[0],q[1],10)
				var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
				for k in had[team]: sim.spawn_tank(team,q,arena-dir*(17.+k/5*4.)+Vector2(0,(k%5-2)*3.6),dir)
			for team in 2: issue(of_tanks(team),{"type":"attack_move","point":arena+(Vector2(14,0) if team==0 else Vector2(-14,0))},false,team)
			run(150.,func(): return of_tanks(0).is_empty() or of_tanks(1).is_empty())
			var worth=[0.,0.]
			for team in 2: for u in of_tanks(team): worth[team]+=u.body.hp/u.body.max_hp/had[team]
			left+=worth[first]-worth[1-first]
			won+=int(worth[first]>worth[1-first])
			await close()
		print("ROLE %s: headquarters in %.0f s | against heavy ones %d of %d, left over %+.2f"%[gun,fell/seeds,won,seeds,left/seeds])

func duel(a:String,b:String,seeds:int,size:int):
	var won=[0,0,0]
	var left=0.
	var long=0.
	var from:=int(OS.get_environment("FROM")) if OS.has_environment("FROM") else 0
	for i in range(from*2,(from+seeds)*2):
		open("bare")
		if arena==Vector2.ZERO: find_arena()
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=(i/2)*1009+pair[1]+77
		lay()
		var first=i%2
		for team in 2:
			var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
			for k in count("hunter",a if team==first else b,size): sim.spawn_tank(team,["hunter",a if team==first else b,0,0],arena-dir*(17.+k/5*4.)+Vector2(0,(k%5-2)*3.6),dir)
		for team in 2: issue(of_tanks(team),{"type":"attack_move","point":arena+(Vector2(14,0) if team==0 else Vector2(-14,0))},false,team)
		long+=run(150.,func(): return of_tanks(0).is_empty() or of_tanks(1).is_empty())
		var worth=[0.,0.]
		for team in 2: for u in of_tanks(team): worth[team]+=u.body.hp/u.body.max_hp
		var d=worth[first]/count("hunter",a,size)-worth[1-first]/count("hunter",b,size)
		left+=d
		won[0 if d>.02 else (1 if d<-.02 else 2)]+=1
		await close()
	print("DUEL %s against %s: %d - %d (%d even), left over %+.2f, %.0f s"%[a,b,won[0],won[1],won[2],left/seeds/2.,long/seeds/2.])

# What the spinning gun does with an enemy in range, second by second, and how much of its damage reaches him: WITH=thunder the foe.
func spinning(seeds:int,size:int):
	var with:=OS.get_environment("WITH") if OS.has_environment("WITH") else "smoky"
	var time={}
	var sum:=0
	var far:=0.
	var part:=0.
	var burnt:=0.
	var dealt:=0.
	var streaks=[]
	for i in seeds:
		open("bare")
		if arena==Vector2.ZERO: find_arena()
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=i*1009+pair[1]+77
		lay()
		for team in 2:
			var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
			for k in size: sim.spawn_tank(team,["hunter","vulcan" if team==0 else with,0,0],arena-dir*(17.+k/5*4.)+Vector2(0,(k%5-2)*3.6),dir)
		for team in 2: issue(of_tanks(team),{"type":"attack_move","point":arena+(Vector2(14,0) if team==0 else Vector2(-14,0))},false,team)
		var run_={}
		var spun={}
		var all=of_tanks(0)
		while sim.clock<150. and not of_tanks(0).is_empty() and not of_tanks(1).is_empty():
			sim.step(DT)
			for u in all:
				if not u.alive: continue
				var c=u.c
				var t=c.tank
				if t.heat>0. and t.source_id==c.get_instance_id(): burnt+=t.burn_rate*t.heat*DT
				var up:bool=t.spin>spun.get(u.id,0.) or t.spin>=1.
				spun[u.id]=t.spin
				if not of_tanks(1).any(func(v): return v.pos().distance_to(u.pos())<=t.weapon_range and sim.fight.in_sight(c,v)): continue
				sum+=1
				var what=""
				if t.spin>=1. and up: what="fires"
				elif up: what="spins up"
				elif c.pause: what="cools"
				else: what=reason(c,t,-9.)
				if what=="fires":
					var d:float=t.position.distance_to(c.foe.position) if c.foe else 0.
					far+=d
					part+=t.falloff(d)
					run_[u.id]=run_.get(u.id,0.)+DT
				elif run_.get(u.id,0.)>0.:
					streaks.append(run_[u.id])
					run_.erase(u.id)
				time[what]=time.get(what,0)+1
		for u in all: if u.c: dealt+=u.c.dealt
		await close()
	var parts=time.keys()
	parts.sort_custom(func(a,b): return time[a]>time[b])
	var fires:float=maxf(1.,time.get("fires",0))
	print("SPIN against %s, %d battles: "%[with,seeds],", ".join(parts.map(func(k): return "%s %.0f %%"%[k,100.*time[k]/sum]))," | fires at %.0f m with %.0f %% of its damage, %.1f s in one piece | dealt %.0f, burnt itself for %.0f a battle"%[far/fires,100.*part/fires,streaks.reduce(func(a,b): return a+b,0.)/maxi(1,streaks.size()),dealt/seeds,burnt/seeds])

func lay():
	if not OS.has_environment("AIM") and not OS.has_environment("TUNE"): return        # as rules.json says
	var book={}                 # TUNE=twins.damage=0.9,shotgun.reload=1.1
	for q in OS.get_environment("TUNE").split(",",false):
		var gun=q.get_slice(".",0)
		if not book.has(gun): book[gun]={}
		book[gun][q.trim_prefix(gun+".").get_slice("=",0)]=float(q.get_slice("=",1))
	Tank.tune(book)
	for gun in book: if book[gun].has("price"): sim.econ.price.gun[gun]=book[gun].price
	if not OS.has_environment("AIM"): return
	var q=OS.get_environment("AIM").split(",")        # lead,window,turn
	sim.fight.aim={"lead":q[0]=="1","window":float(q[1]),"turn":float(q[2]),"sweep":float(q[3]) if q.size()>3 else 0.}

func series(of:String,seeds:int,size:int):
	var sum={"near":0,"load":0,"mute":0}
	var why={}
	var hops=0
	var secs=0.
	var shots=0
	var hull=0.
	var err=0.
	var lags=0
	var longest=0.
	var streaks=[]
	var offs={}                # how far the turret is off, degrees -> times
	var covers=0               # of these: the barrel already looks at the hull of the target
	var from:=int(OS.get_environment("FROM")) if OS.has_environment("FROM") else 0
	for i in range(from,from+seeds):
		open("bare")
		if arena==Vector2.ZERO: find_arena()
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=i*1009+pair[1]+77
		lay()
		for team in 2:
			purse(team).tier=3
			var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
			for k in size:
				var q=KITS[of][k%KITS[of].size()]
				sim.spawn_tank(team,[q[0],q[1],0,0],arena-dir*(17.+k/5*4.)+Vector2(0,(k%5-2)*3.6),dir)
		for team in 2: issue(of_tanks(team),{"type":"attack_move","point":arena+(Vector2(14,0) if team==0 else Vector2(-14,0))},false,team)
		var next=0.
		var foe={}                 # id -> [foe, since]
		var quiet={}               # id -> seconds of silence in one piece
		var all=of_tanks(0)+of_tanks(1)
		while sim.clock<150. and not of_tanks(0).is_empty() and not of_tanks(1).is_empty():
			sim.step(DT)
			if sim.clock<next: continue
			next+=.1
			for u in all:
				if not u.alive: continue
				var c=u.c
				var t=c.tank
				if not foe.has(u.id) or foe[u.id][0]!=c.foe:
					if foe.has(u.id) and c.foe!=null and foe[u.id][0]!=null and is_instance_valid(foe[u.id][0]) and foe[u.id][0].alive: hops+=1
					foe[u.id]=[c.foe,sim.clock]
				if t.down: continue
				var there:bool=of_tanks(1-u.team).any(func(v): return v.pos().distance_to(u.pos())<=t.weapon_range and sim.fight.in_sight(c,v))
				if not there:
					quiet.erase(u.id)
					continue
				sum.near+=1
				if t.time_to_ready()>0. or t.charge>=0.:
					sum.load+=1
					if quiet.get(u.id,0.)>2.: streaks.append(quiet[u.id])
					quiet.erase(u.id)
					continue
				sum.mute+=1
				quiet[u.id]=quiet.get(u.id,0.)+.1
				longest=maxf(longest,quiet[u.id])
				var w=reason(c,t,foe[u.id][1])
				why[w]=why.get(w,0)+1
				if w.begins_with("turret"):
					lags+=1
					hull+=absf(t.yaw_rate)
					var off:=bearing(c,t)
					err+=off
					var step:=rad_to_deg(off)
					var box="under 1" if step<1. else ("1-3" if step<3. else ("3-10" if step<10. else ("10-45" if step<45. else "over 45")))
					offs[box]=offs.get(box,0)+1
					if off<atan2(c.foe.width,t.position.distance_to(c.foe.position)): covers+=1
		secs+=sim.clock
		for u in all: if u.c!=null: shots+=u.c.shots
		await close()
	var parts=why.keys()
	parts.sort_custom(func(a,b): return why[a]>why[b])
	print("MUTE ",sim.fight.aim if is_instance_valid(sim) else OS.get_environment("AIM")," %s %dx%d, %d battles, %.0f s each | loaded and silent %.1f %% of the time with an enemy in range (reloading %.1f %%) | %s | shots a battle %.0f | target dropped alive %.2f a second per side of ten | hull turns %.0f deg/s and the turret is off by %.0f deg while it lags | silent for over 2 s: %d times, longest %.1f s | off by, degrees: %s; the barrel is on the hull already in %.0f %% of it"%[of,size,size,seeds,secs/seeds,100.*sum.mute/maxi(1,sum.near),100.*sum.load/maxi(1,sum.near),
		", ".join(parts.map(func(k): return "%s %.0f %%"%[k,100.*why[k]/maxi(1,sum.mute)])),float(shots)/seeds,hops/secs/2.,rad_to_deg(hull/maxi(1,lags)),rad_to_deg(err/maxi(1,lags)),streaks.size(),longest,
		", ".join(["under 1","1-3","3-10","10-45","over 45"].map(func(k): return "%s: %.0f %%"%[k,100.*offs.get(k,0)/maxi(1,lags)])),100.*covers/maxi(1,lags)])

func of_tanks(team:int)->Array: return sim.units_of(team).filter(func(u): return u.c!=null and u.alive)

func bearing(c,t)->float:
	var local=t.visual.global_basis.orthonormalized().inverse()*(sim.fight.body(c.foe)-t.turret.global_position)
	return absf(wrapf(atan2(-local.x,-local.z)-t.turret.rotation.y,-PI,PI))

func reason(c,t,since:float)->String:
	if c.foe==null or not is_instance_valid(c.foe): return "no target chosen"
	if not c.clear: return "target behind something"
	if t.position.distance_to(c.foe.position)>t.weapon_range: return "target too far"
	var local=t.visual.global_basis.orthonormalized().inverse()*(sim.fight.body(c.foe)-t.turret.global_position)
	var pitch=atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length())
	if absf(pitch)>deg_to_rad(sim.fight.cfg.elevation): return "too steep"
	if bearing(c,t)>Tank.cfg.turn_tol: return "turret, new target" if sim.clock-since<1. else "turret, old target"
	if absf(t.turret.rotation.x-pitch)>=.05: return "barrel"
	return "nothing"
