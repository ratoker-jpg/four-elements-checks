extends RefCounted
# Optional expansion policy, selected separately per Hard seat. All mineral/energy/site/command
# acceptance is still decided by the normal engine; a desired base is not a completed base.
const Gate=preload("res://rts/bot/k4_capacity.gd")
const R2=preload("res://rts/r2.gd")
const COVER=26.
var now_at=-INF
var booked=0.
var destination=null
var selected_kind=""
var anchor_until=-INF
var last_dest=null
var prior_post_count=-1
var next_dispatch=-INF
var first_seen={}
var last_stock={}
var paths={}
var scout_until=-INF
var scout_next=0

static func enabled(b)->bool: return Gate.enabled(b,"p11_expansion")
static func crew_goal(sites:int,capacity:float,worker_flow:=90.)->int:
	# Forecast with the side's observed throughput (or one nominal collector); do not count transient queue backlog as sustained capacity.
	return clampi(mini(2*sites,maxi(2,floori(capacity/maxf(1.,worker_flow)+.20))),2,6)

func is_home(b,d)->bool:
	return d.get("stock_group","")=="home" if d.has("stock_group") else b.view.hq().at.distance_to(d.at)<60.

func stock(b,d)->float:
	var v=b.view
	if v.in_sight(d.at):
		last_stock[d.at]=float(d.left);first_seen[d.at]=v.now()
	return float(last_stock.get(d.at,float(d.full)))

func soldiers(b)->Array:
	# View.seen is a cached look; never use a stale reference to get a new live position.
	return b.view.seen.filter(func(u):return b.sim.visible_to(b.team,u) and (u.combat() or u.kind=="turret"))

func danger(b,point:Vector2,reach:float)->bool:
	for u in soldiers(b):
		if u.pos().distance_to(point)<reach:return true
	for g in b.view.ghosts.values():
		if g.kind=="tank" and b.view.now()-float(g.time)<10. and g.pos.distance_to(point)<reach:return true
	return false

func home_safe(b)->bool:
	var v=b.view
	if v.hq()==null or not v.hq().alive or v.of("harvester").is_empty() or v.of("builder").is_empty():return false
	return not danger(b,v.hq().at,45.)

func road(b,d)->Dictionary:
	var v=b.view
	var from:Vector2=v.hq().at+v.hq().get_meta("front")*9.
	var dest:Vector2=d.at+d.at.direction_to(from)*(float(d.r)+5.)
	var cache=paths.get(d.at)
	if cache==null or v.now()-float(cache.time)>=10.:
		var path:=PackedVector2Array([from])
		path.append_array(b.sim.field.route(from,dest))
		var length:=0.
		for i in path.size()-1:length+=path[i].distance_to(path[i+1])
		cache={"path":path,"time":v.now(),"length":length,"valid":path.size()>1 and path[-1].distance_to(dest)<7.}
		paths[d.at]=cache
	if not cache.valid:return {}
	for i in cache.path.size()-1:
		var start:Vector2=cache.path[i];var end:Vector2=cache.path[i+1]
		var count:=maxi(1,ceili(start.distance_to(end)/10.))
		for j in count+1:
			var p:=start.lerp(end,float(j)/count)
			if not v.explored(p) or danger(b,p,20.):return {}
	return cache

func select_deposit(b,post_count:int):
	var v=b.view;var h=v.hq();var best=INF;var pick=null
	var posts:Array=v.of("outpost")
	for d in b.sim.works.deposits.list:
		if not v.explored(d.at):continue
		if d.endless or is_home(b,d) or stock(b,d)<=20.:continue
		if v.starts().any(func(s):return s.pos.distance_to(d.at)+.01<h.at.distance_to(d.at)):continue
		if posts.any(func(x):return x.at.distance_to(d.at)<32.):continue
		if danger(b,d.at,29.) or b.sim.works.deposits.feared.get(b.team,{}).get(d.at,-INF)>v.now():continue
		var path=road(b,d)
		if path.is_empty():continue
		var near=INF
		for x in v.of("tank")+v.done("turret"):near=minf(near,x.pos().distance_to(d.at))
		# Prefer a safe, short reachable route; a nearby friendly escort is an additional benefit.
		var preferred="second" if post_count==0 else "third"
		var score=float(path.length)+.45*minf(60.,near)+(0. if d.get("stock_group","") in ["",preferred] else 60.)
		if score<best:
			best=score;pick=d
	return pick

func planned(b)->int:
	return b.base.count("outpost")

