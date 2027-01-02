extends "res://rts/tests/t1fight.gd"
# Brief 444: Smoky, Rail and their mixes on M0..M3, with the perks and the percent, under the rules S, equal money by the
# prices of the game. One argument: "<block>-<k>of<n>" (vs, pay, foe) or "probe". Prints only, changes no file and no
# number of the game. NAIL_ROWS="row+row" takes those rows alone.
# Taken from rail_glass.gd of brief 438; unlike it the perks are on here (tech.free=false), so that a Smoky has no crits
# without its perk, as in a match.
const RulesMode=preload("res://rts/rules_mode.gd")
const ELEMENT=10.      # minerals an element counts as
const GUN={"S":"smoky","R":"railgun","T":"twins","F":"freeze","V":"vulcan"}
const MIX={"S":["S"],"R":["R"],"21":["S","S","R"],"12":["S","R","R"],"T":["T"],"F":["F"],"V":["V"]}
const FOE_PERK={"T":"twins_spin","F":"freeze_brittle","V":"vulcan_fury"}
const PAIRS=["S:R","S:21","S:12","R:21","R:12","21:12"]
const COMBOS=["crit,quick","crit,whole","reload,quick","reload,whole"]

var told:={}
var diag:=false      # the probe: what the two sides do, second by second

func go():
	var arg:String=OS.get_cmdline_user_args()[0]
	OS.set_environment("RTS_RULES","res://rts/tournament/overlay.json")      # the factions alike
	# foefix: the enemy rows again with the fix of brief 445 laid over (the Vulcan and the Twins lead a moving mark)
	if arg.begins_with("foefix"): OS.set_environment("RTS_RULES","res://rts/tests/nail_fix.json")
	RulesMode.use("s")
	await stage()
	var mine:=[]
	if arg=="probe":
		diag=true
		mine=["foe|V|V|m3|-|8|6|1","foe|T|T|m3|-|8|6|1","foe|F|F|m3|-|8|6|1","foe|V|S|m3|-|30|6|1","foe|T|S|m3|-|8|6|1",
			"vs|S:R|m3|-|8|6|hornet|1","vs|S:R|m3|-|30|6|hornet|1","rush|m3|-|30|6|1"]
	else:
		var q=arg.split("-")
		var part=q[1].split("of")
		var rows:=table(q[0])
		for i in rows.size(): if i%int(part[1])==int(part[0]): mine.append(rows[i])
		print("  PART ",arg,", rows ",mine.size()," of ",rows.size())
	if OS.has_environment("NAIL_ROWS"): mine=Array(OS.get_environment("NAIL_ROWS").split("+"))
	var from:=Time.get_ticks_msec()
	for row in mine:
		var seeds:=int(row.get_slice("|",row.get_slice_count("|")-1))
		var out:={"row":row,"n":0,"w":0.,"d":0,"timed":0,"size":[0.,0.],"left":[0.,0.],"sec":0.,"dmg":[0.,0.],"life":[0.,0.],"dist":[0.,0.],"hits":[0,0]}
		var t0:=Time.get_ticks_msec()
		for s in seeds:
			for side in 2: await fight(row,s,side,out)
		for k in ["size","left","dmg","life","dist"]:
			for w in 2:
				var by:float=out.hits[w] if k=="dist" else out.n
				out[k][w]=snappedf(out[k][w]/maxf(1.,by),.001)
		out.sec=snappedf(out.sec/out.n,.1)
		out["wall"]=(Time.get_ticks_msec()-t0)/1000.
		print("  R ",JSON.stringify(out))
	print("  WALL ",(Time.get_ticks_msec()-from)/1000.," s")
	print("END PASS ",int(broken==0)," BAD ",broken)
	quit()

