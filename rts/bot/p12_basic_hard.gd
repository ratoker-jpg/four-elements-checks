extends RefCounted
# Game-only Hard controller. One selected plan, shared response, simple ore count; no private rival state.
const Expansion=preload("res://rts/bot/p11_expansion.gd")
const Adaptive=preload("res://rts/bot/p12_adaptive_rush.gd")
const QualityIntel=preload("res://rts/bot/k4_intel.gd")
const SCOUT_INTERVAL=60.
const WEAK=.8
const STRONG=1.3
const HOLD=180.           # s a plan stands before another one may replace it
const GAP=30.             # s at least between two changes, even with the house under attack
const CHANGES=4           # plan changes in a match; with the last one the ordinary war takes over for good
const NEAR=40.            # m from the headquarters or an outpost: a tank of theirs there is an attack on the house
const OPENING=720.        # s: so long the weaker side puts everything into tanks; later it studies and upgrades as well
var opening:="bases"
var plan:="bases"
var response:="unknown"    # the reading the bot is acting on
var intel:="unknown"       # the reading of this moment; it becomes the response only when the plan may change
var changes:=0
var changed_at:=0.
var peak:=0                # the most tanks since the last change of plan
var over:=false            # stepped aside for good
var ore:="rich"
var initial_rush:=false
var response_on:=true
var resources_on:=true
var army_quality_v1:=false
var observed:Dictionary={}
var posts:Dictionary={}
var factories:Dictionary={}
var enemy_tier:=1
var new_tier_at:float=-INF
var sight_at:float=-INF
var last_scout:float=-INF
var scout_seen_id:=-1
var opening_logged:=false
var scout_requested:=false
var mine_value:=0.
var enemy_value:=0.
var local_ore:=0.
var next_ore:=0.
var stock_memory:Dictionary={}
var adaptive=Adaptive.new()
var expansion=Expansion.new()
var greedy_post_id:=-1
var last_alert:=false
var saved_builders:=1

static func choose(seed:int,seat:int)->String:
	# Does not consume native RNG or change OFF behavior. Two residues bases, one rush.
	return "rush" if posmod(hash([seed,seat,"p12_basic_opening"]),3)==0 else "bases"

func _init(seed:int,seat:int,q:Dictionary):
	opening=choose(seed,seat) if q.get("opening",true) else "bases"
	plan=opening;initial_rush=opening=="rush"
	response_on=q.get("response",true);resources_on=q.get("resources",true)
	army_quality_v1=q.get("army_quality_v1",false)

func note(b,what:String,data:Array=[]): b.tell("p12_basic",[what]+data)
var late:=false
func weak()->bool: return response=="weak" and not late
func no_attack()->bool: return response=="weak" or response=="equal"
static func stance(r:String)->String: return "hold" if r in ["weak","equal"] else "press" if r in ["strong","greed"] else "open"
func early()->bool: return initial_rush and plan=="rush"
# the ore at the bases held is running out (or gone): a new base comes before any hold or rush
func short()->bool: return ore!="rich"
func scout_due(now:float)->bool: return now>=60. and now-last_scout>=SCOUT_INTERVAL
func light(u)->bool: return u.body.hull_type in ["wasp","hornet"] and u.body.turret_type!="railgun"
# Equivalent public game-unit quality, not a financial price or a prediction of a duel.
static func quality_reach(gun:String,spec:Dictionary,a:Dictionary,d:float)->float:
	var ref:Dictionary=spec.levels[3]
	var reach:float=Tank.rules.scale*float(ref.get("range_min_damage",ref.get("range",0.)))+float(spec.adjust)
	if d>reach:return 0.
	if gun=="railgun":
		var edge:float=float(Tank.tuned.get("railgun",{}).get("edge",Tank.rules.rail_edge))
		return lerpf(1.,edge,clampf(inverse_lerp(Tank.rules.rail_full,reach,d),0.,1.))
	if not a.has("range_min_damage"):return 1.
	var full:float=reach*float(a.range_max_damage)/maxf(.01,float(a.range_min_damage))
	return lerpf(1.,float(a.weak_damage_pct)/100.,clampf(inverse_lerp(full,reach,d),0.,1.))

