extends RefCounted
# The way home of a harvester under economy.r2 (harvest.gd calls it instead of its own): to the headquarters or an
# outpost, a dock is taken only near the building, with all taken it goes to another point or waits aside.
const R2=preload("res://rts/r2.gd")
const CLAIM=24.            # metres from the building at which a dock may be taken: none is booked from afar
const FULL=18.             # a building with every dock taken counts so many metres farther
const BAD=25.              # for how long a dock that could not be reached is passed over

# The point to go to: the nearest of the headquarters and the outposts, null without any.
static func choose(h,u,skip=null):
	var sim=h.sim
	var points:Array=sim.works.finished(u.team,"outpost").filter(func(b): return not h.shut(b))
	var hq=sim.bases[u.team]
	if hq and hq.alive: points.push_front(hq)
	var best=null
	var near:=INF
	var fixed:=R2.fixed_docks(sim.econ)
	var available=false
	for b in points:
		if b==skip: continue
		if not sim.works.deposits.door_position(u,b.at+h.front(b)*9.):continue
		if fixed and float(u.job.get("dock_retry",{}).get(b.id,0.))>sim.clock: continue
		var d:float=b.at.distance_to(u.m.p)
		if fixed:
			var ready:=not R2.fixed_available(sim,u,b,h.front(b)).is_empty()
			# Prefer a genuinely usable slot over a nearer but full/blocked site.
			if ready and not available:
				best=b
				near=d
				available=true
			elif ready==available and d<near:
				best=b
				near=d
			continue
		if R2.full(sim.econ,b) and not R2.holders(b).has(u.id): d+=FULL
		if d<near:
			near=d
			best=b
	return best

# The way to its dock is barred: that place alone is passed over for a while.
static func ban(sim,u):
	var b=u.job.dock
	if b==null or not R2.holders(b).has(u.id): return
	if not b.job.has("bad"): b.job.bad=[]
	b.job.bad=b.job.bad.filter(func(x): return x[1]>sim.clock)
	b.job.bad.append([u.job.spot,sim.clock+BAD])

# Off this point for another one: a point the player named is forgotten, or he would be sent straight back.
static func _leave_for(h,u,other):
	u.order.erase("dock")
	h.leave_dock(u)
	u.job.aim=null
	u.job.dock=other

static func approach_retry(sim,u,b):
	if not u.job.has("dock_retry"): u.job.dock_retry={}
	u.job.dock_retry[b.id]=sim.clock+BAD
# All fixed slots blocked/taken is a recoverable wait, not discard cargo or abandon a manual return.
static func wait_fixed(sim,u,dt:float):
	u.job.dock_scan_after=sim.clock+1.
	u.m.halt()
	u.job.still=0.
	u.job.lost=0.
	sim.purses[u.team].dock_wait+=dt

static func home(h,u,dt:float):
	var sim=h.sim
	var j=u.job
	var m=u.m
	var b=j.dock
	var fixed:=R2.fixed_docks(sim.econ)
	if fixed and b==null and float(j.get("dock_scan_after",0.))>sim.clock:
		sim.purses[u.team].dock_wait+=dt
		return
	var named=h.named_dock(u)
	if named!=null and not sim.works.deposits.door_position(u,named.at+h.front(named)*9.):named=null
	if b!=null and not R2.holders(b).has(u.id) and not sim.works.deposits.door_position(u,b.at+h.front(b)*9.):
		h.leave_dock(u);b=null
	if fixed and named!=null and float(j.get("dock_retry",{}).get(named.id,0.))>sim.clock: named=null
	if b==null or not b.alive or h.shut(b) or (named!=null and b!=named):
		h.leave_dock(u)
		b=named if named!=null else choose(h,u)
		if b==null:          # no headquarters and no outpost: it waits with its load
			h.trace_worker(u,"dock_none")
			if fixed:
				wait_fixed(sim,u,dt)
				return
			m.halt()
			u.order={"type":"idle"}
			j.state="idle"
			j.retry=3.
			return
		j.dock=b
		j.aim=null
		h.trace_worker(u,"dock_selected",{"reason":"named" if named!=null else "r2_auto"})
	var front:Vector2=h.front(b)
	var side:=Vector2(front.y,-front.x)
	if not R2.holders(b).has(u.id):
		var dist:float=m.p.distance_to(b.at)
		if dist>CLAIM:
			var target:Vector2=b.at+front*16.+side*[-5.,0.,5.][u.id%3]
			if fixed:
				var options:=R2.fixed_available(sim,u,b,front)
				if not options.is_empty(): target=options[0][0]+options[0][1]*8.2
			m.go(sim.field.settle(target,1.8),1.5)
			# no nearer for long, standing or circling: another point, if there is one
			if j.aim!=b or dist<j.best-.5:
				j.aim=b
				j.best=dist
				j.lost=0.
			else: j.lost+=dt
			j.still=j.still+dt if m.v.length()<.2 else 0.
			if j.still>8. or j.lost>h.GIVE_UP*3.:
				h.trace_worker(u,"dock_approach_retry",{"reason":"no_headway"})
				j.still=0.
				m.due=true
				if fixed: approach_retry(sim,u,b)
				_leave_for(h,u,choose(h,u,b))
			return
		if not R2.claim(sim,u,b,front):
			# all taken, or no place of it can be reached: another with a free one, else wait aside
			var other=choose(h,u,b)
			if other!=null and (not R2.fixed_available(sim,u,other,h.front(other)).is_empty() if fixed else not R2.full(sim.econ,other)):
				h.trace_worker(u,"dock_alternate",{"reason":"claim_failed","to":other.id})
				_leave_for(h,u,other)
				return
			m.go(sim.field.settle(b.at+front*19.+side*[-7.,0.,7.][u.id%3],1.8),1.5)
			if fixed and not R2.full(sim.econ,b) and float(b.job.get("dock_warn",0.))<=sim.clock:
				b.job.dock_warn=sim.clock+60.
				sim.note.emit(u.team,"Нет свободного доступного дока: сборщик ждёт с грузом")
			j.still=0.
			sim.purses[u.team].dock_wait+=dt
			h.trace_worker(u,"dock_wait",{"reason":"claim_failed_no_free_alternate"})
			return
		j.aim=null
	var claimed:=R2.claim(sim,u,b,front)
	if fixed and not claimed:       # fixed slot can become blocked after reservation
		h.give_up(u)
		return
	var line:Vector2=j.spot+j.face*6.2
	m.go(line,.8)
	var far=m.p.distance_to(line)
	if j.aim!=b or far<j.best-.5:
		j.aim=b
		j.best=far
		j.lost=0.
	else: j.lost+=dt
	if j.lost>(h.GIVE_UP if far<18. else h.GIVE_UP*3.):
		h.give_up(u)
		return
	if m.arrived and m.p.distance_to(line)<1.6:
		j.state="turn"
		j.still=0.
		j.aim=null
		return
	elif m.arrived:
		m.why=""
		m.go(line,.8)
	j.still=j.still+dt if m.v.length()<.2 else 0.
	if j.still>8.:
		h.trace_worker(u,"dock_approach_retry",{"reason":"no_headway_claimed"})
		j.still=0.
		m.due=true
		ban(sim,u)
		h.leave_dock(u)
