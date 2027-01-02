extends RefCounted
const K4Field=preload("res://rts/bot/k4_field.gd")
const K4Audit=preload("res://rts/bot/k4_audit.gd")
var k4_intel=null
var k4_faction=null
var k4_care=null
# The army: gathering, scouting, waves, falling back, defending the base and the harvesters, raids and the finish.
var bot
var sim
var view
var state="hold"         # hold | attack | back
var wave={}              # ids of the machines sent out
var waves=0
var since=0.             # when the state began
var next_wave=0.
var scout=-1
var scouted={}           # team -> time its start was last looked at, by eyes that got there
var sent={}              # team -> when somebody was last sent to look
var raiders={}           # id -> time to come home
var next_raid=200.
var ambush={}            # ids of those who lie in wait in the wood by the road
var lain=0               # how many times somebody went there
var rounds=0             # raids that took a way round
var defended=0.
var threat_at=Vector2.INF
var attacks=[]           # [time, machines] of every launch
var home=Vector2.INF
var aim=-1               # the side the last wave was aimed at
var chosen=-1
var sieges=0
var grab                  # the detachment for the objects with buffs (grab.gd)
var posts={}             # id -> place it holds in a blockade
var sieged=-999.         # when the last one began
var hunted=0.            # when an enemy digger was last seen during it
var exits_={}            # start -> the ways down from that base
var shut=INF             # since when the fist is being gathered
var lines_={}            # [start, goal] -> the two roads between them
var routed={}            # id -> [side it was sent at, the point of the other road it goes by, INF for the short one]
var detours=0            # packs sent by the other road
var followed=[]          # [time, machines] of every pack that went after a wave: no launch, and an attack all the same

# An isolated, opt-in low-HP HQ push. The target is a unit already in the current player's view.
var finish_target=null
var finish_ending=false
var finish_attempt={}
var finish_blocked={}
var finish_best=INF
var finish_progress_at=0.
var finish_sample_at=0.
var finish_events=[]

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	grab=preload("res://rts/bot/grab.gd").new(self)
	k4_intel=K4Field.setup(self)
	if k4_intel!=null: k4_intel.bases_too=preload("res://rts/s_rules.gd").lab_tiers(sim.econ)
	k4_faction=preload("res://rts/bot/k4_faction.gd").setup(self)
	k4_care=preload("res://rts/bot/k4_care.gd").setup(self)

# A free patch in front of the base, off the lane of the harvesters.
func gather_point()->Vector2:
	if bot.p12_basic!=null and bot.p12_basic.no_attack():
		var guard:Vector2=bot.p12_basic.outer_anchor(self)
		if guard.is_finite():return guard
	if sim.diagnostic_predicate((home.is_finite()),bot.team,"war:55:1"): return home
	var hq=view.home()
	var front:Vector2=hq.get_meta("front")
	var inward=hq.at.direction_to(Vector2.ZERO)
	for turn in [0.,.3,-.3,.6,-.6,1.,-1.,1.5,-1.5]:
		for far in [34.,28.,42.]:
			var p:Vector2=hq.at+(inward*.7+front*.3).normalized().rotated(turn)*far
			if sim.diagnostic_predicate((sim.field.space(p)<6.),bot.team,"war:62:3"): continue
			if sim.diagnostic_predicate((not bot.base.spots.clear_of_lanes(p,5.) or bot.base.spots.blocks_dock(p,5.)),bot.team,"war:63:3"): continue
			if sim.diagnostic_predicate((sim.field.route(hq.at+front*9.,p).is_empty()),bot.team,"war:64:3"): continue
			home=p
			return home
	home=sim.field.settle(hq.at+front*30.,3.)
	return home

# The ways out of a base: the feet of the ramps by it, the nearest to the other side first. A flat base has no ramps:
# there the road to the other base is followed, and then the one that is left when the first way out is shut.
const NEAR=70.
const LEAVES=45.          # metres of road from the base to the way out
const APART=26.           # so far from the first one is the second
func exits(of_base:Vector2,towards:Vector2)->Array:
	var key=[of_base,towards]
	if sim.diagnostic_predicate((exits_.has(key)),bot.team,"war:77:1"): return exits_[key]
	var map=sim.stage.map
	var out=[]
	for q in map.data.get("ramps",[]):
		var c:Vector2=map.pt([float(q.cell[0])+float(q.size[0])*.5,float(q.cell[1])+float(q.size[1])*.5])
		if sim.diagnostic_predicate((c.distance_to(of_base)>NEAR),bot.team,"war:82:2"): continue
		var down:Vector2={"+x":Vector2.RIGHT,"-x":Vector2.LEFT,"+z":Vector2.DOWN,"-z":Vector2.UP}[q.down]
		var long=float(q.size[0] if down.x!=0. else q.size[1])*4.
		var foot:Vector2=sim.field.settle(c+down*(long*.5+8.),2.5)
		# down and away from the base: a ramp inside it leads nowhere out
		if sim.diagnostic_predicate((foot.distance_to(of_base)<c.distance_to(of_base)),bot.team,"war:87:2"): continue
		if sim.diagnostic_predicate((not out.any(func(o): return o.distance_to(foot)<25.)),bot.team,"war:88:2"): out.append(foot)
	var plain=way_out(of_base,towards,[])
	if sim.diagnostic_predicate((out.is_empty() and plain),bot.team,"war:90:1"): out.append(sim.field.settle(plain[0],2.5))
	if sim.diagnostic_predicate((out.size()==1 and plain),bot.team,"war:91:1"):
		var wall=[]
		var r=int(APART*.5)
		for x in range(-r,r+1):
			for y in range(-r,r+1): if sim.diagnostic_predicate((x*x+y*y<=r*r),bot.team,"war:95:27"): wall.append(out[0]+Vector2(x,y)*2.)
		var other=way_out(of_base,towards,wall)
		# a road all round the map is no way out worth guarding
		if sim.diagnostic_predicate((other and other[1]<plain[1]*2.),bot.team,"war:98:2"):
			var p:Vector2=sim.field.settle(other[0],2.5)
			if sim.diagnostic_predicate((p.distance_to(out[0])>=APART-4.),bot.team,"war:100:3"): out.append(p)
	out.sort_custom(func(a,b): return a.distance_squared_to(towards)<b.distance_squared_to(towards))
	exits_[key]=out
	return out

# Where the road between two bases leaves the first one, and how long the road is; [] when there is none.
func way_out(a:Vector2,b:Vector2,shut:Array)->Array:
	var line=sim.field.route(a+a.direction_to(b)*14.,b+b.direction_to(a)*14.,shut)
	# the net gives the nearest it can get to when the way is closed
	if sim.diagnostic_predicate((line.is_empty() or line[-1].distance_to(b)>40.),bot.team,"war:109:1"): return []
	var run=0.
	var at=null
	for i in line.size()-1:
		run+=line[i].distance_to(line[i+1])
		if sim.diagnostic_predicate((at==null and run>=LEAVES),bot.team,"war:114:2"): at=line[i+1]
	return [at,run] if at!=null else []

func drive(list:Array,type:String,p:Vector2,stay:=false)->bool:
	if sim.diagnostic_predicate((list.is_empty()),bot.team,"war:118:1"): return false
	return not bot.order(list,{"type":type,"point":sim.field.settle(p,2.5),"stay":stay}).done.is_empty()