static func quality_dps(gun:String,spec:Dictionary,a:Dictionary,own:bool)->float:
	var rate:float=QualityIntel.nominal(a)
	# Rail charge and delay can change separately in known own effective numbers.
	if gun=="railgun":rate=(float(a.damage_min)+float(a.damage_max))*.5/maxf(.1,float(a.charge)+float(a.shot_delay))
	# Own known critical perk only; public rival stats must not imply a researched perk.
	if own and gun=="smoky":
		var chance:float=clampf(float(a.get("crit_chance_pct",0.))/100.,0.,1.)
		rate=lerpf(rate,float(a.get("crit_damage",0.))/maxf(.1,float(a.reload)),chance)
	return maxf(0.,rate)*(quality_reach(gun,spec,a,0.)+quality_reach(gun,spec,a,15.)+quality_reach(gun,spec,a,30.))/3.

func price(b,u)->float:
	var t=u.body
	var old:float=b.view.purse.tank_price(t.hull_type,t.turret_type)
	if not army_quality_v1:return old
	var own:bool=u.team==b.team
	if not own and not b.sim.visible_to(b.team,u):return 0. # only visible observations are cached by observe()
	var book:Dictionary=b.view.k4_public_guns()
	var gun:String=t.turret_type
	var spec:Dictionary=book.get(gun,{})
	if spec.is_empty():return old
	var a:Dictionary=t.stats if own else spec.levels[clampi(int(t.turret_mod),0,spec.levels.size()-1)]
	var ref:Dictionary=book.smoky
	var normal:float=maxf(.01,quality_dps("smoky",ref,ref.levels[0],false))
	return b.view.purse.tank_price("wasp","smoky")*sqrt(maxf(0.,float(t.hp))/65.*quality_dps(gun,spec,a,own)/normal)
func value(b,list:Array)->float:
	var sum:=0.
	for u in list:sum+=price(b,u)
	return sum
func current(b)->Array: return b.view.seen.filter(func(u):return u.alive and b.sim.visible_to(b.team,u))

static func strength(mine:float,seen:float,fresh:bool)->String:
	# Stale intelligence can never imply a smaller enemy army.
	var theirs=maxf(seen,mine) if not fresh else seen
	if mine<WEAK*theirs:return "weak"
	if fresh and mine>STRONG*theirs and mine>0.:return "strong"
	return "equal"

func weakest_post(b,list:Array):
	var target=null;var least=INF
	for u in current(b):
		if u.kind!="outpost" or not adaptive.turret_safe(b,u.at):continue
		var score=value(b,list.filter(func(v):return v.pos().distance_to(u.at)<32.))
		if score<least or (is_equal_approx(score,least) and target!=null and u.id<target.id):least=score;target=u
	return target

