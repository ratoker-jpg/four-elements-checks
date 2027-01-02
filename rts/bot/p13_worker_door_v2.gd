extends RefCounted
# Game-only guard for remote ore. No builder, construction, move, or cargo order can be vetoed here.
const RADIUS=25.
const MEMORY=20.
const CLEAR=8.
const BREAK_AFTER=90.
const GROUP_RECHECK=45.
var b
var corridor:Array=[]
var remembered:Dictionary={}
var obstruction:Array=[]
var stock_memory:Dictionary={}
var blocked:=false
var blocked_at:=-INF
var clear_since:=-INF
var clear_seen:Dictionary={} # actual, recent clear observations of the copied obstruction points
var next_path:=-INF
var route_cache:Dictionary={}
var last_worker:Dictionary={}
var returning:Dictionary={}
var group:Dictionary={}
var group_at:=-INF
var group_point:=Vector2(INF,INF)
var last_decision:=""

func _init(bot):b=bot
func close():b=null
func note(what:String,data:Array=[]):b.tell("p13_door_v2",[what]+data)
func foes()->Array:return b.view.seen.filter(func(u):return u.alive and u.combat() and b.sim.visible_to(b.team,u))
func turrets()->Array:return b.view.seen.filter(func(u):return u.alive and u.kind=="turret" and b.sim.visible_to(b.team,u) and u.progress>=1.)
func houses()->Array:return b.view.done("hq")+b.view.done("outpost")
func near_path(p:Vector2,path:Array,r:float)->bool:return path.any(func(q):return p.distance_to(q)<r)

func local_position(p:Vector2)->bool:
	return houses().any(func(h):return h.at.distance_to(p)<(60. if h.kind=="hq" else 26.))
func local_deposit(d)->bool:
	if b.view.done("outpost").any(func(h):return h.at.distance_to(d.at)<26.):return true
	var h=b.view.hq()
	if h==null or not h.alive:return false
	if d.get("stock_group","")=="home" and int(d.get("stock_team",b.team))==b.team:return true
	var dist:float=h.at.distance_to(d.at)
	return dist<60. and not b.view.starts().any(func(s):return s.pos.distance_to(d.at)<dist)
func local_raw()->float:
	var sum:=0.
	for d in b.sim.works.deposits.list:
		if not local_deposit(d):continue
		if d.endless:return INF
		if b.view.in_sight(d.at):stock_memory[d.at]=float(d.left)
		sum+=float(stock_memory.get(d.at,d.full)) # only visible memory or public starting stock
	return sum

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
	# Remember local stock before it can move out of sight, even before a closure.
	local_raw()
	for u in seen:live[u.id]=true;remembered[u.id]={"pos":u.pos(),"time":now}
	for id in remembered.keys():
		var z:Dictionary=remembered[id]
		if not live.has(id) and (now-float(z.time)>MEMORY or b.view.in_sight(z.pos)):remembered.erase(id)
	var near:Array=[]
	for z in remembered.values():
		if near_path(z.pos,corridor,RADIUS):near.append(z.pos)
	if near.size()>=3:
		if not blocked:
			blocked=true;blocked_at=now;route_cache.clear();last_decision="";note("closed",[near.size(),now,corridor[0],corridor[-1]])
		obstruction=near.duplicate();clear_since=-INF;clear_seen.clear()
	elif blocked:
		# Disappearing into fog is not clearance. Every copied cell has to be actually seen clear
		# during the last MEMORY seconds; a moving group need not see all cells in the same frame.
		var threats=seen+turrets()
		if threats.any(func(u):return near_path(u.pos(),corridor,RADIUS) or near_path(u.pos(),obstruction,RADIUS)):
			clear_since=-INF;clear_seen.clear()
		else:
			for point in obstruction:
				if b.view.in_sight(point):clear_seen[point]=now
			var verified:bool=obstruction.all(func(point):return now-float(clear_seen.get(point,-INF))<=MEMORY)
			if verified:
				if clear_since==-INF:clear_since=now
				if now-clear_since>=CLEAR:
					blocked=false;route_cache.clear();obstruction.clear();clear_seen.clear();group.clear();last_decision="";note("reopened_visible",[now,now-blocked_at,MEMORY,CLEAR])
			else:clear_since=-INF
	resume_workers()
	if blocked:evacuate_remote_harvester()

func path_points(from:Vector2,to:Vector2)->PackedVector2Array:
	var key=[Vector2i((from/4.).round()),Vector2i((to/4.).round())];var now:float=b.view.now()
	if route_cache.has(key) and now-float(route_cache[key][0])<2.:return route_cache[key][1]
	if route_cache.size()>128:route_cache.clear()
	var path:PackedVector2Array=b.sim.field.route(from,to)
	if path.is_empty() or path[-1].distance_to(to)>10.:path=PackedVector2Array()
	route_cache[key]=[now,path];return path
func hazards()->Array:
	var out=obstruction.duplicate()
	for z in remembered.values():
		if near_path(z.pos,corridor,RADIUS):out.append(z.pos)
	for u in turrets():
		if near_path(u.at,corridor,RADIUS):out.append(u.at)
	return out
static func path_clear(path:PackedVector2Array,from:Vector2,hazards_:Array)->bool:
	if path.is_empty():return false
	for danger in hazards_:
		var initial:float=from.distance_to(danger)
		if initial<RADIUS:
			if path[-1].distance_to(danger)<initial+4.:return false
			for p in path:
				if p.distance_to(danger)<initial-3.:return false
		else:
			for p in path:
				if p.distance_to(danger)<RADIUS:return false
	return true