# The last field of a row is the number of seeds; each seed is fought twice with the places swapped.
# vs|A:B|stage|perks|metres|size|hull   size: how many Rails of that stage the money buys
# pay|what|gun|perk|N|metres            what: pp (M3 with perk and percent against plain M3), m3 (M3 against M0), full
# foe|enemy|mix|stage|perks|metres|size|factor   factor: the enemy has so many times the money of the mix
# rush|stage|perks|metres|size   Smoky against Rail, the Smoky side told to drive into the other's first rank
func table(block:String)->Array:
	var rows:=[]
	match block:
		"vs":
			for pair in PAIRS: for hull in ["hornet","mammoth"]: for stage_ in ["m0","m1","m2","m3","perk","full"]:
				if hull=="mammoth" and stage_ in ["m0","m1","m2"]: continue
				for combo in (COMBOS if stage_ in ["perk","full"] else ["-"]): for d in [30,8]: for size in [6,12]:
					rows.append("vs|%s|%s|%s|%d|%d|%s|%d"%[pair,stage_,combo,d,size,hull,20 if pair=="S:R" else 7])
		"pay":
			for gun in ["S","R"]:
				var perks:=["crit","reload"] if gun=="S" else ["quick","whole"]
				for d in [30,8]:
					for perk in perks:
						for n in [4,6,8,10,12,16]: rows.append("pay|pp|%s|%s|%d|%d|20"%[gun,perk,n,d])
						for n in [4,6,8,12]: rows.append("pay|full|%s|%s|%d|%d|20"%[gun,perk,n,d])
					for n in [4,6,8,12]: rows.append("pay|m3|%s|-|%d|%d|20"%[gun,n,d])
		"rush":
			for stage_ in ["m0","m3","full"]: for combo in (COMBOS if stage_=="full" else ["-"]): for d in [30,8]: for size in [6,12]:
				rows.append("rush|%s|%s|%d|%d|20"%[stage_,combo,d,size])
		"foe","foefix":
			for foe in (["T","V"] if block=="foefix" else ["T","F","V"]): for mix in ["S","R","21","12"]: for d in [30,8]: for size in [6,12]:
				var combos:Array=["crit,-","reload,-"] if mix=="S" else ["-,quick","-,whole"] if mix=="R" else COMBOS
				for f in ["1","1.5","2"]:
					# the same at M0 as well: does a set gain more than the others from the upgrades
					rows.append("%s|%s|%s|m0|-|%d|%d|%s|7"%[block,foe,mix,d,size,f])
					rows.append("%s|%s|%s|m3|-|%d|%d|%s|7"%[block,foe,mix,d,size,f])
					for combo in combos: rows.append("%s|%s|%s|full|%s|%d|%d|%s|7"%[block,foe,mix,combo,d,size,f])
	return rows

# elements of one part taken to M m: the steps of the price list at the discounts of the tier of that M
# (M1 bought at T1, M2 at T2, M3 at T3: 8.5 elements, as the brief counts)
func steps(list:Array,m:int)->float:
	var cuts:Array=sim.econ.k4.paid_mods.discount_pct
	var sum:=0.
	var tier:int=maxi(1,m)
	for n in m: sum+=float(list[n])*(1.-float(cuts[tier-1][n])/100.)
	return sum
func cost(hull:String,gun:String,m:int)->float:
	var purse_=sim.purses[0]
	return purse_.tank_price(hull,gun)+ELEMENT*(purse_.tank_elements(hull,gun)+2.*steps(sim.econ.k4.paid_mods.new_steps,m))
# the studies a side pays before it has the thing, in minerals
func research_m(m:int)->float:
	var base:Array=sim.econ.k4.paid_mods.research_base
	return 2.*ELEMENT*steps(base.map(func(r): return r[1]),m)
func research_perk()->float:      # the perk, the workshop it needs and the percent
	var q:Dictionary=sim.works.tech.cfg.perk
	var p:Dictionary=sim.works.tech.cfg.percent
	var shop:float=sim.purses[0].price("workshop")+ELEMENT*sim.purses[0].elements_of("workshop")
	return float(q.minerals)+ELEMENT*float(q.elements)+float(p.minerals)+ELEMENT*float(p.elements)+shop

# as many as the money buys, the kinds in turn; the last one is taken on that share of the seeds
func fill(money:float,mix:Array,hull:String,m:int,s:int)->Array:
	var list:=[]
	var left:=money
	var i:=0
	while true:
		var gun:String=GUN[mix[i%mix.size()]]
		var price:=cost(hull,gun,m)
		if left<price-.001:
			if fposmod(s*0.6180339+.5,1.)<left/price or list.is_empty(): list.append(gun)
			break
		list.append(gun)
		left-=price
		i+=1
	return list

# a side: {"mix","m","sp","rp","pct","money"}; sp / rp the perk of the Smoky / the Rail, "" for none
func side_of(mix:String,m:int,combo:String,pct:bool)->Dictionary:
	var q=combo.split(",") if "," in combo else PackedStringArray(["",""])
	return {"mix":mix,"m":m,"sp":"" if q[0]=="-" else q[0],"rp":"" if q[1]=="-" else q[1],"pct":pct,"money":0.}

