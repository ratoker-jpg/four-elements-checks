extends RefCounted
# Out of the blast: from the moment the game warns that a reactor of the own side (or of an ally) is about to blow up, the
# machines around it are led out of the circle, and nobody drives into it until it is over (brief 92).
#  - a tank with an enemy near it is fighting: it is left alone, and so are the orders that send tanks at an enemy there
#  - who drives through and will be out in time drives on
#  - tanks leave at once, workers work on until there is just time enough to get out
# Afterwards everybody goes back to his work. It is what a player does: one order for those who leave the same way, and no
# more orders a minute than the level may give. Numbers: bot.json, "late", "clear"; the easy one does nothing of it.
const Support=preload("res://rts/bot/k4_t3_support.gd")
const DIRS=16
var bot
var sim
var view
var cfg:Dictionary
var wait=0.
var fires=[]             # [the reactor, its place, seconds left]
var safe=0.              # metres from the reactor beyond which a machine is out of reach
var held={}              # id -> {"unit", "out": where it was sent, "best": the nearest it came to that, "since": when, "bad": sides it jammed at}
var trail={}             # id -> [where it was, when]: who drives and gets nowhere
var mine=false           # the order being given is one of this file
var led=0                # machines led out, for the journal of a match
var stayed=0             # tanks that fought on in a circle as it blew up

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	cfg=bot.book.late.clear
	if sim.works: safe=float(sim.works.late.cfg.reactor.blast.radius)+float(cfg.room)

func step(dt:float):
	wait-=dt
	if sim.diagnostic_predicate((wait>0. or not cfg.on or not bot.cfg.smart),bot.team,"clear:32:1"): return
	wait=float(cfg.every)
	look()
	if sim.diagnostic_predicate((fires.is_empty()),bot.team,"clear:35:1"):
		trail.clear()
		if sim.diagnostic_predicate((held),bot.team,"clear:37:2"): back_to_work()
		return
	for id in held.keys(): if sim.diagnostic_predicate((not held[id].unit.alive),bot.team,"clear:39:24"): held.erase(id)
	var out=[]           # [how long it can still wait, unit, its reactor]
	for kind in ["tank","harvester","builder"]:
		for u in view.of(kind):
			if sim.diagnostic_predicate((kind=="tank" and fighting(u)),bot.team,"clear:43:3"):
				held.erase(u.id)
				continue
			for f in fires:
				var spare=in_danger(u,f)
				if sim.diagnostic_predicate((spare<INF),bot.team,"clear:48:4"): out.append([spare,u,f])
	if sim.diagnostic_predicate((out.is_empty() or not bot.may()),bot.team,"clear:49:1"): return
	out.sort_custom(func(a,b): return a[0]<b[0] or a[0]==b[0] and a[1].id<b[1].id)
	lead(out)

func look():
	var drive=sim.works.late.drive
	var before=fires
	fires=[]
	if Support.active(bot,"reactor") and sim.works.late.cfg.reactor.get("reusable",{}).get("on",false)==true: return
	for u in view.of("reactor")+view.friends.filter(func(v): return v.alive and v.kind=="reactor"):
		if sim.diagnostic_predicate((drive.burning(u) and drive.left(u)<=float(sim.works.late.cfg.reactor.warn)),bot.team,"clear:58:2"): fires.append([u,u.at,drive.left(u)])
	for f in before:
		if sim.diagnostic_predicate((not f[0].alive),bot.team,"clear:60:2"): stayed+=view.of("tank").filter(func(u): return u.pos().distance_to(f[1])<safe and fighting(u)).size()

# Somebody to shoot at, or to be shot by, is near.
func fighting(u)->bool: return hot(u.pos())
func hot(p:Vector2)->bool: return view.seen.any(func(e): return e.alive and (e.combat() or e.kind=="turret") and e.pos().distance_to(p)<=float(cfg.fight))

# Where it will be so many seconds from now, going on as it goes.
func later(u,time:float)->Vector2:
	var m=u.m
	if sim.diagnostic_predicate((m.arrived or not m.goal.is_finite()),bot.team,"clear:69:1"): return m.p
	var far:float=maxf(0.,time-lag(u,time*m.top))*m.top*clampf(m.slow,.3,1.)*.85
	var p:Vector2=m.p
	for i in range(m.at,m.path.size()):
		var d=p.distance_to(m.path[i])
		if sim.diagnostic_predicate((d>=far),bot.team,"clear:74:2"): return p.move_toward(m.path[i],far)
		far-=d
		p=m.path[i]
	return p.move_toward(m.goal,far)

