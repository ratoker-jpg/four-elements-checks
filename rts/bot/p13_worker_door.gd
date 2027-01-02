extends RefCounted
# Guard only the game bot's worker routes. The door is the actual public map route,
# observed threats are copied from its view, and unseen disappearance is not proof of safety.
const RADIUS=25.
const MEMORY=20.
const CLEAR=8.
const GATHER=28.
var b
var corridor:Array=[]
var remembered:Dictionary={}
var obstruction:Array=[]
var blocked:=false
var clear_since:float=-INF
var next_path:float=-INF
var route_cache:Dictionary={}
var epoch:=0
var group:Dictionary={}
var last_army:=""
var last_worker:Dictionary={}

func _init(bot):b=bot
func note(what:String,data:Array=[]):b.tell("p13_door",[what]+data)
func close():b=null
func foes()->Array:return b.view.seen.filter(func(u):return u.alive and u.combat() and b.sim.visible_to(b.team,u))
func house()->Array:return b.view.done("hq")+b.view.done("outpost")
func near_path(p:Vector2,path:Array,r:float)->bool:return path.any(func(q):return p.distance_to(q)<r)

func make_corridor():
	if not corridor.is_empty() or b.view.now()<next_path:return
	next_path=b.view.now()+10.
	var h=b.view.hq();var rivals=b.view.starts()
	if h==null or not h.alive or rivals.is_empty():return
	var from:Vector2=h.at+h.get_meta("front")*12.
	var path:PackedVector2Array=b.sim.field.route(from,rivals[0].pos)
	var last:=from;var dist:=0.
	for p in path:
		dist+=last.distance_to(p);last=p
		if dist>=60. and dist<=135. and (corridor.is_empty() or p.distance_to(corridor[-1])>=6.):corridor.append(p)

func observe():
	make_corridor()
	if corridor.is_empty():return
	var now:float=b.view.now();var seen=foes();var live={}
	for u in seen:live[u.id]=true;remembered[u.id]={"pos":u.pos(),"time":now}
	for id in remembered.keys():
		var z:Dictionary=remembered[id]
		if not live.has(id) and (now-float(z.time)>MEMORY or b.view.in_sight(z.pos)):remembered.erase(id)
	var near:Array=[]
	for z in remembered.values():
		if near_path(z.pos,corridor,RADIUS):near.append(z.pos)
	if near.size()>=3:
		if not blocked:blocked=true;epoch+=1;route_cache.clear();note("closed",[near.size(),near,corridor[0],corridor[-1]])
		obstruction=near.duplicate();clear_since=-INF
	elif blocked:
		# Retain the last blocked cells until the bot itself can see them clear.
		if obstruction.all(func(p):return b.view.in_sight(p)) and not seen.any(func(u):return near_path(u.pos(),obstruction,RADIUS)):
			if clear_since==-INF:clear_since=now
			if now-clear_since>=CLEAR:
				blocked=false;epoch+=1;route_cache.clear();obstruction.clear();group.clear();last_army="";note("reopened_visible",[now])
		else:clear_since=-INF
	if blocked:evacuate()

func path_points(from:Vector2,to:Vector2)->PackedVector2Array:
	var key=[Vector2i((from/4.).round()),Vector2i((to/4.).round())];var now:float=b.view.now()
	if route_cache.has(key) and now-float(route_cache[key][0])<2.:return route_cache[key][1]
	if route_cache.size()>128:route_cache.clear()
	var path:PackedVector2Array=b.sim.field.route(from,to)
	if path.is_empty() or path[-1].distance_to(to)>10.:path=PackedVector2Array()
	route_cache[key]=[now,path];return path

static func path_clear(path:PackedVector2Array,from:Vector2,hazards:Array)->bool:
	if path.is_empty():return false
	for danger in hazards:
		var initial:float=from.distance_to(danger)
		if initial<RADIUS:
			# A worker already in danger may leave without driving deeper into it.
			if path[-1].distance_to(danger)<initial+4.:return false
			for p in path:
				if p.distance_to(danger)<initial-3.:return false
		else:
			for p in path:
				if p.distance_to(danger)<RADIUS:return false
	return true

func permitted_position(u,point:Vector2)->bool:
	if not blocked or not point.is_finite():return true
	if point.distance_to(u.pos())<4.:return true
	var hazards=obstruction.duplicate()
	for z in remembered.values():
		if near_path(z.pos,corridor,RADIUS):hazards.append(z.pos)
	return path_clear(path_points(u.pos(),point),u.pos(),hazards)

