extends RefCounted
# Separate HARD-only finite memory candidate. The owner supplies only current player sight,
# remembered amount, own workers/deliveries and explored route; never read hidden d.left/dead.
var seen_at={}
var uncertain={}
var prior_brought=-1.
var delivered_at=-INF
var prior_income=-1.
var income_at=-INF
var waiting=-INF
var done_at=-INF
var target=null
var job={}
var trial_at=Vector2.INF
var trial_arrived=false

func observe(d,now:float):
	seen_at[d.at]=now
	uncertain.erase(d.at)

func setting(c,key:String,fallback:float)->float:
	return maxf(20.,float(c.bot.sim.econ.k4.bot_center_finite_recheck.get(key,fallback)))

func old(c,d)->bool:
	return c.v.now()-float(seen_at.get(d.at,-INF))>setting(c,"stock_age_s",90.)

func sample(c):
	var brought:float=c.v.purse.brought
	if prior_brought<0. or brought>prior_brought+.001: delivered_at=c.v.now()
	prior_brought=brought
	var earned:float=c.v.purse.income
	if prior_income<0. or earned>prior_income+.001: income_at=c.v.now()
	prior_income=earned

func idle_workers(c)->Array:
	return c.v.of("harvester").filter(func(w): return w.job.load<=.01 and w.job.state=="idle" and (w.order.type=="idle" or w.order.type=="gather" and w.order.get("dep")==null) and not c.bot.clear.held.has(w.id))

func dry(c)->bool:
	var wait:=setting(c,"dry_s",40.)
	return c.v.now()-delivered_at>=wait and c.v.now()-income_at>=wait and not idle_workers(c).is_empty()

func home_attack(c)->bool:
	return c.v.foe_tanks().any(func(e): return e.pos().distance_to(c.v.hq().at)<40.)

func log_event(c,event:String,d,extra:=[]):
	var at:Vector2=d.at if d!=null else Vector2.INF
	c.bot.tell("k4_finite_recheck",[event,at,float(c.known.get(at,d.full if d!=null else 0.)),minf(9999.,c.v.now()-float(seen_at.get(at,-INF))),minf(9999.,c.v.now()-delivered_at),minf(9999.,c.v.now()-income_at),idle_workers(c).map(func(w):return w.id),extra])

func clear_wait():
	target=null
	waiting=-INF

func nearer(c,a,b)->bool:
	return a!=null and (b==null or a.at.distance_squared_to(c.v.hq().at)<b.at.distance_squared_to(c.v.hq().at))

func trial_unconfirmed(c)->bool:
	return c.center!=null and c.center.at==trial_at and not trial_arrived

func update_trial(c):
	if c.center==null or c.center.at!=trial_at or trial_arrived:return
	# Require actual own arrival at the known infinite ore, not merely a command or a queued post.
	if c.v.in_sight(c.center.at) and c.v.of("harvester").any(func(w): return w.job.get("dep")==c.center and w.job.state in ["face","dig"]):
		trial_arrived=true
		log_event(c,"infinite_probe_arrived",c.center)

func anchor_allowed(c)->bool:
	# Do not spend on a stale finite estimate or the not-yet-reached infinite trial.
	return not trial_unconfirmed(c) and not (target!=null and c.center==null and c.finite==target)

# Called with positive *remembered* finite estimates in distance order, already filtered by the
# same own-side known route as the original policy. A fresh positive blocker always takes priority.
func resolve(c,fresh,stale:Array):
	var live=stale.filter(func(d): return not uncertain.has(d.at))
	var possible=live[0] if not live.is_empty() else null
	if c.center==null or not c.safe or c.post!=null or c.occupied_before.has(c.center.at):
		clear_wait()
		# No permission to use an unknown/unsafe infinite asset; retain the old finite choice if possible.
		return possible if nearer(c,possible,fresh) else fresh
	if nearer(c,fresh,c.center):
		clear_wait()
		trial_at=Vector2.INF;trial_arrived=false
		return fresh
	var blockers=live.filter(func(d): return nearer(c,d,c.center))
	if blockers.is_empty():
		clear_wait()
		update_trial(c)
		return fresh
	target=blockers[0]
	if dry(c) and not home_attack(c):
		if waiting==-INF: waiting=c.v.now()
		# One accepted recon, or a bounded wait when no legal scout path/order was available.
		# Do not treat unknown old amount as zero. Its uncertainty persists until sight updates it.
		if job.is_empty() and (done_at>=waiting or c.v.now()-waiting>=setting(c,"fallback_wait_s",90.)):
			for d in blockers: uncertain[d.at]=true
			trial_at=c.center.at;trial_arrived=false
			log_event(c,"infinite_probe_after_unconfirmed_finite",target,[blockers.map(func(d):return d.at),done_at>=waiting])
			clear_wait()
			return fresh
	elif job.is_empty(): waiting=-INF
	return target