const WALLS=11.          # metres from the middle of a headquarters to the place a push drives to
# Those who are not already going there. drive_in: how near the end of a plain drive has to be, for a headquarters: who
# drives to its walls is going to it. Called back to "stand and fight" in every other decision, the waves danced about in
# front of the base and hardly ever got to shoot at it.
func astray(list:Array,p:Vector2,slack:float,drive_in:=0.)->Array:
	return list.filter(func(u):
		if sim.diagnostic_predicate((u.order.type=="attack"),bot.team,"war:127:2"): return false
		if sim.diagnostic_predicate((u.order.type in ["attack_move","move"]),bot.team,"war:128:2"): return u.order.get("click",u.order.point).distance_to(p)>(slack if u.order.type=="attack_move" else maxf(slack,drive_in))
		return u.pos().distance_to(p)>slack+6.)

func power(list:Array)->float:
	var sum=0.
	for u in list: sum+=view.value(u)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("army_power_evaluated",bot.team,"War.power",{"units":list.map(func(u): return u.id),"power":sum,"metric":"price_mod_hp"})
	return sum

func tanks()->Array:
	var eligible=k4_before_care_tanks()
	return eligible if k4_care==null else k4_care.available(eligible)

func k4_before_care_tanks()->Array: return view.of("tank").filter(func(u): return u.id!=scout and not raiders.has(u.id) and not grab.has(u.id) and (bot.base.posts.center==null or not bot.base.posts.center.guard(u.id)))

# ---------- one decision ----------
func strategy_state()->Dictionary:
	return {"state":state,"wave":wave.duplicate(),"scout":scout,"raiders":raiders.duplicate(),"ambush":ambush.duplicate(),"routed":routed.duplicate(true),"aim":aim,"chosen":chosen,"grab_pad":grab.pad,"grab_squad":grab.squad.duplicate(),"next_wave":next_wave,"waves":waves,"since":since}

func step():
	if k4_care!=null and view.home()!=null: k4_care.check(self)
	if not sim.diagnostic_full.is_valid():
		step_actual()
		return
	var before=strategy_state()
	step_actual()
	var after=strategy_state()
	if before!=after: sim.diagnostic_event("war_strategy_changed",bot.team,"War.step",{"before":before,"after":after})

func step_actual():
	if sim.diagnostic_predicate((view.home()==null),bot.team,"war:140:1"): return
	if bot.p12_adaptive!=null: bot.p12_adaptive.observe(self)
	if sim.diagnostic_predicate((finish_step()),bot.team,"war:141:1"): return
	if bot.p12_basic!=null and bot.p12_basic.no_attack() and state in ["attack","siege"]: finish_wave("p12_basic_hold")
	if bot.p13_door!=null and bot.p13_door.army_step(self):return
	if sim.diagnostic_predicate((defend()),bot.team,"war:142:1"):
		# the step ends here: the detachment is called off now, or it turns back when the enemy slips out of sight
		if sim.diagnostic_predicate((grab.pad>=0),bot.team,"war:144:2"): grab.dismiss(10.)
		return
	if bot.p12_basic!=null: scouting() # independent scout, also while a wave is out
	if bot.base.posts.center!=null and bot.base.posts.center.step(self): return
	if k4_care!=null: k4_care.step(self)
	if not bot.p12_rush_active or waves>0: grab.step()     # the point in the middle stays in play whatever the plan
	if sim.diagnostic_predicate((state=="hold"),bot.team,"war:147:1"): hold()
	elif sim.diagnostic_predicate((state=="siege"),bot.team,"war:148:1"): siege()
	elif sim.diagnostic_predicate((state=="attack"),bot.team,"war:149:1"): attack()
	else: fall_back()

# ---------- an opt-in finish, before the ordinary defence, raid and wave decisions ----------
# JSON.parse_string produces floats for numeric array entries. Validate the entire mask before selecting
# a seat, accept only whole in-range numbers, and never turn strings or fractions into a seat.
static func finish_team_enabled(q:Dictionary,team:int,seats:int)->bool:
	if typeof(q.get("on"))!=TYPE_BOOL or not q.on or team<0 or team>=seats: return false
	var mask=q.get("teams")
	if not mask is Array: return false
	if mask.is_empty(): return true
	var selected=false
	for raw in mask:
		if not (raw is int or raw is float): return false
		var n=float(raw)
		if not is_finite(n) or n!=floorf(n) or n<0. or n>=seats: return false
		if int(n)==team: selected=true
	return selected

func finish_enabled()->bool:
	return finish_team_enabled(sim.econ.k4.finish_hq,bot.team,sim.sides.size())

func finish_available()->Array:
	# All mobile combat units, not workers or turrets; an evacuation from a reactor still takes priority.
	return view.of("tank").filter(func(u): return u.combat() and not bot.clear.held.has(u.id))

func finish_ordered(u)->bool:
	return finish_target!=null and u.order.type=="attack" and u.order.get("target")==finish_target

func finish_log(event:String,reason:="",accepted:=0):
	# A journal entry must never read current HP from a hidden HQ (including on release).
	var visible:bool=view.visible_enemy_hq(finish_target)
	var list=view.of("tank").filter(func(u): return finish_ordered(u))
	finish_events.append({"at":snappedf(view.now(),.1),"event":event,"reason":reason,
		"target":finish_target.id,"enemy_team":finish_target.team,"visible":visible,
		"hp":finish_target.hp_left if visible else null,"full":finish_target.full if visible else null,
		"ordered":list.size(),"firing":list.filter(func(u): return u.c.firing).size(),"accepted":accepted})
	bot.tell("finish_hq",[event,reason,finish_target.team,list.size()])

func finish_release(reason:String):
	finish_log("end",reason)
	finish_blocked[finish_target.id]=view.now()+float(sim.econ.k4.finish_hq.retry_s)
	if sim.diagnostic_predicate((reason=="no_progress"),bot.team,"war:191:1"): finish_blocked[finish_target.id]=view.now()+float(sim.econ.k4.finish_hq.stall_s)
	finish_ending=true

func finish_released()->bool:
	# Clear only this target's outstanding direct orders; the old AI otherwise skips all attack orders in astray().
	# On a dead HQ the engine itself finishes the order. No new target is selected on stale intelligence.
	var list=view.of("tank").filter(func(u): return finish_ordered(u))
	if sim.diagnostic_predicate((not list.is_empty()),bot.team,"war:198:1"):
		if sim.diagnostic_predicate((not bot.may()),bot.team,"war:199:2"): return false
		bot.order(list,{"type":"stop"})
		if sim.diagnostic_predicate((view.of("tank").any(func(u): return finish_ordered(u))),bot.team,"war:201:2"): return false
	finish_target=null
	finish_ending=false
	finish_attempt.clear()
	wave.clear()
	state="hold"
	since=view.now()
	return true

