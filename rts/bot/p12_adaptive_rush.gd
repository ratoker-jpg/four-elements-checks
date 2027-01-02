extends RefCounted
# Fictional RTS policy experiment. OFF-default, no engine/price changes. Both rush roles stay T1.
# All enemy unit reads below are current visible observations, or copied earlier visible records.
const FRESH:=30.
const POST_MARGIN:=1.10
const POST_KNOWN_MARGIN:=.85
const ADVANTAGE:=1.35
const FINISH_MARGIN:=1.80
const TURRET_PAD:=6.
const HOLD_SECONDS:=25.
const LOCAL:=32.
const MAX_POSTS:=2
var known_posts:Dictionary={}
var destroyed_posts:Dictionary={}
var seen_turrets:Dictionary={}
var observed_at:float=-INF
var hq_at:float=-INF
var access_pos:=Vector2.INF
var access_since:float=-INF
var gate_granted:=false
var gate_reason:=""
var goal_pos:=Vector2.INF
var goal_kind:=""
var goal_id:=-1
var wave_high_n:=0
var probe_pos:=Vector2.INF
var probes:=0
var dest=null
var dest_count:=-1
var dest_at:float=-INF
var notes:Dictionary={}

func note(b,kind:String,data:Array=[]):
	notes[kind]=int(notes.get(kind,0))+1
	b.tell("p12_adaptive",[kind]+data)

func visible(b)->Array:
	return b.view.seen.filter(func(u):return u.alive and b.sim.visible_to(b.team,u))

func current_tanks(b)->Array:
	return visible(b).filter(func(u):return u.combat())

func observe(w):
	var b=w.bot;var v=w.view;var now:float=v.now();var seen=visible(b)
	for u in seen:
		if u.combat() or u.kind in ["hq","outpost","builder","harvester"]:observed_at=now
		if u.kind=="hq":hq_at=now
		if u.kind=="outpost":
			if not known_posts.has(u.id):note(b,"post_first_seen",[u.id,u.at,u.progress])
			known_posts[u.id]={"pos":u.at,"time":now,"ready":u.progress>=1.}
		if u.kind=="turret" and u.progress>=1.:seen_turrets[u.id]={"pos":u.at,"time":now}
	# A lost sighting is NOT a destruction. Only current visible empty cells invalidate old memory.
	for id in known_posts.keys():
		if seen.any(func(u):return u.id==id):continue
		if v.in_sight(known_posts[id].pos):
			note(b,"post_no_longer_visible_at_clear_cell",[id,known_posts[id].pos])
			known_posts.erase(id)
	for id in seen_turrets.keys():
		if not seen.any(func(u):return u.id==id) and v.in_sight(seen_turrets[id].pos):seen_turrets.erase(id)

func gone(u,b):
	# Native destruction signal is filtered by our own recent known ID AND currently visible static cell.
	# No hidden enemy HP or unseen death classification. Cancellation/demolition never unlocks this path.
	if not known_posts.has(u.id):return
	var z:Dictionary=known_posts[u.id]
	if b.view.now()-float(z.time)>3. or not b.view.in_sight(z.pos):return
	if u.kind!="outpost" or u.hp_left>.001:return
	destroyed_posts[u.id]={"pos":z.pos,"time":b.view.now()}
	known_posts.erase(u.id)
	note(b,"visible_post_destroyed",[u.id,z.pos])
	grant(b,"visible_native_post_destroyed",z.pos)

func grant(b,why:String,at:Vector2):
	if gate_granted:return
	gate_granted=true;gate_reason=why
	note(b,"own_expansion_unlocked",[why,at])

func turret_radius(b)->float:
	var r:Dictionary=b.sim.traits.rule("turret")
	return maxf(float(r.range),float(r.get("upgrade",{}).get("range",r.range)))+TURRET_PAD

func turret_safe(b,p:Vector2)->bool:
	if not p.is_finite():return false
	var radius=turret_radius(b)
	for z in seen_turrets.values():
		if z.pos.distance_to(p)<radius:return false
	for u in visible(b):
		if u.kind=="turret" and u.progress>=1. and u.at.distance_to(p)<radius:return false
	return true

