extends RefCounted
# Tanks without orders answer for their own (brief 100, A1). When something of a side is struck and the side sees who
# did it, its tanks that stand about nearby drive to where they can shoot him (the same search as for "attack",
# vantage.gd), and go back to their places when he is dead or lost. As many go as the strength of the strikers asks,
# with something to spare: one long gun does not pull a whole army after it. Any order comes first, "stop" and "hold"
# too. A blow on the headquarters is another matter: it is the whole match, so every tank without orders that stands
# within "hq.radius" of it goes, whatever the strength of the strikers. A long gun that reaches it from beyond "hq.near"
# may be a bait: for it go only as many as it takes. Nobody chases farther than "hq.chase" from the headquarters.
# One rule for the player and the bots. A "part" of the match. Numbers: rts/rules.json, "defend".
const LOOK=.36            # how often a tank looks round (drill.gd)
var sim
var cfg:Dictionary
var on:=false
var calls={}              # [side struck, striker id] -> {"team", "foe", "at": where the blow fell, "time"}
var wait:=0.
var sent:=0               # tanks sent, for the checks
var worst:=0              # the dearest step of its own work, microseconds, for the checks
var gave:={}              # why tanks gave it up -> how many times, for the checks
var squads:={}            # [side, striker id] -> {tank id: true}: those sent for him, the same ones if sent again
# One round of answers, spread over the steps so that a big fight does not make one of them long.
var queue:=[]             # the blows still to be answered
var waiting:={}           # [side, striker id] -> true: is in the queue
var per:=1                # how many of them a step
var seen_now:={}          # [side, striker id] -> does the side see him
var ranks:={}             # side -> [[tank, weight], ...]: its tanks that could ever be asked
var rallied:={}           # side -> true: the call to the headquarters has been given this round
var covered:={}           # [side, striker id] -> true: his blow lay next to one already answered, and was answered with it

func _init(match_):
	sim=match_
	cfg=sim.traits.rule("defend")
	on=cfg.on and sim.mode!="bare"

# Something of a side has been hit by the gun of "by" (a crew of fight.gd).
func struck(u,by):
	if not on or by==null or u.kind in ["drone","tree"]: return
	var foe=sim.unit_of(by.tank)
	if foe==null or not sim.hostile(u.team,foe.team): return
	var key:=[u.team,foe.id]
	# he may shoot at something else the next moment: that he has struck the headquarters is kept for a while
	var home:float=sim.clock if u.kind=="hq" else (calls[key].home if calls.has(key) else -INF)
	calls[key]={"team":u.team,"foe":foe.id,"at":u.pos(),"time":sim.clock,"home":home}

# Has he struck the headquarters just now?
func at_home(q:Dictionary)->bool: return cfg.hq.on and sim.clock-q.home<=2.5 and sim.bases[q.team]!=null

func step(dt:float):
	var t:=Time.get_ticks_usec()
	work(dt)
	worst=maxi(worst,Time.get_ticks_usec()-t)

func work(dt:float):
	if not on: return
	wait-=dt
	if wait<=0. and not calls.is_empty():
		wait=float(cfg.every)
		new_round(dt)
		return          # getting a round ready is a step's worth by itself; the answers begin with the next
	var n:=per
	while n>0 and not queue.is_empty():
		var q=queue.pop_front()
		waiting.erase([q.team,q.foe])
		if answer(q): n-=1

func new_round(dt:float):
	seen_now.clear()
	ranks.clear()
	covered.clear()
	rallied.clear()
	for key in calls.keys():
		var q=calls[key]
		var foe=sim.units.get(q.foe)
		if foe==null or not foe.alive or sim.clock-q.time>float(cfg.quiet):
			calls.erase(key)
			squads.erase(key)
		elif sim.clock-q.time<1.5 and not waiting.has(key):
			queue.append(q)          # those the last round did not get to stay in front
			waiting[key]=true
			rank(q.team)
	# the headquarters does not wait its turn; the others keep theirs (a sort would not keep it)
	queue=queue.filter(at_home)+queue.filter(func(q): return not at_home(q))
	per=clampi(ceili(queue.size()*dt/float(cfg.every)),1,int(cfg.most))

func sees(team:int,f)->bool:
	var key:=[team,f.id]
	if not seen_now.has(key): seen_now[key]=sim.visible_to(team,f)
	return seen_now[key]

