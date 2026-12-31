extends RefCounted
# Queues: tanks and workers in the factories (one line for both), research in the headquarters.
# A side left with no factory and no builder gets one free builder from the headquarters, once ("rescue").
const Crawl=preload("res://rts/crawl.gd")
const Economy=preload("res://rts/economy.gd")
const GATE_RUN=9.5        # the new tank leaves the hall this far
const GATE=1.6
var sim
var cfg
var next_item=1
var rescue=false          # the way out is open (rules.json; checks on bare ground switch it on by hand)
var rescued=[]            # per team: already used
var lost_builder={}       # team -> when it last lost one

func _init(match_):
	sim=match_
	cfg=sim.econ
	rescue=cfg.rescue.on and sim.mode!="bare"

static func fresh()->Dictionary: return {"queue":[],"phase":"idle","left":0.,"mover":null,"tank":null,"rally":Vector2.INF,"store":0.,"cycle":0.,"docked":null,"yaw":0.}

# ---------- availability: the same words for the button and for the refusal ----------
func can_tank(team:int,hull:String,gun:String,b=null)->String:
	var purse=sim.purses[team]
	if not cfg.price.hull.has(hull) or not cfg.price.gun.has(gun): return "Такого танка нет"
	var need=purse.tank_tier(hull,gun)
	if need>purse.tier: return Economy.refusal(cfg,need)
	var shut=sim.works.tech.closed_kit(team,hull,gun)
	if shut!="": return shut
	if b!=null and b.job.queue.size()>=int(cfg.queue): return "Очередь завода полна"
	var reason=purse.shortage(tank_offer(b,hull,gun).minerals if b!=null else purse.tank_price(hull,gun),purse.tank_elements(hull,gun))
	if reason=="": reason=purse.no_energy(purse.energy_of(hull))
	return reason
# What this factory asks for the tank as it is set now: price, seconds, level.
func tank_offer(b,hull:String,gun:String)->Dictionary:
	var tech=sim.works.tech
	var mod:int=tech.mod_of(b)
	var more:float=tech.dearer(b,mod)
	return {"minerals":roundf(sim.purses[b.team].tank_price(hull,gun)*more),"time":snappedf(float(cfg.time.tank)*more*tech.belt(b)/tech.speed(b),.1),"mod":mod,"elements":sim.purses[b.team].tank_elements(hull,gun)}
func can_worker(team:int,kind:String,b=null)->String:
	var purse=sim.purses[team]
	if b!=null and b.kind!="factory": return "Рабочих собирает только завод"
	if b!=null and b.job.queue.size()>=int(cfg.queue): return "Очередь завода полна"
	if kind=="builder":
		var no=builder_closed(team)
		if no!="": return no
	var reason=purse.shortage(purse.price(kind))
	if reason!="": return reason
	# without a single builder a power plant could never be put up: that one order ignores energy
	if kind=="builder" and not has_builder(team): return ""
	return purse.no_energy(purse.energy_of(kind))
# Why a side may not order one more builder, "" if it may: no more than three, and a pause after a loss.
func builder_closed(team:int)->String:
	var rule=sim.traits.rule("builder")
	if not rule.on: return ""
	var n=0
	for u in sim.units_of(team):
		if u.kind=="builder": n+=1
		elif u.building(): n+=u.job.queue.filter(func(q): return q.get("kind","")=="builder").size()
	if n>=int(rule.max): return "Не больше %d строителей"%int(rule.max)
	var left=float(rule.respawn)-(sim.clock-float(lost_builder.get(team,-1e9)))
	if left>0.: return "Новый строитель через %d с"%ceili(left)
	return ""
func has_builder(team:int)->bool:
	return sim.units_of(team).any(func(u): return u.kind=="builder" or (u.building() and u.job.queue.any(func(q): return q.get("kind","")=="builder")))
func living_builder(team:int)->bool:
	return sim.units_of(team).any(func(u): return u.kind=="builder")
