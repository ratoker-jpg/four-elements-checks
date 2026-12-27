extends "res://rts/tests/economy_test.gd"
# Briefs 215 and 217: the four sets of T1 against each other (the stand of mute_test.gd of aim97).
# Arg: "<a>.<b>.<level>[.<cases>.<tune>.<seeds>]": ws wr hs hr (wasp / hornet with smoky / railgun), level 0 or 1.
# cases, "+" between: ten four money (open ground, both attack), stand (the railguns hold, the others drive in),
#   column (the others come in single file), high (the railguns hold higher ground), close (6 m apart at the start).
# tune: "base" as rules.json says, else parts with "+": a0/a1 aim off/on, w70 window .7, t12 turn, f100 out of range, d130 rail damage x1.3,
#   r80 rail reload and charge x.8, p200 rail penetration x2, q150 charge alone x1.5, c7 rail price 7, s90 smoky damage x.9.
# Prints only, changes no number of the game.
const SETS={"ws":["wasp","smoky"],"wr":["wasp","railgun"],"hs":["hornet","smoky"],"hr":["hornet","railgun"]}
const SEEDS=16                  # each fought twice, the sides swapped: 32 battles
const MONEY=168                 # minerals of an army: 15 / 12 / 14 / 11 tanks
const LIMIT=150.

func go():
	var q=OS.get_cmdline_user_args()[0].split(".")
	await stage()
	var cases=q[3].split("+") if q.size()>3 else ["ten","four","money"]
	tune=q[4] if q.size()>4 else "base"
	if q.size()>5: seeds=int(q[5])
	for mode in cases:
		await series(q[0],q[1],int(q[2]),mode)
	print("END PASS 1 BAD 0")
	quit()

var tune="base"
var seeds=SEEDS
var places={}                # the ground of a case, found once

func part_of(key:String)->float:       # "d130" -> 130, -1 when not named
	for q in tune.split("+"):
		if q.begins_with(key) and q.substr(key.length()).is_valid_int(): return float(q.substr(key.length()))
	return -1.

# The tune of the arg laid over what the match has taken from rules.json.
func lay():
	if tune=="base": return
	var aim=sim.fight.get("aim")
	if part_of("a")==0.:
		if aim!=null: sim.fight.aim={"lead":false,"window":0.,"turn":0.,"far":0.,"sweep":0.,"only":[]}
	elif part_of("a")==1. and aim!=null:
		sim.fight.aim={"lead":true,"window":maxf(0.,part_of("w"))/100.,"turn":maxf(0.,part_of("t")),"far":maxf(0.,part_of("f")),"sweep":0.,"only":["smoky","railgun"]}
	var book={}
	for q in [["d","railgun","damage"],["r","railgun","reload"],["p","railgun","penetration"],["s","smoky","damage"],["q","railgun","charge"]]:
		if part_of(q[0])<0.: continue
		if not book.has(q[1]): book[q[1]]={}
		book[q[1]][q[2]]=part_of(q[0])/100.
	if part_of("d")>=0. or part_of("r")>=0. or part_of("p")>=0. or part_of("s")>=0. or part_of("q")>=0. or part_of("a")==0.: Tank.tune(book)
	if part_of("c")>=0.:
		sim.econ.price.gun=sim.econ.price.gun.duplicate()
		sim.econ.price.gun.railgun=part_of("c")

# ---------- the ground of the cases ----------
func ground(p:Vector2)->float: return world.map.ground(p)
# n free places on the level of the anchor, the nearest first; `back` is away from the enemy.
func cluster(anchor:Vector2,n:int,back:Vector2,gap:=3.4)->Array:
	var side=back.orthogonal()
	var list=[]
	for i in 9:
		for j in range(-6,7):
			var p:Vector2=anchor+back*i*gap+side*j*gap
			if sim.field.space(p)<2. or absf(ground(p)-ground(anchor))>.5: continue
			list.append([i*gap+absf(j*gap)*.7+j*.001,p])
	list.sort_custom(func(a,b): return a[0]<b[0])
	return list.slice(0,n).map(func(q): return q[1])

