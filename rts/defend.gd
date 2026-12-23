extends RefCounted
# Tanks without orders answer for their own (brief 100, A1). When something of a side is struck and the side sees who
# did it, its tanks that stand about nearby drive to where they can shoot him (the same search as for "attack",
# vantage.gd), and go back to their places when he is dead or lost. As many go as the strength of the strikers asks,
# with something to spare: one long gun does not pull a whole army after it. Any order comes first, "stop" and "hold"
# too. One rule for the player and the bots. A "part" of the match. Numbers: rts/rules.json, "defend".
const LOOK=.36            # how often a tank looks round (drill.gd)
var sim
var cfg:Dictionary
var on:=false
var calls={}              # [side struck, striker id] -> {"team", "foe", "at": where the blow fell, "time"}
var wait:=0.
var sent:=0               # tanks sent, for the checks
var gave:={}              # why tanks gave it up -> how many times, for the checks
var squads:={}            # [side, striker id] -> {tank id: true}: those sent for him, the same ones if sent again

func _init(match_):
	sim=match_
	cfg=sim.traits.rule("defend")
	on=cfg.on and sim.mode!="bare"

# Something of a side has been hit by the gun of "by" (a crew of fight.gd).
func struck(u,by):
	if not on or by==null or u.kind in ["drone","tree"]: return
	var foe=sim.unit_of(by.tank)
	if foe==null or not sim.hostile(u.team,foe.team): return
	calls[[u.team,foe.id]]={"team":u.team,"foe":foe.id,"at":u.pos(),"time":sim.clock}

func step(dt:float):
	if not on or calls.is_empty(): return
	wait-=dt
	if wait>0.: return
	wait=float(cfg.every)
	var fresh=[]
	for key in calls.keys():
		var q=calls[key]
		var foe=sim.units.get(q.foe)
		if foe==null or not foe.alive or sim.clock-q.time>float(cfg.quiet):
			calls.erase(key)
			squads.erase(key)
		elif sim.clock-q.time<1.5 and sim.visible_to(q.team,foe): fresh.append(q)      # nobody drives at what is not seen
	for q in fresh: answer(q)

# What a tank weighs in the count: price, levels, health.
func weight(u)->float:
	var t=u.body
	return sim.purses[u.team].tank_price(t.hull_type,t.turret_type)*(1.+.12*(t.hull_mod+t.turret_mod))*(.4+.6*t.hp/t.max_hp)

func answer(q:Dictionary):
	var radius:=float(cfg.radius)
	# the strikers around this blow, and how strong they are together
	var foes={}
	for p in calls.values():
		if p.team!=q.team or p.at.distance_to(q.at)>radius: continue
		var f=sim.units.get(p.foe)
		if f!=null and f.alive and sim.visible_to(q.team,f): foes[f.id]=f
	var enemy:=0.
	for f in foes.values(): enemy+=weight(f)
	# who is on them already, and who could be
	var have:=0.
	var count:=0
	var free=[]
	# those sent before still count while they live: who turned back is not replaced by one more, and one more
	var asked={}
	for f in foes.values(): asked.merge(squads.get([q.team,f.id],{}))
	for u in sim.units_of(q.team):
		if not u.alive or not u.combat() or u.c==null or u.body.turret_type=="isida": continue
		var engaged:bool=u.c.clear and u.c.foe!=null and foes.values().any(func(f): return f.body==u.c.foe)
		var busy:bool=engaged or u.order.has("help") and foes.has(u.order.help.foe)
		var idle:bool=u.order.type=="idle" and not u.order.has("help") and not u.order.get("stay",false)
		if busy or asked.has(u.id):
			have+=weight(u)
			count+=1
		if not busy and idle and u.pos().distance_to(q.at)<=radius: free.append(u)
	free.sort_custom(func(a,b):
		var x=a.pos().distance_squared_to(q.at)
		var y=b.pos().distance_squared_to(q.at)
		return x<y or (x==y and a.id<b.id))
	# the ones asked before go first and cost nothing new
	free.sort_custom(func(a,b): return asked.has(a.id) and not asked.has(b.id))
	for u in free:
		var again:bool=asked.has(u.id)
		if not again and have>=enemy*float(cfg.margin) and count>=int(cfg.least): continue
		var nearest=null
		for f in foes.values():
			if nearest==null or u.pos().distance_squared_to(f.pos())<u.pos().distance_squared_to(nearest.pos()): nearest=f
		# too far from its place to be got at without leaving it for good
		if nearest==null or u.anchor.distance_to(nearest.pos())>float(cfg.leash)+u.body.weapon_range*.9: continue
		u.order.help={"foe":nearest.id,"lost":0.,"at":q.at}
		var key=[q.team,nearest.id]
		if not squads.has(key): squads[key]={}
		squads[key][u.id]=true
		if not again:
			sent+=1
			have+=weight(u)
			count+=1

# One look of a tank that was sent (drill.gd, guard). False: it is done, the ordinary guard takes it home.
func act(c,u)->bool:
	var h:Dictionary=u.order.help
	var m=u.m
	var foe=sim.units.get(h.foe)
	if foe==null or not foe.alive:
		foe=next_(u,h)
		if foe==null: return done(u,"all dead")
		h.foe=foe.id
		h.lost=0.
		sim.drill.arrived_at_post(u.order)
	if sim.visible_to(u.team,foe): h.lost=0.
	else: h.lost+=LOOK
	if h.lost>float(cfg.lost): return done(u,"lost")
	if m.p.distance_to(u.anchor)>float(cfg.leash)-3.: return done(u,"leash")
	c.committed=true
	m.slow=1.
	m.face=Vector2.ZERO
	# anybody it can hit from where it stands: it stands and shoots
	var at=c.foe
	var shoots:bool=at!=null and at.alive and c.clear and sim.fleet.of.has(at) and m.p.distance_to(sim.fleet.of[at].p)<=c.tank.weapon_range*.95
	# the one it came for, though the gun has another in mind for this look
	if not shoots: shoots=h.lost==0. and m.p.distance_to(foe.pos())<=c.tank.weapon_range*.9 and sim.fight.in_sight(c,foe)
	if shoots:
		if not m.arrived: m.halt()
		return true
	if not calls.has([u.team,h.foe]): return done(u,"quiet")      # he has stopped and cannot be hit from here
	if h.lost>0.: return true
	if not sim.drill.seek(c,u,foe): return done(u,"no place")
	if u.order.has("post") and u.order.post.distance_to(u.anchor)>float(cfg.leash): return done(u,"place too far")
	return true

# The one he came for is dead: the nearest of the others who struck there.
func next_(u,h:Dictionary):
	var best=null
	for p in calls.values():
		if p.team!=u.team or p.at.distance_to(h.at)>float(cfg.radius): continue
		var f=sim.units.get(p.foe)
		if f==null or not f.alive or not sim.visible_to(u.team,f): continue
		if best==null or u.pos().distance_squared_to(f.pos())<u.pos().distance_squared_to(best.pos()): best=f
	return best

func done(u,why:String)->bool:
	gave[why]=gave.get(why,0)+1
	u.order.erase("help")
	sim.drill.arrived_at_post(u.order)
	u.m.why=""
	u.m.halt()
	return false