func can_research(team:int)->String:
	var purse=sim.purses[team]
	if sim.works.research[team]: return "Уже изучается"
	if purse.tier>=3: return "Всё изучено"
	if purse.tier>=Economy.top(cfg): return "T%d будет в следующем обновлении"%(purse.tier+1)
	var r=cfg.tier.research[str(purse.tier+1)]
	return purse.shortage(r.minerals,r.elements)

# ---------- orders ----------
func order_tank(b,hull:String,gun:String)->String:
	var reason=can_tank(b.team,hull,gun,b)
	if reason!="": return reason
	var purse=sim.purses[b.team]
	var offer=tank_offer(b,hull,gun)
	var q={"id":next_item,"hull":hull,"gun":gun,"mod":offer.mod,"cost":offer.minerals,"time":float(cfg.time.tank)*sim.works.tech.dearer(b,offer.mod)+GATE}
	next_item+=1
	if offer.elements>0.: q.elements=offer.elements          # given back with the order, as the minerals are
	purse.pay(q.cost,offer.elements)
	purse.reserve("q%d"%q.id,purse.energy_of(hull))
	b.job.queue.append(q)
	return ""
func order_worker(b,kind:String)->String:
	var reason=can_worker(b.team,kind,b)
	if reason!="": return reason
	var purse=sim.purses[b.team]
	# the only builder of a side goes first: whatever is being assembled waits and starts over
	var first=kind=="builder" and not has_builder(b.team)
	var q=worker_item(kind,purse.price(kind))
	purse.pay(q.cost)
	purse.reserve("q%d"%q.id,purse.energy_of(kind))
	if first:
		if b.job.phase!="idle": stop_factory(b)
		b.job.queue.push_front(q)
	else: b.job.queue.append(q)
	return ""
func worker_item(kind:String,price:float)->Dictionary:
	var q={"id":next_item,"kind":kind,"cost":price,"time":float(cfg.time[kind])}
	q.left=q.time
	next_item+=1
	return q
func order_research(b)->String:
	var reason=can_research(b.team)
	if reason!="": return reason
	var purse=sim.purses[b.team]
	var r=cfg.tier.research[str(purse.tier+1)]
	purse.pay(r.minerals,r.elements)
	sim.works.research[b.team]={"tier":purse.tier+1,"left":float(r.time),"time":float(r.time),"minerals":float(r.minerals),"elements":float(r.elements)}
	return ""

# One order of the queue (the last one unless told): all the money back if not begun, three quarters if begun.
func cancel(b,at:=-1)->String:
	var purse=sim.purses[b.team]
	var queue=b.job.queue
	if at<0 and sim.works.tech.refitting(b):
		sim.works.tech.cancel_refit(b)
		return ""
	# the free builder in the headquarters cannot be cancelled and does not hide the research behind it
	if queue.is_empty() or (at<0 and b.kind=="hq" and queue[-1].get("rescue",false) and sim.works.research[b.team]!=null):
		var r=sim.works.research[b.team]
		if b.kind!="hq" or r==null: return "Отменять нечего"
		var k=float(cfg.refund_started)
		purse.refund(r.minerals*k,r.elements*k)
		sim.works.research[b.team]=null
		return ""
	var i=at if at>=0 else queue.size()-1
	if i>=queue.size(): return "Этого заказа уже нет"
	var q=queue[i]
	if q.get("rescue",false): return "Этот заказ не отменить"
	var begun=i==0 and (b.job.phase!="idle" or (b.kind in ["hq","laboratory"] and q.left<q.time))
	var back=float(cfg.refund_started) if begun else 1.
	purse.refund(q.cost*back,q.get("elements",0.)*back)
	purse.release("q%d"%q.id)
	queue.remove_at(i)
	if begun and b.kind=="factory": stop_factory(b)
	return ""

func progress(b)->float:
	var queue=b.job.queue
	if queue.is_empty(): return 0.
	if queue[0].has("left"): return 1.-queue[0].left/queue[0].time
	var done=0.
	match b.job.phase:
		"make": done=queue[0].time-GATE-b.job.left
		"open","exit": done=queue[0].time
	return clampf(done/queue[0].time,0.,1.)