func finish_step()->bool:
	if sim.diagnostic_predicate((finish_target==null and not finish_enabled()),bot.team,"war:211:1"): return false
	var q:Dictionary=sim.econ.k4.finish_hq
	var now=view.now()
	var list=finish_available()
	if sim.diagnostic_predicate((finish_target!=null),bot.team,"war:215:1"):
		if sim.diagnostic_predicate((not finish_ending),bot.team,"war:216:2"):
			if sim.diagnostic_predicate((not finish_enabled()),bot.team,"war:217:3"): finish_release("switch_off")
			elif sim.diagnostic_predicate((not view.visible_enemy_hq(finish_target)),bot.team,"war:218:3"): finish_release("no_current_sight")
			elif sim.diagnostic_predicate((finish_target.hp_left<=0.),bot.team,"war:219:3"): finish_release("destroyed")
			elif sim.diagnostic_predicate((finish_target.hp_left>finish_target.full*float(q.hp_fraction)),bot.team,"war:220:3"): finish_release("repaired")
			elif sim.diagnostic_predicate((view.of("tank").is_empty()),bot.team,"war:221:3"): finish_release("no_army")
			elif sim.diagnostic_predicate((finish_target.hp_left<finish_best-1.),bot.team,"war:222:3"):
				finish_best=finish_target.hp_left
				finish_progress_at=now
			elif sim.diagnostic_predicate((now-finish_progress_at>=float(q.stall_s)),bot.team,"war:225:3"): finish_release("no_progress")
		if sim.diagnostic_predicate((finish_ending),bot.team,"war:226:2"): return not finish_released()
	else:
		if sim.diagnostic_predicate((list.is_empty() or not bot.may()),bot.team,"war:228:2"): return false
		var targets=view.seen.filter(func(u):
			return (view.visible_enemy_hq(u) and u.full>0. and u.hp_left>0. and u.hp_left<=u.full*float(q.hp_fraction)
				and now>=float(finish_blocked.get(u.id,0.)) and list.any(func(t): return t.pos().distance_to(u.at)<=float(q.near_m))))
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("finish_hq_eligible",bot.team,"War.finish_step",{"targets":targets.map(func(u): return {"id":u.id,"team":u.team}),"army":list.map(func(u): return u.id),"threshold":q.hp_fraction,"near_m":q.near_m})
		if sim.diagnostic_predicate((targets.is_empty()),bot.team,"war:232:2"): return false
		targets.sort_custom(func(a,b): return a.hp_left/a.full<b.hp_left/b.full or (a.hp_left/a.full==b.hp_left/b.full and a.id<b.id))
		finish_target=targets[0]
		finish_best=finish_target.hp_left
		finish_progress_at=now
		finish_sample_at=now+5.
		finish_attempt.clear()
		# Release the scout, raiders, point detachment and ambush rather than leaving most tanks on obsolete missions.
		scout=-1
		raiders.clear()
		ambush.clear()
		grab.dismiss(10.)
		posts.clear()
		routed.clear()
		wave.clear()
		state="attack"
		since=now
		aim=finish_target.team
		chosen=aim
		finish_log("start","visible_low_hp")
	# Stay in the finish branch even if all orders are already present or the bot must wait for its APM gap.
	wave.clear()
	for u in list: wave[u.id]=true
	var fresh=list.filter(func(u):
		return not finish_ordered(u) and now>=float(finish_attempt.get(u.id,-999.))+float(q.retry_s))
	if sim.diagnostic_predicate((not fresh.is_empty() and bot.may()),bot.team,"war:257:1"):
		var done:Array=bot.order(fresh,{"type":"attack","target":finish_target}).done
		for u in fresh: finish_attempt[u.id]=now
		if sim.diagnostic_predicate((not done.is_empty()),bot.team,"war:260:2"): finish_log("order","direct_attack",done.size())
	if sim.diagnostic_predicate((now>=finish_sample_at),bot.team,"war:261:1"):
		finish_sample_at=now+5.
		finish_log("sample","progress")
	return true

# ---------- the decisive push ----------
# The match has gone on long: everything goes to the other headquarters, past the guards, and nothing turns back.
# Two such waves make a race to the walls, so a match between equals still ends.
func decisive()->bool: return view.now()>=float(bot.cfg.all_in)

# Under S, late in a match: nothing is being dug and there is no money for a machine. Waiting brings nothing then — the
# whole army goes for a headquarters, however old the news of it is. Held until money comes in again.
var broke_since:=-1.
var old_since:=-1.      # note 445: the old rule run beside the new one, for the journal only
func old_starved()->bool:
	if not preload("res://rts/s_rules.gd").lab_tiers(sim.econ) or view.now()<900. or view.purse.minerals>=150. or view.of("harvester").any(func(u): return u.order.type=="gather" and u.order.get("dep")!=null):
		old_since=-1.
		return false
	if old_since<0.: old_since=view.now()
	return view.now()-old_since>=60.
func starved()->bool:
	if bot.p14!=null and bot.p14.on("p14_income_window"):
		var fresh:bool=bot.p14.starved(bot)
		var old:=old_starved()
		if fresh!=old: bot.tell("p14_income",["new_only" if fresh else "old_only",view.purse.minerals])      # note 445
		return fresh
	if not preload("res://rts/s_rules.gd").lab_tiers(sim.econ) or view.now()<900. or view.purse.minerals>=150. or view.of("harvester").any(func(u): return u.order.type=="gather" and u.order.get("dep")!=null):
		broke_since=-1.
		return false
	if broke_since<0.: broke_since=view.now()
	return view.now()-broke_since>=60.

# ---------- defence ----------
# Enemy tanks near anything of the own; with nothing to fear at home, near anything of an ally.
func threats()->Array:
	var reach=float(bot.cfg.defend)
	var mine=view.buildings()+view.of("harvester")+view.of("builder")
	var foes=view.foe_tanks()
	var near=foes.filter(func(u):
		return mine.any(func(v): return v.pos().distance_to(u.pos())<reach))
	if sim.diagnostic_predicate((near.is_empty() and state!="attack"),bot.team,"war:279:1"):
		near=foes.filter(func(u):
			return view.friends.any(func(v): return v.pos().distance_to(u.pos())<reach))
	return near

func at_their_base()->bool:
	var p=target()
	return p.is_finite() and view.of("tank").filter(func(u): return wave.has(u.id) and u.pos().distance_to(p)<60.).size()>=3

func defend()->bool:
	var near=threats()
	if sim.diagnostic_predicate((near.is_empty()),bot.team,"war:290:1"):
		threat_at=Vector2.INF
		bot.tell("guard",[])
		return false
	var hq=view.home()
	near.sort_custom(func(a,b): return a.pos().distance_squared_to(hq.at)<b.pos().distance_squared_to(hq.at))
	var p:Vector2=near[0].pos()
	# the scout goes on: called back a step before the goal it left the bot sure that there was nobody
	var all=view.of("tank").filter(func(u): return u.id!=scout)
	# an ambush stays hidden until the enemy is upon it or has got past to the base
	var sprung:bool=ambush.is_empty() or p.distance_to(bot.cover.hideout)<20. or p.distance_to(hq.at)<30.
	var at_home=all.filter(func(u): return not wave.has(u.id) and (sprung or not ambush.has(u.id)))
	bot.tell("guard",["enemy",near.size(),p,at_home.size()])
	if sim.diagnostic_predicate((breakout(near,at_home)),bot.team,"war:303:1"): return true
	# the wave comes back only when the base itself cannot hold and the enemy's is still far
	if sim.diagnostic_predicate((state=="attack" and bot.cfg.smart and not decisive() and p.distance_to(hq.at)<45. and near.size()>=3 and power(near)>power(at_home)*1.3 and not at_their_base()),bot.team,"war:305:1"):
		state="back"
		since=view.now()
		next_wave=view.now()+float(bot.cfg.rest)
		wave.clear()
		at_home=all
		bot.tell("back",["recall",near.size()])
	if sim.diagnostic_predicate((at_home.is_empty()),bot.team,"war:312:1"): return false
	if sim.diagnostic_predicate((threat_at.is_finite() and threat_at.distance_to(p)<14. and view.now()-defended<6.),bot.team,"war:313:1"): return false
	var list=astray(at_home,p,14.)
	if sim.diagnostic_predicate((list.is_empty()),bot.team,"war:315:1"): return false
	if sim.diagnostic_predicate((drive(list,"attack_move",p)),bot.team,"war:316:1"):
		threat_at=p
		defended=view.now()
		return true
	return false