func observe(b):
	var v=b.view;var now:float=v.now();var seen=current(b);var tanks=seen.filter(func(u):return u.combat());var tier_before=enemy_tier
	for u in seen:
		if u.combat():
			observed[u.id]={"value":price(b,u),"pos":u.pos(),"time":now};sight_at=now
			enemy_tier=maxi(enemy_tier,v.purse.tank_tier(u.body.hull_type,u.body.turret_type))
		elif u.kind=="outpost":posts[u.id]={"pos":u.at,"time":now,"ready":u.progress>=1.}
		elif u.kind=="factory":factories[u.id]={"pos":u.at,"time":now}
		elif u.kind=="turret" and u.progress>=1.:enemy_tier=maxi(enemy_tier,2)
		# A visible HQ alone never refreshes army freshness; no hidden purse or lab queue.
	for records in [observed,posts,factories]:
		for id in records.keys():
			if not seen.any(func(u):return u.id==id) and v.in_sight(records[id].pos):records.erase(id)
	for id in observed.keys():
		if now-float(observed[id].time)>SCOUT_INTERVAL:observed.erase(id)
	mine_value=value(b,v.of("tank"));enemy_value=0.
	for r in observed.values():enemy_value+=float(r.value)
	var fresh=now-sight_at<=SCOUT_INTERVAL
	if not fresh:enemy_value=maxf(enemy_value,mine_value)
	var next_response=strength(mine_value,enemy_value,fresh) if sight_at>-INF else "unknown"
	var p=weakest_post(b,tanks);greedy_post_id=-1
	if p!=null and mine_value>0. and v.of("tank").size()>=3:
		var guards=value(b,tanks.filter(func(u):return u.pos().distance_to(p.at)<32.))
		if guards<mine_value*WEAK and value(b,tanks)<mine_value*WEAK and enemy_value<=mine_value/WEAK and (p.progress<1. or guards==0.):greedy_post_id=p.id;next_response="greed"
	if enemy_tier>tier_before:new_tier_at=now
	if now-new_tier_at<=SCOUT_INTERVAL and value(b,tanks)<mine_value*WEAK and enemy_value<=mine_value/WEAK and v.of("tank").size()>=3:next_response="greed"
	if not response_on:next_response="unknown"
	if next_response!=intel:
		intel=next_response;note(b,"response",[intel,mine_value,enemy_value,fresh,posts.size(),factories.size(),enemy_tier,greedy_post_id])
		if army_quality_v1:note(b,"army_quality_v1",[mine_value,enemy_value,mine_value/maxf(.01,enemy_value),fresh,v.of("tank").size(),observed.size()])
	var alert=factories.size()>=2 and posts.is_empty() and now>=240.
	if alert!=last_alert:last_alert=alert;note(b,"factory_warning",[alert,factories.size(),posts.size()])

static func ore_phase(local:float,other:float,threshold:float)->String:
	if local<=.01:return "empty" if other<=.01 else "exhausted" # telemetry only; native handles exhausted/late play
	return "low" if local<=threshold else "rich"

func count_ore(b):
	if not resources_on:return
	var v=b.view;var own=v.done("hq")+v.done("outpost");var others=v.starts()
	var near_stock:=0.;var distant_stock:=0.
	for d in b.sim.works.deposits.list:
		if d.endless:continue # public starting geometry and stock, hidden remaining stock is never read
		if v.in_sight(d.at):stock_memory[d.at]=float(d.left)
		var amount:float=stock_memory.get(d.at,float(d.full)) # only public initial stock or previously visible stock
		if own.any(func(u):return u.at.distance_to(d.at)<45.):near_stock+=amount
		else:
			var ours:=INF
			for u in own:ours=minf(ours,u.at.distance_to(d.at))
			var theirs:=INF
			for z in others:theirs=minf(theirs,z.pos.distance_to(d.at))
			if ours<=theirs+.01:distant_stock+=amount
	local_ore=near_stock;next_ore=distant_stock
	var phase=ore_phase(local_ore,next_ore,maxf(320.,160.*v.of("harvester").size()))
	if phase!=ore:ore=phase;note(b,"resource",[ore,local_ore,next_ore])

func attacked(b)->bool:
	var houses:Array=b.view.done("hq")+b.view.done("outpost")
	return current(b).any(func(u):return u.combat() and houses.any(func(h):return h.at.distance_to(u.pos())<NEAR))

# One change of the plan (rush or bases) and of the stance (hold, press or neither) together, one line with its reason.
func change(b,to_plan:String,to_response:String,why:String):
	changes+=1;changed_at=b.view.now();peak=b.view.of("tank").size()
	note(b,"plan_change",[changes,plan,stance(response),to_plan,stance(to_response),why])
	response=to_response
	transition(b,to_plan,why)

