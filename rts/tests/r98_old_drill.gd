extends RefCounted
# Carries orders out. tick() every step for everybody, think() when a tank looks around (a few times a second).
# The order is the boss: the character of the tank (fight.gd) is let in only on attack-move, patrol and attack.
const LOOK=.36
var sim
var cfg
var stance

func _init(match_):
	sim=match_
	cfg=sim.book.move
	stance=sim.book.stance

func start(u,o:Dictionary):
	u.order=o
	var m=u.m
	if m==null: return
	if u.worker() and sim.works:
		if u.kind=="builder": sim.works.build.leave(u)
		else:
			sim.works.harvest.leave(u)
			# told to drive or stand, it stays put; told to dig, it goes on digging by itself
			if o.type in ["move","stop","hold","patrol"]: u.job.auto=false
			elif o.type in ["gather","return_cargo"]:
				u.job.auto=true
				u.job.brave=float(sim.econ.brave)
	m.anchored=false
	m.halt()
	m.why=""
	m.face=Vector2.ZERO
	m.slow=1.
	m.caution=0.
	var c=u.c
	if c:
		calm_down(c)
		c.manual=false
		c.focus=null
		c.look=0.
		c.shift=false
	match o.type:
		"move","attack_move":
			o.merge({"slack":0.,"wait":0.,"fighting":false,"quiet":0.},true)
			u.anchor=o.point
			go(u,o.point,o.arrive)
		"patrol":
			o.merge({"slack":0.,"wait":0.,"fighting":false,"quiet":0.,"a":m.p,"b":o.point,"leg":1,"laps":0},true)
			go(u,o.point,o.arrive)
		"attack":
			o.merge({"gone":0.,"seen":o.target.pos()},true)
			c.manual=true
			c.focus=o.target.body if o.target.combat() else null
		"stop","idle":
			u.anchor=m.p
		"hold":
			u.anchor=m.p
			m.anchored=true
			m.stake=m.p
	if o.type=="stop":
		u.order={"type":"idle"}
		# a queued stop is a pause between two drives, not the end of the list
		if u.queue: next(u)

# Back to plain driving: whatever the character was up to is forgotten.
func calm_down(c):
	c.m.prey=null
	c.route=[]
	c.stand_by=false
	c.hold=false
	c.state="march"
	c.pending=false
	c.request=false
	c.committed=true       # guns with a cone may fire on the go

func go(u,p:Vector2,close:float):
	var m=u.m
	m.go(p,close)

func next(u):
	if u.queue: start(u,u.queue.pop_front())
	else:
		var place=u.anchor
		start(u,{"type":"idle"})
		# the post is the place it was sent to; if that stayed taken, the post is where it got
		if u.m.p.distance_to(place)<=stance.idle_return*.8: u.anchor=place

# ---------- every step ----------
func tick(u,dt:float):
	if u.m==null: return
	var o=u.order
	match o.type:
		"move":
			pace(u,o)
			if reached(u,o,o.point,dt): next(u)
			else: keep_going(u,o,o.point,dt)
		"attack_move":
			if o.fighting: return
			pace(u,o)
			if reached(u,o,o.point,dt): next(u)
			else: keep_going(u,o,o.point,dt)
		"patrol":
			if o.fighting: return
			pace(u,o)
			var p:Vector2=o.b if o.leg==1 else o.a
			if reached(u,o,p,dt):
				o.leg=-o.leg
				o.slack=0.
				if o.leg==1: o.laps+=1
				go(u,o.b if o.leg==1 else o.a,o.arrive)
			else: keep_going(u,o,p,dt)
		"fell":
			if not sim.woods.stands(o.tree): next(u)
		"attack":
			var target=o.target
			if not target.alive:
				next(u)
				return
			if sim.visible_to(u.team,target):
				o.gone=0.
				o.seen=target.pos()
			else:
				o.gone+=dt
				if o.gone>stance.lost_time:
					# lost from sight: drive to where it was seen last, fighting on the way
					var there:Vector2=o.seen
					start(u,{"type":"attack_move","point":sim.field.settle(there,u.m.keep),"arrive":cfg.arrive,"pace":u.m.top,"group":[u]})

# A group goes at the speed of its slowest, so nobody is left behind; who has fallen back may hurry.
func pace(u,o:Dictionary):
	var m=u.m
	var common:float=o.pace
	if common>=m.top or o.group.size()<2:
		m.slow=1.
		return
	var mine=m.p.distance_to(o.point)
	var sum=0.
	var n=0
	for other in o.group:
		if not other.alive or other.order.get("type")!=o.type: continue
		sum+=other.pos().distance_to(other.order.point)
		n+=1
	m.slow=1. if n and mine>sum/n+cfg.lag else clampf(common/m.top,.3,1.)

