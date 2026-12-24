extends "res://rts/tests/kit.gd"
# A whole match played through orders.issue only, from the start to the fall of the headquarters.
# auto/run.ps1 check_match [match|income] [map]; with four seats the headquarters fall one after another.
#  "income" plays 15 minutes of pure economy.
var mode="match"
var still={}             # unit id -> seconds standing while it should be moving
var idle={}              # unit id -> seconds a worker does nothing without a reason
var worst_still=[0.,""]
var worst_idle=[0.,""]
var think=0.
var minute=[]            # money earned in every minute
var attacked=-1.
var army_ready=-1.

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.size()>0 and args[0]!="": mode=args[0]
	if args.size()>1 and args[1]!="": map_name=args[1]
	await stage()
	open("duel")
	var earned=0.
	var limit=900. if mode=="income" else 1500.+600.*(sim.sides.size()-2)
	while sim.clock<limit and sim.winner<0:
		sim.step(DT)
		watch(DT)
		think-=DT
		if think<=0.:
			think=1.
			play()
		if sim.clock>=60.*(minute.size()+1):
			minute.append(int(purse().income-earned))
			earned=purse().income
	report()
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit()

# The headquarters to take next: of those still standing the nearest to the own one.
func foe():
	var best=INF
	var pick=null
	for team in range(1,sim.sides.size()):
		if sim.lost[team]: continue
		var d=hq(team).at.distance_to(hq().at)
		if d<best:
			best=d
			pick=hq(team)
	return pick
func army()->Array: return of("tank")

func build(type:String)->bool:
	var b=of("builder")
	if b.is_empty(): return false
	var c=cell(type)
	if c.x==-999: return false
	return not issue(b,{"type":"build","what":type,"cell":c},true).done.is_empty()

func count(type:String)->int:
	return of(type).size()+works.build.plans.filter(func(p): return p.team==0 and p.type==type).size()

# The simplest sensible player.
func play():
	var p=purse()
	if count("powerplant")<1: build("powerplant")
	elif count("separator")<1: build("separator")
	elif count("factory")<1: build("factory")
	elif (p.spare()<4 and p.supply()<p.cap() and count("powerplant")<3): build("powerplant")
	var gates=of("factory").filter(func(u): return u.progress>=1.)
	var workers=of("harvester").size()
	for g in gates: workers+=g.job.queue.filter(func(q): return q.has("kind")).size()
	var want=4 if mode=="match" else 5
	if workers<want and gates and p.minerals>=30: issue(gates,{"type":"train","what":"harvester"})
	if mode=="income" and count("separator")<2 and count("factory")>0 and p.minerals>60: build("separator")
	var f=of("factory").filter(func(u): return u.progress>=1.)
	if f and army().size()+f[0].job.queue.size()<11 and f[0].job.queue.size()<2 and (mode=="match" or (workers>=want and count("separator")>=2)):
		var n=works.stats[0].tanks+f[0].job.queue.size()
		var kit=[["wasp","smoky"],["hornet","smoky"],["wasp","railgun"]][n%3]
		issue(f,{"type":"produce","hull":kit[0],"gun":kit[1]})
	if f and f[0].job.rally==Vector2.INF:
		var front=hq().get_meta("front")
		issue(f,{"type":"rally","point":sim.field.settle(hq().at+front*26.,2.5)})
	for u in army():
		if works.pending(u)>0: issue([u],{"type":"upgrade","part":"gun" if u.body.turret_mod<=u.body.hull_mod else "hull"})
	if mode!="match": return
	var enemy=foe()
	if enemy==null: return
	if attacked<0. and army().size()>=11:
		army_ready=sim.clock
		attacked=sim.clock
		issue(army(),{"type":"attack_move","point":enemy.at+enemy.get_meta("front")*12.})
	elif attacked>=0.:
		# whoever has arrived goes for the headquarters; newcomers march after them
		var near=army().filter(func(u): return u.idle() and u.pos().distance_to(enemy.at)<60.)
		if near: issue(near,{"type":"attack","target":enemy})
		var back=army().filter(func(u): return u.idle() and u.pos().distance_to(enemy.at)>=60.)
		if back: issue(back,{"type":"attack_move","point":enemy.at+enemy.get_meta("front")*12.})

