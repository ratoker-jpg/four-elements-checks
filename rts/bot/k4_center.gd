extends RefCounted
# Optional HARD-only center objective. Visible geometry and the side's own last observations only.
# No teleport, outpost/worker/combat/repair API bypass. Safe route means known & no observed/remembered danger;
# it is not a guarantee of actual safety. Early center is deliberately not this policy.
const Gate=preload("res://rts/bot/k4_capacity.gd")
const FiniteRecheck=preload("res://rts/bot/k4_finite_recheck.gd")
var recheck=null
const HOME=60.0
const POST=34.0
const WATCH=30.0
const NEWS=15.0
const LOOK=2.0
var checked=-INF
var ran=-INF
var center=null
var finite=null
var known={}
var route_cache={}
var guards={}
var crew={}
var workers_here=0
var post=null
var closed=true
var safe=false
var reason=""
var bot
var v
var route_ticks=0

func _init(owner):
	bot=owner
	v=bot.view

func active()->bool:
	var deps=bot.sim.works.deposits
	return Gate.enabled(bot,"bot_center") and deps.has_method("bot_late_expansion_enabled") and deps.bot_late_expansion_enabled(bot.team) and deps.bot_visibility_enabled(bot.team)

func stock(d)->float:
	if v.in_sight(d.at):
		known[d.at]=float(d.left)
		if recheck!=null: recheck.observe(d,v.now())
	return float(known.get(d.at,float(d.full)))

# Remember only what was already seen. A never-observed home patch is conservatively counted as full;
# do not infer depletion merely because an ore disappeared on the omniscient map.
func normalized_home()->Array:
	var remaining:=0.0
	var initial:=0.0
	for d in bot.sim.works.deposits.list:
		if d.endless or v.hq().at.distance_to(d.at)>=HOME: continue
		initial+=float(d.full)
		remaining+=stock(d)
	return [remaining,initial]

func road(d)->PackedVector2Array:
	var here:Vector2=v.hq().at+v.hq().get_meta("front")*9.
	var dest:Vector2=d.at+d.at.direction_to(here)*(float(d.r)+3.0)
	var rec=route_cache.get(d.at)
	if rec!=null and v.now()-float(rec[0])<12.: return rec[1]
	var line:=PackedVector2Array([here])
	line.append_array(bot.sim.field.route(here,dest))
	route_ticks+=1
	if line.size()<2 or line[-1].distance_to(dest)>6.: line.clear()
	route_cache[d.at]=[v.now(),line]
	return line

func along(p:Vector2,line:PackedVector2Array,reach:float)->bool:
	for i in line.size()-1:
		if line[i].distance_to(line[i+1])<.001:
			if p.distance_to(line[i])<reach: return true
		elif Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1]).distance_to(p)<reach: return true
	return false

func road_known(d)->bool:
	if not v.explored(d.at): return false
	var line:=road(d)
	if line.size()<2: return false
	for i in line.size()-1:
		var count:=maxi(1,ceili(line[i].distance_to(line[i+1])/8.0))
		for j in count+1:
			if not v.explored(line[i].lerp(line[i+1],float(j)/count)): return false
	return true

func route_ok(d)->bool:
	if not road_known(d): return false
	var line:=road(d)
	# Past sightings are allowed; never query actual units behind the fog.
	for e in v.seen:
		if (e.combat() or e.kind=="turret") and along(e.pos(),line,WATCH): return false
	for g in v.ghosts.values():
		if g.kind=="tank" and v.now()-float(g.time)<NEWS and along(g.pos,line,WATCH): return false
	return bot.sim.works.deposits.feared.get(bot.team,{}).get(d.at,-INF)<=v.now()

