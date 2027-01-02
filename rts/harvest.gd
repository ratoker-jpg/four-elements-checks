extends RefCounted
# The work of a harvester: choose a deposit, dig, back into a dock, dump, again. Flees to the base under fire.
const Crawl=preload("res://rts/crawl.gd")
const R2=preload("res://rts/r2.gd")
const R2Dock=preload("res://rts/r2_dock.gd")
const DOCKED=["turn","line","dump","leave"]
const GIVE_UP=10.         # seconds without getting nearer to the gate before a dock is given up
const SHUT=25.            # for how long such a separator is passed over
var sim
var cfg

func _init(match_):
	sim=match_
	cfg=sim.econ

static func fresh(auto:=true)->Dictionary:
	return {"state":"idle","t":0.,"load":0.,"rich":false,"dep":null,"dock":null,"spot":Vector2.ZERO,"face":Vector2.DOWN,"auto":auto,"calm":0.,"brave":0.,"hp":INF,"still":0.,"retry":0.,"aim":null,"best":INF,"lost":0.}

func trace_worker(u,event:String,detail:={}) -> void:
	if sim.diagnostic_worker.is_valid(): sim.diagnostic_worker.call(u,event,detail)

func capacity(u)->float:
	if R2.fixed_cargo(cfg): return R2.cargo_limit(bool(u.job.rich))
	return float(cfg.cargo)*(float(cfg.endless_factor) if u.job.rich else 1.)*(1.+sim.works.tech.gain(u.team,"harvester","cargo"))

# The scoop preview and actual dig use the same cap, including during a deposit switch.
func deposit_capacity(u,d)->float:
	if R2.fixed_cargo(cfg): return R2.cargo_limit(bool(d.endless))
	return capacity(u)*(float(cfg.endless_factor) if d.endless and not u.job.rich else 1.)

# How fast it digs and dumps: the objects on the flanks and its own half.
func pace(u)->float: return sim.objects.mult(u.team,"mining")*(1.+sim.works.tech.gain(u.team,"harvester","work"))

func scoop_amount(u,room:float)->float:
	var amount:=minf(room/float(cfg.scoops),room-u.job.load)
	return maxf(0.,amount) if R2.fixed_cargo(cfg) else amount

# On the way to an actual deposit the displayed capacity follows that deposit.
# An already carried load is never clamped by a smaller limit.
func fixed_rich(u,rich:bool):
	if u.job.rich==rich: return
	u.job.rich=rich
	u.body.rig.set_load(clampf(u.job.load/R2.cargo_limit(rich)*100.,0.,100.))

# Whatever it was doing is dropped: the place at the deposit, the dock, the exact driving.
func leave(u):
	var j=u.job
	sim.works.deposits.vacate(u)
	leave_dock(u)
	if u.m.pinned: Crawl.release(u.m)
	j.state="idle"
	j.dep=null
	j.still=0.
	var rig=u.body.rig
	rig.action=""

func leave_dock(u):
	var j=u.job
	var b=j.dock
	if b==null: return
	if b.job.get("docked")==u: b.job.docked=null
	if b.job.has("slots"): b.job.slots.erase(u.id)
	if b.kind=="separator" and b.alive and b.job.get("docked")==null: b.body.external_load=false
	j.dock=null

func step(u,dt:float):
	if not sim.diagnostic_full.is_valid():
		step_actual(u,dt)
		return
	var old_state=u.job.state
	var old_order=u.order.type
	step_actual(u,dt)
	if old_state!=u.job.state or old_order!=u.order.type: sim.diagnostic_event("harvest_transition",u.team,"Harvest.step",{"unit":u.id,"from_state":old_state,"to_state":u.job.state,"from_order":old_order,"to_order":u.order.type,"load":u.job.load})

