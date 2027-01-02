extends RefCounted
# Tactical candidate for a GAME bot; combat score is in equivalent healthy M0 units.
# No sim, enemy balances, order queues, observer stream, RNG, or live pointers retained.
# All coefficients below are hypotheses to compare, not measured balance constants.
var public_guns:Dictionary
var contacts={}       # id -> last player-visible attributes, not a pointer
var houses={}
var hq_at={}
var hq_tier={}
var gift_at=-1e9
var gift_observed=false
var goal={}
var returning={}
var gift_notice=false
func _init(types:Dictionary): public_guns=types
func on_notice(side:int,message:String,own:int):
	# This is the side-only gameplay notification emitted AFTER a successful gift spawn.
	if side==own and message=="Подкрепление к первому заводу: танк бесплатно": gift_notice=true
func gift_live(now:float)->bool: return gift_observed and now-gift_at<75.

static func nominal(a:Dictionary)->float:
	var shot:float=(float(a.damage_min)+float(a.damage_max))*.5 if a.has("damage_min") else float(a.get("damage_per_shot",0.))
	if a.has("damage_per_clip"): return float(a.damage_per_clip)/maxf(.1,float(a.charge)+(float(a.clip_size)-1.)*float(a.reload))
	if a.has("damage_per_sec"):
		var burst=float(a.damage_per_sec)
		if a.has("energy_capacity"):
			var active=float(a.energy_capacity)/maxf(1.,a.get("energy_drain",a.get("energy_drain_attack",1.)))
			return burst*active/(active+float(a.reload))
		return burst*.72    # public Vulcan heat/spin approximation
	var cycle=maxf(.1,float(a.get("reload",1.)))
	if a.has("energy_per_shot"): cycle=maxf(cycle,float(a.energy_per_shot)/maxf(1.,a.energy_recharge))
	return shot/cycle

func strength(u)->float:
	var t=u.body
	var gun=public_guns.get(t.turret_type,{})
	var levels=gun.get("levels",[])
	var dps=9. if levels.is_empty() else nominal(levels[clampi(int(t.turret_mod),0,levels.size()-1)])
	# Visible health and visible equipment only; no private upgrades or foe inventory.
	# This is a relative estimate, not a prediction of exact bullets or time to kill.
	return sqrt(maxf(.05,float(t.hp)/140.)*maxf(.2,dps/9.))
func group(units:Array)->float:
	var sum=0.
	for u in units: sum+=strength(u)
	return sum

func observe(view, gift_received:bool, known_hq_tier:Callable):
	var now:float=view.now()
	if gift_received and not gift_observed:
		gift_at=now
		gift_observed=true
	var at_look={}
	for u in view.seen:
		var id:int=u.id
		at_look[id]=true
		var copy={"id":id,"pos":u.pos(),"team":u.team,"kind":u.kind,"time":now}
		if u.building():
			houses[id]=copy
			if u.kind=="hq":
				hq_at[u.team]=now
				hq_tier[u.team]=maxi(int(hq_tier.get(u.team,1)),int(known_hq_tier.call(u)))
		elif u.combat():
			copy["force"]=strength(u)
			contacts[id]=copy
		elif u.kind=="harvester":
			contacts[id]=copy
	for id in houses.keys():
		if not at_look.has(id) and view.in_sight(houses[id].pos): houses.erase(id)
	# Empty cell != dead tank. An old mobile contact can only contribute discounted
	# uncertainty, never a new target or a known death.
	for id in contacts.keys():
		if now-contacts[id].time>155.: contacts.erase(id)