func line_safe(c,d,line:PackedVector2Array)->bool:
	if not c.route_ok(d) or line.size()<2:return false
	for i in line.size()-1:
		var n:=maxi(1,ceili(line[i].distance_to(line[i+1])/8.))
		for j in n+1:
			if not c.v.explored(line[i].lerp(line[i+1],float(j)/n)): return false
	for e in c.v.seen:
		if (e.combat() or e.kind=="turret") and c.along(e.pos(),line,c.WATCH): return false
	for g in c.v.ghosts.values():
		if g.kind=="tank" and c.v.now()-float(g.time)<c.NEWS and c.along(g.pos,line,c.WATCH): return false
	return true

func owns_move(w)->bool:
	return w.order.type=="move" and w.order.get("click",w.order.get("point",Vector2.INF)).distance_to(job.point)<3.

func finished(c,why:String):
	log_event(c,why,job.get("ore"),[job.get("unit",-1)])
	done_at=c.v.now()
	job.clear()
	c.checked=-INF

# Ordinary worker move is a scout: it does not ask the hidden deposit for its live value.
# Once the worker's own sight confirms the place, a positive ore receives an ordinary gather order.
func step(c,war)->bool:
	if not job.is_empty():
		var found=c.v.of("harvester").filter(func(w): return w.id==int(job.unit))
		if found.is_empty():finished(c,"finite_probe_worker_lost");return false
		var w=found[0]
		var d=job.ore
		var moving:=owns_move(w)
		if not moving and w.order.type!="idle":finished(c,"finite_probe_other_order");return false
		if c.closed or home_attack(c) or not line_safe(c,d,job.line) or w.job.state=="flee":
			if moving and w.job.state!="flee":
				var sent:bool=c.give([w],{"type":"return_cargo","dock":c.v.hq().id} if w.job.load>.01 else {"type":"move","point":war.gather_point()},"finite_probe_evacuate")
				if sent:finished(c,"finite_probe_unsafe")
				return sent
			finished(c,"finite_probe_unsafe");return false
		if c.v.in_sight(d.at):
			var observed:float=c.stock(d)
			var sent:bool=c.give([w],{"type":"gather","point":d.at} if observed>0. else {"type":"stop"},"finite_probe_confirmed" if observed>0. else "finite_probe_empty")
			if sent:finished(c,"finite_seen_positive" if observed>0. else "finite_seen_zero")
			return sent
		if c.v.now()>=float(job.until) or not moving:
			if moving:
				var sent:bool=c.give([w],{"type":"stop"},"finite_probe_timeout")
				if not sent:return false
				finished(c,"finite_unconfirmed_timeout");return true
			finished(c,"finite_unconfirmed_timeout")
		return false
	if target==null or waiting==-INF or done_at>=waiting or not dry(c) or c.closed or home_attack(c):return false
	var path:PackedVector2Array=c.road(target)
	if path.size()<2:return false
	var point:Vector2=path[-1]
	var cand:=idle_workers(c)
	cand.sort_custom(func(a,b):return a.pos().distance_squared_to(point)<b.pos().distance_squared_to(point))
	for w in cand:
		var line:=PackedVector2Array([w.pos()]);line.append_array(c.bot.sim.field.route(w.pos(),point))
		if line.size()<2 or line[-1].distance_to(point)>6. or not line_safe(c,target,line):continue
		var sent:bool=c.give([w],{"type":"move","point":point},"finite_probe_recheck")
		if sent:
			job={"unit":w.id,"ore":target,"point":point,"line":line,"until":c.v.now()+setting(c,"scout_timeout_s",60.)}
			log_event(c,"finite_probe_started",target,[w.id,point,job.until])
		return sent
	return false