const SHUT=60.
# Shut in: the enemy stands at a way down. Not one by one into it: the fist is gathered first and goes at once.
func breakout(near:Array,at_home:Array)->bool:
	var hq=view.home()
	var p:Vector2=near[0].pos()
	# waiting is for a while only, and not in the decisive phase: two bots each waiting for the other drew a match
	if sim.diagnostic_predicate((not bot.cfg.smart or decisive() or p.distance_to(hq.at)<40. or at_home.is_empty()),bot.team,"war:328:1"): return false
	var ways=exits(hq.at,Vector2.ZERO)
	if sim.diagnostic_predicate((not ways.any(func(w): return w.distance_to(p)<30.)),bot.team,"war:330:1"): return false
	if sim.diagnostic_predicate((view.buildings().any(func(b): return near.any(func(f): return f.pos().distance_to(b.pos())<22.))),bot.team,"war:331:1"): return false
	var there=near.filter(func(f): return f.pos().distance_to(p)<35.)
	if sim.diagnostic_predicate((view.now()-shut>SHUT*3.),bot.team,"war:333:1"): shut=INF
	# who stood there a moment ago and has stepped out of sight stands there still: counted by what is in sight alone the
	# tanks went in at two, turned home at seven, lost sight of the five and went in again, one after another
	var hidden=0.
	var ids=there.map(func(f): return f.id)
	if sim.diagnostic_predicate((shut!=INF),bot.team,"war:338:1"): for id in view.ghosts:
		var seen_=view.ghosts[id]
		if sim.diagnostic_predicate((seen_.kind=="tank" and seen_.pos.distance_to(p)<35. and not id in ids),bot.team,"war:340:2"): hidden+=seen_.value
	if sim.diagnostic_predicate((power(at_home)<(power(there)+hidden)*1.15),bot.team,"war:341:1"):
		if sim.diagnostic_predicate((shut==INF),bot.team,"war:342:2"): shut=view.now()
		if sim.diagnostic_predicate((view.now()-shut>SHUT),bot.team,"war:343:2"): return false
		var g=gather_point()
		bot.tell("guard",["gather",near.size(),p,at_home.size(),there.size()])
		# Whoever was sent at the enemy is called back, however near to the gathering place that enemy stands; whoever is
		# idle is told to wait there ("stay"), or it runs off to help one that is being shot at (rts/defend.gd).
		var out_=at_home.filter(func(u):
			if sim.diagnostic_predicate((u.order.type=="idle" and not u.order.get("stay",false)),bot.team,"war:349:3"): return true
			if sim.diagnostic_predicate((u.order.type=="attack_move"),bot.team,"war:350:3"):
				var to:Vector2=u.order.get("click",u.order.point)
				if sim.diagnostic_predicate((to.distance_to(p)<to.distance_to(g)),bot.team,"war:352:4"): return true
			return not astray([u],g,15.).is_empty())
		return drive(out_,"move",g,true) if out_ else true
	var list=astray(at_home,p,14.)
	return drive(list,"attack_move",p) if list else true

# ---------- the blockade ----------
# Much stronger than what is known of the other side: before storming, hold the ways down from its base, kill the
# diggers and take the endless ore. Choked, or after two and a half minutes, everything goes in.
const SIEGE=150.
const DRY_SIEGE=60.
const PACK=4
func siege_worth(list:Array)->bool:
	if k4_intel!=null: return false
	if sim.diagnostic_predicate((not bot.cfg.smart or decisive() or view.now()-sieged<240. or list.size()<PACK*3),bot.team,"war:365:1"): return false
	if sim.diagnostic_predicate((power(list)<view.known_power()*1.6),bot.team,"war:366:1"): return false
	var p=target()
	return p.is_finite() and not exits(p,view.home().at).is_empty()

func siege():
	var out=view.of("tank").filter(func(u): return wave.has(u.id))
	var p=target()
	if sim.diagnostic_predicate((not p.is_finite() or out.size()<PACK*2 or decisive()),bot.team,"war:373:1"):
		if sim.diagnostic_predicate((decisive() and out),bot.team,"war:374:2"): state="attack"
		else: finish_wave("siege_small")
		return
	var ways=exits(p,view.home().at)
	var places=ways.slice(0,clampi(out.size()/PACK,1,ways.size()))
	# the rich places nobody can dig dry, the nearest to that base first, while there are machines to spare: some maps
	# have three of them, and with all three taken nobody was left for the main way
	var rich=sim.works.deposits.list.filter(func(d): return d.endless)
	rich.sort_custom(func(a,b): return a.at.distance_squared_to(p)<b.at.distance_squared_to(p))
	for d in rich:
		if sim.diagnostic_predicate((out.size()>=(places.size()+1)*PACK),bot.team,"war:384:2"): places.append(d.at+d.at.direction_to(view.home().at)*(d.r+6.))
	for g in view.ghosts.values():
		if sim.diagnostic_predicate((g.kind=="harvester" and view.now()-g.time<5.),bot.team,"war:386:2"): hunted=view.now()
	# the target may have changed in the middle of the siege, and a base may have no way out and no endless ore by it
	if sim.diagnostic_predicate((places.is_empty() or view.now()-since>SIEGE or view.now()-since>DRY_SIEGE and view.now()-hunted>DRY_SIEGE),bot.team,"war:388:1"):
		state="attack"
		posts.clear()
		return
	# at the main way the weaker side gets no time to gather: outgunned there, back home
	var at_main=view.foe_tanks().filter(func(f): return f.pos().distance_to(places[0])<35.)
	if sim.diagnostic_predicate((power(at_main)>power(out)*1.1),bot.team,"war:394:1"):
		finish_wave("siege_weak")
		return
	for id in posts.keys():
		if sim.diagnostic_predicate((not wave.has(id) or posts[id]>=places.size()),bot.team,"war:398:2"): posts.erase(id)
	for i in places.size():
		var held=out.filter(func(u): return posts.get(u.id,-1)==i)
		# the first place takes the rest
		var want=PACK if i>0 else out.size()-PACK*(places.size()-1)
		for u in out:
			if sim.diagnostic_predicate((held.size()>=want),bot.team,"war:404:3"): break
			if sim.diagnostic_predicate((not posts.has(u.id)),bot.team,"war:405:3"):
				posts[u.id]=i
				held.append(u)
		if sim.diagnostic_predicate((held.is_empty()),bot.team,"war:408:2"): continue
		var prey=view.seen.filter(func(e): return e.kind=="harvester" and e.pos().distance_to(places[i])<45.)
		if sim.diagnostic_predicate((prey),bot.team,"war:410:2"):
			var list=held.filter(func(u): return not (u.order.type=="attack" and u.order.get("target")==prey[0]))
			if sim.diagnostic_predicate((list and not bot.order(list,{"type":"attack","target":prey[0]}).done.is_empty()),bot.team,"war:412:3"): return
		var list_=astray(held,places[i],10.)
		if sim.diagnostic_predicate((list_ and drive(list_,"attack_move",places[i])),bot.team,"war:414:2"): return
	# reinforcements from home
	var waiting=tanks().filter(func(u): return not wave.has(u.id) and u.pos().distance_to(gather_point())<25.)
	if sim.diagnostic_predicate((waiting.size()>=PACK),bot.team,"war:417:1"):
		followed.append([snappedf(view.now(),.1),waiting.size()])
		for u in waiting: wave[u.id]=true

