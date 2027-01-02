extends "res://rts/tests/t1fight.gd"
# Brief 438 as the owner amended it: the Rail as a glass cannon, under the rules S, equal money by the prices of the game.
# One argument: "<variant>-<chunk>of<chunks>[-<seeds>]", e.g. "pro-0of8". Prints only, changes no file and no number of
# the game. RAIL_ROWS="row+row" takes those rows alone; RAIL_PROBE=1 says every 2 s where the tanks stand.
const RulesMode=preload("res://rts/rules_mode.gd")
const Traits=preload("res://rts/traits.gd")
const ELEMENT=5.
# damage: factor on guns.json by M (absent: as rail_final); edge: share of the shot at the end of its range (absent: .5
# of guns.json); reload: factor on the pause between shots; m3: the M3 piercing 50 / 25 %
const VARIANTS={
	"cur":{},
	"pro":{"damage":[1.6,1.2,1.05,1.]},
	"proe":{"damage":[1.6,1.2,1.05,1.],"edge":1.},
	"proes":{"damage":[1.6,1.2,1.05,1.],"edge":1.,"reload":1.3},
	"m3":{"damage":[1.6,1.2,1.05,1.],"edge":1.,"m3":true},
}
const HULLS=["wasp","hornet","hunter","viking","dictator","titan","mammoth"]
const GUNS=["smoky","thunder","shotgun","freeze","isida","flamethrower","twins"]
const CLOSE=["freeze","isida","flamethrower"]
# behind armour: enemy guns in turn, on hornets
const ENEMY={"smoky":["smoky"],"thunder":["thunder"],"freeze":["freeze"],"mix":["freeze","smoky","thunder"]}

var variant:={}
var vname:=""
var shot_log:=[]      # of this step: [time, crew of a Rail]
var harm:=[]          # of this step: [victim body, crew of the striker]

func go():
	var q=OS.get_cmdline_user_args()[0].split("-")
	vname=q[0]
	variant=VARIANTS[vname]
	var part=q[1].split("of")
	var k:=int(part[0])
	var of_:=int(part[1])
	var n_seeds:=int(q[2]) if q.size()>2 else 7
	OS.set_environment("RTS_RULES","res://rts/tournament/overlay.json")      # the factions alike
	RulesMode.use("s")
	await stage()
	var rows:=table()
	if vname=="m3": rows=rows.filter(func(r): return r.split(".")[2]=="3" and r.split(".")[0] in ["few","sup","crowd","rot"])
	var mine:=[]
	for i in rows.size(): if i%of_==k: mine.append(rows[i])
	if OS.has_environment("RAIL_ROWS"): mine=Array(OS.get_environment("RAIL_ROWS").split("+"))
	print("  PART ",vname," ",k," of ",of_,", rows ",mine.size()," of ",rows.size()," profile ",preload("res://rts/rules.gd").profile)
	var from:=Time.get_ticks_msec()
	for row in mine:
		var out:={"v":vname,"row":row,"w":[],"timed":0,"n":[0.,0.],"vol":[0,0,0,0],"hits":[],"left":0.}
		for s in n_seeds:
			for side in 2: await fight(row,s,side,out)
		var count:float=out.w.size()
		out.n=[snappedf(out.n[0]/count,.01),snappedf(out.n[1]/count,.01)]
		out.left=snappedf(out.left/count,.001)
		print("  R ",JSON.stringify(out))
	print("  WALL ",(Time.get_ticks_msec()-from)/1000.," s")
	print("END PASS ",int(broken==0)," BAD ",broken)
	quit()

