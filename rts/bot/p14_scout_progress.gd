extends RefCounted
# Game-only scout assignment bookkeeping; no change to movement or visibility rules.
const STALL=25.
const LIMIT=120.
const RETRY=30.
var id:=-1
var target:=Vector2(INF,INF)
var best:=INF
var began:=-INF
var progress_at:=-INF
var retry_at:Dictionary={}

func available(w)->Array:
	var now:float=w.view.now()
	var list=w.view.of("tank").filter(func(u):
		return now>=float(retry_at.get(u.id,-INF)) and (w.bot.base.posts.center==null or not w.bot.base.posts.center.guard(u.id)) and not w.grab.has(u.id) and (w.bot.p12_basic==null or not w.wave.has(u.id)) and u.body.hull_type in ["wasp","hornet"] and u.body.turret_type!="railgun")
	return list if w.k4_care==null else w.k4_care.available(list)

func started(w,u):
	id=u.id;target=u.order.get("point",u.pos())
	best=u.pos().distance_to(target);began=w.view.now();progress_at=began

func failure(w,u)->String:
	if id!=u.id: started(w,u)
	if u.order.type=="idle":return "idle_without_confirmation"
	if u.order.type!="move" or u.order.get("point",Vector2.INF).distance_to(target)>4.:return "reassigned"
	if not available(w).has(u):return "reserved_elsewhere"
	var distance:float=u.pos().distance_to(target)
	if distance<best-2.:
		best=distance;progress_at=w.view.now()
	if w.view.now()-progress_at>=STALL:return "no_objective_progress"
	if w.view.now()-began>=LIMIT:return "scout_duration_limit"
	return ""

func released(w,u,why:String):
	retry_at[u.id]=w.view.now()+RETRY
	w.bot.tell("p14_scout",["released",u.id,why,w.view.now()-began])
	id=-1

func has_scout(w)->bool:
	# Exactly the same eligibility as assignment; an already accepted, still usable scout counts.
	return not available(w).is_empty()
