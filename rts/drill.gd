extends RefCounted
# Carries orders out. tick() every step for everybody, think() when a tank looks around (a few times a second).
# The order is the boss: the character of the tank (fight.gd) is let in only on attack-move, patrol and attack.
const LOOK=.36
const Vantage=preload("res://rts/vantage.gd")
const Traits=preload("res://rts/traits.gd")
const BLIND=1.1               # so long it may be without a line before it looks for another place
var vantage
var sim
var cfg
var stance
var push:Dictionary          # rules.json, "push": "attack" does not stand in the way of its own
var pushed:=0                # times a tank drove on for that, for the checks

func _init(match_):
	sim=match_
	cfg=sim.book.move
	stance=sim.book.stance
	vantage=Vantage.new(match_)
	push=Traits.rule("push")

var turned:=0              # grows with every order begun
func start(u,o:Dictionary):
	# an attack that waited its turn while the target went into the fog: where it stands now is not known any more, so the
	# tank drives to where it was seen last and fights whoever it meets, as it does when a target is lost on the way
	if o.type=="attack" and o.has("seen") and u.m!=null and o.target.alive and not sim.visible_to(u.team,o.target): o=to_last_seen(u,o.seen)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_start",u.team,"Drill.start",{"unit":u.id,"previous":sim.diagnostic_command(u.order),"command":sim.diagnostic_command(o),"remaining_queue":u.queue.map(func(q): return sim.diagnostic_command(q))})
	if u.kind=="tank" and u.job.get("paid_install")!=null and not o.type in ["idle","hold","stop"]: preload("res://rts/paid_mods.gd").cancel(sim,u,"order_replaced")
	turned+=1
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
		u.order={"type":"idle","stay":true}       # told to stop: it does not run off to help (defend.gd)
		# a queued stop is a pause between two drives, not the end of the list
		if u.queue: next(u)

# The order of a tank whose target is out of sight: to the place it was seen at last.
func to_last_seen(u,there:Vector2)->Dictionary: return {"type":"attack_move","point":sim.field.settle(there,u.m.keep),"arrive":cfg.arrive,"pace":u.m.top,"group":[u]}

# Back to plain driving: whatever the character was up to is forgotten.
func calm_down(c):
	if c.pending and sim.fight.diagnostic_maneuver.is_valid(): sim.fight.diagnostic_maneuver.call("reset",c,null,{})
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
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_advance",u.team,"Drill.next",{"unit":u.id,"previous":sim.diagnostic_command(u.order),"remaining_queue":u.queue.map(func(q): return sim.diagnostic_command(q))})
	if u.queue: start(u,u.queue.pop_front())
	else:
		# a builder whose work is over goes back to what was begun and left
		var left=sim.works.build.unfinished(u) if u.kind=="builder" and u.order.type=="build" else null
		if left!=null:
			start(u,{"type":"build","target":left,"what":left.kind,"point":left.at})
			return
		var place=u.anchor
		var stay:bool=u.order.get("stay",false)
		start(u,{"type":"idle","stay":true} if stay else {"type":"idle"})
		# the post is the place it was sent to; if that stayed taken, the post is where it got
		if u.m.p.distance_to(place)<=stance.idle_return*.8: u.anchor=place

