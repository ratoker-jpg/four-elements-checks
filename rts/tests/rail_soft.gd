extends "res://rts/tests/t1fight.gd"
# Brief 466: the Rail made weaker, on trial. Six variants against the present one, under the rules S, equal money by the
# prices of the game. One argument: "<k>of<n>" or "probe". Prints only, changes no file and no number of the game: a
# variant is a file of numbers laid over the rules for its rows alone (soft_<v>.json here).
# The stand of brief 444 (nail_duel.gd): the laboratory is on, so nobody has anything it has not studied.
const RulesMode=preload("res://rts/rules_mode.gd")
const ELEMENT=10.      # minerals an element counts as
const BASE_PRICE=35.   # minerals of the Rail as it is: the money of a fight is counted by it in every variant
# 0 as now; a edge .5; b edge .7; v edge 1 and damage -15 %; g the gun 35 -> 50; d edge .7 and damage -10 %
const VARIANTS=["0","a","b","v","g","d"]
const OTHERS=["smoky","thunder","shotgun","twins","ricochet","vulcan","flamethrower","freeze","isida"]

var told:={}
var tally:={}

func go():
	var arg:String=OS.get_cmdline_user_args()[0]
	lay("0")
	await stage()
	var mine:=[]
	if arg=="probe":
		for v in VARIANTS: mine+=["sm|%s|0|30|6|1"%v,"his|%s|smoky|30|6|1"%v]
		mine+=["vk|0|twins|3|8|6|1","one|0|flamethrower|15|1","mix|0|1|30|1"]
	else:
		var part=arg.split("of")
		var rows:=table()
		for i in rows.size(): if i%int(part[1])==int(part[0]): mine.append(rows[i])
		print("  PART ",arg,", rows ",mine.size()," of ",rows.size())
	var from:=Time.get_ticks_msec()
	for row in mine:
		var seeds:=int(row.get_slice("|",row.get_slice_count("|")-1))
		var out:={"row":row,"n":0,"w":0.,"timed":0,"size":[0.,0.],"left":[0.,0.],"sec":0.,"dmg":[0.,0.],"dist":[0.,0.],"hits":[0,0]}
		for s in seeds:
			for side in 2: await fight(row,s,side,out)
		for k in ["size","left","dmg","dist"]:
			for w in 2:
				var by:float=out.hits[w] if k=="dist" else out.n
				out[k][w]=snappedf(out[k][w]/maxf(1.,by),.001)
		out.sec=snappedf(out.sec/out.n,.1)
		print("  R ",JSON.stringify(out))
	print("  WALL ",(Time.get_ticks_msec()-from)/1000.," s")
	print("END PASS ",int(broken==0)," BAD ",broken)
	quit()

# the rules S with the factions alike, and the numbers of the variant over them
func lay(v:String):
	RulesMode.use("s","res://rts/tournament/overlay.json" if v=="0" else "res://rts/tests/soft_%s.json"%v)

# A side A is always the Rails, and "w" of a row is their share of wins. The last field: seeds, two battles each.
# sm|v|M|metres|size      Hornets: Rails against Smokies
# vk|v|gun|M|metres|size  Vikings with that gun against Hornets with Rails
# his|v|gun|metres|size   the owner's match: Vikings M0 against Hornets M2 with Rails M2
# one|v|gun|metres        eight Rails M2 against the money of eight in that gun, Hornets
# mix|v|M|metres          twelve Rails against the money of twelve in all the other guns in turn, Hornets
func table()->Array:
	var rows:=[]
	for v in VARIANTS:
		for m in 4: for d in [30,8]: for size in [6,12]: rows.append("sm|%s|%d|%d|%d|15"%[v,m,d,size])
		for gun in ["smoky","twins"]:
			for m in 4: for d in [30,8]: for size in [6,12]: rows.append("vk|%s|%s|%d|%d|%d|15"%[v,gun,m,d,size])
			for d in [30,8]: for size in [6,12]: rows.append("his|%s|%s|%d|%d|15"%[v,gun,d,size])
		for gun in OTHERS: for d in [30,15]: rows.append("one|%s|%s|%d|15"%[v,gun,d])
		for m in 4: for d in [30,8]: rows.append("mix|%s|%d|%d|15"%[v,m,d])
	return rows

# {"v", "metres", "money", "sides": [{"m", "kinds": [[hull, gun]]}, ...], "mix"}
func read_row(row:String)->Dictionary:
	var q=row.split("|")
	var out:={"v":q[1],"mix":false}
	var rails:={"m":0,"kinds":[["hornet","railgun"]]}
	var foe:={"m":0,"kinds":[["hornet","smoky"]]}
	var count:=0
	match q[0]:
		"sm":
			rails.m=int(q[2])
			foe.m=rails.m
			out.metres=float(q[3])
			count=int(q[4])
		"vk":
			rails.m=int(q[3])
			foe={"m":rails.m,"kinds":[["viking",q[2]]]}
			out.metres=float(q[4])
			count=int(q[5])
		"his":
			rails.m=2
			foe={"m":0,"kinds":[["viking",q[2]]]}
			out.metres=float(q[3])
			count=int(q[4])
		"one":
			rails.m=2
			foe={"m":2,"kinds":[["hornet",q[2]]]}
			out.metres=float(q[3])
			count=8
		"mix":
			rails.m=int(q[2])
			foe={"m":rails.m,"kinds":OTHERS.map(func(g): return ["hornet",g])}
			out.mix=true
			out.metres=float(q[3])
			count=12
	out.sides=[rails,foe]
	out.count=count
	return out