# ---------- at home ----------
func hold():
	var g=gather_point()
	if bot.p12_basic!=null:
		pass # dedicated scout already has its turn; no independent raiders/ambush overriding response.
	elif not bot.p12_rush_active:
		if sim.diagnostic_predicate((scouting()),bot.team,"war:424:1"): return
		if sim.diagnostic_predicate((raid()),bot.team,"war:425:1"): return
		if sim.diagnostic_predicate((lie_in_wait()),bot.team,"war:426:1"): return
	elif bot.p12_adaptive!=null:
		scouting() # active scout does not veto an eligible independent group.
	elif view.now()<270. or tanks().size()<3:
		if scouting(): return
	var all=tanks()
	var list=bot.p13_rush.select(self,all) if bot.p13_rush!=null and bot.p12_adaptive!=null else all
	var n=list.size()
	if sim.diagnostic_predicate((n>0 and launch_now(list)),bot.team,"war:429:1"):
		wave={}
		ambush.clear()
		for u in list: wave[u.id]=true
		if sim.diagnostic_predicate((scout>=0 and not bot.cfg.smart),bot.team,"war:433:2"): scout=-1
		var choke=false if bot.p12_adaptive!=null or (bot.p12_rush_active and waves==0) else siege_worth(list)
		state="siege" if choke else "attack"
		if k4_intel!=null and K4Audit.active(self): K4Audit.record(self,"wave_commit",{"wave":wave.keys(),"goal":k4_intel.goal,"state":state})
		since=view.now()
		if sim.diagnostic_predicate((choke),bot.team,"war:437:2"):
			sieged=since
			hunted=since
			posts.clear()
			sieges+=1
		waves+=1
		attacks.append([snappedf(view.now(),.1),n])
		bot.tell("wave",["siege" if choke else "attack",n])
		if sim.diagnostic_predicate((choke),bot.team,"war:445:2"): siege()
		else: attack()
		return
	if bot.p13_rush!=null and bot.p12_adaptive!=null:bot.p13_rush.gather(self,all)
	var late=all.filter(func(u): return not ambush.has(u.id) and u.order.type=="idle" and not u.order.has("help") and u.pos().distance_to(g)>18.)
	if sim.diagnostic_predicate((late),bot.team,"war:449:1"): drive(late,"attack_move",g)

# A third of those at home, three at most, stands behind trees by the road to the base. Long guns and medics do not.
func lie_in_wait()->bool:
	var p:Vector2=bot.cover.hideout
	if sim.diagnostic_predicate((not p.is_finite()),bot.team,"war:454:1"):
		ambush.clear()
		return false
	var fit=tanks().filter(func(u): return not u.body.turret_type in ["railgun","isida"])
	for id in ambush.keys(): if sim.diagnostic_predicate((not fit.any(func(u): return u.id==id)),bot.team,"war:458:26"): ambush.erase(id)
	var many=0 if tanks().size()<5 else mini(int(bot.cfg.cover.squad),fit.size()/3)
	if sim.diagnostic_predicate((ambush.size()<many),bot.team,"war:460:1"):
		fit.sort_custom(func(a,b): return a.pos().distance_squared_to(p)<b.pos().distance_squared_to(p) or (a.pos()==b.pos() and a.id<b.id))
		for u in fit: if sim.diagnostic_predicate((ambush.size()<many and not ambush.has(u.id)),bot.team,"war:462:16"): ambush[u.id]=true
	var list=astray(fit.filter(func(u): return ambush.has(u.id)),p,3.)
	if sim.diagnostic_predicate((list.is_empty()),bot.team,"war:464:1"): return false
	lain+=1
	return drive(list,"move",p,true)

# The answer of launch_now() with its numbers kept for the window of the developer.
func told(go:bool,why:Array)->bool:
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("wave_launch_decision",bot.team,"War.told",{"go":go,"reason":why,"scouted":scouted,"sent_cooldown_values":sent,"wave_number":waves,"state":state})
	bot.tell("launch",why)
	return go
func launch_now(list:Array)->bool:
	if bot.p12_basic!=null and bot.p12_basic.launch_override(self,list)==0:return told(false,["p12_basic_hold",bot.p12_basic.response,bot.p12_basic.ore])
	if bot.p12_adaptive!=null: return bot.p12_adaptive.launch(self,list)
	if bot.p12_rush_active:
		var now:float=view.now()
		var n:int=list.size()
		if now<270. or now<next_wave or not threats().is_empty(): return told(false,["p12_wait_or_home_threat",n])
		if n<3: return told(false,["p12_small_wave",n])
		# First sortie target, not a result guarantee; later sorties need legal visible/local strength.
		var go:bool=waves==0 or power(list)>=view.known_power()*.8 or n>=8
		if go and k4_intel!=null: k4_intel.goal={}
		return told(go,["p12_first_sortie" if waves==0 and go else "p12_continue" if go else "p12_regroup",n])
	if k4_intel!=null: return K4Field.dispatch(self,list)
	var n=list.size()
	var now=view.now()
	# no big wave before this time (bot.json, "big_after"): the pairs of raid() go all the same
	if sim.diagnostic_predicate((now<float(bot.cfg.get("big_after",0))),bot.team,"war:476:1"): return told(false,["early",float(bot.cfg.get("big_after",0))-now])
	# no wave leaves a base that is being fought over
	if sim.diagnostic_predicate((now<next_wave or not threats().is_empty()),bot.team,"war:478:1"): return told(false,["rest",next_wave-now] if now<next_wave else ["threat"])
	# never wait for more than the energy lets be built
	var need:int=mini(bot.plan("wave"),n+int(maxi(0,view.purse.spare())/2.6))
	need=maxi(need,3)
	var first:float=bot.plan("first")
	var mine=power(list)
	var theirs=view.known_power()
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("wave_launch_context",bot.team,"War.launch_now",{"n":n,"need":need,"own_power":mine,"known_enemy_power":theirs,"first":first,"since":since,"margin":bot.cfg.margin,"all_in_after":bot.cfg.all_in,"scouted":scouted,"ghosts":view.ghosts,"list":list.map(func(u): return u.id)})
	# a side that shows next to nothing is punished early
	if sim.diagnostic_predicate((bot.cfg.smart and waves==0 and now>150. and not blind_night() and n>=5 and theirs<mine*.3 and scouted.size()>0),bot.team,"war:486:1"): return told(true,["punish",n,mine,theirs])
	if sim.diagnostic_predicate((now<first),bot.team,"war:487:1"): return told(false,["first",first-now,n,need])
	if sim.diagnostic_predicate((not bot.cfg.smart),bot.team,"war:488:1"): return told(n>=need,["go" if n>=need else "few",n,need])
	var full=view.purse.spare()<3
	# in the dark a far attack leaves only when somebody has looked there lately, or with strength to spare
	if sim.diagnostic_predicate((blind_night() and not decisive()),bot.team,"war:491:1"):
		var go:bool=n>=need and mine>=theirs*float(bot.cfg.margin)*float(bot.cfg.night.margin) and now-since>60.
		return told(go,["go" if go else "dark",n,need,mine,theirs])
	# late in the match only everything at once breaks a defended base
	var capped=full and view.purse.supply()>=view.purse.cap()
	if sim.diagnostic_predicate((decisive()),bot.team,"war:496:1"):
		var go:bool=n>=8 and (capped or n>=int(bot.cfg.wave_max) or mine>theirs*1.5 or (full and now-since>120.))
		return told(go,["go" if go else "all_in",n,8,mine,theirs])
	# the defender fights at home with his reinforcements: go only when clearly stronger, or with no room to grow
	if sim.diagnostic_predicate((n>=need and mine>=theirs*float(bot.cfg.margin)),bot.team,"war:500:1"): return told(true,["go",n,need,mine,theirs])
	var go:bool=n>=8 and (full or now-since>180.) and mine>=theirs*.8
	return told(go,["go" if go else ("few" if n<need else "weak"),n,need,mine,theirs,float(bot.cfg.margin)])

# Night, and the news from the enemy's side is old.
func blind_night()->bool:
	if sim.diagnostic_predicate((not bot.cfg.has("night") or view.daylight()>=.5),bot.team,"war:506:1"): return false
	return not scouted.values().any(func(t): return view.now()-t<float(bot.cfg.night.news))