# The tank in the hall goes away with its order.
func stop_factory(b):
	var j=b.job
	if j.mover!=null:
		sim.fleet.remove(j.mover)
		j.tank.queue_free()
		j.mover=null
		j.tank=null
	j.phase="idle"
	b.body.finish_production()

# ---------- time ----------
func step(dt:float):
	for team in sim.sides.size():
		var r=sim.works.research[team]
		if r!=null and not sim.out(team):
			r.left-=dt*sim.objects.mult(team,"research")
			if r.left<=0.:
				sim.purses[team].tier=r.tier
				sim.works.research[team]=null
				sim.note.emit(team,"Изучен T%d"%r.tier)
	if rescue:
		# whoever has a builder or a factory needs no help: one look at everybody instead of two for each side
		var fine={}
		for u in sim.units.values(): if u.kind=="builder" or (u.kind=="factory" and u.alive and u.progress>=1.): fine[u.team]=true
		for team in sim.sides.size(): if not fine.has(team): way_out(team)
	for b in sim.units.values():
		if b.m!=null or b.progress<1. or sim.out(b.team): continue
		if sim.works.tech.refitting(b): sim.works.tech.rebuild(b,dt)
		if b.kind=="hq": headquarters(b,dt)
		elif b.kind=="laboratory":
			if not sim.purses[b.team].deficit() and not sim.works.tech.refitting(b): sim.works.tech.step(b,dt)
		elif b.kind=="factory":
			hurry(b)
			if not sim.purses[b.team].deficit() or urgent(b): factory(b,dt)

# Without energy the factory stands; the builder a side cannot live without is assembled all the same.
func urgent(b)->bool: return builder_next(b) and not living_builder(b.team)

# Is a builder what this factory turns out next: first in the line, or right behind a tank that is driving out.
func builder_next(b)->bool:
	var i=1 if b.job.phase in ["open","exit"] else 0
	return b.job.queue.size()>i and b.job.queue[i].get("kind","")=="builder"

# The last builder is lost and another one is already paid for: it goes first, as one ordered after the loss would
# (order_worker). One for the side is enough. A tank on its way through the gate is let out before it.
func hurry(b):
	var queue=b.job.queue
	var gate:bool=b.job.phase in ["open","exit"]
	var to=1 if gate else 0
	for i in range(to+1,queue.size()):
		if queue[i].get("kind","")!="builder": continue
		if living_builder(b.team) or sim.works.tech.refitting(b): return
		if sim.units_of(b.team).any(func(v): return v.kind=="factory" and not sim.works.tech.refitting(v) and builder_next(v)): return
		if not gate and b.job.phase!="idle": stop_factory(b)
		queue.insert(to,queue.pop_at(i))
		return

# No builder and no factory: nobody could ever build again. The headquarters helps out, once a match.
func way_out(team:int):
	while rescued.size()<=team: rescued.append(false)
	var hq=sim.bases[team]
	if rescued[team] or hq==null or not hq.alive or sim.out(team): return
	if has_builder(team) or not sim.works.finished(team,"factory").is_empty(): return
	rescued[team]=true
	var q=worker_item("builder",0.)
	q.time=float(cfg.rescue.time)
	q.left=q.time
	q.rescue=true
	hq.job.queue.append(q)
	sim.note.emit(team,"Нет ни завода, ни строителя: штаб бесплатно соберёт строителя, один раз за партию")

func headquarters(b,dt:float):
	var queue=b.job.queue
	if queue.is_empty(): return
	queue[0].left-=dt*sim.works.tech.speed(b)*sim.objects.mult(b.team,"production")
	if queue[0].left<=0.: turn_out(b)

