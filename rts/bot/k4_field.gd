extends RefCounted
# Player-side adapter. The model sees only the bot's own army and copies from view.seen;
# FULL captures bot.tell() through its existing read-only note callback.
const Intel=preload("res://rts/bot/k4_intel.gd")
const Audit=preload("res://rts/bot/k4_audit.gd")
const Flags=preload("res://rts/bot/k4_hard_flags.gd")
static func setup(w):
	if not Flags.active(w.sim.econ,"hard_strategy_v1",w.bot.level,w.bot.team,w.sim.sides.size()): return null
	# Use the live PUBLIC weapon rulebook (not the opponent's personal modifiers).
	var intel=Intel.new(w.view.k4_public_guns())
	w.sim.note.connect(intel.on_notice.bind(w.bot.team))
	return intel

static func observe(w):
	var gift:bool=w.k4_intel.gift_notice
	var old:bool=w.k4_intel.gift_observed
	w.k4_intel.observe(w.view,gift,w.view.k4_public_hq_tier)
	Audit.observe(w)
	if not old and w.k4_intel.gift_observed:
		w.bot.tell("k4_gift",["own_factory_gift","scout_for_opening",w.view.now(),75.])

static func style(w):
	var starts=w.rivals()
	if starts.is_empty(): return
	var rival=starts[0]
	var q=w.k4_intel.estimate(rival.team,w.view.now(),w.sim.econ.time.tank)
	var own_units=w.view.of("tank")
	var own:float=w.k4_intel.group(own_units)
	var next:String=w.bot.style
	var why="insufficient_evidence"
	if q.visible>maxf(1.5,own*1.25):
		next="economy"; why="observed_outgunned_defend_grow"
	elif q.tier_seen>w.view.purse.tier and w.bot.ceiling()>1:
		next="tech"; why="observed_hq_tech_lead"
	elif q.hq_age<50. and own>1.5*maxf(1.,q.forecast) and w.view.now()<420.:
		next="rush"; why="fresh_estimated_advantage"
	w.bot.tell("k4_style",[w.bot.style,next,why,q,own])
	if Audit.active(w): Audit.record(w,"style",{"before":w.bot.style,"after":next,"reason":why,"estimate":q,"own_force":own,"own":Audit.roster(own_units),"own_tier":w.view.purse.tier})
	w.bot.choose_style(next)

static func dispatch(w,units:Array)->bool:
	var now:float=w.view.now()
	var intel=w.k4_intel
	var rivals=w.rivals()
	if rivals.is_empty():
		w.bot.tell("k4_plan",["hold","no_rival"])
		return false
	var own:float=intel.group(units)
	var threat:bool=not w.threats().is_empty()
	if w.starved() and not threat and not units.is_empty():
		intel.goal={"id":-1,"team":rivals[0].team,"kind":"hq","pos":rivals[0].pos,"time":now}
		w.bot.tell("k4_plan",["all_in_starved",units.size()])
		return true
	var choice={}
	var chosen_goal={}
	var audit_rows=[]
	var best=-INF
	for rival in rivals:
		var q=intel.estimate(rival.team,now,w.sim.econ.time.tank)
		var obj=intel.best_goal(rival.team,rival.pos,now,w.view.home().at)
		var row=intel.plan_wave(q,obj,units.size(),own,now,threat,now<w.next_wave,w.view.daylight()<.5)
		var go:bool=row.action in ["pressure_income","attack_hq"]
		var value:float=(1000. if go else 0.)-row.required_force-.005*obj.pos.distance_to(w.view.home().at)
		if Audit.active(w): audit_rows.append({"plan":row,"score":value,"objective":obj})
		if value>best:
			best=value; choice=row; chosen_goal=obj
	w.bot.tell("k4_plan",[choice])
	if Audit.active(w): Audit.record(w,"dispatch",{"chosen":choice,"candidates":audit_rows,"own":Audit.roster(units),"hq_last":intel.hq_at,"cycle":w.sim.econ.time.tank})
	if choice.action not in ["pressure_income","attack_hq"]: return false
	intel.goal=chosen_goal.duplicate()
	return true

static func scout_due(w,rival)->bool:
	var now:float=w.view.now()
	var known=float(w.k4_intel.hq_at.get(rival.team,-1e9))
	var gap=38. if w.k4_intel.gift_live(now) else (62. if w.view.daylight()<.5 else 75.)
	# Existing scout writes sent=now-30; account for this deliberately when throttling retries.
	var due:bool=now-known>gap and now-float(w.sent.get(rival.team,-1e9))>gap+30.
	if Audit.active(w): Audit.record(w,"scout_evaluation",{"rival":rival.team,"hq_last":w.k4_intel.hq_at.get(rival.team),"hq_age":now-known,"last_cooldown_timestamp":w.sent.get(rival.team),"gap":gap,"due":due,"gift_window":w.k4_intel.gift_live(now)})
	return due