# The starts of the rivals, the nearest first; of two equally far the one met first going round from the own
# front. In the order of the map every side of a free-for-all went to look at, and to raid, the first seat.
func rivals()->Array:
	var hq=view.home()
	var front:Vector2=hq.get_meta("front")
	var key=func(q): return Vector2(roundf(hq.at.distance_to(q.pos)/10.),front.angle_to(q.pos-hq.at)*sim.works.build.hand(bot.team))
	var out=view.starts()
	out.sort_custom(func(a,b): return key.call(a)<key.call(b))
	return out

# ---------- the wave ----------
func target()->Vector2:
	if bot.p12_adaptive!=null and state=="attack" and bot.p12_adaptive.goal_pos.is_finite(): return bot.p12_adaptive.goal_pos
	if k4_intel!=null and state=="attack" and not k4_intel.goal.is_empty():
		chosen=k4_intel.goal.team; aim=chosen
		return k4_intel.goal.pos
	var hq=view.home()
	var best=INF
	var pick=Vector2.INF
	# the nearest headquarters wins the match: the marked starts of those still playing
	var starts=rivals()
	for s in starts:
		var d=s.pos.distance_to(hq.at)
		# of several rivals the weaker is worth a longer road: what was seen of each
		if sim.diagnostic_predicate((bot.cfg.smart and starts.size()>1),bot.team,"war:529:2"):
			var strength=0.
			for g in view.ghosts.values(): if sim.diagnostic_predicate((g.kind=="tank" and g.team==s.team),bot.team,"war:531:34"): strength+=g.value
			d*=1.+minf(1.,strength/200.)*.5
			if sim.diagnostic_predicate((s.team==aim),bot.team,"war:533:3"): d*=.8          # a choice made is not thrown away for a small difference
		if sim.diagnostic_predicate((d<best),bot.team,"war:534:2"):
			best=d
			pick=s.pos
			chosen=s.team
	aim=chosen
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("war_target_selected",bot.team,"War.target",{"target_team":chosen,"position":pick,"score":best,"marked_starts":starts,"known_ghosts":view.ghosts})
	return pick

func attack():
	var out=view.of("tank").filter(func(u): return wave.has(u.id))
	if bot.p12_adaptive!=null:
		bot.p12_adaptive.attack(self,out)
		return
	if k4_intel!=null and K4Field.review(self,out): return
	var p=target()
	if sim.diagnostic_predicate((not p.is_finite() or out.is_empty() or (bot.cfg.smart and not decisive() and out.size()<maxi(2,int(bot.plan("wave")*.3)) and view.now()-since>20.)),bot.team,"war:544:1"):
		finish_wave("no_target" if not p.is_finite() else ("lost" if out.is_empty() else "thin"))
		return
	# reinforcements leave in a bunch, not one by one
	# in the decisive push nobody stands about: an idle crowd left by the way would block the others for good
	var waiting=tanks().filter(func(u): return not wave.has(u.id) and (u.pos().distance_to(gather_point())<25. or decisive() and u.order.type=="idle"))
	if sim.diagnostic_predicate((waiting.size()>=(4 if bot.cfg.smart else 99)),bot.team,"war:550:1"):
		for u in waiting: wave[u.id]=true
		followed.append([snappedf(view.now(),.1),waiting.size()])
		out.append_array(waiting)
	var foes=view.foe_tanks()
	if sim.diagnostic_predicate((finish_off(out,foes)),bot.team,"war:555:1"): return
	# at the enemy's base there is no turning back
	if sim.diagnostic_predicate((bot.cfg.retreat>0. and foes and not at_their_base() and not decisive()),bot.team,"war:557:1"):
		var front=out[0]
		var close=INF
		for u in out:
			for f in foes:
				var d=u.pos().distance_squared_to(f.pos())
				if sim.diagnostic_predicate((d<close),bot.team,"war:563:4"):
					close=d
					front=u
		if sim.diagnostic_predicate((close<28.*28.),bot.team,"war:566:2"):
			var here=front.pos()
			var ours=out.filter(func(u): return u.pos().distance_to(here)<36.)
			var them=foes.filter(func(u): return u.pos().distance_to(here)<36.)
			if sim.diagnostic_predicate((power(ours)<power(them)*float(bot.cfg.retreat)),bot.team,"war:570:3"):
				finish_wave("stronger")
				return
	if sim.diagnostic_predicate((push_through(out,p)),bot.team,"war:573:1"): return
	if sim.diagnostic_predicate((bot.cfg.smart and not decisive() and formation(out,p)),bot.team,"war:574:1"): return
	if sim.diagnostic_predicate((by_other_road(out,p)),bot.team,"war:575:1"): return
	var list=astray(out.filter(func(u): return not aside(u)),p,9.,WALLS+3.)
	if sim.diagnostic_predicate((list),bot.team,"war:577:1"): drive(list,"attack_move",p)

# ---------- the other road ----------
# Late in a match of many two neighbours send their machines at each other along one and the same road, as many each: the
# packs meet halfway, and for ten minutes nobody sees the walls of anybody. A pack that knows of a crowd on the short
# road takes the other one, when there is one not much longer.
const ASIDE=30.           # metres between the middle of one road and the other road
const LONGER=1.4
const FRESH=40.           # seconds the news of a tank on a road is good for
const CROWDED=60.         # what has to stand there: some five light tanks
func by_other_road(out:Array,p:Vector2)->bool:
	if sim.diagnostic_predicate((not decisive() or not bot.cfg.get("other_road",false) or view.starts().size()<2),bot.team,"war:588:1"): return false
	for id in routed.keys(): if sim.diagnostic_predicate((not wave.has(id)),bot.team,"war:589:26"): routed.erase(id)
	var new_=out.filter(func(u): return not routed.has(u.id) or routed[u.id][0]!=aim)
	if sim.diagnostic_predicate((new_.is_empty()),bot.team,"war:591:1"): return false
	# one choice for a pack, made at home; who is under way already goes on
	var g=gather_point()
	var pack=new_.filter(func(u): return u.pos().distance_to(g)<40.)
	var via=other_road(view.home().at,p) if pack else Vector2.INF
	if sim.diagnostic_predicate((via.is_finite() and not drive(pack,"move",via)),bot.team,"war:596:1"): return false
	for u in new_: routed[u.id]=[aim,via if u in pack else Vector2.INF]
	if sim.diagnostic_predicate((not via.is_finite()),bot.team,"war:598:1"): return false
	bot.order(pack,{"type":"attack_move","point":sim.field.settle(p,2.5)},true)
	detours+=1
	return true
# Still on its way round.
func aside(u)->bool: return routed.has(u.id) and routed[u.id][1].is_finite() and u.order.type=="move"

# The middle of the other road, INF when the short one is free, the other is no better or there is none.
func other_road(a:Vector2,b:Vector2)->Vector2:
	var two=roads(a,b)
	if sim.diagnostic_predicate((two[1].is_empty()),bot.team,"war:608:1"): return Vector2.INF
	var here=crowd(two[0])
	return middle(two[1]) if here>=CROWDED and crowd(two[1])<here*.6 else Vector2.INF

# The strength of the enemies seen lately on the middle half of a road.
func crowd(line:Array)->float:
	var part=line.slice(line.size()/4,line.size()*3/4)
	var sum=0.
	for g in view.ghosts.values():
		if sim.diagnostic_predicate((g.kind=="tank" and view.now()-g.time<FRESH and part.any(func(q): return q.distance_to(g.pos)<ASIDE)),bot.team,"war:617:2"): sum+=g.value
	return sum