func step_actual(u,dt:float):
	var j=u.job
	if j.hp<INF and u.hp_left<j.hp-.01: j.calm=float(cfg.flee_calm)
	j.hp=u.hp_left
	j.calm-=dt
	j.brave-=dt
	j.retry-=dt
	var type:String=u.order.type
	if type=="idle":
		if not j.auto or j.retry>0.: return
		u.order={"type":"gather","dep":null}
		type="gather"
		j.state="idle"
	if type!="gather" and type!="return_cargo": return
	if j.calm>0. and j.brave<=0. and j.state!="flee": flee(u)
	var m=u.m
	if R2.fixed_cargo(cfg) and j.state in ["to ore","face","dig"] and sim.works.deposits.alive(j.dep):
		var rich:bool=j.dep.endless
		# A carried legacy/infinite load can exceed the current destination's nominal cap.
		# Return it intact before a scoop could pass a negative amount to deposits.take().
		if j.load>=R2.cargo_limit(rich)-.01:
			stop_digging(u)
			go_home(u)
			return
		fixed_rich(u,rich)
	match j.state:
		"idle":
			if type=="return_cargo" or j.load>=capacity(u)-.01:
				if j.load>.01: go_home(u)
				else: done(u)
				return
			seek(u)
		"wait":
			j.t+=dt
			if j.t>1.5: j.state="idle"
		"to ore":
			if not sim.works.deposits.alive(j.dep):
				leave(u)
				return
			if not arrive(u,dt): return
			j.face=m.p.direction_to(j.dep.at)
			j.state="face"
		"face":
			if Crawl.turn(sim.fleet,m,j.face,dt):
				j.state="dig"
				j.t=0.
				u.body.rig.mine()
		"dig":
			if not sim.works.deposits.alive(j.dep):
				stop_digging(u)
				return
			j.t+=dt*pace(u)
			if j.t<float(cfg.scoop_time): return
			j.t-=float(cfg.scoop_time)
			if j.dep.endless: j.rich=true
			var got=sim.works.deposits.take(j.dep,scoop_amount(u,capacity(u)))
			j.load+=got
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("harvest_scoop",u.team,"Harvest.step",{"unit":u.id,"raw":got,"load":j.load,"deposit":j.dep.at})
			sim.purses[u.team].mined+=got
			u.body.rig.set_load(j.load/capacity(u)*100.)
			if j.load>=capacity(u)-.01 or not sim.works.deposits.alive(j.dep): stop_digging(u)
			else:
				u.body.rig.action=""
				u.body.rig.mine()
		"home":
			home(u,dt)
		"turn":
			if not dock_alive(u): return
			if Crawl.turn(sim.fleet,m,j.face,dt):
				j.state="line"
				j.still=0.
		"line":
			if not dock_alive(u): return
			# sideways error of the stop is taken out while backing
			if Crawl.crawl(sim.fleet,m,j.spot,2.6,dt):
				j.state="dump"
				j.t=0.
				u.body.rig.action=""
				if u.body.rig.has_method("aim"): u.body.rig.aim(j.dock.body.tray() if j.dock.body.has_method("tray") else [])
				u.body.rig.unload()
				if j.dock.kind=="separator": j.dock.body.external_load=true
				elif j.dock.kind=="outpost" and not sim.blind: j.dock.body.receive(j.load)
			# barred on the way in: once is bad luck, then the dock is given up
			elif stuck(u,dt,20.): give_up(u)
		"dump":
			if not dock_alive(u) or rebuilding(j.dock): return
			j.t+=dt*pace(u)
			if j.t<float(cfg.dump_time): return
			deliver(u)
			j.state="leave"
			j.still=0.
		"leave":
			if j.dock==null or Crawl.crawl(sim.fleet,m,j.spot+j.face*4.6,4.,dt) or stuck(u,dt,12.):
				leave_dock(u)
				Crawl.release(m)
				j.state="idle"
				if type=="return_cargo": done(u)
		"flee":
			if j.calm<=0.:
				m.halt()
				j.state="idle"
			elif m.arrived and m.p.distance_to(j.spot)>6.: m.go(j.spot,2.)