func read_row(row:String)->Dictionary:
	var q=row.split("|")
	match q[0]:
		"vs":
			var pair=q[1].split(":")
			var m:=3 if q[2] in ["m3","perk","full"] else int(q[2].substr(1))
			var combo:String=q[3] if q[2] in ["perk","full"] else "-"
			var money:=int(q[5])*cost(q[6],"railgun",m)
			var a:=side_of(pair[0],m,combo,q[2]=="full")
			var b:=side_of(pair[1],m,combo,q[2]=="full")
			a.money=money
			b.money=money
			return {"hull":q[6],"metres":float(q[4]),"sides":[a,b]}
		"pay":
			var what:String=q[1]
			var gun:String=q[2]
			var n:=int(q[4])
			var combo:String="%s,-"%q[3] if gun=="S" else "-,%s"%q[3]
			if q[3]=="-": combo="-"
			var a:=side_of(gun,3,combo,what!="m3")
			var b:=side_of(gun,3 if what=="pp" else 0,"-",false)
			var research:=research_perk() if what=="pp" else research_m(3) if what=="m3" else research_m(3)+research_perk()
			a.money=n*cost("hornet",GUN[gun],3)
			b.money=a.money+research
			return {"hull":"hornet","metres":float(q[5]),"sides":[a,b]}
		"rush":
			var m:=0 if q[1]=="m0" else 3
			var money:=int(q[4])*cost("hornet","railgun",m)
			var a:=side_of("S",m,q[2],q[1]=="full")
			var b:=side_of("R",m,q[2],q[1]=="full")
			a.money=money
			b.money=money
			return {"hull":"hornet","metres":float(q[3]),"sides":[a,b],"rush":true}
		_:      # foe: the mix is side A, the enemy side B
			var full:bool=q[3]=="full"
			var m:=0 if q[3]=="m0" else 3
			var a:=side_of(q[2],m,q[4],full)
			var b:=side_of(q[1],m,"-",full)
			var money:=int(q[6])*cost("hornet","railgun",m)
			a.money=money
			b.money=money*float(q[7])
			return {"hull":"hornet","metres":float(q[5]),"sides":[a,b]}

func study(team:int,side:Dictionary):
	var tech=sim.works.tech
	var guns:Array=MIX[side.mix].map(func(g): return GUN[g])
	if side.sp!="" and guns.has("smoky"): tech.learn(team,"smoky_"+side.sp)
	if side.rp!="" and guns.has("railgun"): tech.learn(team,"railgun_"+side.rp)
	for g in ["twins","freeze","vulcan"]:
		if side.pct and guns.has(g): tech.learn(team,FOE_PERK[g.substr(0,1).to_upper()])
	if side.pct:
		var seen_:={}
		for g in guns:
			if not seen_.has(g): tech.learn(team,g+"_plus_damage")
			seen_[g]=true

var tally:={}      # of this battle: "dmg","hits","dist" by side

func hurt_(victim,by,taken,_left):
	if by==null or victim==null: return
	var w:int=tally.of.get(by.tank,-1)
	if w<0: return
	tally.dmg[w]+=float(taken)
	tally.hits[w]+=1
	tally.dist[w]+=by.tank.position.distance_to(victim.body.position)

# of a side: tanks alive, health, how many have a mark, see it, have it in reach, fire; metres to the nearest enemy; states
func say(w:int,first:int)->String:
	var team:=first if w==0 else 1-first
	var mine:=of_tanks(team)
	var n:={"hp":0,"foe":0,"clear":0,"reach":0,"fire":0,"shots":0,"near":0.}
	var states:={}
	for u in mine:
		var c=u.c
		var t=u.body
		n.hp+=int(t.hp)
		if c.foe!=null and is_instance_valid(c.foe):
			n.foe+=1
			if c.clear: n.clear+=1
			if t.position.distance_to(c.foe.position)<=t.weapon_range: n.reach+=1
		if c.firing or t.spin>0. or t.charge>=0.: n.fire+=1
		n.shots+=c.shots
		states[c.state]=states.get(c.state,0)+1
		var best:=999.
		for e in of_tanks(1-team): best=minf(best,t.position.distance_to(e.body.position))
		n.near+=best/mine.size()
	return " | %s n %d %s near %.1f %s"%["A" if w==0 else "B",mine.size(),n,n.near,states]

