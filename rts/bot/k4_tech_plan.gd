extends RefCounted
# Optional HARD-only development policy. The chosen company plan reserves only the next legal step.
# All payments, build/refit/research orders and combat commands remain in existing game APIs.
const F=preload("res://rts/factory_levels.gd")
var bot
var sim
var view
var mastered=1                  # own real factory output of an appropriate senior HULL, not gift or research
var requested_hq=0
var goal_tier=0
var gate_id=-1
var kit=[]
var pending_item=-1
var pending_factory=-1
var phase="idle"
var pause_reason=""
var can_advance=true
var cache={"active":false,"paused":false,"minerals":0.,"elements":0.,"energy":0,"phase":"idle","tier":0,"factory_id":-1,"reason":"idle","kit":[]}

static func enabled(b,key:String)->bool:
	if b.level!="hard": return false
	var q=b.sim.econ.get("k4",{}).get(key,{})
	if not (q is Dictionary and typeof(q.get("on"))==TYPE_BOOL and q.on and q.get("teams") is Array): return false
	var chosen:bool=q.teams.is_empty()
	for n in q.teams:
		if not (n is float or n is int) or not is_finite(float(n)) or float(n)!=floorf(float(n)) or int(n)<0 or int(n)>=b.sim.sides.size(): return false
		if int(n)==b.team: chosen=true
	return chosen

static func plan_enabled(b)->bool: return enabled(b,"hard_tech_plan") and F.on(b.sim.econ)

func _init(b):
	bot=b
	sim=b.sim
	view=b.view
	sim.unit_added.connect(on_added)

func close():
	if sim.unit_added.is_connected(on_added): sim.unit_added.disconnect(on_added)
	bot=null
	view=null
	sim=null

func note(topic:String,data:Dictionary):
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("tech_plan_"+topic,bot.team,"K4TechPlan",data)

func economy_reserve()->Dictionary: return cache.duplicate(true)

func reserving()->bool: return cache.active and not cache.paused

# Never reserve a currency which this particular optional purchase doesn't touch.
func allow_spending(m:float,e:float,energy:=0)->bool:
	if not reserving(): return true
	var p=view.purse
	return (m<=0. or p.minerals-m+.001>=float(cache.minerals)) and (e<=0. or p.elements-e+.001>=float(cache.elements)) and (energy<=0 or p.spare()-energy>=int(cache.energy))

func set_phase(name:String,why:String,m:=0.,e:=0.,energy:=0,study_id:=""):
	phase=name
	var active=name!="idle"
	var paused=active and pause_reason!=""
	var q={"active":active,"paused":paused,"minerals":maxf(0.,m),"elements":maxf(0.,e),"energy":maxi(0,energy),"phase":name,"tier":goal_tier,"factory_id":gate_id,"reason":pause_reason if paused else why,"plan_reason":why,"kit":kit.duplicate(),"study_id":study_id}
	if not active: q.reason=why
	if q!=cache:
		cache=q
		note("transition",q)

# Only visible local threats and own units. Existing defend radius / 3-tank upgrade requirement;
# no new enemy knowledge, no blanket prohibition on attacking.
func emergency()->String:
	var p=view.purse
	if p.deficit(): return "energy_deficit"
	if view.of("harvester").size()<2 or view.of("builder").is_empty(): return "worker_recovery"
	if view.done("separator").is_empty(): return "separator_recovery"
	if view.of("tank").size()<3: return "low_army"
	var radius:float=float(bot.cfg.defend)
	var own:Array=view.buildings()+view.of("harvester")+view.of("builder")
	for foe in view.foe_tanks():
		if not foe.alive: continue
		if own.any(func(v): return v.alive and v.pos().distance_to(foe.pos())<radius): return "visible_home_threat"
	return ""

# Read-only clamp of the underlying existing target. Once accepted, planned HQ is persistent until complete.
# Do not initiate the next tier until the current physical gate and genuine own senior hull output were achieved.
func clamp_hq(want:int)->int:
	var current:int=view.purse.tier
	if current>=2 and not can_advance: return current
	if requested_hq>current: want=maxi(want,requested_hq)
	return want

# Only called from the actual Base.research decision, not additional tier_target evaluations.
func consider_hq(want:int):
	var p=view.purse
	if want<=p.tier or (p.tier>=2 and not can_advance): return
	requested_hq=p.tier+1
	if sim.works.research[bot.team]!=null:
		set_phase("hq_wait","actual_hq_research")
		return
	goal_tier=requested_hq
	gate_id=-1
	kit=[]
	var q:Dictionary=sim.econ.tier.research[str(requested_hq)]
	set_phase("hq","existing_hq_wish",float(q.minerals),float(q.elements))