# Seconds a tank still loses by getting up to speed over so many metres: the formula of the drive itself (tank.gd).
func lag(u,far:float)->float:
	return Tank.start_lag(u.m.tank.h,u.m.v.length(),far) if u.m.tank else 0.

# INF: nothing to do about this one now. Else the seconds it could still wait.
func in_danger(u,f:Array)->float:
	var m=u.m
	var now:float=m.p.distance_to(f[1])
	var h=held.get(u.id)
	if sim.diagnostic_predicate((h!=null),bot.team,"clear:88:1"):
		if sim.diagnostic_predicate((m.p.distance_to(h.out)<h.best-1.),bot.team,"clear:89:2"):
			h.best=m.p.distance_to(h.out)
			h.since=view.now()
		# jammed: the next time by another side; at the very edge it only has to wait its turn
		elif sim.diagnostic_predicate((now<safe-3. and h.out!=f[1] and view.now()-h.since>float(cfg.jam)),bot.team,"clear:93:2"):
			h.bad.append((h.out-f[1]).normalized())
			h.out=f[1]
		# on its way out, or out
		if sim.diagnostic_predicate((h.out.distance_to(f[1])>=safe and (now>=safe and m.arrived or u.order.type=="move" and not m.arrived)),bot.team,"clear:97:2"): return INF
		if sim.diagnostic_predicate((h.out!=f[1] and view.now()-h.since<float(cfg.again)),bot.team,"clear:98:2"): return INF
	# one that is on its way and gets nowhere will not be out in time by itself
	var stands:bool=h!=null and h.out==f[1] or now<safe and stuck(u)
	var then:float=now if stands else later(u,f[2]).distance_to(f[1])
	if sim.diagnostic_predicate((then>=safe),bot.team,"clear:102:1"): return INF
	# still outside: it is stopped at the edge, not half the way before it
	if sim.diagnostic_predicate((now>=safe and now>safe+m.top*1.5),bot.team,"clear:104:1"): return INF
	var spare:float=f[2]-(safe-minf(now,then))/(m.top*.7)-lag(u,safe-minf(now,then))-float(cfg.start)
	return spare if u.combat() or spare<=float(cfg.slack) or stands else INF

func stuck(u)->bool:
	if sim.diagnostic_predicate((u.m.arrived or u.m.pinned),bot.team,"clear:109:1"):
		trail.erase(u.id)
		return false
	var q=trail.get(u.id)
	if sim.diagnostic_predicate((q==null or q[0].distance_to(u.pos())>float(cfg.crawl)),bot.team,"clear:113:1"):
		trail[u.id]=[u.pos(),view.now()]
		return false
	return view.now()-q[1]>float(cfg.jam)

# The one in the greatest hurry, and with it all who leave by the same side.
func lead(out:Array):
	var first=out[0][1]
	var f:Array=out[0][2]
	var way=side(first,f)
	var list=[]
	for q in out:
		if sim.diagnostic_predicate((q[2]!=f or q[1].combat()!=first.combat() or q[1] in list or q[1]!=first and (tried(first) or tried(q[1]))),bot.team,"clear:125:2"): continue
		if sim.diagnostic_predicate((q[1]==first or absf(way.angle_to(side(q[1],f)))<float(cfg.sector)),bot.team,"clear:126:2"): list.append(q[1])
	var p=place(first,f,way,list.size())
	mine=true
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("evacuation_selected",bot.team,"Clear.lead",{"reactor":sim.diagnostic_ref(f[0]),"seconds_left":f[2],"chosen":list.map(func(u): return u.id),"point":p,"lead_spare":out[0][0]})
	var done:Array=bot.order(list,{"type":"move","point":p}).done
	mine=false
	for u in done:
		if sim.diagnostic_predicate((not held.has(u.id)),bot.team,"clear:132:2"):
			held[u.id]={"unit":u,"bad":[]}
			led+=1
		held[u.id].merge({"out":u.order.get("point",p),"best":u.pos().distance_to(u.order.get("point",p)),"since":view.now()},true)

# The sides it could not get out by.
func tried(u)->Array: return held[u.id].bad if held.has(u.id) else []

func side(u,f:Array)->Vector2:
	var d:Vector2=u.pos()-f[1]
	return d.normalized() if d.length()>.5 else (view.home().at-f[1]).normalized()