# What the reading of the moment asks for is taken up only if the plan has stood long enough, or the house is attacked,
# or half of the army is gone; and no more than CHANGES times.
func decide(b):
	var n:int=b.view.of("tank").size();peak=maxi(peak,n)
	var p=b.view.purse
	if not over and (b.war.starved() or (p.supply()>=p.cap() and p.spare()<3)):
		over=true
		if plan!="bases" or stance(response)!="open":change(b,"bases","unknown","nothing_to_wait_for")
		response="unknown"
	if over:return
	var to_plan:=plan
	if intel in ["weak","equal"] and not (intel=="equal" and initial_rush and sight_at==-INF):to_plan="bases"
	elif intel in ["strong","greed"]:to_plan="rush"
	if short() and intel not in ["weak","strong","greed"]:to_plan="bases"
	if to_plan==plan and stance(intel)==stance(response):
		response=intel        # the same plan, a finer reading of it
		return
	var quiet:float=b.view.now()-changed_at
	var why:="held_3_min" if quiet>=HOLD else ""
	if why=="" and quiet>=GAP:
		if attacked(b):why="home_attacked"
		elif peak>=4 and n*2<peak:why="army_halved"
	if why=="":return
	if changes>=CHANGES-1:
		over=true;change(b,"bases","unknown",why+" last_change")
		return
	change(b,to_plan,intel,why+" "+intel)

func transition(b,to:String,why:String):
	if to==plan:return
	var before=plan;plan=to;initial_rush=false;b.p12_rush_active=false
	note(b,"transition",[before,to,why])
	b.choose_style("rush" if to=="rush" else "economy")

func refresh(b):
	late=b.view.now()>=OPENING
	if not opening_logged:opening_logged=true;note(b,"opening",[opening])
	adaptive.observe(b.war)
	observe(b);count_ore(b)
	if initial_rush and b.war.waves>0:
		initial_rush=false;note(b,"opening_release",["first_native_wave",b.war.waves])
	decide(b)        # already accepted construction is not cancelled
	b.p12_rush_active=early() and not weak() and not short()
	b.cfg["builders"]=1 if b.p12_rush_active else saved_builders
	# Only one expansion decision owner and one army policy; keep cached expansion/scout state for transitions.
	b.p12_adaptive=adaptive if plan=="rush" else null
	var expand=short() or (not weak() and (plan=="bases" or not early()))
	if not expand:expansion.selected_kind="";expansion.destination=null;expansion.booked=0.
	b.base.expansion=expansion if expand else null
	if weak() or b.p12_rush_active:
		if b.tech_progression!=null:b.tech_progression.close();b.tech_progression=null
	# native tech controller is restored by Bot after this refresh; no artificial tier lock after opening.
	if b.war.scout>=0 and not b.view.of("tank").any(func(u):return u.id==b.war.scout):
		note(b,"scout_lost",[b.war.scout]);b.war.scout=-1;scout_seen_id=-1

func scout_sent(b,id:int):
	last_scout=b.view.now();scout_seen_id=id;scout_requested=false;note(b,"scout_sent",[id,last_scout])

func needs_scout(b)->bool:
	if b.view.of("tank").any(func(u):return light(u) and not b.war.wave.has(u.id)):scout_requested=false;return false
	for f in b.view.done("factory"):
		if f.job.queue.any(func(q):return q.get("hull","") in ["wasp","hornet"] and q.get("gun","")!="railgun"):return false
	if not scout_requested:scout_requested=true;note(b,"scout_replacement_priority",[])
	return true

func outer_anchor(w)->Vector2:
	var h=w.view.home();var rivals=w.rivals()
	if h==null or rivals.is_empty():return Vector2.INF
	var enemy:Vector2=rivals[0].pos;var outer=h
	for p in w.view.done("outpost"):
		if p.at.distance_to(enemy)<outer.at.distance_to(enemy):outer=p
	for turn in [0.,.5,-.5,1.,-1.]:
		var x:Vector2=w.sim.field.settle(outer.at+outer.at.direction_to(enemy).rotated(turn)*25.,3.)
		if w.sim.field.space(x)>=3. and w.bot.base.spots.clear_of_lanes(x,4.) and not w.bot.base.spots.blocks_dock(x,4.):return x
	return Vector2.INF

func launch_override(w,list:Array)->int:
	# -1 baseline, 0 hold, 1 use selected adaptive launch. Greed may override global stale estimate, never local threat.
	if not response_on:return -1
	if no_attack():return 0
	if response=="greed" or response=="strong":return 1
	return -1