# The finished worker comes out beside the gate, not in the way of the tanks, and goes to its work.
func turn_out(b):
	var q=b.job.queue.pop_front()
	var purse=sim.purses[b.team]
	purse.release("q%d"%q.id)
	var f:Vector2=b.get_meta("front") if b.kind=="hq" else sim.works.build.front(b.job.yaw)
	var side=Vector2(f.y,-f.x)*(4. if next_item%2 else -4.)
	var out=9.5 if b.kind=="hq" else b.half+4.
	var w=sim.spawn_worker(b.team,q.kind,b.at+f*out+side,f)
	next_item+=1
	sim.works.stats[b.team].workers+=1
	if not b.job.rally.is_finite(): return
	var d=sim.works.deposits.at(b.job.rally)
	if d!=null and w.kind=="harvester":
		sim.orders.issue(b.team,[w],{"type":"gather","point":b.job.rally},false)
	# the factory's rally point is where the army gathers: workers stay at home
	elif b.kind=="hq": sim.orders.issue(b.team,[w],{"type":"move","point":b.job.rally},false)

func factory(b,dt:float):
	var j=b.job
	var f=sim.works.build.front(j.yaw)
	var tech=sim.works.tech
	# rebuilt: nothing new is begun or goes on, only a tank already in the gate drives out
	if tech.refitting(b) and j.phase in ["idle","assemble","make"]: return
	j.left-=dt*tech.speed(b)/tech.belt(b)*sim.objects.mult(b.team,"production")*sim.comeback.haste(b.team) if j.phase=="make" else dt
	match j.phase:
		"idle":
			if j.queue.is_empty(): return
			j.phase="assemble" if j.queue[0].has("kind") else "make"
			j.left=j.queue[0].time-GATE
			b.body.start_production()
		"assemble":      # a worker: no gate run, it appears outside when ready
			j.queue[0].left-=dt*tech.speed(b)*sim.objects.mult(b.team,"production")
			if j.queue[0].left>0.: return
			b.body.finish_production()
			j.phase="idle"
			turn_out(b)
		"make":
			# half a second before the gate moves the tank already stands in the hall
			if j.left<=.5 and j.mover==null:
				var q=j.queue[0]
				var t=sim.make_tank(b.team,[q.hull,q.gun,q.mod,q.mod])
				# the hall of the newer factory is deeper: the tank stands further in, clear of the gate
				var deep:=.75 if b.body.has_method("young") and b.body.young() else .3
				var m=sim.fleet.add(t,b.team,b.at-f*deep,f)
				m.lane=sim.rng.randf_range(-.95,.95)
				m.pinned=true
				sim.fleet.place(m)
				j.mover=m
				j.tank=t
			if j.left>0.: return
			b.body.finish_production()
			j.phase="open"
			j.left=GATE
		"open":
			if j.left>0.: return
			j.phase="exit"
			j.left=0.
		"exit":
			var m=j.mover
			j.tank.tick(dt)          # the gun keeps cooling, springs settle
			var out=b.at+f*GATE_RUN
			var clear:bool=Crawl.crawl(sim.fleet,m,out,minf(4.,m.top*.7),dt)
			# blocked for long: it is set down at the nearest free place outside, inside the walls it would stand for ever
			if clear or j.left<-20.:
				Crawl.release(m)
				if not clear:
					m.p=sim.field.settle(out,m.keep+.5)
					sim.fleet.place(m)
				roll_out(b)

func roll_out(b):
	var j=b.job
	var q=j.queue.pop_front()
	sim.purses[b.team].release("q%d"%q.id)
	var u=sim.enlist_tank(b.team,j.tank,j.mover)
	sim.works.tech.temper(b,u)
	sim.comeback.welcome(u)
	j.mover=null
	j.tank=null
	j.phase="idle"
	sim.works.stats[b.team].tanks+=1
	sim.works.log_once(b.team,"first tank")
	if j.rally.is_finite(): sim.orders.issue(b.team,[u],{"type":"move","point":j.rally},false)
	elif sim.stands(b.team): sim.drill.start(u,{"type":"hold"})
	else: off_the_gate(b,u)

# Nobody has called it anywhere: it drives a little way off by itself, else a crowd at the gate holds up all the next ones.
func off_the_gate(b,u):
	var f:Vector2=sim.works.build.front(b.job.yaw)
	for far in [22.,17.,13.]:
		var to:Vector2=sim.field.settle(b.at+f*far,u.m.keep)
		if sim.field.straight(b.at+f*GATE_RUN,to,u.m.keep):
			sim.orders.issue(b.team,[u],{"type":"move","point":to},false)
			return
