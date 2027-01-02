extends "res://rts/tests/t1fight.gd"
# Brief 471: the Rail stays the gun it is, its price goes up. Money equal, energy equal, the Rail driving off between its
# shots. One argument: "<k>of<n>" or "probe" (then seeds may follow: "1of4.2" is every row on 2 seeds). Prints only,
# changes no file and no number of the game. The stand of rail_soft.gd (brief 466) and of nail_duel.gd (brief 444).
#
# Two ways of driving, the last but one field of a row:
#   a  as in the game: attack_move at the enemy, the tank keeps to its own sense (what the Rails of the bot Opus did in
#      the owner's match of 2.01, 21:28);
#   k  the owner's words "shot and drove off": after every shot the Rail drives away from the enemy, out of reach of its
#      own gun, and turns back when it is 1.6 s from the next one.
const RulesMode=preload("res://rts/rules_mode.gd")
const ELEMENT=10.      # minerals an element counts as
const BASE_PRICE=35.   # minerals of the Rail as it is: the money of a fight is counted by it at every price
const PRICES=[35,55,75,100,165]
const ENERGY_EACH=40.
const THINK=.2           # seconds between two looks of the one who gives the orders
const FAR=1.            # metres inside its own range the Rail stops driving off
const STEP=9.            # metres of one order away
const GUN={"vtw":["viking","twins"],"vsm":["viking","smoky"],"smoky":["hornet","smoky"]}

var told:={}
var tally:={}
var held_:={}            # unit -> {"fled", "order_at"}
var window:={}           # Rail unit -> {"shots","p","from","best","at","near"}
var goals:=[Vector2.ZERO,Vector2.ZERO]

func go():
	var arg:String=OS.get_cmdline_user_args()[0]
	use_rules("35")
	await stage()
	var head:=arg.get_slice(".",0)
	var cut:=int(arg.get_slice(".",1)) if arg.contains(".") else 0
	var mine:=[]
	if head=="probe":
		for v in PRICES: mine+=["sm|%d|0|30|6|k|1"%v,"sm|%d|0|30|6|a|1"%v]
		mine+=["vk|75|twins|0|2|8|6|k|1","vk|75|smoky|2|2|30|12|k|1","en|0|vtw|2|30|k|1","en|2|smoky|0|8|a|1","en|1|vsm|2|30|k|1"]
	else:
		var part=head.split("of")
		var rows:=table()
		for i in rows.size(): if i%int(part[1])==int(part[0]): mine.append(rows[i])
		print("  PART ",arg,", rows ",mine.size()," of ",rows.size())
	var from:=Time.get_ticks_msec()
	for row in mine:
		var seeds:=int(row.get_slice("|",row.get_slice_count("|")-1))
		if cut>0: seeds=cut
		var out:={"row":row,"n":0,"w":0.,"timed":0,"size":[0.,0.],"left":[0.,0.],"sec":0.,"dmg":[0.,0.],"dist":[0.,0.],"hits":[0,0],"win_n":0,"back":0.,"back3":0}
		var began:=Time.get_ticks_msec()
		for s in seeds:
			for side in 2: await fight(row,s,side,out)
		for k in ["size","left","dmg","dist"]:
			for w in 2:
				var by:float=out.hits[w] if k=="dist" else out.n
				out[k][w]=snappedf(out[k][w]/maxf(1.,by),.001)
		out.sec=snappedf(out.sec/out.n,.1)
		out.back=snappedf(out.back/maxf(1.,out.win_n),.01)
		print("  R ",JSON.stringify(out))
		if head=="probe": print("  TOOK ",(Time.get_ticks_msec()-began)/1000.," s")
	print("  WALL ",(Time.get_ticks_msec()-from)/1000.," s")
	print("END PASS ",int(broken==0)," BAD ",broken)
	quit()

func use_rules(v:String):
	RulesMode.use("s","res://rts/tournament/overlay.json" if v=="35" else "res://rts/tests/rail_%s.json"%v)