func lane_safe(b,from:Vector2,to:Vector2)->bool:
	if not from.is_finite() or not to.is_finite():return false
	var radius=turret_radius(b)
	for z in seen_turrets.values():
		var nearest_point=Geometry2D.get_closest_point_to_segment(z.pos,from,to)
		if nearest_point.distance_to(z.pos)<radius:return false
	return true

func known_power(w)->float:
	# Do not treat unknown enemy army as zero. Include native 100s ghost memory and a conservative two cheap-tank floor.
	var b=w.bot
	return maxf(w.view.purse.tank_price("wasp","smoky")*2.,maxf(w.view.known_power(),w.power(current_tanks(b))))

func mean_pos(list:Array)->Vector2:
	if list.is_empty():return Vector2.INF
	var p:=Vector2.ZERO
	for u in list:p+=u.pos()
	return p/float(list.size())

func defenders(b,point:Vector2,reach:float=LOCAL)->Array:
	return current_tanks(b).filter(func(u):return u.pos().distance_to(point)<reach)

func posts_now(b)->Array:
	return visible(b).filter(func(u):return u.kind=="outpost")

func nearest(list:Array,p:Vector2):
	if list.is_empty():return null
	var best=null;var distance:=INF
	for u in list:
		var d:float=u.pos().distance_squared_to(p)
		if d<distance or (is_equal_approx(d,distance) and best!=null and u.id<best.id):best=u;distance=d
	return best

func post_target(b,from:Vector2):
	if b.p12_basic!=null:return b.p12_basic.weakest_post(b,current_tanks(b))
	var best=null;var score:=INF
	for u in posts_now(b):
		# Sites under construction first, safe ones before turret-protected ones, stable ID ties.
		var x:float=from.distance_to(u.at)+(0. if u.progress<1. else 70.)+(0. if turret_safe(b,u.at) else 160.)
		if x<score or (is_equal_approx(x,score) and best!=null and u.id<best.id):best=u;score=x
	return best

func launch_ready(n:int,mine:float,known:float,local:float,post_visible:bool,fresh:bool,home_safe:bool)->bool:
	if not home_safe or not fresh:return false
	if post_visible and n>=3 and mine>=local*POST_MARGIN and mine>=known*POST_KNOWN_MARGIN:return true
	return n>=4 and mine>=known*ADVANTAGE

func launch(w,list:Array)->bool:
	var b=w.bot;observe(w)
	if w.view.now()<w.next_wave or not w.threats().is_empty():return w.told(false,["p12_adaptive_home_or_rest",list.size()])
	var p=post_target(b,mean_pos(list));var local:float=w.power(defenders(b,p.at)) if p!=null else 0.
	var fresh:bool=w.view.now()-observed_at<=FRESH
	var mine:float=w.power(list);var known=known_power(w)
	var go=launch_ready(list.size(),mine,known,local,p!=null,fresh,true)
	if b.p12_basic!=null:
		var q=b.p12_basic
		if q.response=="greed":go=list.size()>=3 and (p!=null or q.enemy_tier>=2)
		elif q.response=="strong":go=list.size()>=3 and q.mine_value>q.enemy_value*q.STRONG
		elif q.no_attack():go=false
	if b.p13_rush_v2!=null:
		# In this gated branch, native no-post count four is not a permanent floor. All non-count conditions remain.
		var context:bool=launch_ready(maxi(list.size(),4),mine,known,local,p!=null,fresh,true)
		if b.p12_basic!=null:
			var q=b.p12_basic
			if q.response=="greed":context=p!=null or q.enemy_tier>=2
			elif q.response=="strong":context=q.mine_value>q.enemy_value*q.STRONG
			elif q.no_attack():context=false
		go=b.p13_rush_v2.ready(w,list,mine,known,local,p!=null,fresh,context)
	if go:
		goal_kind="post" if p!=null else "access";goal_id=p.id if p!=null else -1;goal_pos=p.at if p!=null else access_anchor(w,null)
		wave_high_n=list.size();access_since=-INF;access_pos=Vector2.INF
		if w.k4_intel!=null:w.k4_intel.goal={}
		note(b,"launch_visible_post" if p!=null else "launch_visible_advantage",[list.size(),mine,known,local,goal_id,goal_pos])
	return w.told(go,["p12_adaptive_go" if go else "p12_adaptive_wait_intel_or_strength",list.size(),mine,known,local,fresh])