# elements of one part taken to M m, each step at the discount of the tier it is first sold at (as in brief 444)
func steps(m:int)->float:
	var q:Dictionary=sim.econ.k4.paid_mods
	var sum:=0.
	var tier:int=maxi(1,m)
	for n in m: sum+=float(q.new_steps[n])*(1.-float(q.discount_pct[tier-1][n])/100.)
	return sum
func cost(hull:String,gun:String,m:int)->float:
	var purse_=sim.purses[0]
	return purse_.tank_price(hull,gun)+ELEMENT*(purse_.tank_elements(hull,gun)+2.*steps(m))

# as many as the money buys, the kinds in turn from `first`; the last one is taken on that share of the seeds
func fill(money:float,kinds:Array,m:int,s:int,first:int)->Array:
	var list:=[]
	var left:=money
	var i:=0
	while true:
		var kind:Array=kinds[(first+i)%kinds.size()]
		var price:=cost(kind[0],kind[1],m)
		if left<price-.001:
			if fposmod(s*0.6180339+.5,1.)<left/price or list.is_empty(): list.append(kind)
			break
		list.append(kind)
		left-=price
		i+=1
	return list

func hurt_(victim,by,taken,_left):
	if by==null or victim==null: return
	var w:int=tally.of.get(by.tank,-1)
	if w<0: return
	tally.dmg[w]+=float(taken)
	tally.hits[w]+=1
	tally.dist[w]+=by.tank.position.distance_to(victim.body.position)

func fight(row:String,s:int,first:int,out:Dictionary):
	var spec:=read_row(row)
	lay(spec.v)
	open("bare")
	aside()
	sim.works.tech.free=false
	if arena==Vector2.ZERO: find_arena()
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=s*1009+first*499+pair[1]+77
	var jig=RandomNumberGenerator.new()
	jig.seed=s*7919+13
	var shift=[]
	for k in 200: shift.append(Vector2(jig.randf_range(-1.2,1.2),jig.randf_range(-.8,.8)))
	tally={"of":{},"dmg":[0.,0.],"hits":[0,0],"dist":[0.,0.]}
	# the money: so many Rails of that M at the price the Rail has now, whatever the variant asks for it
	var money:float=spec.count*(cost("hornet","railgun",spec.sides[0].m)-(float(sim.purses[0].part_price("gun","railgun")[0])-BASE_PRICE))
	var worth:={}
	var count_:=[0,0]
	var j:=0
	var front:float=spec.metres*.5
	for team in 2:
		var w:=0 if team==first else 1
		var side:Dictionary=spec.sides[w]
		var list:=fill(money,side.kinds,side.m,s,s*2+first if spec.mix and w==1 else 0)
		var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
		var per:=clampi(ceili(list.size()/4.),5,9)
		for k in list.size():
			var in_rank:=mini(per,list.size()-k/per*per)
			var off:Vector2=shift[j%200]
			off.x*=dir.x
			var p:Vector2=arena-dir*(front+k/per*3.6)+Vector2(0,(k%per-(in_rank-1)*.5)*3.4)+off
			var u=sim.spawn_tank(team,[list[k][0],list[k][1],side.m,side.m],p,dir)
			j+=1
			if u==null: continue
			count_[w]+=1
			tally.of[u.body]=w
			worth[u]=[w,cost(list[k][0],list[k][1],side.m)]
			var t=u.body
			var key_:="%s %s %s %d"%[spec.v,list[k][0],list[k][1],side.m]
			if list[k][1]=="railgun" or OS.get_cmdline_user_args()[0]=="probe":
				if not told.has(key_):
					told[key_]=true
					print("  SPEC ",key_,": hp ",t.max_hp," damage ",snappedf(t.damage,.1)," at15 ",snappedf(t.falloff(15.),.01)," at30 ",snappedf(t.falloff(t.weapon_range),.01),
						" range ",snappedf(t.weapon_range,.1)," cost ",snappedf(cost(list[k][0],list[k][1],side.m),.1))
		var to:Vector2=arena+(Vector2(14,0) if team==0 else Vector2(-14,0))
		issue(of_tanks(team),{"type":"attack_move","point":to},false,team)
	if OS.get_cmdline_user_args()[0]=="probe" and not told.has(row):
		told[row]=true
		print("  ROW ",row," money ",snappedf(money,1.)," tanks ",count_)
	sim.wounded.connect(hurt_)
	while fought(): sim.step(DT)
	var left:=[0.,0.]
	var standing:=[0,0]
	var total:=[0.,0.]
	for u in worth:
		var w:int=worth[u][0]
		var price:float=worth[u][1]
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
	out.timed+=1 if timed else 0
	out.sec+=sim.clock
	for w in 2:
		out.size[w]+=count_[w]
		out.left[w]+=shares[w]
		out.dmg[w]+=tally.dmg[w]
		out.dist[w]+=tally.dist[w]
		out.hits[w]+=tally.hits[w]
	await close()