func fight(row:String,s:int,first:int,out:Dictionary):
	open("bare")
	aside()
	sim.works.tech.free=false
	if arena==Vector2.ZERO: find_arena()
	var spec:=read_row(row)
	var hull:String=spec.hull
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=s*1009+first*499+pair[1]+77
	var jig=RandomNumberGenerator.new()
	jig.seed=s*7919+13
	var shift=[]
	for k in 200: shift.append(Vector2(jig.randf_range(-1.2,1.2),jig.randf_range(-.8,.8)))
	tally={"of":{},"dmg":[0.,0.],"hits":[0,0],"dist":[0.,0.]}
	var worth:={}
	var count_:=[0,0]
	var j:=0
	var front:float=spec.metres*.5
	for team in 2:
		var w:=0 if team==first else 1
		var side:Dictionary=spec.sides[w]
		study(team,side)
		var list:=fill(side.money,MIX[side.mix],hull,side.m,s)
		var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
		var per:=clampi(ceili(list.size()/4.),5,9)
		for k in list.size():
			var in_rank:=mini(per,list.size()-k/per*per)
			var off:Vector2=shift[j%200]
			off.x*=dir.x
			var p:Vector2=arena-dir*(front+k/per*3.6)+Vector2(0,(k%per-(in_rank-1)*.5)*3.4)+off
			var u=sim.spawn_tank(team,[hull,list[k],side.m,side.m],p,dir)
			j+=1
			if u==null: continue
			count_[w]+=1
			tally.of[u.body]=w
			worth[u]=w
			if k==0 or k==1:
				var key_:="%s %s %d %s %s %s %s"%[side.mix,list[k],side.m,side.sp,side.rp,side.pct,hull]
				if not told.has(key_):
					told[key_]=true
					var t=u.body
					var a:Dictionary=t.stats
					print("  SPEC ",key_,": hp ",t.max_hp," damage ",snappedf(t.damage,.1)," crit ",snappedf(t.crit,.1),"/",snappedf(float(a.get("crit_damage",0.)),.1),
						" reload ",snappedf(float(t.gun.get("reload",0.)),1.)," charge ",t.gun.get("chargingTimeMsec",0)," range ",snappedf(t.weapon_range,.1)," cost ",snappedf(cost(hull,list[k],side.m),.1))
		var to:Vector2=arena+(Vector2(14,0) if team==0 else Vector2(-14,0))
		if w==0 and spec.get("rush",false):
			# into the first rank of the others, shooting on the way, then on with the fight
			issue(of_tanks(team),{"type":"move","point":arena+dir*front},false,team)
			issue(of_tanks(team),{"type":"attack_move","point":to},true,team)
		else: issue(of_tanks(team),{"type":"attack_move","point":to},false,team)
	if not told.has(row):
		told[row]=true
		if row.begins_with("pay") or OS.get_cmdline_user_args()[0]=="probe":
			print("  ROW ",row," money ",snappedf(spec.sides[0].money,1.)," / ",snappedf(spec.sides[1].money,1.)," tanks ",count_," research m3 ",research_m(3)," perk+pct ",research_perk())
	if not told.has("aim"):
		told["aim"]=true
		print("  SPEC aim only: ",sim.fight.aim.get("only"))
	sim.wounded.connect(hurt_)
	var next:=0.
	var life:=[0.,0.]
	while fought():
		sim.step(DT)
		if sim.clock<next: continue
		next+=.5
		for u in worth: if u.alive: life[worth[u]]+=.5
		if diag and absf(sim.clock-roundf(sim.clock))<.26 and int(roundf(sim.clock))%2==0: print("  AT ",row," t ",roundi(sim.clock),say(0,first),say(1,first))
	var left:=[0.,0.]
	var standing:=[0,0]
	var total:=[0.,0.]
	for u in worth:
		var w:int=worth[u]
		var price:=cost(hull,u.body.turret_type,u.body.turret_mod)
		total[w]+=price
		if u.alive:
			left[w]+=price*u.body.hp/u.body.max_hp
			standing[w]+=1
	var timed:bool=standing[0]>0 and standing[1]>0
	var win:=.5
	var shares:=[left[0]/maxf(1.,total[0]),left[1]/maxf(1.,total[1])]
	if standing[0]>0 and standing[1]==0: win=1.
	elif standing[1]>0 and standing[0]==0: win=0.
	elif timed and absf(shares[0]-shares[1])>.001: win=1. if shares[0]>shares[1] else 0.
	if sim.winner>=0:
		broken+=1
		print("  BAD a headquarters fell in ",row)
	out.n+=1
	out.w+=win
	out.d+=1 if win==.5 else 0
	out.timed+=1 if timed else 0
	out.sec+=sim.clock
	for w in 2:
		out.size[w]+=count_[w]
		out.left[w]+=shares[w]
		out.dmg[w]+=tally.dmg[w]
		out.life[w]+=life[w]
		out.dist[w]+=tally.dist[w]
		out.hits[w]+=tally.hits[w]
	await close()