func refresh():
	if v.now()-checked<LOOK: return
	checked=v.now()
	if Gate.enabled(bot,"bot_center_finite_recheck"):
		if recheck==null: recheck=FiniteRecheck.new()
		recheck.sample(self)
	else: recheck=null
	var home:=normalized_home()
	var fraction:=clampf(float(bot.sim.econ.k4.bot_late_expansion.home_fraction),0.,1.)
	closed=home[1]<=0.0 or home[0]>home[1]*fraction+.001
	post=null
	safe=false
	finite=null
	var old=center
	center=null
	var hq=v.hq()
	if closed:
		if recheck!=null: recheck.clear_wait()
		reason="home_not_depleted"
	else:
		var ds:Array=bot.sim.works.deposits.list.filter(func(d): return d.at.distance_to(hq.at)>=HOME and v.explored(d.at))
		ds.sort_custom(func(a,b): return a.at.distance_squared_to(hq.at)<b.at.distance_squared_to(hq.at))
		var stale=[]
		# Prefer known finite supply on our side nearer than an endless deposit, unless we already have a center post.
		for d in ds:
			if d.endless:
				if center==null: center=d
				if post==null:
					for b in v.of("outpost"):
						if b.at.distance_to(d.at)<POST:
							center=d
							post=b
							break
				continue
			if (recheck==null and finite!=null) or v.starts().any(func(s): return s.pos.distance_to(d.at)<hq.at.distance_to(d.at)): continue
			if recheck==null:
				if stock(d)>0.0 and route_ok(d): finite=d
			else:
				# Update all currently visible observations, even after finding a nearer candidate.
				if stock(d)<=0.0: continue
				if recheck.old(self,d):
					if route_ok(d): stale.append(d)
				elif finite==null and route_ok(d): finite=d
		if center!=null: safe=route_ok(center)
		if recheck!=null: finite=recheck.resolve(self,finite,stale)
		if center!=null:
			# Don't leap over an equally safe, nearer finite source. A contested center can be retaken once used.
			if post==null and not center.at in occupied_before and finite!=null and hq.at.distance_to(finite.at)<hq.at.distance_to(center.at):
				center=null
				safe=false
		if post!=null and post.progress>=1.0: occupied_before[center.at]=true
		reason="finite_first" if center==null and finite!=null else ("unexplored_center" if center==null else ("known_clear" if safe else "route_unsafe"))
		if recheck!=null and recheck.target!=null and center==null: reason="finite_recheck"
		elif recheck!=null and recheck.trial_unconfirmed(self) and safe: reason="known_clear_infinite_probe"
	if center==null or center!=old:
		if center==null: guards.clear()
		if old!=null and center!=null and old!=center: crew.clear()
	if center==null: crew.clear()
	if center!=null:
		if post==null or not post.alive or post.progress<1.0: workers_here=1
		else: workers_here=mini(3,int(bot.sim.works.deposits.slots(center)))
		if post!=null and post.progress>=1.0 and workers_here>2 and v.of("harvester").size()<4: workers_here=2
		workers_here=clampi(workers_here,0,bot.sim.works.deposits.slots(center))
		for id in crew.keys():
			if not v.of("harvester").any(func(w): return w.id==id): crew.erase(id)
		for id in crew.keys().slice(workers_here): crew.erase(id)
		if safe:
			var free:Array=v.of("harvester").filter(func(w): return not crew.has(w.id))
			free.sort_custom(func(a,b): return a.pos().distance_squared_to(center.at)<b.pos().distance_squared_to(center.at))
			for w in free:
				if crew.size()>=workers_here: break
				crew[w.id]=true
	bot.tell("k4_center_state",[reason,home,center.at if center!=null else null,safe,post.id if post!=null else -1,crew.keys(),guards.keys()])

var occupied_before={}

# The old timer only says a decisive launch is allowed, not that a wave exists.
# This independent candidate is active ONLY in that late phase. Use own live wave membership,
# never an opponent's hidden units or a timer as a proxy for the army's actual assignment.
func late_recovery(war)->bool:
	return war.decisive() and Gate.enabled(bot,"bot_center_late_recovery")

func home_attacked()->bool:
	return v.foe_tanks().any(func(e): return e.pos().distance_to(v.hq().at)<40.)

func live_decisive_push(war,ours:Array)->bool:
	return war.state in ["attack","siege"] and ours.any(func(u): return u.combat() and war.wave.has(u.id))

func permitted(u,d)->bool:
	if not d.endless: return true
	if recheck!=null and recheck.trial_unconfirmed(self) and recheck.home_attack(self): return false
	# No game mutation or decisions from a harvester's query. Snapshot is refreshed by the bot's own phase.
	return not closed and safe and center!=null and d.at==center.at and crew.has(u.id) and (not late_recovery(bot.war) or not home_attacked())

func nearby_post_or_plan()->bool:
	if center==null: return false
	if post!=null and post.alive: return true
	return bot.sim.works.build.plans.any(func(q): return q.team==bot.team and q.type=="outpost" and bot.sim.works.build.centre(q.cell).distance_to(center.at)<POST)

func wants_post()->bool:
	refresh()
	return (recheck==null or recheck.anchor_allowed(self)) and center!=null and safe and not nearby_post_or_plan() and not v.done("separator").is_empty()

func anchor_ore():
	refresh()
	if recheck!=null and not recheck.anchor_allowed(self): return null
	return center if center!=null and safe else finite

func guard(id:int)->bool: return guards.has(id)

func ready_guard(war,u,late:=false)->bool:
	var ready:bool=u.id!=war.scout and not war.wave.has(u.id) and not war.raiders.has(u.id) and not war.grab.has(u.id) and not war.ambush.has(u.id) and u.body.turret_type!="isida" and u.body.hp>=u.body.max_hp*.65
	if not ready or not late: return ready
	# Newly available late-center guards must not take over a returning, healing,
	# player-assigned or reactor-evacuating fighter already owned by another policy.
	if war.k4_intel!=null and war.k4_intel.returning.has(u.id): return false
	if war.k4_care!=null and war.k4_care.available([u]).is_empty(): return false
	return not bot.clear.held.has(u.id)

func give(units:Array,order:Dictionary,why:String)->bool:
	if units.is_empty(): return false
	var r:Dictionary=bot.order(units,order)
	bot.tell("k4_center_order",[why,order.type,units.map(func(u): return u.id),order.target.id if order.has("target") else -1,order.get("point"),r.reason,not r.done.is_empty()])
	return not r.done.is_empty()

