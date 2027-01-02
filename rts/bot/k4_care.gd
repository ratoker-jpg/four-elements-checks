extends RefCounted
# Optional GAME-only Hard candidate: route a valuable survivor to a safe own Isida.
# Does not touch HP, ammunition, healing, movement speed, money or weapon characteristics.
const Flags=preload("res://rts/bot/k4_hard_flags.gd")
const Audit=preload("res://rts/bot/k4_audit.gd")
const LOW=.43
const READY=.84
const TIMEOUT=42.
var owner:int
var patient=-1
var medic=-1
var since=0.
var meeting=Vector2.INF
var started_hp=0.
var since_mend=0.
var actual_mended=0.
var last_report=0.
var previously_in_wave=false
var medic_was_in_wave=false
var my_order=false
var own_issue=false
var waiting_until=0.
var player_orders={}
var why=""
var viable=false
var interval=0.
var reports=[]
static func setup(w):
	if not Flags.active(w.sim.econ,"hard_care_v1",w.bot.level,w.bot.team,w.sim.sides.size()): return null
	var care=load("res://rts/bot/k4_care.gd").new()
	care.owner=w.bot.team
	w.sim.orders.issued.connect(care.issued)
	w.sim.fight.k4_actual_mend.connect(care.mend)
	return care

func issued(side:int,units:Array,o:Dictionary,_queue:bool):
	if side!=owner or own_issue or o.get("type","") not in ["move","attack_move","attack","stop","hold","patrol","fell"]: return
	for u in units:
		if not u.combat(): continue
		player_orders[u.id]=true
		if reserved(u.id): why="player_override"

func mend(side:int,healer:int,to:int,amount:float,game_time:float):
	if side!=owner or healer!=medic or to!=patient or amount<=0.: return
	actual_mended+=amount
	# Delivered from the real engine AFTER native perks/soot, before XP capping.
	# Each emission is drained on the following think; no strength or patient HP is inferred.
	reports.append([healer,to,amount,game_time])

func reserved(id:int)->bool:return patient>=0 and id in [patient,medic]
func available(units:Array)->Array:return units.filter(func(u):return not reserved(u.id) and not player_orders.has(u.id))
func allowed(units:Array,o:Dictionary,evacuating:bool)->Array:
	if o.get("type","") not in ["move","attack_move","attack","stop","hold","patrol","fell"]:return units
	return units.filter(func(u): return not player_orders.has(u.id) and (evacuating or my_order or not reserved(u.id)))

func legal(w,u)->bool:
	if player_orders.has(u.id) or not u.queue.is_empty() or u.id==w.scout or w.grab.has(u.id) or w.raiders.has(u.id) or w.ambush.has(u.id):return false
	if w.bot.clear.held.has(u.id):return false
	if u.order.type in ["hold","patrol","fell"] or u.order.get("stay",false):return false
	# Optional other candidate guard; do not steal an active center defender.
	var posts=w.bot.base.posts
	if "center" in posts and posts.center!=null and posts.center.guard(u.id):return false
	return true

func ratio(u)->float:return float(u.body.hp)/maxf(1.,u.body.max_hp)
func seen_dangers(w)->Array:
	var out=[]
	for f in w.view.foe_tanks():out.append([f.pos(),clampf(float(f.body.weapon_range)+5.,18.,45.)])
	for b in w.view.foe_buildings():
		if b.kind=="turret":out.append([b.pos,31.])
	return out

func safe_point(p:Vector2,dangers:Array)->bool:
	return not dangers.any(func(v):return p.distance_to(v[0])<v[1])
func safe_path(w,u,p:Vector2,dangers:Array)->bool:
	if not safe_point(p,dangers):return false
	var start:Vector2=u.pos()
	var line=PackedVector2Array([p]) if w.sim.field.straight(start,p,u.m.keep) else w.sim.field.route(start,p)
	if line.is_empty() or line[-1].distance_to(p)>4.:return false
	var a:Vector2=start
	var total=0.
	for b in line:
		total+=a.distance_to(b)
		for d in dangers:
			var here:float=a.distance_to(d[0])
			var nearest:float=Geometry2D.get_closest_point_to_segment(d[0],a,b).distance_to(d[0]) if a!=b else here
			# Leaving fire is allowed, but do not pass closer to that enemy or enter another firing arc.
			if nearest+.15<minf(here,d[1]):return false
		a=b
	return total<=start.distance_to(p)*1.6+7.

func command(w,units:Array,o:Dictionary)->bool:
	my_order=true
	var mark=Audit.serial(w)
	var result=w.bot.order(units,o)
	Audit.order_result(w,mark,units,o.type,not result.done.is_empty(),"care",{"patient":patient,"medic":medic,"episode":since,"accepted":result.done.map(func(u):return u.id),"reason":result.get("reason","")})
	my_order=false
	return not result.done.is_empty()
func clear_pair(w,reason:String):
	w.bot.tell("k4_care_end",[patient,medic,reason,actual_mended])
	if Audit.active(w): Audit.record(w,"care_close",{"patient":patient,"medic":medic,"episode":since,"reason":reason,"mended":actual_mended})
	patient=-1;medic=-1;why="";meeting=Vector2.INF;waiting_until=w.view.now()+2.