# ---------- every step ----------
func tick(u,dt:float):
	if u.m==null: return
	# what waits in the line follows its target as long as the side sees it, and not a step further
	for q in u.queue: if q.type=="attack" and q.target.alive and sim.visible_to(u.team,q.target): q.seen=q.target.pos()
	var o=u.order
	match o.type:
		"move":
			pace(u,o,dt)
			if reached(u,o,o.point,dt):
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_end",u.team,"Drill.tick",{"unit":u.id,"reason":"move_arrived","command":sim.diagnostic_command(o)})
				next(u)
			else: keep_going(u,o,o.point,dt)
		"attack_move":
			if o.fighting: return
			pace(u,o,dt)
			if reached(u,o,o.point,dt):
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_end",u.team,"Drill.tick",{"unit":u.id,"reason":"attack_move_arrived","command":sim.diagnostic_command(o)})
				next(u)
			else: keep_going(u,o,o.point,dt)
		"patrol":
			if o.fighting: return
			pace(u,o,dt)
			var p:Vector2=o.b if o.leg==1 else o.a
			if reached(u,o,p,dt):
				o.leg=-o.leg
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("patrol_leg_changed",u.team,"Drill.tick",{"unit":u.id,"leg":o.leg,"to":o.b if o.leg==1 else o.a})
				o.slack=0.
				if o.leg==1: o.laps+=1
				go(u,o.b if o.leg==1 else o.a,o.arrive)
			else: keep_going(u,o,p,dt)
		"fell":
			if not sim.woods.stands(o.tree):
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_end",u.team,"Drill.tick",{"unit":u.id,"reason":"tree_gone","tree":o.tree})
				next(u)
		"attack":
			var target=o.target
			if not target.alive:
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_end",u.team,"Drill.tick",{"unit":u.id,"reason":"attack_target_gone","target":sim.diagnostic_ref(target)})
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
					if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_end",u.team,"Drill.tick",{"unit":u.id,"reason":"attack_target_lost_sight","last_seen":there,"target":sim.diagnostic_ref(target)})
					start(u,to_last_seen(u,there))

# A group goes at the speed of its slowest, so nobody is left behind; who has fallen back may hurry.
# And a hull quick off the mark does not run away from the slow one it waits for (rules.json, move: "wait_for").
func pace(u,o:Dictionary,dt:float):
	var m=u.m
	if o.group.size()<2 or o.get("through",0.)>sim.clock:
		m.slow=1.
		return
	var share:float=ahead(u,o)
	var want:float=shared(u,o)
	# braking comes on over a second or so, not in one jerk
	if share<want: m.slow=move_toward(minf(m.slow,want),share,dt*.8)
	else: m.slow=want

# The part of its speed one may go that is more than cfg.lead metres ahead of a comrade it waits for: 0.8 of his, and
# never below .3 of its own, so a stuck comrade does not stop it. 1: nobody to wait for.
# Orders.issue gives every member the same unique group-array reference.
func same_group(other,o:Dictionary)->bool:
	return other.alive and other.m!=null and other.order.get("type")==o.type and is_same(other.order.get("group"),o.get("group"))

func ahead(u,o:Dictionary)->float:
	var m=u.m
	if m.tank==null: return 1.
	var whom:Array=cfg.wait_for.get(m.tank.hull_type,[])
	if whom.is_empty(): return 1.
	var mine:float=m.p.distance_to(o.point)
	var slowest:=INF
	for other in o.group:
		if other==u or not same_group(other,o) or other.m.tank==null: continue
		if not other.m.tank.hull_type in whom: continue
		if other.pos().distance_to(other.order.point)-mine>float(cfg.lead): slowest=minf(slowest,other.m.v.length())
	return 1. if slowest==INF else clampf(slowest*.8/m.top,.3,1.)