# A delivery ordered by hand is over: the harvester goes back to its own life.
func done(u):
	leave(u)
	u.job.auto=true
	sim.drill.next(u)

func stop_digging(u):
	var j=u.job
	sim.works.deposits.vacate(u)
	Crawl.release(u.m)
	u.body.rig.action=""
	j.state="idle"

func seek(u):
	var j=u.job
	var deposits=sim.works.deposits
	var wanted=u.order.get("dep")
	var found=[]
	var lost:bool=wanted!=null and not deposits.alive(wanted)
	# A factory rally can name ore without going through choose(). Recheck this inherited
	# target when a guarded bot seeks; the ordinary player's explicit gather is unchanged.
	if wanted!=null and not lost and (not deposits.inherited_permitted(u.team,wanted) or (deposits.center_filters.has(u.team) and not deposits.center_filters[u.team].call(u,wanted))):
		lost=true
		u.order.erase("point")
	if lost: u.order.dep=null
	# Shift: the next order of the line has its turn when the ordered deposit is gone, or, with none named,
	# when one trip is over ("went": it has set out for ore under this order)
	if u.queue and u.order.get("dep")==null and (lost or u.order.has("went")):
		sim.drill.next(u)
		return
	if deposits.alive(u.order.get("dep")):
		wanted=u.order.dep
		if R2.fixed_cargo(cfg) and j.load>=R2.cargo_limit(bool(wanted.endless))-.01:
			go_home(u)
			return
		if deposits.room(wanted,u):
			var p=deposits.spot(wanted,u)
			if p.is_finite(): found=[wanted,p]
		if found.is_empty():
			# all places taken: wait beside it
			var side=sim.field.settle(wanted.at+wanted.at.direction_to(u.m.p)*(wanted.r+7.),u.m.keep+.2)
			u.m.go(side,2.5)
			j.state="wait"
			j.t=0.
			trace_worker(u,"ore_wait",{"reason":"explicit_deposit_no_free_spot"})
			return
	else: found=deposits.choose(u)
	if found.is_empty():
		trace_worker(u,"ore_none",{"reason":"no_eligible_deposit"})
		if j.load>.01: go_home(u)
		elif u.queue: sim.drill.next(u)
		else:
			u.order={"type":"idle"}      # nothing to dig: a free worker, F1 finds it
			j.retry=3.
			ask(u)
		return
	# the double body is for the endless deposit only: over to ordinary ore with more than that holds, it goes home
	if R2.fixed_cargo(cfg):
		var rich:bool=found[0].endless
		if j.load>=R2.cargo_limit(rich)-.01:
			go_home(u)
			return
		fixed_rich(u,rich)
	elif not found[0].endless:
		j.rich=false
		if j.load>=capacity(u)-.01:
			go_home(u)
			return
	u.order.went=true
	j.dep=found[0]
	j.spot=found[1]
	deposits.claim(j.dep,u,j.spot)
	u.m.go(j.spot,.7)
	j.state="to ore"
	j.still=0.
	trace_worker(u,"ore_selected",{"explicit":u.order.get("dep")==j.dep})

# Nothing scouted and quiet is left: the player is told once, then every minute, one voice for the whole side.
var asked={}
func ask(u):
	var deposits=sim.works.deposits
	if deposits.bold.has(u.team) or not deposits.careful or asked.get(u.team,-INF)>sim.clock-60.: return
	asked[u.team]=sim.clock
	sim.note_at=u.pos()
	sim.note.emit(u.team,"Сборщику нечего копать: разведай залежь или укажи её сам")