static func review(w,out:Array)->bool:
	if out.is_empty() or w.k4_intel.goal.is_empty(): return false
	var g=w.k4_intel.goal
	var now:float=w.view.now()
	# Of three or four sides the one the wave goes for may fall on the way: the wave goes on to the next one, it does not
	# march to a ruin and stand there (a side that is out is told to everybody).
	if w.sim.lost[g.team]:
		var rest=w.rivals()
		w.k4_intel.goal={} if rest.is_empty() else w.k4_intel.best_goal(rest[0].team,rest[0].pos,now,w.view.home().at)
		w.bot.tell("k4_retarget",[g.team,-1 if rest.is_empty() else rest[0].team])
		return false
	if g.kind=="hq" and w.starved(): return false      # no way back: there is nothing to go back to
	var foe=null
	var observed=w.view.foe_tanks()
	var closest=INF
	var front=null
	for u in out:
		for f in observed:
			var d=u.pos().distance_squared_to(f.pos())
			if d<closest:
				closest=d; front=u
	var own_here:float=0.
	var other_here:float=0.
	var ours=[]
	var theirs=[]
	if front!=null and closest<32.*32.:
		var at:Vector2=front.pos()
		ours=out.filter(func(u): return u.pos().distance_to(at)<=35.)
		theirs=observed.filter(func(u): return u.pos().distance_to(at)<=35.)
		own_here=w.k4_intel.group(ours)
		other_here=w.k4_intel.group(theirs)
	var missing=false
	if g.kind!="hq":
		for f in w.view.seen:
			if f.id==g.id:
				foe=f; break
		if foe!=null:
			g.pos=foe.pos(); g.time=now
		else: missing=w.view.in_sight(g.pos)
	var guards=w.view.of("tank").filter(func(u): return not w.wave.has(u.id) and u.pos().distance_to(w.view.home().at)<44.)
	var intruders=observed.filter(func(u): return u.pos().distance_to(w.view.home().at)<40.)
	var home_threat:bool=not intruders.is_empty() and w.k4_intel.group(intruders)>w.k4_intel.group(guards)*1.25
	var expired:bool=g.kind!="hq" and now-float(g.time)>(38. if g.kind=="harvester" else 85.)
	var reason=w.k4_intel.reconsider(own_here,other_here,home_threat,missing,expired)
	w.bot.tell("k4_wave_review",[g.team,g.kind,g.id,g.pos,own_here,other_here,home_threat,missing,expired,reason])
	if Audit.active(w): Audit.record(w,"review",{"goal":g,"wave":out.map(func(u):return u.id),"near_own":Audit.roster(ours),"near_observed":Audit.roster(theirs),"guard_ids":guards.map(func(u):return u.id),"intruder_ids":intruders.map(func(u):return u.id),"own_force":own_here,"observed_force":other_here,"home_threat":home_threat,"missing":missing,"expired":expired,"reason":reason})
	if reason!="":
		w.finish_wave(reason)
		return true
	return false

static func pressure(w,out:Array)->bool:
	var g=w.k4_intel.goal
	for target in w.view.seen:
		if target.id!=g.id: continue
		# No attack by id through fog. March with normal formation until within reach of the site.
		var ready=out.filter(func(u): return u.pos().distance_to(target.pos())<32. and u.body.turret_type!="isida" and not (u.order.type=="attack" and u.order.get("target")==target))
		if not ready.is_empty():
			var mark=Audit.serial(w)
			var r=w.bot.order(ready,{"type":"attack","target":target})
			Audit.order_result(w,mark,ready,"attack",not r.done.is_empty(),"pressure",{"target":target.id,"accepted":r.done.map(func(u):return u.id),"reason":r.get("reason","")})
			w.bot.tell("k4_pressure",[g.id,ready.map(func(u):return u.id),not r.done.is_empty()])
			return not r.done.is_empty()
		return false
	return false

# Preserve a withdrawal intent across APM/rate-limit rejections. Do not recall unrelated
# workers, reserves or scouts; only the wave which actually received finish_wave().
static func regroup(w):
	var point:Vector2=w.gather_point()
	var back=w.view.of("tank").filter(func(u): return w.k4_intel.returning.has(u.id) and u.pos().distance_to(point)>25.)
	if back.is_empty() or w.view.now()-w.since>60.:
		w.bot.tell("k4_regroup",["home" if back.is_empty() else "timeout",back.map(func(u):return u.id)])
		w.k4_intel.returning.clear()
		w.state="hold"
		return
	var needs=back.filter(func(u): return u.order.type!="move" or u.order.get("click",u.order.get("point",Vector2.INF)).distance_to(point)>10.)
	if not needs.is_empty():
		var mark=Audit.serial(w)
		var accepted:bool=w.drive(needs,"move",point)
		Audit.order_result(w,mark,needs,"move",accepted,"regroup",{"point":point})
		w.bot.tell("k4_regroup",["ordered" if accepted else "retry",needs.map(func(u):return u.id)])