# The share of its speed by the pace of the group.
func shared(u,o:Dictionary)->float:
	var m=u.m
	var mine=m.p.distance_to(o.point)
	# Cache average and slowest of the active members of this exact order, not the original roster.
	var pack:Dictionary=o.get("pack",{})
	var all=pack.get(o.type)
	if all==null or all[0]!=sim.clock or all[1]!=turned:
		var sum=0.
		var n=0
		var common:=INF
		for other in o.group:
			if not same_group(other,o): continue
			sum+=other.pos().distance_to(other.order.point)
			common=minf(common,other.m.top)
			n+=1
		all=[sim.clock,turned,sum/n if n else INF,common]
		pack[o.type]=all
	if all[3]>=m.top:return 1.
	return 1. if mine>all[2]+cfg.lag else clampf(float(all[3])/m.top,.3,1.)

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
			# whom it cannot hit from anywhere it leaves alone and drives on
			if siege and o.get("skip")==siege: siege=null
			if engaged and not c.clear and o.get("skip")==foe: engaged=false
			if o.type=="attack_move" and push.on and sim.mode!="bare":
				# whoever cannot shoot from here, or only has a building, lets its own by; whoever is shooting at a tank
				# gives way only out of a tight place, and only to one who has come to a stand behind it
				# a turret that fires is met like a tank: nobody drives past it under its fire just because it is a building
				var fired_at:bool=push.turret and siege!=null and siege.kind=="turret" and siege.progress>=1. and not sim.posts.dumb(siege)
				var shooting:bool=engaged and c.clear or fired_at
				if (engaged or siege or o.fighting) and m.p.distance_to(o.point)>float(push.near) and (not shooting or sim.field.space(m.p)<float(push.narrow)) and corks(u,o,shooting):
					if o.get("through",0.)<=sim.clock: pushed+=1
					o.through=sim.clock+float(push.hold)
				if o.get("through",0.)>sim.clock:
					if o.has("post"):
						arrived_at_post(o)
						go(u,o.point,o.arrive)
					engaged=false
					siege=null
					o.quiet=stance.calm
			if siege and siege.alive and not engaged:
				o.quiet=0.
				if not o.fighting:
					o.fighting=true
					c.committed=false
					m.halt()
				if not close_in(c,u,siege): o.skip=siege
				return
			if engaged and not c.clear and m.p.distance_to(sim.fleet.of[foe].p)<=t.weapon_range*.95:
				o.dark=o.get("dark",0.)+LOOK
				if o.dark>BLIND*2.:
					var it=sim.unit_of(foe)
					if it!=null and seek(c,u,it): return
					o.skip=foe
			elif engaged: o.dark=0.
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
			# While the lost-sight grace is running, route only to the last visible point.
			if not sim.visible_to(u.team,o.target):
				m.slow=1.
				go(u,o.seen,maxf(2.,t.weapon_range*stance.chase_stop))
				m.why="chase"
				return
			if not o.target.combat():
				if not close_in(c,u,o.target): give_up(u)
				return
			var goal=sim.fleet.of.get(o.target.body)
			if goal==null: return
			var d=m.p.distance_to(goal.p)
			var near=d<=t.weapon_range*.95
			var sure=near and c.clear and bends(o,c,fight.body(o.target.body))
			if sure: arrived_at_post(o)
			elif near or o.has("post"):
				if not seek(c,u,o.target): give_up(u)
				return
			if not sure:
				m.slow=1.
				go(u,o.seen,maxf(2.,t.weapon_range*stance.chase_stop))
				m.why="chase"
			else:
				if m.why=="chase":
					m.halt()
					m.why=""
				fight.character(c)

# Somebody of the same order is close behind and still on the way: standing here, this one is in the road.
func corks(u,o:Dictionary,stuck_only:=false)->bool:
	var here:Vector2=u.m.p
	var mine:=here.distance_to(o.point)
	for other in o.group:
		if other==u or not same_group(other,o): continue
		# somebody who has a clear shot from where he is does not need the road
		if other.c==null or (other.c.foe!=null and other.c.clear): continue
		if stuck_only and other.m.v.length()>.5: continue
		var p:Vector2=other.pos()
		if p.distance_to(here)<=float(push.behind) and p.distance_to(o.point)>mine+2.: return true
	return false

# ---------- a place to shoot from ----------
# A clear line is not enough when the barrel does not bend that low. A bump under the tracks is not a reason to drive away.
func bends(o:Dictionary,c,end:Vector3)->bool:
	o.steep=0. if vantage.level(c,end) else o.get("steep",0.)+LOOK
	return o.steep<=BLIND
