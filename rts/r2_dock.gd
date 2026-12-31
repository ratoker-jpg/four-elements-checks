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
	for b in points:
		if b==skip: continue
		var d:float=b.at.distance_to(u.m.p)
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

static func home(h,u,dt:float):
	var sim=h.sim
	var j=u.job
	var m=u.m
	var b=j.dock
	var named=h.named_dock(u)
	if b==null or not b.alive or h.shut(b) or (named!=null and b!=named):
		h.leave_dock(u)
		b=named if named!=null else choose(h,u)
		if b==null:          # no headquarters and no outpost: it waits with its load
			m.halt()
			u.order={"type":"idle"}
			j.state="idle"
			j.retry=3.
			return
		j.dock=b
		j.aim=null
	var front:Vector2=h.front(b)
	var side:=Vector2(front.y,-front.x)
	if not R2.holders(b).has(u.id):
		var dist:float=m.p.distance_to(b.at)
		if dist>CLAIM:
			m.go(sim.field.settle(b.at+front*16.+side*[-5.,0.,5.][u.id%3],1.8),1.5)
			# no nearer for long, standing or circling: another point, if there is one
			if j.aim!=b or dist<j.best-.5:
				j.aim=b
				j.best=dist
				j.lost=0.
			else: j.lost+=dt
			j.still=j.still+dt if m.v.length()<.2 else 0.
			if j.still>8. or j.lost>h.GIVE_UP*3.:
				j.still=0.
				m.due=true
				_leave_for(h,u,choose(h,u,b))
			return
		if not R2.claim(sim,u,b,front):
			# all taken, or no place of it can be reached: another with a free one, else wait aside
			var other=choose(h,u,b)
			if other!=null and not R2.full(sim.econ,other):
				_leave_for(h,u,other)
				return
			m.go(sim.field.settle(b.at+front*19.+side*[-7.,0.,7.][u.id%3],1.8),1.5)
			j.still=0.
			sim.purses[u.team].dock_wait+=dt
			return
		j.aim=null
	R2.claim(sim,u,b,front)          # the place and the way out of its own dock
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
		j.still=0.
		m.due=true
		ban(sim,u)
		h.leave_dock(u)