func step(war)->bool:
	if v.now()-ran<LOOK: return false
	ran=v.now()
	refresh()
	if recheck!=null and recheck.step(self,war): return true
	if center==null: return false
	var d=center
	var hq=v.hq()
	var home_attack:bool=home_attacked()
	var late:=late_recovery(war)
	var release:=late and (home_attack or live_decisive_push(war,v.of("tank")))
	if release: guards.clear()
	if late: bot.tell("k4_center_late_recovery",["defend_home" if home_attack else "release_for_live_wave" if release else "no_live_decisive_wave",safe,war.state,war.wave.keys()])
	# Match engine owns legal drone repair; no builder "repair" order and no health/resource mutation.
	# Keep workers away from a contested route. Don't cancel a return already under way.
	if not safe or home_attack:
		for w in v.of("harvester"):
			if not crew.has(w.id) or w.pos().distance_to(hq.at)<30. or w.job.state=="flee": continue
			if w.job.load>0.0:
				if w.order.type=="return_cargo" and w.order.get("dock",-1)==hq.id: continue
				return give([w],{"type":"return_cargo","dock":hq.id},"evacuate_load")
			if w.order.type=="move" and w.order.get("click",Vector2.INF).distance_to(war.gather_point())<3.: continue
			return give([w],{"type":"move","point":war.gather_point()},"evacuate_worker")
	if home_attack or (war.decisive() and not late):
		guards.clear()
		return false
	# An actual late wave can own the fighters. This does not own the workers:
	# a safe route can still be worked, unless the emergency branch above applied.
	if release: return work_center(d,true)
	var ours:Array=v.of("tank")
	for id in guards.keys():
		if not ours.any(func(u): return u.id==id and ready_guard(war,u,late)): guards.erase(id)
	# If defense/retake lacks force, don't feed solitary units. At least one fighter remains for the home front.
	var pool:Array=ours.filter(func(u): return ready_guard(war,u,late))
	pool.sort_custom(func(a,b): return a.pos().distance_squared_to(d.at)<b.pos().distance_squared_to(d.at))
	var need:=mini(2,maxi(0,pool.size()-1))
	for id in guards.keys().slice(need): guards.erase(id)
	for u in pool:
		if guards.size()>=need: break
		guards[u.id]=true
	var squad:Array=ours.filter(func(u): return guard(u.id))
	var local:Array=v.foe_tanks().filter(func(e): return e.pos().distance_to(d.at)<45.)
	var defended:bool=post!=null and post.alive
	var retake:bool=occupied_before.has(d.at)
	var own_power:float=war.power(squad)
	var seen_power:float=war.power(local)
	var power_ok:bool=not squad.is_empty() and own_power>=seen_power*float(bot.cfg.margin)
	bot.tell("k4_center_safety",[d.at,squad.map(func(u): return u.id),local.map(func(u): return u.id),own_power,seen_power,float(bot.cfg.margin),safe,defended,retake])
	if not power_ok and not local.is_empty():
		var gather:Vector2=war.gather_point()
		var retreat:Array=squad.filter(func(u): return u.pos().distance_to(gather)>15.0 and not (u.order.type=="move" and u.order.get("click",Vector2.INF).distance_to(gather)<3.0))
		if not retreat.is_empty(): return give(retreat,{"type":"move","point":gather},"outmatched_return")
	if power_ok and (safe or (defended or retake) and road_known(d) and v.in_sight(d.at) and not v.seen.any(func(e): return e.kind=="turret" and e.pos().distance_to(d.at)<45.) and not war.grab.way_shut(squad,d.at)):
		var strategic:Array=v.seen.filter(func(e): return e.kind in ["outpost","harvester"] and e.pos().distance_to(d.at)<POST)
		var threats:Array=local if local.size()>0 else strategic
		if threats:
			var foe=threats[0]
			var free:Array=squad.filter(func(u): return u.order.type!="attack" or u.order.get("target")!=foe)
			if not free.is_empty(): return give(free,{"type":"attack","target":foe},"protect_or_retake")
		var at:Vector2=d.at+d.at.direction_to(hq.at)*(float(d.r)+13.0)
		var drift:Array=war.astray(squad,at,12.)
		if not drift.is_empty(): return give(drift,{"type":"attack_move","point":at},"guard_center")
	return work_center(d,late)

func work_center(d,late:=false)->bool:
	if not safe: return false
	for w in v.of("harvester"):
		if not crew.has(w.id) or w.job.state=="flee": continue
		if late:
			# An outstanding return or dock exit belongs to the engine. A free stopped
			# worker with real cargo can unload first through the ordinary legal order.
			if w.order.type=="return_cargo" or w.job.state in ["home","turn","line","dump","leave"]: continue
			if w.order.type=="idle" and w.job.load>.01:
				var dock=post if post!=null and post.alive and post.progress>=1. else v.hq()
				return give([w],{"type":"return_cargo","dock":dock.id},"recover_stranded_load")
		if w.job.load>.01: continue
		if w.order.type=="gather" and w.order.get("dep")==d: continue
		return give([w],{"type":"gather","point":d.at},"work_center")
	return false