# The short road and the one that is left when the middle of it is shut, a point every eight metres; [] for none.
func roads(a:Vector2,b:Vector2)->Array:
	var key=[a,b]
	if sim.diagnostic_predicate((lines_.has(key)),bot.team,"war:623:1"): return lines_[key]
	var from=a+a.direction_to(b)*14.
	var to=b+b.direction_to(a)*14.
	var one=beads(sim.field.route(from,to))
	var two=[]
	if sim.diagnostic_predicate((one),bot.team,"war:628:1"):
		var wall=[]
		var r=int(ASIDE*.5)
		for x in range(-r,r+1):
			for y in range(-r,r+1): if sim.diagnostic_predicate((x*x+y*y<=r*r),bot.team,"war:632:27"): wall.append(middle(one)+Vector2(x,y)*2.)
		two=beads(sim.field.route(from,to,wall))
		if sim.diagnostic_predicate((two and (two[-1].distance_to(b)>40. or two.size()>one.size()*LONGER)),bot.team,"war:634:2"): two=[]
	lines_[key]=[one,two]
	return lines_[key]
func beads(line:PackedVector2Array)->Array:
	var out=[]
	var run=8.
	for i in line.size():
		if sim.diagnostic_predicate((i),bot.team,"war:641:2"): run+=line[i-1].distance_to(line[i])
		if sim.diagnostic_predicate((run<8.),bot.team,"war:642:2"): continue
		run=0.
		out.append(line[i])
	return out
func middle(line:Array)->Vector2: return line[line.size()/2]

# The headquarters is in sight and nobody guards it: all guns on it.
func finish_off(out:Array,foes:Array)->bool:
	if k4_intel!=null and k4_intel.goal.get("kind","hq")!="hq": return K4Field.pressure(self,out)
	for u in view.seen:
		if sim.diagnostic_predicate((not u.building() or u.kind!="hq"),bot.team,"war:651:2"): continue
		var close=out.filter(func(v): return v.pos().distance_to(u.at)<50.)
		var near=close.filter(func(v): return not (v.order.type=="attack" and v.order.target==u))
		if sim.diagnostic_predicate((near.is_empty()),bot.team,"war:654:2"): return false
		# guards are dealt with first only while they are clearly stronger and the walls still whole
		var guards=foes.filter(func(f): return f.pos().distance_to(u.at)<30.)
		if sim.diagnostic_predicate((not decisive() and power(close)<power(guards)*(.4 if bot.cfg.smart else 1.2) and u.hp_left>u.full*.5),bot.team,"war:657:2"): return false
		return not bot.order(near,{"type":"attack","target":u}).done.is_empty()
	return false

# At the enemy's base with the headquarters still out of sight: past the guards, to the walls.
func push_through(out:Array,p:Vector2)->bool:
	if k4_intel!=null and k4_intel.goal.get("kind","hq")!="hq": return false
	if sim.diagnostic_predicate((view.seen.any(func(u): return u.building() and u.kind=="hq" and u.at.distance_to(p)<8.)),bot.team,"war:663:1"): return false
	var close=out.filter(func(u): return u.pos().distance_to(p)<65.)
	if sim.diagnostic_predicate((close.size()<(1 if decisive() else maxi(3,int(out.size()*.4)))),bot.team,"war:665:1"): return false
	var spot=p.move_toward(view.home().at,WALLS)
	var list=close.filter(func(u): return not (u.order.type=="move" and u.order.click.distance_to(spot)<9.) and u.pos().distance_to(spot)>12.)
	return drive(list,"move",spot)

# Short guns lead, long ones keep behind, the medic stays with the heaviest.
func formation(out:Array,p:Vector2)->bool:
	var back=[]
	var medics=[]
	var front=[]
	for u in out:
		if sim.diagnostic_predicate((u.body.turret_type=="railgun"),bot.team,"war:676:2"): back.append(u)
		elif sim.diagnostic_predicate((u.body.turret_type=="isida"),bot.team,"war:677:2"): medics.append(u)
		else: front.append(u)
	if sim.diagnostic_predicate((front.is_empty()),bot.team,"war:679:1"): return false
	var list=astray(front,p,9.,WALLS+3.)
	if sim.diagnostic_predicate((list),bot.team,"war:681:1"): return drive(list,"attack_move",p)
	front.sort_custom(func(a,b): return a.max_hp()>b.max_hp())
	var lead=Vector2.ZERO
	for u in front: lead+=u.pos()
	lead/=front.size()
	var behind=lead.move_toward(gather_point(),10.)
	if sim.diagnostic_predicate((p.distance_to(lead)<30.),bot.team,"war:687:1"): behind=p.move_toward(lead,17.)
	list=astray(back,behind,13.)
	if sim.diagnostic_predicate((list),bot.team,"war:689:1"): return drive(list,"attack_move",behind)
	var heavy:Vector2=front[0].pos()
	list=astray(medics,heavy,12.)
	if sim.diagnostic_predicate((list),bot.team,"war:692:1"): return drive(list,"attack_move",heavy)
	# A mixed formation already owns these orders even when everyone is in place.
	# Returning false here made the general HQ fallback undo the rear-rank order next tick.
	if (back or medics) and preload("res://rts/bot/k4_hard_flags.gd").active(sim.econ,"hard_formation_v1",bot.level,bot.team,sim.sides.size()):
		if K4Audit.active(self): K4Audit.record(self,"formation_owned",{"back":back.map(func(u):return u.id),"medics":medics.map(func(u):return u.id),"front":front.map(func(u):return u.id),"rear_point":behind,"medic_point":heavy,"goal":p,"why":"formation_owns_existing_orders"})
		return true
	return false

func finish_wave(why:=""):
	if k4_intel!=null:
		k4_intel.goal={}
		k4_intel.returning=wave.duplicate()
		if K4Audit.active(self): K4Audit.record(self,"wave_exit",{"reason":why,"returning":k4_intel.returning.keys()})
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("wave_ended",bot.team,"War.finish_wave",{"reason":why,"state":state,"wave":wave.keys()})
	bot.tell("back",[why])
	var out=view.of("tank").filter(func(u): return wave.has(u.id))
	wave.clear()
	state="back"
	since=view.now()
	next_wave=view.now()+float(bot.cfg.rest)
	bot.grow+=int(bot.cfg.wave_step)
	var mark=K4Audit.serial(self)
	var sent_home:bool=drive(out,"move",gather_point())
	if k4_intel!=null: K4Audit.order_result(self,mark,out,"move",sent_home,"finish_wave",{"reason":why})

func fall_back():
	if k4_intel!=null and not k4_intel.returning.is_empty():
		K4Field.regroup(self)
		return
	var g=gather_point()
	var far=tanks().filter(func(u): return u.pos().distance_to(g)>25.)
	if sim.diagnostic_predicate((far.is_empty() or view.now()-since>30.),bot.team,"war:708:1"):
		state="hold"
		return
	var idle=far.filter(func(u): return u.order.type=="idle")
	if sim.diagnostic_predicate((idle),bot.team,"war:712:1"): drive(idle,"move",g)