func scout_point(w,s,normal:Vector2)->Vector2:
	# Alternate known public second deposit zone and the native home-approach scan.
	probe_pos=Vector2.INF
	if probes%2==0:
		var map_id:String=w.sim.stage.map_file.get_file().get_basename().trim_prefix("map_")
		var zones:Array=w.sim.econ.s.bases.maps.get(map_id,{}).get("zones",[]).duplicate(true)
		if zones.is_empty():
			for z in w.sim.stage.map.data.get("bases",[]):
				if int(z.get("n",0))==2:zones.append({"name":"second","at":z.at})
		var best:=INF
		for z in zones:
			if z.name!="second":continue
			var p:Vector2=w.sim.stage.map.pt(z.at)
			var d=p.distance_to(s.pos)
			if d<best:best=d;probe_pos=p.move_toward(w.view.home().at,10.)
		if probe_pos.is_finite() and turret_safe(w.bot,probe_pos):return probe_pos
	probe_pos=Vector2.INF
	return normal

func scout_sent(b):
	probes+=1
	note(b,"scout_route",["public_second_zone" if probe_pos.is_finite() else "native_hq_scan",probe_pos])

func scout_probe_done(w,u)->bool:
	if not probe_pos.is_finite() or u.pos().distance_to(probe_pos)>24. or not w.view.in_sight(probe_pos):return false
	note(w.bot,"scout_public_zone_observed",[u.id,probe_pos])
	probe_pos=Vector2.INF
	return true

func access_anchor(w,post)->Vector2:
	var h:Vector2=w.view.home().at
	var rivals=w.rivals()
	if rivals.is_empty():return Vector2.INF
	var enemy:Vector2=rivals[0].pos
	var p:Vector2=post.at if post!=null else enemy
	var pull:Vector2=p.direction_to(h)
	if pull.length_squared()<.01:pull=Vector2.LEFT
	# Stay outside public maximum turret range; don't close onto an intact HQ without a finish gate.
	for far in ([18.,24.,32.,40.,52.] if post!=null else [48.,58.,68.,78.]):
		for a in [0.,.45,-.45,.9,-.9,1.3,-1.3]:
			var q:Vector2=w.sim.field.settle(p+pull.rotated(a)*far,2.5)
			if q.distance_to(enemy)<38. or not turret_safe(w.bot,q):continue
			if w.sim.field.space(q)<3.:continue
			var front=mean_pos(w.view.of("tank").filter(func(u):return w.wave.has(u.id)))
			if front.is_finite() and not lane_safe(w.bot,front,q):continue
			return q
	return Vector2.INF

func current_enemy_hq(b):
	for u in visible(b):
		if u.kind=="hq":return u
	return null

func finish_allowed(w,out:Array,hq)->bool:
	if w.bot.p12_basic!=null and w.bot.p12_basic.response=="strong" and known_posts.is_empty():
		return hq!=null and turret_safe(w.bot,hq.at) and out.size()>=3 and w.bot.p12_basic.mine_value>w.bot.p12_basic.enemy_value*w.bot.p12_basic.STRONG
	if hq==null or out.size()<6 or w.view.now()-hq_at>FRESH or not known_posts.is_empty():return false
	if not turret_safe(w.bot,hq.at):return false
	return w.power(out)>=known_power(w)*FINISH_MARGIN

func aim(w,kind:String,target,p:Vector2):
	var id:int=target.id if target!=null else -1
	if kind!=goal_kind or id!=goal_id:
		note(w.bot,"retarget",[goal_kind,goal_id,kind,id,p])
		access_since=-INF;access_pos=Vector2.INF
	goal_kind=kind;goal_id=id;goal_pos=p

func order_at(w,out:Array,target)->bool:
	if target==null or not visible(w.bot).has(target):return false
	if not turret_safe(w.bot,target.pos()):return false
	var ready=out.filter(func(u):return u.pos().distance_to(target.pos())<32. and (not target.building() or u.body.turret_type!="isida") and not (u.order.type=="attack" and u.order.get("target")==target))
	if ready.is_empty():return false
	var accepted=w.bot.order(ready,{"type":"attack","target":target}).done
	if not accepted.is_empty():note(w.bot,"accepted_focus_"+target.kind,[target.id,accepted.map(func(u):return u.id)])
	return not accepted.is_empty()

