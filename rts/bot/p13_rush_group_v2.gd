extends RefCounted
# Fictional game wave readiness: relax only the minimum count, never the existing visible-strength or recall gate.
const FIRST_MIN=5
const MIN_GROUP=3
const GATHER=28.
const RELAX_STEP=30.
var retry_min:=FIRST_MIN
var waiting_since:=-INF
var recalling:=false
var last_wait:=""

static func needed(initial:int,wait_seconds:float)->int:
	return maxi(MIN_GROUP,initial-floori(maxf(0.,wait_seconds)/RELAX_STEP))
static func allowed(n:int,mine:float,known:float,local:float,post:bool,fresh:bool,need:int,context:bool)->bool:
	if not context or not fresh or n<maxi(MIN_GROUP,need):return false
	return mine>=maxf(local*1.15,known*(.85 if post else 1.35))
func select(w,list:Array)->Array:
	var g:Vector2=w.gather_point()
	return list.filter(func(u):return u.pos().distance_to(g)<=GATHER)
func ready(w,list:Array,mine:float,known:float,local:float,post:bool,fresh:bool,context:bool)->bool:
	var now:float=w.view.now()
	# A timer starts when three are genuinely assembled after the mandatory native home/rest check.
	# Temporary movement or stale news cannot reset it; fresh news and the actual force still gate departure.
	if waiting_since==-INF and list.size()>=MIN_GROUP:waiting_since=now
	var elapsed:float=now-waiting_since if waiting_since!=-INF else 0.
	var need:int=needed(retry_min,elapsed)
	var go=allowed(list.size(),mine,known,local,post,fresh,need,context)
	var why="ready" if go else ("wait_count" if list.size()<need else "wait_visible_context_or_strength")
	var marker="%s:%d"%[why,need]
	if marker!=last_wait:
		last_wait=marker;w.bot.tell("p13_rush_v2",[why,list.size(),need,elapsed,mine,known,local,fresh,context])
	if go:
		if recalling:w.bot.tell("p13_rush_v2",["retry_departure",list.size(),need,elapsed,mine,known,local])
		recalling=false;retry_min=FIRST_MIN;waiting_since=-INF;last_wait=""
	return go
func recall(w,n:int,high:int,mine:float,theirs:float):
	# After a true bad trade initially ask for one extra unit, bounded 5..7; the wait then relaxes 1/30s down to 3.
	retry_min=clampi(high+1,FIRST_MIN,FIRST_MIN+2);recalling=true;waiting_since=-INF;last_wait=""
	w.bot.tell("p13_rush_v2",["recall",n,high,retry_min,mine,theirs])
func gather(w,list:Array):
	var g:Vector2=w.gather_point()
	var far=list.filter(func(u):return u.pos().distance_to(g)>GATHER and u.order.type in ["idle","hold","move","attack_move"] and not (u.order.type=="move" and u.order.get("click",u.order.get("point",Vector2.INF)).distance_to(g)<10.))
	if not far.is_empty() and w.drive(far,"move",g):w.bot.tell("p13_rush_v2",["regroup_order",far.size(),g])