# A side A is always the Rails, and "w" of a row is their share of wins. The last field: seeds, two battles each.
# sm|price|M|metres|size|way            Hornets: Rails against Nails, equal money
# vk|price|gun|M of them|M of Rails|metres|size|way    Vikings with that gun against Hornets with Rails, equal money
# en|more|pair|M|metres|way             40 energy a side, money no matter; a Rail takes `more` energy over its hull
func table()->Array:
	var rows:=[]
	for v in PRICES:
		for way in ["k","a"]:
			for d in [30,8]: for size in [6,12]:
				for m in 4: rows.append("sm|%d|%d|%d|%d|%s|15"%[v,m,d,size,way])
				for gun in ["smoky","twins"]:
					for levels in [[0,0],[2,2],[0,2]]: rows.append("vk|%d|%s|%d|%d|%d|%d|%s|15"%[v,gun,levels[0],levels[1],d,size,way])
	for more in 3:
		for pair in ["smoky","vtw","vsm"]:
			for m in [0,2]: for d in [30,8]: for way in ["k","a"]: rows.append("en|%d|%s|%d|%d|%s|15"%[more,pair,m,d,way])
	return rows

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

func read_row(row:String)->Dictionary:
	var q=row.split("|")
	var out:={"v":"35","mix":false,"more":-1,"way":q[q.size()-2]}
	var rails:={"m":0,"kinds":[["hornet","railgun"]]}
	var foe:={"m":0,"kinds":[["hornet","smoky"]]}
	match q[0]:
		"sm":
			out.v=q[1]
			rails.m=int(q[2])
			foe.m=rails.m
			out.metres=float(q[3])
			out.count=int(q[4])
		"vk":
			out.v=q[1]
			rails.m=int(q[4])
			foe={"m":int(q[3]),"kinds":[["viking",q[2]]]}
			out.metres=float(q[5])
			out.count=int(q[6])
		"en":
			out.more=int(q[1])
			rails.m=int(q[3])
			foe={"m":int(q[3]),"kinds":[GUN[q[2]]]}
			out.metres=float(q[4])
			out.count=0
	out.sides=[rails,foe]
	return out

# as many as ENERGY_EACH holds; the last one on that share of the seeds
func by_energy(kind:Array,more:int,s:int)->Array:
	var each:float=sim.purses[0].energy_of(kind[0])+(more if kind[1]=="railgun" else 0)
	var n:=ENERGY_EACH/each
	var list:=[]
	for i in int(n): list.append(kind)
	if fposmod(s*0.6180339+.5,1.)<n-int(n): list.append(kind)
	return list

func fight(row:String,s:int,first:int,out:Dictionary):
	var spec:=read_row(row)
	use_rules(spec.v)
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
	var money:float=0.
	if spec.more<0: money=spec.count*(cost("hornet","railgun",spec.sides[0].m)-(float(sim.purses[0].part_price("gun","railgun")[0])-BASE_PRICE))
	var worth:={}
	var count_:=[0,0]
	var j:=0
	var front:float=spec.metres*.5
	for team in 2:
		var w:=0 if team==first else 1
		var side:Dictionary=spec.sides[w]
		var list:=fill(money,side.kinds,side.m,s,0) if spec.more<0 else by_energy(side.kinds[0],spec.more,s)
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
			if list[k][1]=="railgun" or OS.get_cmdline_user_args()[0].begins_with("probe"):
				if not told.has(key_):
					told[key_]=true
					print("  SPEC ",key_,": hp ",t.max_hp," damage ",snappedf(t.damage,.1)," range ",snappedf(t.weapon_range,.1)," cost ",snappedf(cost(list[k][0],list[k][1],side.m),.1),
						" energy ",sim.purses[0].energy_of(list[k][0])," speed ",snappedf(float(t.get("max_speed") if t.get("max_speed")!=null else 0.),.1))
		var to:Vector2=arena+(Vector2(14,0) if team==0 else Vector2(-14,0))
		goals[team]=to
		issue(of_tanks(team),{"type":"attack_move","point":to},false,team)
	if OS.get_cmdline_user_args()[0].begins_with("probe") and not told.has(row):
		told[row]=true
		print("  ROW ",row," money ",snappedf(money,1.)," tanks ",count_)
	sim.wounded.connect(hurt_)
	held_={}
	window={}
	var rail_team:=first
	var wait:=0.
	var chase:=0.
	while fought():
		sim.step(DT)
		wait+=DT
		chase+=DT
		if wait>=THINK-.0001:
			wait=0.
			measure(rail_team,out)
			if spec.way=="k": kite(rail_team)
		if chase>=1.:
			chase=0.
			press(rail_team,spec.way)
	for u in window: shut_window(window[u],out)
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

func at_(u)->Vector2: return Vector2(u.body.position.x,u.body.position.z)