# "<block>.<what>.<M>...": vol two Rails on one tank of a hull from 15 or 28 m; one a Rail against one tank; few two or
# three Rails against equal money; sup Rails behind three hunters; crowd twelve Rails; rot nine Rails on high ground
func table()->Array:
	var rows:=[]
	for m in 4:
		for hull in HULLS: for d in [15,28]: rows.append("vol.%s.%d.%d"%[hull,m,d])
		for gun in GUNS: for d in ["f","c"]: rows.append("one.%s.%d.%s"%[gun,m,d])
		for gun in GUNS: for n in [2,3]: for d in ["f","c"]: rows.append("few.%s.%d.%d.%s"%[gun,m,n,d])
		for foe in ENEMY: for n in [2,3]: rows.append("sup.%s.%d.%d"%[foe,m,n])
		for gun in CLOSE: for hull in ["hornet","hunter"]: for d in ["f","c"]: rows.append("crowd.%s.%d.%s.%s"%[gun,m,hull,d])
		if m>=2:
			for foe in ["mix","mam"]: for how in ["turns","stand"]: rows.append("rot.%s.%d.%s"%[foe,m,how])
	return rows

func cost(hull:String,gun:String)->float:
	return sim.purses[0].tank_price(hull,gun)+ELEMENT*sim.purses[0].tank_elements(hull,gun)

# as many as the money buys, the kinds [hull, gun] in turn; the last one is taken on that share of the seeds
func fill(money:float,kinds:Array,s:int)->Array:
	var list:=[]
	var left:=money
	var i:=0
	while true:
		var kind:Array=kinds[i%kinds.size()]
		var price:=cost(kind[0],kind[1])
		if left<price-.001:
			if fposmod(s*0.6180339+.5,1.)<left/price or list.is_empty(): list.append(kind)
			break
		list.append(kind)
		left-=price
		i+=1
	return list

func lay_variant():
	var rule:Dictionary=Traits.rule("t1_guns")
	var book:Dictionary=rule.set.duplicate(true)
	if variant.has("damage"): book.railgun.damage=variant.damage
	book.railgun.reload=float(book.railgun.reload)*float(variant.get("reload",1.))
	Tank.tune(book)
	Tank.rail_range={"edge":variant.edge} if variant.has("edge") else {}
	var one:Array=rule.pierce.shares
	Tank.pierce=[one,one,one,[1.,.5,.25]] if variant.get("m3",false) else one

func watch(kind:String,c,_u,_more):
	if kind=="shot" and c.tank.turret_type=="railgun": shot_log.append([sim.clock,c])

func hurt_(victim,by,_taken,_left):
	if by!=null and victim!=null: harm.append([victim.body,by])