# Arrived, or so close and unable to get closer that waiting longer only blocks the others.
func reached(u,o:Dictionary,p:Vector2,dt:float)->bool:
	var m=u.m
	var d=m.p.distance_to(p)
	if d<=o.arrive+.25: return true
	if d<cfg.slack_near and (m.v.length()<.6 or m.arrived): o.slack+=dt
	else: o.slack=maxf(0.,o.slack-dt)
	return o.slack>cfg.slack_time

func keep_going(u,o:Dictionary,p:Vector2,dt:float):
	var m=u.m
	if not m.arrived:
		o.wait=0.
		return
	# stepped aside to let somebody through: give him a moment before going back
	if m.why=="aside":
		o.wait+=dt
		if o.wait<cfg.give_way: return
		m.why=""
	go(u,p,o.arrive)

# ---------- several times a second, tanks only ----------
func think(c):
	var u=sim.unit_of(c.tank)
	if u==null: return
	var o=u.order
	var fight=sim.fight
	var m=u.m
	var t=c.tank
	match o.type:
		"move","hold":
			c.committed=true
			m.face=Vector2.ZERO
		"idle": guard(c,u)
		"fell": if sim.woods.stands(o.tree): close_in(c,u,sim.woods.mark(o.tree))
		"attack_move","patrol":
			var foe=c.foe
			var engaged=foe!=null and foe.alive and fleet_has(foe) and (c.clear or m.p.distance_to(sim.fleet.of[foe].p)<t.weapon_range*stance.engage_reach)
			var siege=fight.aims.get(c)
			if siege and siege.alive and not engaged:
				o.quiet=0.
				if not o.fighting:
					o.fighting=true
					c.committed=false
					m.halt()
				close_in(c,u,siege)
				return
			if engaged: o.quiet=0.
			else: o.quiet+=LOOK
			if engaged or (o.fighting and o.quiet<stance.calm and foe!=null and foe.alive):
				if not o.fighting:
					o.fighting=true
					c.committed=false
					m.halt()
				c.seen_at=fight.clock
				fight.character(c)
			else:
				if o.fighting:
					o.fighting=false
					o.slack=0.
					calm_down(c)
					m.why=""
					m.face=Vector2.ZERO
					go(u,o.point if o.type=="attack_move" else (o.b if o.leg==1 else o.a),o.arrive)
				c.committed=true
		"attack":
			if not o.target.alive: return
			if not o.target.combat():
				close_in(c,u,o.target)
				return
			var goal=sim.fleet.of.get(o.target.body)
			if goal==null: return
			var d=m.p.distance_to(goal.p)
			if d>t.weapon_range*.95 or not c.clear:
				m.slow=1.
				go(u,o.seen,maxf(2.,t.weapon_range*stance.chase_stop))
				m.why="chase"
			else:
				if m.why=="chase":
					m.halt()
					m.why=""
				fight.character(c)

# Up to a worker or a building: near enough and with a clear line it stands and fires.
func close_in(c,u,target):
	var m=u.m
	var fight=sim.fight
	c.committed=true
	m.slow=1.
	m.face=Vector2.ZERO
	var p:Vector2=fight.edge(target,m.p)
	if m.p.distance_to(p)>c.tank.weapon_range*.9 or not fight.in_sight(c,target):
		go(u,p+p.direction_to(m.p)*maxf(2.,c.tank.weapon_range*stance.chase_stop),2.)
		m.why="chase"
	elif m.why=="chase" or not m.arrived:
		m.halt()
		m.why=""

func fleet_has(t)->bool: return sim.fleet.of.has(t)

# Standing: answers back, goes a few steps for a target and returns. Never leaves the post for good.
func guard(c,u):
	var m=u.m
	var t=c.tank
	c.committed=true
	m.slow=1.
	m.face=Vector2.ZERO
	var foe=c.foe
	if foe and foe.alive and fleet_has(foe):
		var p:Vector2=sim.fleet.of[foe].p
		if c.clear and m.p.distance_to(p)<=t.weapon_range*.95:
			if not m.arrived: m.halt()
			return
		# just far enough to have him well inside the range, never past the leash
		var need=u.anchor.distance_to(p)-t.weapon_range*.9
		var spot:Vector2=u.anchor.move_toward(p,clampf(need,0.,stance.idle_leash))
		if spot.distance_to(p)<=t.weapon_range*.95 and sim.field.straight(m.p,spot,m.keep) and sim.fleet.vacant(spot,3.,m):
			go(u,spot,.4)
			return
	if m.why!="aside" and m.p.distance_to(u.anchor)>stance.idle_return: go(u,u.anchor,1.)
	elif m.arrived: m.why=""