func rank(team:int)->Array:
	if not ranks.has(team):
		var list:=[]
		for u in sim.units_of(team):
			if u.alive and u.combat() and u.c!=null and u.body.turret_type!="isida": list.append([u,weight(u)])
		ranks[team]=list
	return ranks[team]

# What a tank weighs in the count: price, levels, health.
func weight(u)->float:
	var t=u.body
	return sim.purses[u.team].tank_price(t.hull_type,t.turret_type)*(1.+.12*(t.hull_mod+t.turret_mod))*(.4+.6*t.hp/t.max_hp)

# False: nothing had to be looked through (the striker is not seen, or a blow next to this one was answered).
func answer(q:Dictionary)->bool:
	var striker=sim.units.get(q.foe)
	if striker==null or not striker.alive: return false      # he fell while the blow stood in the queue
	if at_home(q) and not rallied.has(q.team) and sees(q.team,striker): return rally(q.team)
	if covered.has([q.team,q.foe]): return false
	if sim.clock-q.time>2.5 or not sees(q.team,striker): return false      # nobody drives at what is not seen
	var radius:=float(cfg.radius)
	# the strikers around this blow, and how strong they are together
	var foes={}
	var bodies={}
	var spots:=[q.at]      # where the blows fell that this one answer is for: the radius is counted from any of them
	for p in calls.values():
		if p.team!=q.team: continue
		var apart:float=p.at.distance_to(q.at)
		if apart>radius: continue
		var f=sim.units.get(p.foe)
		if f==null or not f.alive or not sees(q.team,f): continue
		foes[f.id]=f
		bodies[f.body]=true
		if apart<=float(cfg.same):
			covered[[q.team,f.id]]=true
			if not p.at in spots: spots.append(p.at)
	var enemy:=0.
	for f in foes.values(): enemy+=weight(f)
	# who is on them already, and who could be
	var have:=0.
	var count:=0
	var free=[]
	# those sent before still count while they live: who turned back is not replaced by one more, and one more
	var asked={}
	for f in foes.values(): asked.merge(squads.get([q.team,f.id],{}))
	for r in rank(q.team):
		var u=r[0]
		if not u.alive: continue
		var engaged:bool=u.c.clear and u.c.foe!=null and bodies.has(u.c.foe)
		var busy:bool=engaged or u.order.has("help") and foes.has(u.order.help.foe)
		var was:bool=asked.has(u.id)
		if busy or was:
			have+=r[1]
			count+=1
		if busy or u.order.type!="idle" or u.order.has("help") or u.order.get("stay",false): continue
		var here:Vector2=u.pos()
		var d:float=here.distance_to(q.at)
		# the ones asked before go first (they cost nothing new), then the nearest
		var near:=false
		for s in spots:
			if here.distance_to(s)<=radius:
				near=true
				break
		if near: free.append([0 if was else 1,d,u.id,u,r[1]])
	free.sort()
	for r in free:
		var u=r[3]
		var again:bool=r[0]==0
		if not again and have>=enemy*float(cfg.margin) and count>=int(cfg.least): continue
		var nearest=null
		for f in foes.values():
			if nearest==null or u.pos().distance_squared_to(f.pos())<u.pos().distance_squared_to(nearest.pos()): nearest=f
		# too far from its place to be got at without leaving it for good
		if nearest==null or u.anchor.distance_to(nearest.pos())>float(cfg.leash)+u.body.weapon_range*.9: continue
		u.order.help={"foe":nearest.id,"lost":0.,"at":q.at}
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("defense_assigned",u.team,"Defend.answer",{"unit":u.id,"target":nearest.id,"help":u.order.help})
		var key=[q.team,nearest.id]
		if not squads.has(key): squads[key]={}
		squads[key][u.id]=true
		if not again:
			sent+=1
			have+=r[4]
			count+=1
	return true