func move_group(w,out:Array,p:Vector2,hold:=false):
	if not p.is_finite() or not turret_safe(w.bot,p):return
	if not lane_safe(w.bot,mean_pos(out),p):
		w.finish_wave("p12_adaptive_observed_turret_lane");return
	if hold:
		var late=w.astray(out,p,9.)
		if not late.is_empty():w.drive(late,"move",p,true)
	else:
		if w.formation(out,p):return
		var late=w.astray(out,p,9.)
		if not late.is_empty():w.drive(late,"attack_move",p)

func check_hold(w,out:Array,p:Vector2):
	var now:float=w.view.now()
	var group=out.filter(func(u):return u.pos().distance_to(p)<20.)
	var safe:bool=p.is_finite() and w.view.in_sight(p) and turret_safe(w.bot,p) and group.size()>=3 and defenders(w.bot,p,LOCAL).is_empty() and not current_tanks(w.bot).any(func(u):return u.pos().distance_to(p)<LOCAL+4.)
	# Confirm visible access relative to an observed enemy base; never infer global enemy base count from fog.
	var actual_enemy_context:bool=now-observed_at<=FRESH or now-hq_at<=FRESH or not known_posts.is_empty() or not destroyed_posts.is_empty()
	if not safe or not actual_enemy_context:access_since=-INF;access_pos=Vector2.INF;return
	if not access_pos.is_finite() or p.distance_to(access_pos)>8.:access_pos=p;access_since=now;note(w.bot,"containment_started",[p,group.size()]);return
	if now-access_since>=HOLD_SECONDS:grant(w.bot,"visible_uncontested_access_25s",p)

func attack(w,out:Array):
	var b=w.bot;observe(w)
	if out.is_empty():w.finish_wave("p12_adaptive_lost");return
	var waiting=w.tanks().filter(func(u):return not w.wave.has(u.id) and u.pos().distance_to(w.gather_point())<25.)
	if waiting.size()>=4:
		for u in waiting:w.wave[u.id]=true
		w.followed.append([snappedf(w.view.now(),.1),waiting.size()]);out.append_array(waiting)
		note(b,"reinforcement_group",[waiting.size()])
	wave_high_n=maxi(wave_high_n,out.size())
	var mid=mean_pos(out);var close=current_tanks(b).filter(func(u):return out.any(func(v):return v.pos().distance_to(u.pos())<LOCAL))
	if not close.is_empty():
		var own_here=out.filter(func(u):return close.any(func(v):return v.pos().distance_to(u.pos())<LOCAL+4.) )
		if w.power(own_here)<w.power(close)*.90 or (wave_high_n>=5 and out.size()<=floori(wave_high_n*.65)):
			if b.p13_rush_v2!=null:b.p13_rush_v2.recall(w,out.size(),wave_high_n,w.power(own_here),w.power(close))
			note(b,"retreat_bad_trade",[out.size(),wave_high_n,w.power(own_here),w.power(close)])
			w.finish_wave("p12_adaptive_bad_trade");return
	if out.size()<2 and w.view.now()-w.since>20.:w.finish_wave("p12_adaptive_thin");return
	var p=post_target(b,mid)
	var hq=current_enemy_hq(b)
	var focus=null
	# Fight actual observed nearby defenders before any building or worker objective.
	var defending=close.filter(func(u):return turret_safe(b,u.pos()))
	if p!=null:
		for u in defenders(b,p.at):
			if turret_safe(b,u.pos()) and not defending.has(u):defending.append(u)
	if not defending.is_empty():focus=nearest(defending,mid);aim(w,"defender",focus,focus.pos())
	elif p!=null and turret_safe(b,p.at):
		var workers=visible(b).filter(func(u):return u.kind=="builder" and p.progress<1. and u.pos().distance_to(p.at)<20. and turret_safe(b,u.pos()))
		focus=nearest(workers,p.at) if not workers.is_empty() else p
		aim(w,"post_builder" if focus.kind=="builder" else "outpost",focus,focus.pos())
	elif finish_allowed(w,out,hq):focus=hq;aim(w,"known_one_base_finish",hq,hq.at)
	else:
		var a=access_anchor(w,p)
		var workers=visible(b).filter(func(u):return u.kind=="harvester" and turret_safe(b,u.pos()) and a.is_finite() and u.pos().distance_to(a)<26. and mid.distance_to(u.pos())<38.)
		if not workers.is_empty():focus=nearest(workers,mid);aim(w,"visible_harvester",focus,focus.pos())
		else:
			if not a.is_finite():w.finish_wave("p12_adaptive_no_safe_access");return
			aim(w,"hold_access",null,a);check_hold(w,out,a);move_group(w,out,a,true);return
	# When a visible target becomes protected/hidden, immediately use the access hold rather than chase into fog.
	if focus!=null and order_at(w,out,focus):return
	if focus!=null and visible(b).has(focus):move_group(w,out,focus.pos())