func estimate(team:int,now:float,cycle:float)->Dictionary:
	var age:float=now-float(hq_at.get(team,-1e9))
	var known=0.
	var mobile_reserve=0.
	var factory_reserve=0.
	var gates=0
	var near_turrets=0
	var evidence=[]
	var tier=int(hq_tier.get(team,1))
	for q in contacts.values():
		if q.team!=team or q.kind!="tank": continue
		var lag:float=now-q.time
		if lag<1.5: known+=float(q.force)
		else: mobile_reserve+=float(q.force)*clampf(1.-lag/160.,.15,1.)
		evidence.append([q.id,q.time,q.force])
	# A seen factory has enough time to have assembled more tanks. We don't know
	# whether its owner could afford those orders, so count plausible capacity, not
	# confirmed tanks. Even observing its exterior does not reveal queues/balances.
	var gate_ids=[]
	for q in houses.values():
		if q.team!=team: continue
		if q.kind=="turret": near_turrets+=1
		if q.kind!="factory": continue
		gates+=1
		var fog:float=clampf(now-minf(float(q.time),float(hq_at.get(team,q.time))),0.,120.)
		factory_reserve+=minf(3.,.4+.55*fog/maxf(12.,cycle))
		gate_ids.append([q.id,q.time])
	var blind_reserve=clampf(age/90.,0.,1.5) if gates==0 else .35
	var reserve=mobile_reserve+(factory_reserve+blind_reserve)*(1.+.18*(tier-1))
	return {"team":team,"hq_age":minf(999.,age),"tier_seen":tier,"gates_seen":gates,"gates":gate_ids,
		"contacts":evidence,"visible":known,"mobile_reserve":mobile_reserve,"production_reserve":factory_reserve,
		"uncertainty":reserve,"forecast":known+reserve,"turrets_seen":near_turrets}

var bases_too:=false      # under S an outpost of the other side is a base of theirs and a goal of a wave (war.gd sets it)

func best_goal(team:int,start:Vector2,now:float,home:Vector2)->Dictionary:
	var best={}
	var rank=-INF
	for values in [contacts.values(),houses.values()]:
		for q in values:
			if q.team!=team or not (q.kind in ["separator","harvester"] or bases_too and q.kind=="outpost"): continue
			var age:float=now-q.time
			if age>(12. if q.kind=="harvester" else 60.): continue
			var score:float=(1.5 if q.kind in ["separator","outpost"] else 1.)-age*.012-q.pos.distance_to(home)*.003
			if score>rank:
				rank=score
				best=q.duplicate()
	if not best.is_empty(): return best
	return {"id":-1,"team":team,"kind":"hq","pos":start,"time":hq_at.get(team,-1e9)}

func plan_wave(q:Dictionary,objective:Dictionary,n:int,own:float,now:float,has_threat:bool,rest:bool,night:bool)->Dictionary:
	var is_income:bool=objective.kind!="hq"
	var opportunity=gift_live(now) and is_income
	var need=2 if opportunity else (3 if is_income else 5)
	var seen_recent:bool=q.hq_age<=75. or is_income and now-float(objective.time)<=(60. if objective.kind=="outpost" else 12.)
	var margin:float=(1.25 if is_income else 1.55)*(1.12 if night else 1.)
	# A nearby observed turret matters, not every turret known anywhere on the map.
	var turrets=0
	for b in houses.values():
		if b.team==q.team and b.kind=="turret" and b.pos.distance_to(objective.pos)<34.: turrets+=1
	var guard:float=float(q.forecast)+1.6*turrets+.5 # includes defenders/travel uncertainty
	var action="pressure_income" if is_income else "attack_hq"
	var reason="observed_target_and_margin"
	if has_threat: action="defend"; reason="home_contact"
	elif rest: action="hold"; reason="regroup"
	elif not seen_recent: action="scout"; reason="information_stale"
	elif n<need: action="hold"; reason="few_available"
	elif own<guard*margin: action="hold"; reason="forecast_exceeds_margin"
	var data=q.duplicate()
	# Already evaluated operands, surfaced for reproducible journal reconstruction.
	data.merge({"recent":seen_recent,"home_threat":has_threat,"in_rest":rest,"night":night,"margin":margin,"guard":guard,"near_turrets":turrets,"objective_time":objective.time})
	data.merge({"action":action,"why":reason,"id":objective.id,"goal":objective.kind,"point":objective.pos,
		"own":own,"n":n,"required_n":need,"required_force":guard*margin,"gift_window":opportunity,
		"intended_effect":"interrupt_raw_processing" if objective.kind=="separator" else ("reduce_deliveries" if objective.kind=="harvester" else "damage_hq")})
	return data

func reconsider(own_local:float,seen_local:float,home_threat:bool,goal_missing:bool,goal_old:bool)->String:
	if home_threat: return "home_uncovered"
	if seen_local>0. and own_local<seen_local*.92: return "lost_local_advantage"
	if goal_missing: return "target_no_longer_there"
	if goal_old: return "unconfirmed_expired_target"
	return ""