func watch(dt:float):
	for u in sim.units.values():
		if u.building() or not u.alive: continue
		var m=u.m
		var driving=not m.arrived and not m.pinned and m.why!="aside"
		if u.kind=="harvester" and u.job.state in ["turn","line","leave"]: driving=true
		if u.combat() and (u.order.type=="idle" or u.order.get("fighting",false) or (u.c and u.c.firing)): driving=false
		if driving and m.v.length()<.3 and absf(m.spin)<.1: still[u.id]=still.get(u.id,0.)+dt
		else: still[u.id]=0.
		if OS.has_environment("RTS_TRACE") and u.kind=="harvester" and still[u.id]>3. and fmod(still[u.id],2.)<DT:
			var b=u.job.dock
			print("  TRACE ",u.id," ",u.job.state," p ",m.p," spot ",u.job.spot," face ",u.job.face," yaw ",m.get("yaw")," dock ",b.kind if b else "-"," at ",b.at if b else Vector2.ZERO," near ",sim.units.values().filter(func(o): return o!=u and not o.building() and o.alive and o.pos().distance_to(m.p)<8.).map(func(o): return [o.kind,o.id,o.pos().round(),o.job.get("state","")]))
		if still[u.id]>worst_still[0]: worst_still=[still[u.id],"%s %s %s at %s t=%d"%[u.kind,u.order.type,u.job.get("state",m.why),str(m.p.round()),int(sim.clock)]]
		if u.team!=0 or not u.worker(): continue
		var lazy=false
		if u.kind=="harvester":
			var st:String=u.job.state
			# waiting for its turn at the dock or for a free place at the deposit is a reason
			var queued=st=="wait" or (st=="home" and u.job.dock!=null and u.job.dock.job.get("docked")!=u)
			lazy=u.order.type=="idle" or (not queued and not st in ["dig","dump"] and m.v.length()<.2 and absf(m.spin)<.1)
		else:
			lazy=u.order.type in ["build","repair"] and not u.job.state in ["build","repair"] and m.v.length()<.2 and absf(m.spin)<.1
		idle[u.id]=idle.get(u.id,0.)+dt if lazy else 0.
		if idle[u.id]>worst_idle[0]: worst_idle=[idle[u.id],"%s %s %s at %s t=%d"%[u.kind,u.order.type,u.job.state,str(m.p.round()),int(sim.clock)]]

func report():
	var log=works.log[0]
	print("  first building ",log.get("first building",-1)," s, first tank ",log.get("first tank",-1)," s, events ",log)
	print("  income per minute ",minute)
	print("  buildings ",sim.units.values().filter(func(u): return u.team==0 and u.building() and u.alive).map(func(u): return "%s %d"%[u.kind,int(u.job.get("store",0))]),", harvesters ",of("harvester").size(),", energy ",purse().used(),"/",purse().supply())
	print("  ",works.summary(0))
	print("  army of 11 at ",snappedf(army_ready,.1)," s, end at ",snappedf(sim.clock,.1)," s, costs ms ",works.costs)
	print("  longest standing while driving ",snappedf(worst_still[0],.1)," s (",worst_still[1],")")
	print("  longest idle worker ",snappedf(worst_idle[0],.1)," s (",worst_idle[1],")")
	if mode=="match":
		ok(map_name+": the enemy headquarters fall",sim.winner==0,"winner %d at %.0f s"%[sim.winner,sim.clock])
		ok("plant, separator, factory, ten tanks made",log.has("powerplant") and log.has("separator") and log.has("factory") and works.stats[0].tanks>=10,str(works.stats[0].tanks))
	else:
		ok("income goes on for 15 minutes",minute.size()>=15 and minute.slice(3,10).min()>0,str(minute))
	ok("nobody stands stuck longer than 10 s",worst_still[0]<=10.,"%.1f s %s"%worst_still)
	ok("no worker idles longer than 20 s without a reason",worst_idle[0]<=20.,"%.1f s %s"%worst_idle)
	for team in sim.sides.size():
		var p=purse(team)
		ok("books of side %d balance"%team,absf(p.minerals-p.balance())<.01 and absf(works.raw_balance(team))<.05,"money %.3f raw %.3f"%[p.minerals-p.balance(),works.raw_balance(team)])