func nearest(list:Array,p:Vector2):
	var best=null
	var d:=INF
	for e in list:
		var q:=p.distance_to(at_(e))
		if q<d:
			d=q
			best=e
	return best

# Where the one who gives the orders drives its side: at the middle of the other one, told anew when that has moved.
func press(rail_team:int,way:String):
	for team in 2:
		var foes:=of_tanks(1-team)
		if foes.is_empty(): return
		var mid:=Vector2.ZERO
		for e in foes: mid+=at_(e)
		mid/=foes.size()
		var moved:bool=mid.distance_to(goals[team])>8.
		if moved: goals[team]=mid
		var list:=[]
		for u in of_tanks(team):
			if way=="k" and team==rail_team: continue        # every Rail has its own orders, see kite()
			if u.body.charge>=0.: continue
			if moved or u.m.arrived: list.append(u)
		if not list.is_empty(): issue(list,{"type":"attack_move","point":goals[team]},false,team)

# After a shot: away till the next one is nearly ready, but no farther than its own gun reaches.
func kite(team:int):
	var foes:=of_tanks(1-team)
	if foes.is_empty(): return
	var peek:float=sim.fight.rules.rail_peek
	for u in of_tanks(team):
		var t=u.body
		if not held_.has(u): held_[u]={"mode":"","at":-9.}
		var h:Dictionary=held_[u]
		if t.charge>=0.: continue
		var p:=at_(u)
		var e=nearest(foes,p)
		var d:float=p.distance_to(at_(e))
		var ready:float=t.time_to_ready()
		var mode:="close"
		if u.c.shots>0 and ready>peek: mode="flee" if d<t.weapon_range-FAR else "wait"
		if mode=="flee":
			if h.mode=="flee" and sim.clock-h.at<1. and not u.m.arrived: continue
			var q:=away(u,foes,p)
			if q.is_finite():
				issue([u],{"type":"move","point":q},false,team)
				h.at=sim.clock
		elif mode=="wait":
			if h.mode!="wait": issue([u],{"type":"hold"},false,team)
		elif h.mode!="close" or (sim.clock-h.at>=1. and u.m.arrived):
			issue([u],{"type":"attack_move","point":at_(e)},false,team)
			h.at=sim.clock
		h.mode=mode

# The point to drive to: a step away from those who can reach it, on free ground.
func away(u,foes:Array,p:Vector2)->Vector2:
	var from:=Vector2.ZERO
	var n:=0
	for e in foes:
		if p.distance_to(at_(e))<36.:
			from+=at_(e)
			n+=1
	if n==0: return Vector2.INF
	var back:Vector2=(p-from/n).normalized()
	var now_:float=p.distance_to(at_(nearest(foes,p)))
	var best:=now_+1.
	var pick:=Vector2.INF
	for reach in [STEP,STEP*.5]:
		for a in [0.,.6,-.6,1.2,-1.2,1.8,-1.8]:
			var q:Vector2=p+back.rotated(a)*reach
			if sim.field.space(q)<u.m.keep or not sim.field.straight(p,q,u.m.keep): continue
			var value:=q.distance_to(at_(nearest(foes,q)))-absf(a)
			if value>best:
				best=value
				pick=q
		if pick.is_finite(): return pick
	return pick

# How far a Rail backed off between a shot and the next one, as it was counted in the owner's record: only shots with an
# enemy within 28 m and windows of 4 s or longer.
func measure(team:int,out:Dictionary):
	var foes:=of_tanks(1-team)
	for u in window.keys():
		if not u.alive:
			shut_window(window[u],out)
			window.erase(u)
	if foes.is_empty(): return
	for u in of_tanks(team):
		var p:=at_(u)
		var q=window.get(u)
		if q!=null and q.p!=null: q.best=maxf(q.best,(p-q.p).dot(q.from))
		if q==null:
			window[u]={"shots":u.c.shots,"p":null,"from":Vector2.ZERO,"best":0.,"at":0.}
		elif u.c.shots!=q.shots:
			shut_window(q,out)
			var e=nearest(foes,p)
			var near:bool=p.distance_to(at_(e))<28.
			window[u]={"shots":u.c.shots,"p":p if near else null,"from":(p-at_(e)).normalized(),"best":0.,"at":sim.clock}

func shut_window(q:Dictionary,out:Dictionary):
	if q.p==null or sim.clock-q.at<4.: return
	out.win_n+=1
	out.back+=q.best
	out.back3+=1 if q.best>=3. else 0
	q.p=null