# Drives to j.spot; repaths if it makes no way, gives the place up if that does not help.
func arrive(u,dt:float)->bool:
	var j=u.job
	var m=u.m
	if m.arrived:
		if m.p.distance_to(j.spot)<=1.3 or (m.p.distance_to(j.spot)<2.6 and j.still>2.):
			j.still=0.
			u.order.erase("fails")
			return true
		j.still+=dt
		if m.why!="aside" or j.still>1.5:
			m.why=""
			m.go(j.spot,.7)
	elif m.v.length()<.3: j.still+=dt
	else: j.still=0.
	if j.still>7.:
		j.still=0.
		# twice in a row it could not reach the ore the player named: say so, and go on trying as before
		var o:Dictionary=u.order
		if o.type=="gather" and o.get("dep")!=null and o.dep==j.dep:
			o.fails=int(o.get("fails",0))+1
			if o.fails==2:
				sim.note_at=u.pos()
				sim.note.emit(u.team,"Сборщик никак не подъедет к залежи: можно указать другую")
		leave(u)
	return false

func stuck(u,dt:float,limit:float)->bool:
	var j=u.job
	j.still=j.still+dt if u.m.v.length()<.1 else 0.
	if j.still<limit: return false
	j.still=0.
	return true

func back_off(u):
	var j=u.job
	Crawl.release(u.m)
	leave_dock(u)
	j.state="home"

func go_home(u):
	var j=u.job
	trace_worker(u,"return_started")
	sim.works.deposits.vacate(u)
	if u.m.pinned: Crawl.release(u.m)
	if R2.on(cfg): leave_dock(u)
	j.state="home"
	j.dock=null
	j.dep=null
	j.still=0.

func dock_of(u):
	if R2.on(cfg): return R2Dock.choose(self,u)
	var best=sim.bases[u.team]
	var near=INF
	for b in sim.works.finished(u.team,"separator"):
		if sim.purses[u.team].deficit(): break
		if shut(b): continue
		var d=b.at.distance_to(u.m.p)+(18. if b.job.get("docked")!=null else 0.)+b.job.store*.25
		if d<near:
			near=d
			best=b
	# the outpost by the far ore, when it is nearer than where it would go otherwise
	var than:float=near if near<INF else (best.at.distance_to(u.m.p) if best!=null and best.alive else INF)
	for b in sim.works.finished(u.team,"outpost"):
		if shut(b): continue
		var d=b.at.distance_to(u.m.p)+(18. if b.job.get("docked")!=null else 0.)
		if d<than:
			than=d
			best=b
	return best if best!=null and best.alive else null

# The outpost the player has clicked, while it can still take the load; else null.
func named_dock(u):
	var b=sim.units.get(u.order.get("dock",-1)) if u.order.type=="return_cargo" else null
	if R2.on(cfg) and b!=null and not b.kind in ["hq","outpost"]: return null
	return b if b!=null and b.alive and b.team==u.team and b.progress>=1. and not shut(b) else null

# Somebody could not get to its gate lately.
func shut(b)->bool: return (b.kind in ["separator","outpost"] and b.job.get("blocked",0.)>sim.clock) or rebuilding(b)
# An outpost being rebuilt takes no load: nobody new goes there, who stands in it waits.
func rebuilding(b)->bool: return b.kind=="outpost" and sim.works.tech.refitting(b)

# The way to the gate is barred: everybody goes elsewhere for a while.
func give_up(u):
	var j=u.job
	trace_worker(u,"dock_path_give_up")
	if R2.on(cfg): R2Dock.ban(sim,u)
	elif j.dock!=null and j.dock.kind in ["separator","outpost"]: j.dock.job.blocked=sim.clock+SHUT
	Crawl.release(u.m)
	u.m.halt()
	leave_dock(u)
	j.state="home"
	j.aim=null
	j.still=0.

func front(b)->Vector2:
	return b.get_meta("front") if b.kind=="hq" else Vector2(sin(deg_to_rad(b.job.yaw)),cos(deg_to_rad(b.job.yaw)))
func dock_spot(b)->Vector2:
	var f=front(b)
	return b.at+f*(8.6 if b.kind=="hq" else 6.34)+Vector2(f.y,-f.x)*(0. if b.kind=="hq" else .18)