func permitted_deposit(u,d)->bool:
	if not blocked or d==null or u.kind!="harvester" or local_deposit(d):return true
	var aim:Vector2=d.at+d.at.direction_to(u.pos())*(float(d.r)+3.)
	var ok=path_clear(path_points(u.pos(),aim),u.pos(),hazards())
	if not ok and b.view.now()-float(last_worker.get(u.id,-INF))>10.:
		last_worker[u.id]=b.view.now();note("blocked_remote_ore",[u.id,d.at])
	return ok

func gather_units(units:Array,o:Dictionary)->Array:
	# No path lookup whatsoever for builders or for any non-gather command, including return_cargo.
	if not blocked or b.clear.mine or o.get("type","")!="gather" or not o.has("point"):return units
	# Match a public deposit footprint without asking whether its hidden live node is depleted.
	var d=null
	for q in b.sim.works.deposits.list:
		if q.at.distance_to(o.point)<q.r+1.:d=q;break
	if d==null:return units
	return units.filter(func(u):return u.kind!="harvester" or permitted_deposit(u,d))
func resume_workers():
	for id in returning.keys():
		var unit=null
		for u in b.view.of("harvester"):
			if u.id==id:unit=u;break
		if unit==null or unit.order.type=="gather":returning.erase(id);continue
		if unit.order.type!="idle":continue # native return movement / later orders have priority
		if b.clear.held.has(id) or (blocked and local_raw()<=.01):continue
		if not b.may():return
		if not b.order([unit],{"type":"gather"}).done.is_empty():returning.erase(id);note("worker_resumed",[id,blocked]);return
func evacuate_remote_harvester():
	if not b.may():return
	var risk=hazards()
	for u in b.view.of("harvester"):
		if b.clear.held.has(u.id) or u.order.type!="gather" or u.job.state in ["flee","home","turn","line","dump","leave"]:continue
		var d=u.job.get("dep") if u.job.get("dep")!=null else u.order.get("dep")
		if d==null or permitted_deposit(u,d):continue
		var order:Dictionary={}
		var back:=Vector2(INF,INF)
		if u.job.load>.01:order={"type":"return_cargo"} # delivery is never blocked by our guard
		elif local_position(u.pos()):order={"type":"gather"} # native automatic choice can find local ore, otherwise wait and retry
		else:
			var gap:=INF
			for h in houses():
				var front:Vector2=h.get_meta("front") if h.kind=="hq" else b.sim.works.build.front(h.job.yaw)
				var p:Vector2=b.sim.field.settle(h.at+front*9.,2.)
				if u.pos().distance_to(p)<gap and path_clear(path_points(u.pos(),p),u.pos(),risk):back=p;gap=u.pos().distance_to(p)
			if back.is_finite():order={"type":"move","point":back}
		if order.is_empty():continue # never blindly send a worker through a known unsafe route
		if not b.order([u],order).done.is_empty():
			if order.type=="move":returning[u.id]=true
			note("remote_gather_redirected",[u.id,d.at,order.type,back]);return

func army_step(w)->bool:
	if not blocked or corridor.is_empty() or not w.state in ["hold","back"]:return false
	var seen=foes()
	if seen.any(func(u):return houses().any(func(h):return h.at.distance_to(u.pos())<25.)):return false # ordinary home defence first
	var now:float=b.view.now()
	if now-blocked_at<BREAK_AFTER:return false # no perpetual pre-90s army hold; native plans continue
	var eligible=w.tanks().filter(func(u):return not b.clear.held.has(u.id))
	var outside=seen.filter(func(u):return near_path(u.pos(),corridor,RADIUS) or near_path(u.pos(),obstruction,RADIUS))
	var raw:float=local_raw();var low:bool=raw<=maxf(320.,160.*b.view.of("harvester").size())
	var mine:float=w.power(eligible);var theirs:float=w.power(outside)
	var equal_visible:bool=not outside.is_empty() and mine>=theirs # no inferred zero army through the fog
	# While an actually accepted grouped game order is still underway, ordinary dispatch must not tug it back.
	# Bounded retry avoids another hold-forever even if the group cannot make progress.
	if not group.is_empty():
		var active=eligible.filter(func(u):return group.has(u.id) and u.order.type=="attack_move" and u.order.get("click",u.order.get("point",Vector2.INF)).distance_to(group_point)<12.)
		if not active.is_empty() and now-group_at<GROUP_RECHECK:return true
		note("group_retry",[active.size(),now-group_at,low,equal_visible]);group.clear()
	if eligible.is_empty() or not (low or equal_visible) or now-group_at<8.:
		var reason="no_available_group" if eligible.is_empty() else "waiting_condition"
		if reason!=last_decision:last_decision=reason;note(reason,[now-blocked_at,raw,mine,theirs,outside.size()])
		return false
	var target:Vector2=outside[0].pos() if not outside.is_empty() else obstruction[0]
	group_point=b.sim.field.settle(target,2.5)
	var done:Array=b.order(eligible,{"type":"attack_move","point":group_point}).done
	if done.is_empty():return false
	group_at=now;last_decision="breakout"
	for u in done:group[u.id]=true
	note("breakout_order",[now-blocked_at,raw,low,equal_visible,mine,theirs,eligible.size(),done.map(func(u):return u.id),group_point]);return true