# Higher ground 30 m from lower, room for both, sight from one to the other and a road up.
func find_high()->Dictionary:
	var best={}
	var score=-INF
	for x in range(-72,73,3):
		for z in range(-72,73,3):
			var h=Vector2(x,z)
			if sim.field.space(h)<2.5: continue
			for k in 16:
				var dir=Vector2.RIGHT.rotated(k*PI/8.)
				var l:Vector2=h+dir*30.
				if sim.field.space(l)<2.5 or ground(h)-ground(l)<=sim.step_: continue
				var up=cluster(h,16,-dir)
				var down=cluster(l,16,dir)
				if up.size()<14 or down.size()<14: continue
				var seen_=0
				for p in up:
					if not sim.field.blocked(Vector3(p.x,world.map.height_at(p)+2.,p.y),Vector3(l.x,world.map.height_at(l)+1.4,l.y)).is_finite(): seen_+=1
				if seen_<8: continue
				var road=sim.field.route(l,h)
				if road.is_empty() or road[-1].distance_to(h)>6.: continue
				var len_=l.distance_to(road[0])
				for i in road.size()-1: len_+=road[i].distance_to(road[i+1])
				var v:float=seen_*5.+mini(up.size(),16)+mini(down.size(),16)-len_*.2
				if v>score:
					score=v
					best={"a":h,"b":l,"dir":dir,"road":len_,"rise":ground(h)-ground(l),"seen":seen_}
	return best

# The longest straight free strip, up to 80 m.
func find_lane()->Dictionary:
	var best={}
	var score=-INF
	for x in range(-72,73,4):
		for z in range(-72,73,4):
			var a=Vector2(x,z)
			if sim.field.space(a)<2.5: continue
			for k in 16:
				var dir=Vector2.RIGHT.rotated(k*PI/8.)
				var n=0.
				while n<80.:
					var p=a+dir*(n+2.)
					if sim.field.space(p)<2. or absf(ground(p)-ground(a))>.5: break
					n+=2.
				var room=mini(cluster(a,16,-dir).size(),16)
				var v:float=n+room*3.
				if v>score:
					score=v
					best={"a":a,"dir":dir,"len":n,"room":room}
	return best

# Where the two armies start: [place of each machine of the set], the way each looks, and its order.
func deploy(mode:String,ids:Array,size:Array)->Array:
	var rail=[SETS[ids[0]][1]=="railgun",SETS[ids[1]][1]=="railgun"]
	if mode=="high" and not places.has("high"):
		places.high=find_high()
		print("  high ground: ",places.high)
	if mode=="column" and not places.has("column"):
		places.column=find_lane()
		print("  lane: ",places.column)
	var out=[{},{}]
	for w in 2:
		var q=out[w]
		var r:bool=rail[w]
		var n:int=size[w]
		if mode=="high":
			var f=places.high
			q.at=cluster(f.a,n,-f.dir) if r else cluster(f.b,n,f.dir)
			q.face=f.dir if r else -f.dir
			q.to=f.b if r else f.a
		elif mode=="column":
			var f=places.column
			if r:
				q.at=cluster(f.a,n,-f.dir)
			else:
				var sp=clampf((f.len-30.)/maxi(1,n-1),2.6,3.4)
				q.at=range(n).map(func(k): return f.a+f.dir*(30.+k*sp))
			q.face=f.dir if r else -f.dir
			q.to=f.a+f.dir*30. if r else f.a
		if mode in ["high","column"]:
			q.order="hold" if r else "attack_move"
			q.single=mode=="column" and not r
	return out

func count(set_:Array,mode:String)->int:
	if mode=="ten": return 10
	if mode=="four": return 4
	var p=sim.econ.price
	return roundi(float(MONEY)/(p.hull[set_[0]]+p.gun[set_[1]]))