func arrived_at_post(o:Dictionary):
	for k in ["post","post_for","bad","blind"]: o.erase(k)
# Near the target and no line to it: drives to where there is one (vantage.gd). False: there is no such place.
func seek(c,u,target)->bool:
	var o=u.order
	var m=u.m
	var there:Vector2=target.pos()
	# it has moved on: the old places mean nothing any more
	if o.has("post_for") and o.post_for.distance_to(there)>4.: arrived_at_post(o)
	if o.has("post"):
		if m.p.distance_to(o.post)<=1.5 or (m.arrived and m.p.distance_to(o.post)<4.):
			# it is there: the next look or two have to tell whether the gun reaches
			o.blind=o.get("blind",0.)+LOOK
			if o.blind<=BLIND: return true
			if not o.has("bad"): o.bad=[]
			o.bad.append(o.post)
			o.erase("post")
			if o.bad.size()>4: return false
	if not o.has("post"):
		var q:Vector2=vantage.find(c,target,o.get("bad",[]))
		if not q.is_finite():
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("shooting_position_refused",u.team,"Drill.seek",{"unit":u.id,"target":sim.diagnostic_ref(target),"reason":"vantage_find_no_finite_position"})
			return false
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("shooting_position_selected",u.team,"Drill.seek",{"unit":u.id,"target":sim.diagnostic_ref(target),"position":q})
		o.merge({"post":q,"post_for":there,"blind":0.,"steep":0.},true)
	c.committed=true
	m.slow=1.
	m.face=Vector2.ZERO
	go(u,o.post,1.)
	m.why="chase"
	return true
func give_up(u):
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_end",u.team,"Drill.give_up",{"unit":u.id,"reason":"target_unreachable_or_no_shooting_position","target":sim.diagnostic_ref(u.order.target)})
	sim.note_at=u.order.target.pos()
	sim.note.emit(u.team,"Цель не достать: нет ни дороги к ней, ни места для выстрела")
	u.anchor=u.m.p
	next(u)

# Up to a worker or a building: near enough and with a clear line it stands and fires. False: it will never hit it.
func close_in(c,u,target)->bool:
	var m=u.m
	var fight=sim.fight
	c.committed=true
	m.slow=1.
	m.face=Vector2.ZERO
	var p:Vector2=fight.edge(target,m.p)
	var near=m.p.distance_to(p)<=c.tank.weapon_range*.9
	var sure=near and fight.in_sight(c,target) and (target.building() or bends(u.order,c,fight.aim_point(c,target)))
	if sure: arrived_at_post(u.order)
	elif (near or u.order.has("post")) and target.kind!="tree": return seek(c,u,target)
	if not sure:
		go(u,p+p.direction_to(m.p)*maxf(2.,c.tank.weapon_range*stance.chase_stop),2.)
		m.why="chase"
	elif m.why=="chase" or not m.arrived:
		m.halt()
		m.why=""
	return true

func fleet_has(t)->bool: return sim.fleet.of.has(t)

# A Thunder without orders with somebody so near that its own shell hurts it backs away, as on the order to attack,
# but takes no place farther from its post than it goes for a target (one sent to help: than that leash). Nowhere to
# go: it stays and fires (c.stuck).
func back_out(c,u)->bool:
	c.stuck=false
	var foe=c.foe
	if not (foe and foe.alive and fleet_has(foe) and c.clear): return false
	var leash:float=stance.idle_leash
	if u.order.has("help"): leash=u.order.help.get("leash",float(sim.defend.cfg.leash))
	u.m.slow=1.
	u.m.face=Vector2.ZERO
	if not sim.fight.back_off(c,foe,u.anchor,leash): return false
	c.committed=true
	return true

# Standing: answers back, goes a few steps for a target and returns. Never leaves the post for good.
func guard(c,u):
	if c.tank.turret_type=="thunder" and back_out(c,u): return
	if u.order.has("help") and sim.defend.act(c,u): return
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