func home(u,dt:float):
	if R2.on(cfg):
		R2Dock.home(self,u,dt)
		return
	var j=u.job
	var m=u.m
	var b=j.dock
	var named=named_dock(u)
	if b==null or not b.alive or shut(b) or (b.kind=="separator" and sim.purses[u.team].deficit()) or (named!=null and b!=named):
		leave_dock(u)
		b=named if named!=null else dock_of(u)
		if b==null:          # no headquarters and no separator: it waits with its load
			m.halt()
			u.order={"type":"idle"}
			j.state="idle"
			j.retry=3.
			return
		j.dock=b
		j.face=front(b)
		j.spot=dock_spot(b)
		trace_worker(u,"dock_selected",{"reason":"named" if named!=null else "legacy_auto"})
	# one at a time: the others wait a little aside
	var first=b.job.get("docked")
	if first==null or first==u or not first.alive:
		b.job.docked=u
		var line=j.spot+j.face*6.2
		m.go(line,.8)
		# circling, or barred by walls or by those who will not move: it never stands long enough to tell
		var far=m.p.distance_to(line)
		if j.aim!=b or far<j.best-.5:
			j.aim=b
			j.best=far
			j.lost=0.
		else: j.lost+=dt
		if j.lost>(GIVE_UP if far<18. else GIVE_UP*3.):
			give_up(u)
			return
		if m.arrived and m.p.distance_to(line)<1.6:
			j.state="turn"
			j.still=0.
			j.aim=null
		elif m.arrived:
			m.why=""
			m.go(line,.8)
	else:
		var f:Vector2=j.face
		var q=sim.field.settle(j.spot+f*13.+Vector2(-f.y,f.x)*[-5.5,0.,5.5][u.id%3],1.8)
		m.go(q,1.5)
		j.still=0.
		sim.purses[u.team].dock_wait+=dt
		trace_worker(u,"dock_wait",{"reason":"legacy_busy"})
		return
	j.still=j.still+dt if m.v.length()<.2 and j.state=="home" else 0.
	if j.still>8.:
		j.still=0.
		m.due=true
		leave_dock(u)

func dock_alive(u)->bool:
	var j=u.job
	if j.dock!=null and j.dock.alive:
		if R2.fixed_docks(cfg) and not R2.fixed_reserved_clear(sim,u,j.dock):
			# A wall/obstacle can close the backing segment after reservation. Do not drive
			# through it or credit unloaded resources; release and retry with cargo.
			give_up(u)
			u.body.rig.action=""
			return false
		return true
	Crawl.release(u.m)
	leave_dock(u)
	u.body.rig.action=""
	j.state="home"
	return false

func deliver(u):
	var j=u.job
	var purse=sim.purses[u.team]
	sim.works.log_once(u.team,"first ore")
	purse.brought+=j.load
	if R2.on(cfg): purse.stock+=j.load          # one heap of the side, whichever point
	elif j.dock.kind=="separator": j.dock.job.store+=j.load
	elif j.dock.kind=="outpost":
		# money only, as at the headquarters: what gives elements is the separator
		purse.handed+=j.load
		purse.earn(j.load*float(sim.traits.rule("outpost").rate))
	else:
		# the headquarters sorts by hand: less money and no element
		purse.handed+=j.load
		purse.earn(j.load*float(cfg.hand_rate))
	trace_worker(u,"delivered",{"amount":j.load})
	if j.dock.kind=="separator": j.dock.body.external_load=false
	j.load=0.
	j.rich=false
	u.body.rig.set_load(0)

func flee(u):
	var j=u.job
	trace_worker(u,"flee",{"reason":"damage_calm"})
	var hq=sim.bases[u.team]
	sim.works.deposits.fear(u.team,j.dep)
	leave(u)
	var f:Vector2=hq.get_meta("front")
	j.spot=sim.field.settle(hq.at+f*11.+Vector2(-f.y,f.x)*[-7.,0.,7.][u.id%3],u.m.keep+.3)
	u.m.go(j.spot,2.)
	j.state="flee"
	sim.alarm.emit(u.team,u.pos(),"Сборщик уходит из-под огня")