func permitted_deposit(u,d)->bool:
	if not blocked or d==null:return true
	var aim:Vector2=d.at+d.at.direction_to(u.pos())*(float(d.r)+3.)
	var ok=permitted_position(u,aim)
	if not ok and b.view.now()-float(last_worker.get(u.id,-INF))>10.:
		last_worker[u.id]=b.view.now();note("blocked_ore",[u.id,d.at])
	return ok

func command_units(units:Array,o:Dictionary)->Array:
	if not blocked or b.clear.mine:return units
	var kind:String=o.get("type","")
	if not kind in ["move","gather","build"]:return units
	var dest=o.get("point")
	if kind=="build":dest=o.target.at if o.has("target") else b.sim.works.build.centre(o.cell)
	if dest==null:return units # implicit ore choice has its own guard
	return units.filter(func(u):
		if not u.worker():return true
		if kind=="gather":
			var d=b.sim.works.deposits.at(dest)
			if d!=null:return permitted_deposit(u,d)
		return permitted_position(u,dest))

func evacuate():
	if not b.may():return
	for u in b.view.of("harvester")+b.view.of("builder"):
		if b.clear.held.has(u.id):continue
		var target=null;var unsafe=false
		if u.kind=="harvester":
			if u.job.state in ["flee","home","turn","line","dump","leave"]:continue # preserve native cargo/flee, guarded dock separately
			var d=u.job.get("dep") if u.job.get("dep")!=null else u.order.get("dep")
			if d!=null and u.order.type=="gather" and not permitted_deposit(u,d):target=d.at;unsafe=true
		elif u.order.type=="build":target=u.order.get("point",u.order.target.at if u.order.get("target")!=null else null)
		if target==null and u.order.type=="move":target=u.order.get("point")
		if target==null or (not unsafe and permitted_position(u,target)):continue
		var best=Vector2.INF;var gap:=INF
		for h in house():
			var p:Vector2=b.sim.field.settle(h.at+h.get_meta("front")*9.,2.)
			if u.pos().distance_to(p)<gap and permitted_position(u,p):best=p;gap=u.pos().distance_to(p)
		if best.is_finite():
			# If safely inside, stop locally so native automatic/guarded P1 may choose inside ore.
			var order={"type":"stop"} if gap<12. else {"type":"move","point":best}
			if not b.order([u],order).done.is_empty():note("evacuated",[u.id,u.kind,target,best]);return

func army_step(w)->bool:
	if not blocked or not w.state in ["hold","back"] or corridor.is_empty():return false
	# Immediate danger at own base and native final/finish take priority over the door.
	var enemies=foes()
	if enemies.any(func(u):return house().any(func(h):return h.at.distance_to(u.pos())<25.)):return false
	if w.starved():return false
	var h=b.view.hq()
	if h==null:return false
	# The inner edge of the last observed obstruction, not a distant HQ rally.
	# A grouped hold here can see the door open without sending workers into fog.
	var inner:Vector2=corridor[0].move_toward(h.at,20.)
	for c in corridor:
		if near_path(c,obstruction,RADIUS+5.):break
		inner=c
	var point:Vector2=b.sim.field.settle(inner,3.)
	var eligible=w.tanks();var at=eligible.filter(func(u):return u.pos().distance_to(point)<GATHER)
	var defenders=enemies.filter(func(u):return near_path(u.pos(),obstruction,RADIUS))
	if not group.is_empty():
		var live=eligible.filter(func(u):return group.has(u.id))
		if not live.is_empty() and (defenders.is_empty() or w.power(live)>=w.power(defenders)*.9):return true
		group.clear();last_army="" # genuine lost local strength, regroup below
	if defenders.size()>0 and at.size()>=5 and w.power(at)>=w.power(defenders)*1.25:
		var target:Vector2=defenders[0].pos()
		if w.drive(at,"attack_move",target):
			for u in at:group[u.id]=true
			note("army_group",[at.size(),w.power(at),w.power(defenders),target]);return true
	var go=eligible.filter(func(u):return (u.pos().distance_to(point)>12. or u.order.type=="attack_move") and not (u.order.type=="move" and u.order.get("click",u.order.get("point",Vector2.INF)).distance_to(point)<10.))
	if not go.is_empty():w.drive(go,"move",point,true)
	if last_army!="hold":last_army="hold";note("army_hold",[at.size(),eligible.size(),w.power(at),w.power(defenders),point])
	return true