func series(a:String,b:String,level:int,mode:String):
	var won=[0,0,0]
	var rem=[0.,0.]             # hp share of the army left, all battles
	var alive=[0.,0.]           # machines left, all battles
	var winrem=[0.,0.]          # hp share left, in the battles this one won
	var near=[0,0]
	var mute=[0,0]
	var turret=[0,0]
	var long=0.
	var late_=0
	var size=[0,0]
	var ups=0
	var fired=[0,0]
	var why=[{},{}]
	var through=[0,0]
	for i in seeds*2:
		open("bare")
		lay()
		if arena==Vector2.ZERO: find_arena()
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=(i/2)*1009+pair[1]+77
		var jig=RandomNumberGenerator.new()
		jig.seed=(i/2)*7919+13
		var shift=[]
		for k in 40: shift.append(Vector2(jig.randf_range(-1.2,1.2),jig.randf_range(-.8,.8)))
		var first=i%2           # the team of the set A
		var ids=[a,b]
		size=[count(SETS[ids[0]],mode),count(SETS[ids[1]],mode)]
		var field_=deploy(mode,ids,size)
		for team in 2:
			var w=0 if team==first else 1
			var set_:Array=SETS[ids[w]]
			var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
			var front=3. if mode=="close" else 17.
			for k in size[w]:
				var off:Vector2=shift[k]
				off.x*=dir.x
				if field_[w].has("at"):
					var at:Array=field_[w].at
					sim.spawn_tank(team,[set_[0],set_[1],level,level],at[k%at.size()]+shift[k]*.5,field_[w].face)
				else:
					sim.spawn_tank(team,[set_[0],set_[1],level,level],arena-dir*(front+k/5*4.)+Vector2(0,(k%5-2)*3.6)+off,dir)
		for team in 2:
			var w=0 if team==first else 1
			var q:Dictionary=field_[w]
			var to:Vector2=q.get("to",arena+(Vector2(14,0) if team==0 else Vector2(-14,0)))
			var order:String=q.get("order","hold" if mode=="stand" and SETS[ids[w]][1]=="railgun" else "attack_move")
			if order=="hold": issue(of_tanks(team),{"type":"hold"},false,team)
			elif q.get("single",false):
				for u in of_tanks(team): issue([u],{"type":"attack_move","point":to},false,team)
			else: issue(of_tanks(team),{"type":"attack_move","point":to},false,team)
		var shots={}
		var next=0.
		var all=of_tanks(0)+of_tanks(1)
		if i==0:
			for hn in sim.bases.size():
				var hb=sim.bases[hn]
				if hb!=null: print("  HQ %d at %s hp %.0f, to a %.0f to b %.0f"%[hn,str(hb.at),hb.hp_left,hb.at.distance_to(places.high.a) if places.has("high") else -1.,hb.at.distance_to(places.high.b) if places.has("high") else -1.])
		var hqhit=false
		while sim.clock<LIMIT and not of_tanks(0).is_empty() and not of_tanks(1).is_empty():
			sim.step(DT)
			if not hqhit:
				for hb2 in sim.bases:
					if hb2!=null and hb2.hp_left<hb2.full:
						hqhit=true
						print("  HQHIT %s battle %d: the headquarters of side %d is shot at, clock %.1f"%[mode,i,hb2.team,sim.clock])
			if sim.winner>=0:
				var guns_on={}
				for crew_ in sim.fight.aims: guns_on[sim.fight.aims[crew_].kind]=guns_on.get(sim.fight.aims[crew_].kind,0)+1
				var stood:float=sim.clock
				for k1 in 100: sim.step(DT)
				print("  HANG %s battle %d: winner %d, clock %.3f, after 100 more steps %.3f, tanks %d/%d, guns on %s"%[mode,i,sim.winner,stood,sim.clock,of_tanks(0).size(),of_tanks(1).size(),str(guns_on)])
				# the game's own frame with the match over: it has to come back, on a quick screen and on a slow one
				sim.paused=false
				var wall0=Time.get_ticks_msec()
				for k2 in 100: sim.frame(1./60.)
				for k3 in 100: sim.frame(.1)
				print("  FRAME 200 frames of the game back in %d ms, clock %.3f, owed %.3f"%[Time.get_ticks_msec()-wall0,sim.clock,sim.owed_time])
				break
			if sim.clock<next: continue
			next+=.1
			var foes=[of_tanks(1),of_tanks(0)]
			for u in all:
				if not u.alive: continue
				var c=u.c
				var t=c.tank
				if t.down: continue
				var w=0 if u.team==first else 1
				# a shot since the last look: did it go through the hull of one of its own
				if c.shots>shots.get(u.id,0):
					shots[u.id]=c.shots
					if c.foe!=null and is_instance_valid(c.foe):
						fired[w]+=1
						var from:Vector3=t.muzzle_position()
						var far:float=from.distance_to(c.foe.position)
						for v in foes[1-u.team]:
							if v==u: continue
							var hit:Vector3=sim.fight.ray(v.c.tank,from,t.barrel_forward())
							if hit.is_finite() and from.distance_to(hit)<far:
								through[w]+=1
								break
				if not foes[u.team].any(func(v): return v.pos().distance_to(u.pos())<=t.weapon_range and sim.fight.in_sight(c,v)): continue
				near[w]+=1
				if t.time_to_ready()>0. or t.charge>=0.: continue
				mute[w]+=1
				var cause=reason(c,t)
				why[w][cause]=why[w].get(cause,0)+1
				if c.foe!=null and is_instance_valid(c.foe) and c.clear and t.position.distance_to(c.foe.position)<=t.weapon_range and bearing(c,t)>Tank.cfg.turn_tol: turret[w]+=1
		long+=sim.clock
		if sim.clock>=LIMIT: late_+=1
		var worth=[0.,0.]
		var left=[0,0]
		for team in 2:
			var w=0 if team==first else 1
			for u in of_tanks(team):
				worth[w]+=u.body.hp/u.body.max_hp/size[w]
				left[w]+=1
				if u.body.hull_mod!=level or u.body.turret_mod!=level: ups+=1
		var d=worth[0]-worth[1]
		var res=0 if d>.02 else (1 if d<-.02 else 2)
		won[res]+=1
		if res<2: winrem[res]+=worth[res]
		for w in 2:
			rem[w]+=worth[w]
			alive[w]+=left[w]
		await close()
	var n=seeds*2
	print("  DATA ",JSON.stringify({"a":a,"b":b,"level":level,"mode":mode,"tune":tune,"n":n,"size":size,"won":won,"own":[100.*through[0]/maxi(1,fired[0]),100.*through[1]/maxi(1,fired[1])],"why":why,
		"rem":[rem[0]/n,rem[1]/n],"alive":[alive[0]/n,alive[1]/n],"winrem":[winrem[0]/maxi(1,won[0]),winrem[1]/maxi(1,won[1])],
		"sec":long/n,"late":late_,"mute":[100.*mute[0]/maxi(1,near[0]),100.*mute[1]/maxi(1,near[1])],
		"turret":[100.*turret[0]/maxi(1,mute[0]),100.*turret[1]/maxi(1,mute[1])],"leveled":ups}))

func of_tanks(team:int)->Array: return sim.units_of(team).filter(func(u): return u.c!=null and u.alive)

func bearing(c,t)->float:
	var local=t.visual.global_basis.orthonormalized().inverse()*(sim.fight.body(c.foe)-t.turret.global_position)
	return absf(wrapf(atan2(-local.x,-local.z)-t.turret.rotation.y,-PI,PI))

# What a loaded gun with an enemy in range waits for.
func reason(c,t)->String:
	if c.foe==null or not is_instance_valid(c.foe): return "no target"
	if not c.clear: return "target behind something"
	if t.position.distance_to(c.foe.position)>t.weapon_range: return "target too far"
	if bearing(c,t)>Tank.cfg.turn_tol: return "turret"
	return "other"