# Everybody without orders near the headquarters, each at the nearest of those who strike it from near; for the long guns
# beyond them as many as their strength asks, with something to spare.
func rally(team:int)->bool:
	rallied[team]=true
	var home:Vector2=sim.bases[team].at
	var near:=[]
	var far:=[]
	for p in calls.values():
		if p.team!=team or not at_home(p): continue
		covered[[team,p.foe]]=true
		var f=sim.units.get(p.foe)
		if f==null or not f.alive or not sees(team,f): continue
		var d:float=f.pos().distance_to(home)
		if d<=float(cfg.hq.near): near.append(f)
		elif d<=float(cfg.hq.chase): far.append(f)
	var free:=[]
	for r in rank(team):
		var u=r[0]
		if not u.alive or u.order.type!="idle" or u.order.has("help") or u.order.get("stay",false) or u.pos().distance_to(home)>float(cfg.hq.radius): continue
		if u.c.clear and u.c.foe!=null and (near+far).any(func(f): return f.body==u.c.foe): continue
		free.append(r)
	if far:
		var asks:=0.
		for f in far: asks+=weight(f)
		var asked:={}
		for f in far: asked.merge(squads.get([team,f.id],{}))
		var have:=0.
		var count:=0
		for r in rank(team):
			var u=r[0]
			if u.alive and (asked.has(u.id) or u.c.clear and u.c.foe!=null and far.any(func(f): return f.body==u.c.foe)):
				have+=r[1]
				count+=1
		var line:=free.map(func(r): return [0 if asked.has(r[0].id) else 1,r[0].pos().distance_to(closest(r[0],far).pos()),r[0].id,r])
		line.sort()
		for q in line:
			if q[0]==1 and have>=asks*float(cfg.margin) and count>=int(cfg.least): break
			if not call_home(q[3][0],far,home): continue
			free.erase(q[3])
			if q[0]==1:
				have+=q[3][1]
				count+=1
	if near: for r in free: call_home(r[0],near,home)
	return not near.is_empty() or not far.is_empty()

func closest(u,foes:Array):
	var out=null
	for f in foes: if out==null or u.pos().distance_squared_to(f.pos())<u.pos().distance_squared_to(out.pos()): out=f
	return out

func call_home(u,foes:Array,home:Vector2)->bool:
	var foe=closest(u,foes)
	if u.anchor.distance_to(foe.pos())>float(cfg.hq.leash)+u.body.weapon_range*.9: return false
	u.order.help={"foe":foe.id,"lost":0.,"at":home,"leash":float(cfg.hq.leash),"chase":float(cfg.hq.chase)}
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("defense_assigned",u.team,"Defend.call_home",{"unit":u.id,"target":foe.id,"help":u.order.help})
	var key=[u.team,foe.id]
	if not squads.has(key): squads[key]={}
	if not squads[key].has(u.id): sent+=1
	squads[key][u.id]=true
	return true

# One look of a tank that was sent (drill.gd, guard). False: it is done, the ordinary guard takes it home.
func act(c,u)->bool:
	var h:Dictionary=u.order.help
	var leash:float=h.get("leash",float(cfg.leash))
	var m=u.m
	var foe=sim.units.get(h.foe)
	if foe==null or not foe.alive or strayed(h,foe) and sim.visible_to(u.team,foe):
		foe=next_(u,h)
		if foe==null: return done(u,"all dead or gone")
		h.foe=foe.id
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("defense_retarget",u.team,"Defend.act",{"unit":u.id,"target":foe.id,"reason":"prior_target_gone_or_strayed"})
		h.lost=0.
		sim.drill.arrived_at_post(u.order)
	if sim.visible_to(u.team,foe): h.lost=0.
	else: h.lost+=LOOK
	if h.lost>float(cfg.lost): return done(u,"lost")
	if m.p.distance_to(u.anchor)>leash-3.: return done(u,"leash")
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
	if u.order.has("post") and u.order.post.distance_to(u.anchor)>leash: return done(u,"place too far")
	return true

# Away from the headquarters farther than anybody goes after him.
func strayed(h:Dictionary,foe)->bool: return h.has("chase") and foe.pos().distance_to(h.at)>h.chase

# The one he came for is dead: the nearest of the others who struck there.
func next_(u,h:Dictionary):
	var best=null
	for p in calls.values():
		if p.team!=u.team or p.at.distance_to(h.at)>float(cfg.radius): continue
		var f=sim.units.get(p.foe)
		if f==null or not f.alive or not sim.visible_to(u.team,f) or strayed(h,f): continue
		if best==null or u.pos().distance_squared_to(f.pos())<u.pos().distance_squared_to(best.pos()): best=f
	return best

func done(u,why:String)->bool:
	gave[why]=gave.get(why,0)+1
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("defense_ended",u.team,"Defend.done",{"unit":u.id,"reason":why,"help":u.order.get("help")})
	u.order.erase("help")
	sim.drill.arrived_at_post(u.order)
	u.m.why=""
	u.m.halt()
	return false