func allow_hq()->bool: return pause_reason=="" and phase=="hq"

func own_gate(list:Array):
	for f in list:
		if f.id==gate_id: return f
	return null

func choose_gate(list:Array):
	var best=null
	for f in list:
		if best==null or F.level(f)>F.level(best) or (F.level(f)==F.level(best) and f.id<best.id): best=f
	return best

# Preserve actual doctrine, not a prescribed tank. Prefer a legal senior hull paired with the fewest
# missing studies, then original doctrine weight. Exclude support only when old Army.wanted would.
func choose_kit(tier:int)->Array:
	var p=view.purse
	var tech=sim.works.tech
	var total:int=view.of("tank").size()
	var best=[]
	var miss_best=99
	var alternatives=[]
	for k in bot.study.list_of(tier):
		if not (k is Array and k.size()>=3): continue
		if int(sim.econ.tier.hull.get(k[0],0))!=tier or p.tank_tier(k[0],k[1])>tier: continue
		if k[1]=="isida" and total<5: continue
		var missing=0
		var valid=true
		for part in [k[0],k[1]]:
			if tech.opened(bot.team,part): continue
			if not tech.book.has("open_"+str(part)):
				valid=false
				break
			missing+=1
		if not valid: continue
		alternatives.append({"kit":[k[0],k[1]],"doctrine_weight":k[2],"missing_studies":missing,"base_m":p.tank_price(k[0],k[1]),"base_e":p.tank_elements(k[0],k[1]),"energy":p.energy_of(k[0])})
		if best.is_empty() or missing<miss_best or (missing==miss_best and float(k[2])>float(best[2])):
			best=k.duplicate()
			miss_best=missing
	note("senior_kit_options",{"tier":tier,"alternatives":alternatives,"chosen":best,"criterion":"fewest_missing_studies_then_doctrine_weight","no_claim_of_relative_combat_power":true})
	return best

func build_goal()->String:
	if not reserving(): return ""
	return "factory" if phase=="factory_build" else "laboratory" if phase=="lab_build" else ""

func protected_gate_id()->int: return gate_id if reserving() and phase=="factory" else -1

func factory_candidate():
	if protected_gate_id()<0:
		note("factory_choice",{"reason":"not_active_or_paused","phase":phase,"paused":cache.paused})
		return null
	var f=own_gate(view.done("factory"))
	if f==null or F.upgrading(f):
		note("factory_choice",{"reason":"gone_or_already_refitting","factory":gate_id})
		return null
	note("factory_choice",{"reason":"persistent_drain","factory":f.id,"queue":f.job.queue.size(),"phase":f.job.phase,"bank_m":view.purse.minerals,"bank_e":view.purse.elements})
	return f

func study_goal()->String:
	if not reserving() or phase!="study" or kit.is_empty(): return ""
	# Snapshot the next actual known missing study chosen during refresh, never call wishes here.
	return str(cache.get("study_id",""))

func production_goal()->Array: return kit.duplicate() if reserving() and phase=="produce" else []

func is_goal_kit(k:Array)->bool: return not production_goal().is_empty() and k[0]==kit[0] and k[1]==kit[1]

func blocks_optional_refits()->bool:
	return reserving() and phase in ["hq","factory","factory_build","lab_build","study","produce"]

# This signal is only from the actual own factory roll-out (body identity still in factory.job.tank).
# An initial/faction gift/resurrection is not evidence that a technology path was used.
func on_added(u):
	if u.team!=bot.team or u.kind!="tank": return
	for f in sim.units_of(bot.team):
		if f.kind!="factory" or f.job.get("tank")!=u.body: continue
		var n:int=int(sim.econ.tier.hull.get(u.body.hull_type,1))
		if n>mastered and F.level(f)>=n:
			mastered=n
			note("senior_hull_produced",{"factory":f.id,"unit":u.id,"hull":u.body.hull_type,"gun":u.body.turret_type,"mastered":mastered})
		if pending_factory==f.id and not kit.is_empty() and u.body.hull_type==kit[0] and u.body.turret_type==kit[1]:
			pending_factory=-1
			pending_item=-1
		return

func accepted_kit(f,k:Array):
	if not is_goal_kit(k) or f.job.queue.is_empty(): return
	var q=f.job.queue[-1]
	if q.get("hull")!=k[0] or q.get("gun")!=k[1]: return
	pending_factory=f.id
	pending_item=int(q.id)
	set_phase("production_wait","actual_order_enqueued")
	note("kit_enqueued",{"factory":f.id,"item":pending_item,"kit":k})

