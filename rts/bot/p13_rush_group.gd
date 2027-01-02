extends RefCounted
# Game-only fix: depart as an actual gathered wave, not as the whole nominal army.
const MIN_GROUP=5 # native Hard rush doctrine wave size (bot.json)
const GATHER=28.
var retry_min:=MIN_GROUP
var recalling:=false
var last_wait:=""

static func allowed(n:int,mine:float,known:float,local:float,post:bool,fresh:bool,retry:int)->bool:
	if not fresh or n<maxi(MIN_GROUP,retry):return false
	return mine>=maxf(local*1.15,known*(.85 if post else 1.35))

func select(w,list:Array)->Array:
	var g:Vector2=w.gather_point()
	return list.filter(func(u):return u.pos().distance_to(g)<=GATHER)

func ready(w,list:Array,mine:float,known:float,local:float,post:bool,fresh:bool)->bool:
	var go=allowed(list.size(),mine,known,local,post,fresh,retry_min)
	var why="ready" if go else "gather_and_recheck"
	if why!=last_wait:
		last_wait=why;w.bot.tell("p13_rush",[why,list.size(),retry_min,mine,known,local,fresh])
	if go:
		if recalling:w.bot.tell("p13_rush",["retry_departure",list.size(),mine,known,local])
		recalling=false;retry_min=MIN_GROUP
	return go

func recall(w,n:int,high:int,mine:float,theirs:float):
	# One extra gathered tank after a failed small wave, bounded by the native rush wave size+2.
	# The next launch still evaluates freshly observed strength. Never waive a legitimate retreat.
	retry_min=clampi(high+1,MIN_GROUP,MIN_GROUP+2);recalling=true;last_wait=""
	w.bot.tell("p13_rush",["recall",n,high,retry_min,mine,theirs])

func gather(w,list:Array):
	var g:Vector2=w.gather_point()
	var far=list.filter(func(u):return u.pos().distance_to(g)>GATHER and u.order.type in ["idle","hold","move","attack_move"] and not (u.order.type=="move" and u.order.get("click",u.order.get("point",Vector2.INF)).distance_to(g)<10.))
	if not far.is_empty() and w.drive(far,"move",g):w.bot.tell("p13_rush",["regroup_order",far.size(),g])