func check(w):
	var now:float=w.view.now()
	var mine=w.view.of("tank")
	var units={}
	for u in mine:units[u.id]=u
	for id in player_orders.keys():
		# Explicit stop/hold/patrol and queued commands retain ownership; plain idle releases it.
		var u=units.get(id)
		if u==null or (u.order.type=="idle" and not u.order.get("stay",false) and u.queue.is_empty()):player_orders.erase(id)
	if patient>=0:
		for r in reports:w.bot.tell("k4_mend",r)
		if not reports.is_empty():since_mend=now
		reports.clear()
		if not units.has(patient) or not units.has(medic):clear_pair(w,"participant_lost");return
		if why!="" or player_orders.has(patient) or player_orders.has(medic):clear_pair(w,"player_override");return
		if w.bot.clear.held.has(patient) or w.bot.clear.held.has(medic):clear_pair(w,"evacuation_first");return
		if not safe_point(units[medic].pos(),seen_dangers(w)):clear_pair(w,"medic_under_pressure");return
		if now-since>TIMEOUT:clear_pair(w,"timeout");return
	viable=not w.view.foe_tanks().any(func(f):return f.pos().distance_to(w.view.home().at)<32.)
	if not viable and patient>=0:clear_pair(w,"base_defence_first")

func step(w):
	var now:float=w.view.now()
	if not viable or now<interval or now<waiting_until:return
	interval=now+1.
	var own=w.view.of("tank")
	var uu={}
	for u in own:uu[u.id]=u
	if patient<0:
		var injured=own.filter(func(u):return legal(w,u) and ratio(u)<=LOW and u.body.turret_type!="isida")
		if injured.is_empty():return
		var healers=own.filter(func(u):return legal(w,u) and u.body.turret_type=="isida" and ratio(u)>.6 and not u.c.manual and u.order.type in ["idle","attack_move"])
		if healers.is_empty():w.bot.tell("k4_care_wait",["no_available_isida",injured.map(func(u):return u.id)]);return
		var dangers=seen_dangers(w)
		var home:Vector2=w.view.home().at
		var best=-INF
		for u in injured:
			for h in healers:
				var dist:float=u.pos().distance_to(h.pos())
				if dist>55.:
					Audit.record(w,"care_candidate",{"patient":u.id,"medic":h.id,"rejected":"too_far","distance":dist});continue
				if h.pos().distance_to(home)>u.pos().distance_to(home)+6.:
					Audit.record(w,"care_candidate",{"patient":u.id,"medic":h.id,"rejected":"not_fallback_direction","distance":dist});continue
				if not safe_point(h.pos(),dangers):
					Audit.record(w,"care_candidate",{"patient":u.id,"medic":h.id,"rejected":"known_danger","distance":dist});continue
				var p:Vector2=w.sim.field.settle(h.pos().move_toward(home,minf(4.,float(h.body.weapon_range)*.4)),u.m.keep)
				if p.distance_to(h.pos())>float(h.body.weapon_range)*.74:
					Audit.record(w,"care_candidate",{"patient":u.id,"medic":h.id,"rejected":"outside_beam","meeting":p});continue
				if not safe_path(w,u,p,dangers):
					Audit.record(w,"care_candidate",{"patient":u.id,"medic":h.id,"rejected":"no_safe_path","meeting":p});continue
				var score=2.*(1.-ratio(u))+.25*(u.body.hull_mod+u.body.turret_mod)+.001*u.body.max_hp-.014*dist
				Audit.record(w,"care_candidate",{"patient":u.id,"medic":h.id,"score":score,"meeting":p,"distance":dist})
				if score>best:
					best=score;patient=u.id;medic=h.id;meeting=p
		if patient<0:w.bot.tell("k4_care_wait",["no_safe_reachable_medic",injured.map(func(u):return u.id)]);return
		since=now;since_mend=now;started_hp=uu[patient].body.hp;actual_mended=0.
		previously_in_wave=w.wave.has(patient);medic_was_in_wave=w.wave.has(medic)
		w.wave.erase(patient);w.wave.erase(medic)
		w.bot.tell("k4_care_begin",[patient,medic,started_hp,meeting,best,previously_in_wave])
		if Audit.active(w): Audit.record(w,"care_begin",{"patient":patient,"medic":medic,"episode":since,"units":Audit.roster([uu[patient],uu[medic]]),"point":meeting,"score":best,"in_wave":previously_in_wave})
	var u=uu[patient];var h=uu[medic]
	if ratio(u)>=READY:
		var join_wave:bool=previously_in_wave and w.state=="attack" and not w.wave.is_empty()
		var back:Vector2=w.target() if join_wave else w.gather_point()
		if not back.is_finite():back=w.gather_point();join_wave=false
		var group=[u,h] if medic_was_in_wave or not join_wave else [u]
		if command(w,group,{"type":"attack_move","point":back}):
			if join_wave:
				w.wave[u.id]=true
				if medic_was_in_wave:w.wave[h.id]=true
			clear_pair(w,"healed_rejoin" if actual_mended>0. else "health_recovered_source_unconfirmed")
		return
	if h.order.type!="hold" and h.order.type!="idle":
		if not command(w,[h],{"type":"stop"}):return
	var gap:float=u.pos().distance_to(h.pos())
	var here:bool=gap<float(h.body.weapon_range)*.78 and not w.sim.field.blocked(w.sim.fight.eye(h.body),w.sim.fight.body(u.body)).is_finite()
	if here and u.order.type=="idle" and u.order.get("stay",false):
		if now-since_mend>10.:clear_pair(w,"no_effective_heal")
		return
	if here:
		command(w,[u],{"type":"stop"});return
	if not safe_path(w,u,meeting,seen_dangers(w)):clear_pair(w,"route_became_unsafe");return
	if u.order.type=="move" and u.order.get("click",u.order.get("point",Vector2.INF)).distance_to(meeting)<4.:return
	command(w,[u],{"type":"move","point":meeting,"stay":true})