func territory_economy(b)->Array:
	# Existing C's nominal capacity + actual boosts and tiers, not number of buildings alone.
	var cap:=0.
	for e in b.view.done("separator"):
		cap+=R2.speed(b.sim.econ,R2.level(e))*float(b.sim.works.tech.speed(e))
	var worker_flow:=Gate.per_worker(b.k4_flow)
	return [crew_goal(1+b.view.done("outpost").size(),cap,clampf(worker_flow,65.,105.) if worker_flow>0. else 90.),cap]

func next(b):
	if b.view.now()-now_at<1.:return
	now_at=b.view.now()
	selected_kind="";destination=null;booked=0.
	var v=b.view;var p=v.purse;var base=b.base
	if v.done("separator").is_empty() or not home_safe(b):return
	var n=planned(b)
	var supply:int=base.supply_coming()
	var headroom:int=supply-p.used()
	if base.count("powerplant")>0 and supply<p.cap() and headroom<maxi(6,p.energy_of("harvester")+p.energy_of("wasp")+2) and base.count("powerplant")==v.done("powerplant").size():
		selected_kind="powerplant";return
	if n>=2 or (n>0 and v.done("outpost").size()<n):return
	# Begin looking before the desired arrival window. No teleport or waiver of build time.
	if v.now()<(46. if n==0 else 250.):return
	if n==1 and (v.done("factory").is_empty() or v.of("tank").size()<2):return
	if not base.roomy("outpost") or not base.posts.open("outpost"):return
	if n==prior_post_count and v.now()<anchor_until and last_dest!=null and not danger(b,last_dest.at,29.) and stock(b,last_dest)>20.:
		destination=last_dest
	else:
		destination=select_deposit(b,n)
		last_dest=destination;anchor_until=v.now()+17.;prior_post_count=n
	if destination==null:return
	selected_kind="outpost"
	booked=float(p.price("outpost"))
	b.tell("p11_expansion",["reserve",n+2,destination.at,booked,v.now()])

func anchor(b,kind:String,fallback:Vector2)->Vector2:
	if kind=="powerplant" and not b.view.done("outpost").is_empty():
		# Place on the defended, home-facing side, not at an exposed map edge.
		if b.view.of("tank").any(func(x):return x.pos().distance_to(b.view.hq().at)<32.):return b.view.hq().at
	if kind=="outpost" and destination!=null:
		return destination.at+destination.at.direction_to(b.view.hq().at)*(float(destination.r)+9.)
	return fallback

func wanted_workers(b,n:int)->bool:
	var sites=b.view.done("outpost")
	if sites.is_empty() or not home_safe(b):return false
	var q=territory_economy(b)
	return n<int(q[0]) and b.view.purse.minerals>=b.view.purse.price("harvester")+booked and b.view.purse.spare()>b.view.purse.energy_of("harvester")

func sep_needed(b)->bool:
	var sites=b.view.done("outpost").size()
	if sites==0 or b.view.done("factory").is_empty() or not home_safe(b):return false
	var ws=b.view.of("harvester").size()+b.base.queued("harvester")
	var q=territory_economy(b)
	return b.base.count("separator")==b.view.done("separator").size() and b.base.count("separator")<1+sites and ws>=int(q[0]) and ws<(1+sites)*2 and b.view.purse.minerals>=b.view.purse.price("separator")+booked

func local_ore(b,post,d)->bool:
	return d!=null and not d.endless and b.view.explored(d.at) and not is_home(b,d) and post.at.distance_to(d.at)<COVER

func v_start_other(b,d)->bool:
	return b.view.starts().any(func(s):return s.pos.distance_to(d.at)+.01<b.view.hq().at.distance_to(d.at))