func fight(row:String,s:int,first:int,out:Dictionary):
	var q=row.split(".")
	var block:String=q[0]
	var what:String=q[1]
	var m:=int(q[2])
	open("bare")
	aside()
	lay_variant()
	if arena==Vector2.ZERO: find_arena()
	var high:bool=block=="rot"
	if high and not places.has("high"):
		places.high=find_high()
		print("  HIGH ",places.high)
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=s*1009+first*499+pair[1]+77
	var jig=RandomNumberGenerator.new()
	jig.seed=s*7919+13
	var shift=[]
	for k in 80: shift.append(Vector2(jig.randf_range(-1.2,1.2),jig.randf_range(-.8,.8)))
	# the two sides: [tanks, metres behind its front] groups; 0 the side with Rails
	var groups:=[[],[]]
	var rail:=["hornet","railgun"]
	var front:=15.
	var holds:=[false,false]
	match block:
		"vol":
			groups=[[[[rail,rail],0.]],[[[[what,"smoky"]],0.]]]
			front=float(q[3])*.5
			holds=[true,true]
		"one":
			groups=[[[[rail],0.]],[[[["hornet",what]],0.]]]
			front=15. if q[3]=="f" else 4.
		"few":
			var n:=int(q[3])
			var list:=[]
			for k in n: list.append(rail)
			groups=[[[list,0.]],[[fill(n*cost("hornet","railgun"),[["hornet",what]],s),0.]]]
			front=15. if q[4]=="f" else 4.
		"sup":
			var n:=int(q[3])
			var armour:=[]
			for k in 3: armour.append(["hunter","smoky"])
			var back:=[]
			for k in n: back.append(rail)
			var money:=0.
			for t in armour+back: money+=cost(t[0],t[1])
			var kinds:Array=ENEMY[what].map(func(g): return ["hornet",g])
			groups=[[[armour,0.],[back,7.]],[[fill(money,kinds,s),0.]]]
		"crowd":
			var list:=[]
			for k in 12: list.append(rail)
			groups=[[[list,0.]],[[fill(12*cost("hornet","railgun"),[[q[3],what]],s),0.]]]
			front=15. if q[4]=="f" else 4.
		"rot":
			var list:=[]
			for k in 9: list.append(rail)
			var kinds:Array=[["mammoth","thunder"]] if what=="mam" else [["hunter","smoky"],["hornet","freeze"],["hunter","thunder"]]
			groups=[[[list,0.]],[[fill(9*cost("hornet","railgun"),kinds,s),0.]]]
	var count_:=[0,0]
	var j:=0
	var units:=[[],[]]
	var turns:bool=high and q[3]=="turns"
	var fire_spots:=[]      # the places to shoot from and to wait at (rot)
	var wait_spots:=[]
	for team in 2:
		var w:=0 if team==first else 1
		var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
		for g in groups[w]:
			var list:Array=g[0]
			var spots:=[]
			if high:
				var f:Dictionary=places.high
				dir=f.dir if w==0 else -f.dir
				if w==1: spots=cluster(f.b,list.size(),f.dir)
				else:
					var all_:Array=cluster(f.a,48,-f.dir)
					if turns:
						var back:Array=all_.filter(func(p): return (p-f.a).dot(-f.dir)>=9.)
						fire_spots=all_.filter(func(p): return (p-f.a).dot(-f.dir)<6.).slice(0,3)
						wait_spots=back.slice(0,9) if back.size()>=9 else all_.slice(maxi(0,all_.size()-9))
						spots=wait_spots
					else: spots=all_.slice(0,9)
			for k in list.size():
				var p:Vector2
				if high: p=spots[k%spots.size()]+shift[j%80]*.2
				else:
					var in_rank:=mini(5,list.size()-k/5*5)
					var off:Vector2=shift[k%40+(40 if g[1]>0. else 0)]
					off.x*=dir.x
					if block in ["vol","one"]: off*=.3
					p=arena-dir*(front+g[1]+k/5*4.)+Vector2(0,(k%5-(in_rank-1)*.5)*3.6)+off
				var u=sim.spawn_tank(team,[list[k][0],list[k][1],m,m],p,dir)
				units[w].append(u)
				count_[w]+=1
				j+=1
	var worth:={}
	for w in 2:
		var team:=first if w==0 else 1-first
		for u in of_tanks(team): worth[u]=[w,cost(u.body.hull_type,u.body.turret_type)]
		if holds[w] or (high and w==0 and not turns): issue(of_tanks(team),{"type":"hold"},false,team)
		elif high and w==0: pass
		else:
			var to:Vector2=arena+(Vector2(14,0) if team==0 else Vector2(-14,0))
			if high: to=places.high.a
			issue(of_tanks(team),{"type":"attack_move","point":to},false,team)
	# nine in three groups of three: one comes out, fires, goes back, the next comes out
	var squads:=[]
	var active:=0
	var since:=0.
	var fired:={}
	if turns:
		for g in 3: squads.append(units[0].slice(g*3,g*3+3))
		dispatch(squads[0],fire_spots,first)
		for g in [1,2]: issue(squads[g],{"type":"hold"},false,first)
	sim.fight.diagnostic_full_tactics=watch
	sim.wounded.connect(hurt_)
	var shots:=[]          # [time, crew, victims]
	var hits_on:=0
	var probe:=OS.has_environment("RAIL_PROBE")
	var next:=0.
	while fought() and not (block=="vol" and sim.clock>60.):
		shot_log.clear()
		harm.clear()
		sim.step(DT)
		for entry in shot_log:
			var hit:=harm.filter(func(h): return h[1]==entry[1]).map(func(h): return h[0])
			shots.append([entry[0],entry[1],hit])
			fired[entry[1]]=true
		if block=="vol":
			for h in harm: if h[1].tank.turret_type=="railgun": hits_on+=1
		if turns:
			var squad:Array=squads[active].filter(func(u): return u.alive)
			if squad.is_empty() or squad.all(func(u): return fired.has(u.c)) or sim.clock-since>20.:
				if not squad.is_empty(): dispatch(squad,wait_spots.slice(active*3,active*3+3),first)
				for n in [1,2,3]:
					var g:int=(active+n)%3
					if not squads[g].any(func(u): return u.alive): continue
					active=g
					break
				since=sim.clock
				var out_:Array=squads[active].filter(func(u): return u.alive)
				for u in out_: fired.erase(u.c)
				dispatch(out_,fire_spots,first)
		if probe and sim.clock>=next:
			next=sim.clock+2.
			print("  AT ",snappedf(sim.clock,.1),say(0,first),say(1,first))
	# volleys: shots of different Rails no more than .6 s apart; how often two of them or more struck one tank
	var i:=0
	while i<shots.size():
		var j_:=i+1
		while j_<shots.size() and shots[j_][0]-shots[i][0]<=.6: j_+=1
		var group:=shots.slice(i,j_)
		i=j_
		if group.size()<2: continue
		var seen_:={}
		var same:=false
		for shot in group:
			for body_ in shot[2]:
				if seen_.has(body_): same=true
			for body_ in shot[2]: seen_[body_]=true
		out.vol[0]+=1
		out.vol[1]+=1 if same else 0
	out.vol[2]+=shots.size()
	out.vol[3]+=shots.filter(func(x): return x[2].is_empty()).size()
	var left:=[0.,0.]
	var standing:=[0,0]
	var total:=[0.,0.]
	for u in worth:
		var w:int=worth[u][0]
		total[w]+=worth[u][1]
		if u.alive:
			left[w]+=worth[u][1]*u.body.hp/u.body.max_hp
			standing[w]+=1
	var timed:bool=standing[0]>0 and standing[1]>0
	var win:=.5
	if standing[0]>0 and standing[1]==0: win=1.
	elif standing[1]>0 and standing[0]==0: win=0.
	elif timed and absf(left[0]/total[0]-left[1]/total[1])>.001: win=1. if left[0]/total[0]>left[1]/total[1] else 0.
	if block=="vol": out.hits.append(hits_on if standing[1]==0 else 99)
	if sim.winner>=0:
		broken+=1
		print("  BAD a headquarters fell in ",row)
	out.w.append(win)
	out.timed+=1 if timed else 0
	out.n[0]+=count_[0]
	out.n[1]+=count_[1]
	out.left+=left[0]/total[0]
	worth.clear()
	await close()

# each to its place, then it holds there
func dispatch(squad:Array,spots:Array,team:int):
	for k in squad.size():
		issue([squad[k]],{"type":"move","point":spots[k%spots.size()]},false,team)
		issue([squad[k]],{"type":"hold"},true,team)

# of a side: tanks alive, their health, and how far each stands from the nearest enemy
func say(w:int,first:int)->String:
	var team:=first if w==0 else 1-first
	var mine:=of_tanks(team)
	var hp:=0.
	var far:=[]
	for u in mine:
		hp+=u.body.hp
		var best:=INF
		for e in of_tanks(1-team): best=minf(best,u.body.position.distance_to(e.body.position))
		far.append(snappedf(best,.1))
	return " | %s n %d hp %d gap %s"%["rails" if w==0 else "other",mine.size(),hp,far]