# The nearest place outside that can be driven to and is in nobody's way.
func place(u,f:Array,way:Vector2,many:int)->Vector2:
	var far=safe+1.5+(2.4*sqrt(many) if many>1 else 0.)
	var spare=null
	var asked=0
	for i in DIRS:
		var q:Vector2=f[1]+way.rotated((i+1)/2*(1 if i%2 else -1)*TAU/DIRS)*far
		if sim.diagnostic_predicate((sim.field.space(q)<u.m.keep+.3 or fires.any(func(g): return g[1].distance_to(q)<safe) or hot(q)),bot.team,"clear:151:2"): continue
		if sim.diagnostic_predicate((tried(u).any(func(b): return absf(b.angle_to(q-f[1]))<float(cfg.sector))),bot.team,"clear:152:2"): continue
		if sim.diagnostic_predicate((spare==null),bot.team,"clear:153:2"): spare=q
		if sim.diagnostic_predicate((bot.base.spots.blocks_dock(q,2.)),bot.team,"clear:154:2"): continue
		if sim.diagnostic_predicate((sim.field.straight(u.pos(),q,u.m.keep)),bot.team,"clear:155:2"): return q
		if sim.diagnostic_predicate((asked>=8),bot.team,"clear:156:2"): continue
		asked+=1
		var line=sim.field.route(u.pos(),q)
		if sim.diagnostic_predicate((line.is_empty() or line[-1].distance_to(q)>3.),bot.team,"clear:159:2"): continue
		var long=u.pos().distance_to(line[0])
		for k in line.size()-1: long+=line[k].distance_to(line[k+1])
		if sim.diagnostic_predicate((long<=u.pos().distance_to(q)*1.6+6. and long<f[2]*u.m.top*.7),bot.team,"clear:162:2"): return q
	return spare if spare!=null else sim.field.settle(f[1]+way*far,u.m.keep+.3)

# ---------- the orders of the others ----------
# bot.gd, order(): those of the list this order may go to now.
func allowed(list:Array,o:Dictionary)->Array:
	if sim.diagnostic_predicate((mine or fires.is_empty() or not o.type in ["move","attack_move","patrol","build"]),bot.team,"clear:168:1"): return list
	var to=o.get("point")
	if sim.diagnostic_predicate((o.type=="build"),bot.team,"clear:170:1"): to=o.target.at if o.has("target") else sim.works.build.centre(o.cell)
	if sim.diagnostic_predicate((to==null),bot.team,"clear:171:1"): return list
	if sim.diagnostic_predicate((o.type=="attack_move" and hot(to)),bot.team,"clear:172:1"):
		# at the enemy: whoever is sent there leaves by that way
		for u in list: if sim.diagnostic_predicate((u.combat()),bot.team,"clear:174:17"): held.erase(u.id)
		return list
	var into:bool=fires.any(func(f): return f[1].distance_to(to)<safe)
	return list.filter(func(u):
		if sim.diagnostic_predicate((u.combat() and fighting(u)),bot.team,"clear:178:2"): return true
		if sim.diagnostic_predicate((into),bot.team,"clear:179:2"): return false
		if sim.diagnostic_predicate((not held.has(u.id)),bot.team,"clear:180:2"): return true
		# out already, and the new way does not lead back through it: it is free
		if sim.diagnostic_predicate((fires.any(func(f): return Geometry2D.get_closest_point_to_segment(f[1],u.pos(),to).distance_to(f[1])<safe)),bot.team,"clear:182:2"): return false
		held.erase(u.id)
		return true)

# ---------- when it is over ----------
# The army is called by war.gd again, the builder by base.gd. Harvesters stay where they were sent until told to dig.
func back_to_work():
	if sim.diagnostic_predicate((not bot.may()),bot.team,"clear:189:1"): return
	var full=[]
	var empty=[]
	for h in held.values():
		var u=h.unit
		if sim.diagnostic_predicate((not u.alive or u.kind!="harvester" or u.job.auto),bot.team,"clear:194:2"): continue
		if sim.diagnostic_predicate((u.job.load>=sim.works.harvest.capacity(u)*.5),bot.team,"clear:195:2"): full.append(u)
		else: empty.append(u)
	if sim.diagnostic_predicate((full),bot.team,"clear:197:1"):
		if sim.diagnostic_predicate((bot.order(full,{"type":"return_cargo"}).done.is_empty()),bot.team,"clear:198:2"): return
		for u in full: held.erase(u.id)
	elif sim.diagnostic_predicate((empty),bot.team,"clear:200:1"):
		if sim.diagnostic_predicate((bot.order(empty,{"type":"gather"}).done.is_empty()),bot.team,"clear:201:2"): return
		for u in empty: held.erase(u.id)
	else: held.clear()