func refresh():
	var p=view.purse
	pause_reason=emergency()
	var current:int=p.tier
	var factories:Array=view.done("factory")
	var best=choose_gate(factories)
	# If HQ tick finished, the next legal project is now the physical gate and not an additional HQ.
	if requested_hq>0 and current>=requested_hq: requested_hq=0
	if current>=2:
		var needs_gate:bool=best==null or F.level(best)<current or F.upgrading(best)
		can_advance=not needs_gate and mastered>=current
		if not can_advance:
			if goal_tier!=current:
				goal_tier=current
				kit=[]
				gate_id=-1
				pending_factory=-1
				pending_item=-1
			if needs_gate:
				var chosen=own_gate(factories)
				if chosen==null: chosen=best
				if chosen==null:
					gate_id=-1
					var planned:int=bot.base.count("factory")
					set_phase("factory_wait" if planned>0 else "factory_build","rebuild_current_tier",0. if planned>0 else p.price("factory"),0.,0 if planned>0 else p.energy_of("factory"))
					return
				gate_id=chosen.id
				if F.upgrading(chosen):
					set_phase("factory_wait","actual_factory_level_in_progress")
					return
				# At HQ3 a F1 must still buy F2 first. No skip or combined fictional quote.
				var q=F.quote(sim,chosen)
				if F.level(chosen)<current:
					if q.is_empty(): set_phase("idle","invalid_factory_quote")
					else: set_phase("factory","physical_gate_needed",float(q.minerals),float(q.elements))
					return
			if best!=null and not needs_gate: gate_id=best.id
			if mastered<current:
				if kit.is_empty(): kit=choose_kit(current)
				if kit.is_empty():
					# No viable upper hull in this doctrine/edition: do not deadlock future HQ.
					can_advance=true
					set_phase("idle","no_viable_senior_kit")
					return
				var tech=sim.works.tech
				var next=""
				for part in [kit[1],kit[0]]:
					if not tech.opened(bot.team,part):
						next="open_"+str(part)
						break
				if next!="":
					var labs=view.done("laboratory")
					if labs.is_empty():
						var planned:int=bot.base.count("laboratory")
						set_phase("lab_wait" if planned>0 else "lab_build","senior_detail_requires_lab",0. if planned>0 else p.price("laboratory"),0.,0 if planned>0 else p.energy_of("laboratory"))
						return
					if tech.ordered(bot.team).has(next):
						set_phase("study_wait","actual_detail_study_in_progress")
						return
					var cost:Dictionary=tech.asked(tech.book[next],labs,bot.team)
					set_phase("study","senior_detail_missing",float(cost.minerals),float(cost.elements),0,next)
					return
				for f in factories:
					if F.level(f)<current: continue
					for q in f.job.queue:
						if q.get("hull")==kit[0] and q.get("gun")==kit[1]:
							pending_factory=f.id
							pending_item=int(q.id)
							set_phase("production_wait","actual_senior_kit_in_queue")
							return
				pending_factory=-1
				pending_item=-1
				set_phase("produce","first_senior_hull",p.tank_price(kit[0],kit[1]),p.tank_elements(kit[0],kit[1]),p.energy_of(kit[0]))
				return
	if sim.works.research[bot.team]!=null:
		set_phase("hq_wait","actual_hq_research")
		return
	if requested_hq>current:
		goal_tier=requested_hq
		var q:Dictionary=sim.econ.tier.research[str(requested_hq)]
		set_phase("hq","pending_hq",float(q.minerals),float(q.elements))
		return
	goal_tier=0
	gate_id=-1
	kit=[]
	set_phase("idle","current_tier_developed")

# Goal step itself can consume its own reserve; only optional actions have to leave it untouched.
func allow_worker(kind:String,builders:int,harvesters:int,price:float,energy:int)->bool:
	if harvesters<2 or builders<1: return true
	return allow_spending(price,0.,energy)

func allow_build(kind:String,price:float,elements:float,energy:int)->bool:
	if not reserving() or kind==build_goal(): return true
	if kind=="separator" and bot.base.no_separator(): return true
	if kind=="factory" and view.of("factory").is_empty(): return true
	if kind=="powerplant" and (view.purse.deficit() or view.purse.spare()<int(cache.energy)): return true
	return allow_spending(price,elements,energy)

func remaining_elements_for_optional()->float:
	return maxf(0.,view.purse.elements-float(cache.elements)) if reserving() else view.purse.elements