# ---------- eyes ----------
func scouting()->bool:
	if sim.diagnostic_predicate((not bot.cfg.smart),bot.team,"war:716:1"): return false
	var mine=view.of("tank")
	var unit=null
	for u in mine: if sim.diagnostic_predicate((u.id==scout),bot.team,"war:719:16"): unit=u
	var starts=rivals()
	if sim.diagnostic_predicate((unit!=null),bot.team,"war:721:1"):
		if (bot.p12_basic.adaptive.scout_probe_done(self,unit) if bot.p12_basic!=null else bot.p12_adaptive!=null and bot.p12_adaptive.scout_probe_done(self,unit)):
			scout=-1
			return drive([unit],"move",gather_point())
		for s in starts:
			# near enough to have looked
			var near_start:bool=unit.pos().distance_to(s.pos)<30.
			var looked:bool=not near_start and view.in_sight(s.pos)
			if sim.diagnostic_predicate((near_start or looked),bot.team,"war:724:3"):
				if sim.diagnostic_predicate((view.now()-scouted.get(s.team,-99.)>20.),bot.team,"war:725:4"):
					scouted[s.team]=view.now()
					if sim.diagnostic_full.is_valid(): sim.diagnostic_event("scout_confirmed",bot.team,"War.scouting",{"scout":unit.id,"rival":s.team,"target":s.pos,"near_start":near_start,"visibility_checked":not near_start,"visible_if_checked":looked,"confirmed_t":scouted[s.team],"seen_ids":view.seen.map(func(u): return u.id)})
					scout=-1
					bot.tell("scout",["seen",s.team])
					return drive([unit],"move",gather_point())
		if bot.p14!=null and bot.p14.scout!=null:
			var why:String=bot.p14.scout.failure(self,unit)
			if why!="":
				bot.p14.scout.released(self,unit,why)
				scout=-1
				if why in ["no_objective_progress","scout_duration_limit"]:return drive([unit],"move",gather_point())
				return false
		if sim.diagnostic_predicate((unit.order.type=="idle"),bot.team,"war:730:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("scout_failed",bot.team,"War.scouting",{"scout":unit.id,"reason":"idle_without_confirmation","order":unit.order.type,"scouted":scouted})
			scout=-1
		return false
	if scout>=0 and sim.diagnostic_full.is_valid(): sim.diagnostic_event("scout_failed",bot.team,"War.scouting",{"scout":scout,"reason":"not_in_live_own_tanks","scouted":scouted})
	scout=-1
	if sim.diagnostic_predicate((view.now()<60. or starts.is_empty() or mine.size()<1),bot.team,"war:733:1"): return false
	var old=starts.filter(func(s): return view.now()-maxf(scouted.get(s.team,-999.),sent.get(s.team,-999.))>(float(bot.cfg.night.news) if view.daylight()<.5 else 150.))
	if bot.p12_basic!=null: old=starts if bot.p12_basic.scout_due(view.now()) else []
	elif k4_intel!=null: old=starts.filter(func(s): return K4Field.scout_due(self,s))
	if sim.diagnostic_predicate((old.is_empty()),bot.team,"war:735:1"): return false
	var bounded:bool=bot.p14!=null and bot.p14.scout!=null
	var fast=bot.p14.scout.available(self) if bounded else mine.filter(func(u): return (bot.base.posts.center==null or not bot.base.posts.center.guard(u.id)) and not grab.has(u.id) and (bot.p12_basic==null or not wave.has(u.id)) and u.body.hull_type in ["wasp","hornet"] and u.body.turret_type!="railgun")
	if sim.diagnostic_predicate((fast.is_empty()),bot.team,"war:737:1"): return false
	if k4_care!=null:
		fast=k4_care.available(fast)
		if fast.is_empty(): return false
	var s=old[0]
	var k4_scout_point:Vector2=s.pos.move_toward(view.home().at,20.)
	if k4_faction!=null: k4_scout_point=k4_faction.scout_point(self,fast[0],s,k4_scout_point)
	if bot.p12_basic!=null: k4_scout_point=bot.p12_basic.adaptive.scout_point(self,s,k4_scout_point)
	elif bot.p12_adaptive!=null: k4_scout_point=bot.p12_adaptive.scout_point(self,s,k4_scout_point)
	var audit_scout_mark=K4Audit.serial(self)
	if sim.diagnostic_predicate((drive([fast[0]],"move",k4_scout_point)),bot.team,"war:739:1"):
		scout=fast[0].id
		if bounded:bot.p14.scout.started(self,fast[0])
		if bot.p12_basic!=null:
			bot.p12_basic.scout_sent(bot,scout)
			bot.p12_basic.adaptive.scout_sent(bot)
		elif bot.p12_adaptive!=null: bot.p12_adaptive.scout_sent(bot)
		bot.tell("scout",["go",s.team])
		# if it dies on the way another is not fed at once
		sent[s.team]=view.now()-30.
		if k4_intel!=null or k4_faction!=null: K4Audit.order_result(self,audit_scout_mark,[fast[0]],"move",true,"scout",{"rival":s.team,"planned_point":k4_scout_point})
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("scout_sent",bot.team,"War.scouting",{"scout":scout,"rival":s.team,"target":s.pos,"actual_send_t":sim.clock,"policy_cooldown_timestamp":sent[s.team],"prior_confirmation":scouted.get(s.team)})
		return true
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("scout_send_refused",bot.team,"War.scouting",{"scout":fast[0].id,"rival":s.team,"target":s.pos,"reason":"drive_returned_false"})
	if k4_intel!=null or k4_faction!=null: K4Audit.order_result(self,audit_scout_mark,[fast[0]],"move",false,"scout",{"rival":s.team,"planned_point":k4_scout_point})
	return false

# A pair of fast machines goes for the harvesters.
func raid()->bool:
	if k4_intel!=null: return false # replaces ungated side raids with one risk-assessed goal
	if sim.diagnostic_predicate((not bot.cfg.smart),bot.team,"war:749:1"): return false
	for id in raiders.keys():
		var alive=view.of("tank").filter(func(u): return u.id==id)
		if sim.diagnostic_predicate((alive.is_empty()),bot.team,"war:752:2"): raiders.erase(id)
		elif sim.diagnostic_predicate((view.now()>raiders[id]),bot.team,"war:753:2"):
			raiders.erase(id)
			return drive(alive,"move",gather_point())
	if sim.diagnostic_predicate((view.now()<next_raid or raiders),bot.team,"war:756:1"): return false
	var fast=tanks().filter(func(u): return u.body.hull_type in ["wasp","hornet"])
	if sim.diagnostic_predicate((fast.size()<2 or tanks().size()<bot.plan("wave")*.6+2),bot.team,"war:758:1"): return false
	var p=Vector2.INF
	for g in view.ghosts.values():
		if sim.diagnostic_predicate((g.kind=="harvester" and view.now()-g.time<40.),bot.team,"war:761:2"): p=g.pos
	if sim.diagnostic_predicate((not p.is_finite()),bot.team,"war:762:1"):
		var starts=rivals()
		if sim.diagnostic_predicate((starts.is_empty()),bot.team,"war:764:2"): return false
		# ore near the enemy start: where harvesters go
		var best=INF
		for d in sim.works.deposits.list:
			# the places of the ore are on the map; what is left in them is not looked up
			if sim.diagnostic_predicate((d.endless or d.at.distance_to(starts[0].pos)<22.),bot.team,"war:769:3"): continue
			var w=d.at.distance_to(starts[0].pos)
			if sim.diagnostic_predicate((w<best),bot.team,"war:771:3"):
				best=w
				p=d.at+d.at.direction_to(view.home().at)*(d.r+5.)
	if sim.diagnostic_predicate((not p.is_finite()),bot.team,"war:774:1"): return false
	var pair=[fast[0],fast[1]]
	# behind the woods, when that shows them to fewer eyes
	var via=bot.cover.round_(pair[0].pos(),p)
	if sim.diagnostic_predicate((via==null),bot.team,"war:778:1"): return false
	next_raid=view.now()+110.
	bot.tell("raid",[p])
	if sim.diagnostic_predicate((via.is_finite() and drive(pair,"move",via)),bot.team,"war:781:1"):
		bot.order(pair,{"type":"attack_move","point":sim.field.settle(p,2.5)},true)
		rounds+=1
		for u in pair: raiders[u.id]=view.now()+65.
		return true
	if sim.diagnostic_predicate((drive(pair,"attack_move",p)),bot.team,"war:786:1"):
		for u in pair: raiders[u.id]=view.now()+45.
		return true
	return false