func home_safe(b)->bool:
	return b.view.hq()!=null and b.view.hq().alive and b.view.of("builder").size()>0 and b.view.of("harvester").size()>0 and defenders(b,b.view.hq().at,45.).is_empty()

func public_group(b,d)->String:
	if d.has("stock_group"):return str(d.stock_group)
	var best:=INF;var label:=""
	for z in b.sim.stage.map.data.get("bases",[]):
		var p:Vector2=b.sim.stage.map.pt(z.at);var gap=p.distance_to(d.at)
		if gap<best:
			best=gap
			label="home" if int(z.n)==1 else "second" if int(z.n)==2 else "third" if int(z.n)==3 else ""
	return label

func ore_site(b):
	var v=b.view;var h=v.hq();var best:=INF;var pick=null
	for d in b.sim.works.deposits.list:
		if d.endless or not v.explored(d.at) or public_group(b,d)=="home" or d.at.distance_to(h.at)<45.:continue
		if v.of("outpost").any(func(u):return u.at.distance_to(d.at)<34.):continue
		# Exact stock only when presently seen; otherwise initial publicly known stock is an estimate.
		var ore:float=float(d.left) if v.in_sight(d.at) else float(d.full)
		if ore<=40. or not turret_safe(b,d.at) or not defenders(b,d.at,29.).is_empty():continue
		var enemy_half:bool=v.starts().any(func(s):return s.pos.distance_to(d.at)<h.at.distance_to(d.at))
		if enemy_half and (not v.in_sight(d.at) or not v.of("tank").any(func(u):return u.pos().distance_to(d.at)<25.)):continue
		if visible(b).any(func(u):return u.building() and u.at.distance_to(d.at)<29.):continue
		var toward:Vector2=d.at+d.at.direction_to(h.at)*(float(d.r)+8.)
		if not turret_safe(b,toward):continue
		var line=b.sim.field.route(h.at+h.get_meta("front")*9.,toward)
		if line.is_empty() or line[-1].distance_to(toward)>9.:continue
		var length:=0.;var valid:=true
		for k in line.size()-1:
			length+=line[k].distance_to(line[k+1])
			if not v.explored(line[k]) or not turret_safe(b,line[k]) or not defenders(b,line[k],18.).is_empty():valid=false;break
		if not valid:continue
		var x:float=length+(0. if public_group(b,d)==("second" if b.base.count("outpost")==0 else "third") else 35.)
		if x<best:best=x;pick=d
	return pick

func can_expand(b,keep:float)->bool:
	if not gate_granted or not home_safe(b) or b.view.done("factory").is_empty() or not b.base.posts.open("outpost"):return false
	var n:int=b.base.count("outpost")
	if n>=MAX_POSTS or n>b.view.done("outpost").size():return false
	if b.sim.works.stats[b.team].tanks<2 or b.view.purse.minerals<b.view.purse.price("outpost")+keep:return false
	if dest==null or dest_count!=n or b.view.now()-dest_at>=20. or (b.view.in_sight(dest.at) and dest.left<=40.) or not turret_safe(b,dest.at) or not defenders(b,dest.at,29.).is_empty():
		dest=ore_site(b);dest_count=n;dest_at=b.view.now()
		if dest!=null:note(b,"own_post_site_selected",[n+2,dest.at,gate_reason])
	return dest!=null

func anchor(b,otherwise:Vector2)->Vector2:
	if dest==null:return otherwise
	return dest.at+dest.at.direction_to(b.view.hq().at)*(float(dest.r)+8.)

func legal_site(b,p:Vector2)->bool:
	return gate_granted and dest!=null and home_safe(b) and turret_safe(b,p) and defenders(b,p,29.).is_empty() and p.distance_to(dest.at)<=26.