func assess(b):
	next(b)
	if b.view.now()<next_dispatch:return
	next_dispatch=b.view.now()+2.
	if not home_safe(b):return
	var posts:Array=b.view.done("outpost")
	var h=b.view.hq()
	if posts.is_empty():
		if b.view.now()>=25. and b.view.now()<170. and destination==null and not b.view.of("tank").is_empty():recon(b)
		return
	if posts.size()<2 and b.view.now()>165. and destination==null:recon(b)
	var workers:Array=b.view.of("harvester")
	var home_stock:=0.;var home_total:=0.
	for d in b.sim.works.deposits.list:
		if is_home(b,d) and not d.endless and not v_start_other(b,d):
			home_total+=float(d.full);home_stock+=stock(b,d)
	var preserve_home:=1 if home_stock>=home_total*.28 else 0
	var used=workers.filter(func(w):return w.order.get("dep")!=null and posts.any(func(p):return local_ore(b,p,w.order.dep))).size()
	var spare=workers.size()-used-preserve_home
	if spare<=0:return
	var chosen=null;var least=99;var dst=null
	for p in posts:
		if danger(b,p.at,32.):continue
		var d0=null;var shortest=INF
		for d in b.sim.works.deposits.list:
			if not local_ore(b,p,d) or stock(b,d)<1.:continue
			var distance:float=p.at.distance_to(d.at)
			if distance>=COVER or distance>=shortest or danger(b,d.at,26.):continue
			d0=d;shortest=distance
		if d0==null:continue
		var rank=workers.filter(func(w):return w.order.get("dep")!=null and local_ore(b,p,w.order.dep)).size()
		if rank<mini(2,b.sim.works.deposits.slots(d0)) and rank<least:least=rank;chosen=p;dst=d0
	if dst==null:return
	var cand=workers.filter(func(w):return w.job.load<.01 and w.job.state in ["idle","wait","to ore","face"] and w.order.type in ["idle","gather"] and not b.clear.held.has(w.id) and not (w.order.get("dep")!=null and posts.any(func(p):return local_ore(b,p,w.order.dep))))
	cand.sort_custom(func(a,c):return a.pos().distance_squared_to(dst.at)<c.pos().distance_squared_to(dst.at))
	if not cand.is_empty():
		var res=b.order([cand[0]],{"type":"gather","point":dst.at})
		if not res.done.is_empty():b.tell("p11_workers",["move_before_depletion",cand[0].id,chosen.id,dst.at,home_stock,home_total])

func recon(b):
	# A map-independent scouting sweep from one's own HQ towards a public starting marker.
	# Never derive undiscovered ore locations from sim.deposits.list.
	if b.view.now()<scout_until or not b.may():return
	var starts:Array=b.view.starts()
	if starts.is_empty():return
	var home:Vector2=b.view.hq().at
	var axis:Vector2=home.direction_to(starts[0].pos)
	var directions=[axis.rotated(-.76),axis.rotated(.76),axis,axis.rotated(-1.06),axis.rotated(1.06)]
	var tanks=b.view.of("tank").filter(func(t):return t.body.hp>=t.body.max_hp*.75 and t.order.type in ["idle","hold","move"] and not b.war.wave.has(t.id) and not b.clear.held.has(t.id))
	if tanks.is_empty():return
	tanks.sort_custom(func(a,c):return int(a.id)<int(c.id))
	for i in directions.size():
		var index=(scout_next+i)%directions.size()
		var aim:Vector2=home+directions[index]*(78. if b.view.now()<180. else 101.)
		if b.view.explored(aim) or danger(b,aim,30.):continue
		var route=b.sim.field.route(tanks[0].pos(),aim)
		if route.is_empty() or route[-1].distance_to(aim)>8.:continue
		var res=b.order([tanks[0]],{"type":"move","point":aim})
		if not res.done.is_empty():
			scout_until=b.view.now()+17.;scout_next=(index+1)%directions.size()
			b.tell("p11_expansion",["scout_known_frontier",tanks[0].id,aim])
		return
	scout_until=b.view.now()+12.

# New S production API is independently enabled for every side. This policy only ranks
# the identical legal ready HQ/outpost choices by local unmet mining demand and haul.
func local_gate(b,gates:Array,kind:String):
	var best=INF
	var selected=null
	for gate in gates:
		if gate.kind not in ["hq","outpost"] or not gate.alive or gate.progress<1.: continue
		if b.sim.works.produce.can_worker(b.team,kind,gate)!="":continue
		if danger(b,gate.at,30.):continue
		var distance:=INF
		if kind=="builder" and destination!=null:
			distance=gate.at.distance_to(destination.at)
		else:
			for d in b.sim.works.deposits.list:
				if not b.view.explored(d.at) or d.endless or stock(b,d)<=0.: continue
				if gate.kind=="outpost" and not local_ore(b,gate,d):continue
				var dist:float=gate.at.distance_to(d.at)
				if dist<distance and dist<45.:distance=dist
		if not is_finite(distance):distance=100.
		var assigned=0
		for worker in b.view.of(kind):
			var dep=worker.order.get("dep")
			var position:Vector2=dep.at if dep!=null else worker.pos()
			var nearest=gate
			for receiver in gates:
				if receiver.kind in ["hq","outpost"] and receiver.at.distance_squared_to(position)<nearest.at.distance_squared_to(position):nearest=receiver
			if nearest==gate:assigned+=1
		var score=assigned*32.+gate.job.queue.size()*50.+distance
		if score<best or (is_equal_approx(score,best) and gate.id<selected.id):
			best=score;selected=gate
	if selected!=null:b.tell("p11_workers",["train_at_local_base",kind,selected.id,selected.kind,best])
	return selected
