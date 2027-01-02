extends RefCounted
# Optional spectator recorder for botwar only. No strategy calls, only existing reasons, accepted orders and observations.
# Simulation t and tick, not wall time. Event sequence disambiguates events on one tick.
var sim
var bots:Array
var file:FileAccess
var seq=0
var stopped=false
var full=false
var path_=""
var invalid_reason=""
var max_rows=5000000
var max_bytes=2147483648
var event_counts={}
var last_written=0
# Full event capture integrity is separate from semantic coverage. The sidecar is mandatory for full traces.
func status(state:String,why:= ""):
	if not full: return
	var out=FileAccess.open(path_+".status.json",FileAccess.WRITE)
	if out==null:
		push_error("RTS FULL TRACE status write failed: "+path_)
		return
	out.store_string(JSON.stringify({"v":2,"state":state,"reason":why,"attempted_seq":seq,"last_written_seq":last_written,"event_counts":event_counts,"policy_coverage":"statement_predicates+explicit_action_sites+linked_attempts_semantic_choices","semantic_coverage_complete":false}))
	out.flush()
	if out.get_error()!=OK: push_error("RTS FULL TRACE status I/O failed: "+path_)
	out.close()

func fail_full(why:String):
	invalid_reason=why
	stopped=true
	status("incomplete",why)
	push_error("RTS FULL TRACE INCOMPLETE: "+why+" "+path_)

func attach_bot(b):
	b.diagnostic_note=note.bind(b)
	b.diagnostic_order=order.bind(b)
	if full:
		row("bot_initial",b.team,"bot_constructor_observed",{"style":b.style,"style_history":b.styles,"level":b.level,"doctrine":b.study.title,"initial_tastes":b.study.tastes,"own":own(b)})

func full_tactics(event:String,c,target,extra:Dictionary):
	if not full or stopped: return
	var u=crew_unit(c)
	if u==null: return
	var d=extra.duplicate()
	for key in ["friend","previous"]:
		if d.has(key) and (d[key]==null or typeof(d[key])==TYPE_OBJECT): d[key]=sim.diagnostic_ref(tank_ref(d[key]))
	if d.has("candidate_values"):
		d.candidate_values=d.candidate_values.map(func(q): return {"score":q[0],"target":sim.diagnostic_ref(tank_ref(q[1]))})
	d.unit=u.id
	d.target=sim.diagnostic_ref(tank_ref(target))
	d.state=c.state
	row("tactical_decision",u.team,"spectator_exact_tactical_branch",d.merged({"event":event},true))

func full_ledger(event:String,data:Dictionary,team:int):
	full_event("ledger",team,"Economy."+event,data.merged({"event":event},true))

func full_event(kind:String,team:int,source:String,data:Dictionary):
	if not full or stopped: return
	var d=data.duplicate()
	if sim.diagnostic_order_id>=0: d.order_id=sim.diagnostic_order_id
	row(kind,team,source,d)

const MAX_ROWS=50000
const MAX_BYTES=64*1024*1024
var next_sample=0.
var next_snapshot=0.
var seen={}
var hq_bins={}
# Bounded per-active-pair and live-unit observer state. Never read by strategy.
var heal_bins={}
var healing_by_life={}
var episodes={}
var episode_serial=0
const MAX_HEALERS_PER_UNIT=16
const UPDATE=10.

func _init(sim_,bots_:Array,path:String,meta:Dictionary):
	sim=sim_
	bots=bots_
	full=OS.get_environment("RTS_DIAG_MODE")=="full"
	path_=path
	if full:
		# An existing trace is not silently overwritten. A unique filename is part of the run contract.
		if FileAccess.file_exists(path) or FileAccess.file_exists(path+".status.json"):
			stopped=true
			push_error("RTS FULL TRACE path already exists; choose a fresh path: "+path)
			return
		if OS.has_environment("RTS_DIAG_MAX_ROWS"): max_rows=maxi(2,int(OS.get_environment("RTS_DIAG_MAX_ROWS")))
		if OS.has_environment("RTS_DIAG_MAX_BYTES"): max_bytes=maxi(1024,int(OS.get_environment("RTS_DIAG_MAX_BYTES")))
	file=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		if full: fail_full("open_failed")
		else: push_warning("RTS_DIAG_FILE could not be opened; diagnostics disabled")
		return
	if full:
		status("active")
		meta=meta.merged({"diag_mode":"full","max_rows":max_rows,"max_bytes":max_bytes,"policy_site_map":"ci/full_diag_sites.json","coverage_complete":false,"observer_ground_truth_separate":true},true)
	row("header",-1,"metadata",meta)
	if full:
		sim.diagnostic_full=full_event
		sim.fight.diagnostic_full_tactics=full_tactics
		for team in sim.purses.size(): sim.purses[team].diagnostic_ledger=full_ledger.bind(team)
		for u in sim.units.values():
			sim.diagnostic_attach_mover(u)
			row("initial_unit",u.team,"spectator_initial_state",{"unit":sim.diagnostic_unit_state(u),"pos":u.pos(),"hp":u.hp(),"max_hp":u.max_hp()})
	for b in bots: attach_bot(b)
	sim.diagnostic_hq=hq_change
	sim.diagnostic_worker=worker_event
	sim.diagnostic_tank=tank_event
	sim.diagnostic_isida=isida_event
	sim.fight.diagnostic_maneuver=maneuver_event
	# Diagnostics attach after match setup. Initial units are not factory production.
	for u in sim.units.values():
		if u.kind=="tank": tank_event("initial",u,{})

static func clean(v):
	match typeof(v):
		TYPE_FLOAT: return v if is_finite(v) else null
		TYPE_VECTOR2,TYPE_VECTOR2I: return [v.x,v.y] if is_finite(float(v.x)) and is_finite(float(v.y)) else null
		TYPE_VECTOR3,TYPE_VECTOR3I: return [v.x,v.y,v.z] if is_finite(float(v.x)) and is_finite(float(v.y)) and is_finite(float(v.z)) else null
		TYPE_ARRAY: return v.map(func(q): return clean(q))
		TYPE_DICTIONARY:
			var out={}
			for k in v: out[str(k)]=clean(v[k])
			return out
		TYPE_OBJECT: return null
	return v

func row(kind:String,team:int,source:String,data:Dictionary):
	if file==null or stopped: return
	seq+=1
	if full:
		if sim.diagnostic_bot_attempt_id>=0: data=data.merged({"bot_attempt_id":sim.diagnostic_bot_attempt_id},true)
		if sim.diagnostic_order_id>=0: data=data.merged({"order_id":sim.diagnostic_order_id},true)
		if seq>=max_rows or file.get_position()>=max_bytes:
			file.store_line(JSON.stringify({"v":2,"seq":seq,"t":sim.clock,"tick":sim.ticks,"kind":"limit","team":-1,"source":"metadata","data":{"reason":"diagnostic_limit","complete":false}}))
			file.flush()
			if file.get_error()==OK: last_written=seq
			fail_full("diagnostic_limit")
			return
		file.store_line(JSON.stringify(clean({"v":2,"seq":seq,"t":sim.clock,"tick":sim.ticks,"kind":kind,"team":team,"source":source,"data":data})))
		if file.get_error()!=OK:
			fail_full("trace_write_failed")
			return
		last_written=seq
		event_counts[kind]=event_counts.get(kind,0)+1
		if seq%4096==0:
			file.flush()
			if file.get_error()!=OK: fail_full("trace_flush_failed")
		return
	if seq>=MAX_ROWS or file.get_position()>=MAX_BYTES:
		file.store_line(JSON.stringify({"v":1,"seq":seq,"t":sim.clock,"tick":sim.ticks,"kind":"limit","team":-1,"source":"metadata","data":{"reason":"diagnostic_limit"}}))
		stopped=true
		return
	file.store_line(JSON.stringify(clean({"v":1,"seq":seq,"t":sim.clock,"tick":sim.ticks,"kind":kind,"team":team,"source":source,"data":data})))
	if file.get_error()!=OK: stopped=true

# Only semantic changes, plus a slow update of changing numeric context; no per-tick repeated decisions.
func changed(key:String,signature,raw=null,update:=false)->bool:
	var sig=JSON.stringify(clean(signature))
	var val=JSON.stringify(clean(raw))
	var previous=seen.get(key)
	if previous!=null and previous[0]==sig and (not update or previous[1]==val or sim.clock-previous[2]<UPDATE): return false
	seen[key]=[sig,val,sim.clock]
	return true

static func field(a:Array,i:int):
	return a[i] if i<a.size() else null

func note_signature(topic:String,a:Array)->Array:
	var head=field(a,0)
	match topic:
		"build": return [head,field(a,1),field(a,2)]
		"make": return [head,field(a,1),field(a,2)]
		"study","worker","tier","study_candidate": return [head,field(a,1)]
		"make_candidate":
			var reason=str(head)
			if reason.begins_with("Не хватает "): reason="mineral_shortage" if "минерал" in reason else "element_shortage"
			return [reason,field(a,1),field(a,2),field(a,3)]
		"guard": return [head,field(a,1),field(a,3),field(a,4)]
		"t2": return a if head=="army" else [head]
		"launch": return [head] if head in ["first","rest","early","dark"] else [head,field(a,1),field(a,2)]
		"raid","scout","back","wave","finish_hq": return a
	return [head]

func cached_enemy_power(b)->float:
	var sum=0.
	for g in b.view.ghosts.values():
		if g.kind=="tank": sum+=g.value
	return sum

func own(b)->Dictionary:
	# The exact current purse of the bot's own side; seen/ghosts are its cached view, not a fresh enemy scan.
	var p=b.view.purse
	var gates=b.view.of("factory")
	var queue=[]
	var sep=[]
	for f in gates:
		queue.append({"id":f.id,"level":f.job.get("level",1),"progress":f.progress,"phase":f.job.phase,"queue":f.job.queue.size(),"refitting":f.job.get("refit")!=null})
	for q in b.view.of("separator"):
		sep.append({"id":q.id,"level":q.job.get("level",1),"progress":q.progress,"mode":q.job.get("mode"),"refitting":q.job.get("refit")!=null})
	var plans=sim.works.build.plans.filter(func(q): return q.team==b.team).map(func(q): return q.type)
	var r=sim.works.research[b.team]
	return {"minerals":p.minerals,"elements":p.elements,"tier":p.tier,"energy":{"used":p.used(),"supply":p.supply(),"cap":p.cap(),"spare":p.spare(),"deficit":p.deficit()},
		"raw":{"stock":p.stock,"mined":p.mined,"delivered":p.brought,"dock_wait":p.dock_wait,"separator_wait":p.sep_wait},
		"army":b.view.of("tank").size(),"workers":b.view.of("harvester").size(),"builders":b.view.of("builder").size(),
		"gates":queue,"separators":sep,"plans":plans,"labs":b.view.done("laboratory").size(),
		"known_enemy_power":cached_enemy_power(b) if full else b.view.known_power(),"known_enemy_units":b.view.seen.size(),
		"style":b.style,"war":b.war.state,"wave":b.war.wave.size(),"saving":b.base.saving,"energy_hold":b.base.energy_hold,"worker_hold":b.base.worker_hold,
		"research":{"tier":r.tier,"left":r.left} if r!=null else null,
		"placement":{"stage":b.base.stage,"why":b.base.why_,"no_room_until":b.base.no_room,"tried_cells":b.base.tried.size(),"bad_cells":b.base.spots.bad.size(),"refused_cache":b.base.spots.refused.size(),"search_progress":b.base.spots.progress}}

func note(topic:String,data:Array,b):
	if file==null or stopped: return
	var key="n:%d:%s"%[b.team,topic]
	if topic=="make_candidate": key+=":%s:%s:%s"%[field(data,1),field(data,2),field(data,3)]
	elif topic=="study_candidate": key+=":%s"%field(data,1)
	if full or changed(key,note_signature(topic,data),data,true):
		row("decision",b.team,"bot_tell",{"topic":topic,"reason":data,"own":own(b)})

static func ids(list:Array)->Array: return list.map(func(u): return u.id)

func order(requested:Array,o:Dictionary,queued:bool,result:Dictionary,blocked:String,before:Dictionary,b):
	if file==null or stopped: return
	var command={}
	for k in ["type","hull","gun","what","part","to","point","cell","at","stay","hull_mod","gun_mod"]:
		if o.has(k): command[k]=o[k]
	# This is what the bot attempted, not a claim that the target is still visible/alive.
	var target=o.get("target")
	if target!=null: command.target={"id":target.id,"team":target.team,"kind":target.kind}
	var done:Array=result.get("done",[])
	var reason=blocked if blocked!="" else result.get("reason","")
	var d={"command":command,"requested":ids(requested),"accepted":ids(done),"queued":queued,"reason":reason}
	if not full and done.is_empty() and not changed("refused:%d:%s"%[b.team,o.type],[o.type,reason,command.get("what"),command.get("hull"),command.get("gun"),command.get("target")],d,true): return
	row("order",b.team,"bot_order",d.merged({"before":before,"own":own(b)}))

func worker_data(u)->Dictionary:
	var j=u.job
	var dep=j.get("dep")
	var b=j.get("dock")
	var claimed=false
	if b!=null: claimed=b.job.get("docked")==u or b.job.get("slots",{}).has(u.id)
	return {"id":u.id,"state":j.get("state"),"order":u.order.type,"load":j.get("load"),"pos":u.pos(),"goal":u.m.goal,
		"dep":{"at":dep.at,"kind":dep.klass,"endless":dep.endless} if dep!=null else null,
		"dock":{"id":b.id,"kind":b.kind,"pos":b.at,"claimed":claimed,"spot":j.spot} if b!=null else null,
		"still":j.get("still"),"lost":j.get("lost"),"reason_mover":u.m.why}

func worker_event(u,event:String,detail:Dictionary):
	if file==null or stopped: return
	if not full and event in ["dock_wait","ore_wait","ore_none"]:
		var dock=u.job.get("dock")
		var dep=u.job.get("dep")
		if not changed("wait:%d"%u.id,[event,detail,dock.id if dock!=null else null,dep.at if dep!=null else null]): return
	else: seen.erase("wait:%d"%u.id)
	row("worker",u.team,"own_engine_event",{"event":event,"detail":detail,"worker":worker_data(u)})

func hq_change(kind:String,target,amount:float,source):
	if file==null or stopped or amount<=0.: return
	var by_team:int=source.team if source!=null else -1
	var id=-1
	if kind=="damage" and source!=null and is_instance_valid(source.tank):
		var u=sim.unit_of(source.tank)
		if u!=null: id=u.id
	elif kind=="repair" and source!=null: id=source.seat
	if full:
		row("hq_hp",target.team,"spectator_actual_hp_change",{"event":kind,"target":target.id,"source_team":by_team,"first_t":sim.clock,"last_t":sim.clock,"first_tick":sim.ticks,"last_tick":sim.ticks,"amount":amount,"count":1,"hp_before":target.hp_left+amount if kind=="damage" else target.hp_left-amount,"hp_after":target.hp_left,"source_ids":[id] if id>=0 else [],"unknown_source":1 if id<0 else 0})
		return
	var key="%s:%d:%d"%[kind,target.team,by_team]
	var bin=hq_bins.get(key)
	if bin!=null and int(bin.first_t)!=int(sim.clock):
		flush_one(key)
		bin=null
	if bin==null:
		bin={"event":kind,"target":target.id,"source_team":by_team,"first_t":sim.clock,"first_tick":sim.ticks,"last_t":sim.clock,"last_tick":sim.ticks,
			"amount":0.,"count":0,"hp_before":target.hp_left+amount if kind=="damage" else target.hp_left-amount,"hp_after":target.hp_left,"source_ids":[],"unknown_source":0}
		hq_bins[key]=bin
	bin.amount+=amount
	bin.count+=1
	bin.last_t=sim.clock
	bin.last_tick=sim.ticks
	bin.hp_after=target.hp_left
	if id<0: bin.unknown_source+=1
	elif not id in bin.source_ids: bin.source_ids.append(id)

func flush_one(key:String):
	var bin=hq_bins[key]
	var team=int(key.split(":")[1])
	row("hq_hp",team,"spectator_actual_hp_change",bin)
	hq_bins.erase(key)

# The tank body already owns these concrete parts; do not use Unit.type() before its Crew is installed.
func tank_data(u)->Dictionary:
	if u==null or u.kind!="tank" or not is_instance_valid(u.body): return {}
	var t=u.body
	return {"id":u.id,"team":u.team,"faction":sim.sides[u.team].faction,"hull":t.hull_type,"gun":t.turret_type,
		"hull_mod":t.hull_mod,"gun_mod":t.turret_mod,"hp":t.hp,"max_hp":t.max_hp,"alive_body":t.alive}

func crew_unit(c):
	return sim.unit_of(c.tank) if c!=null and is_instance_valid(c.tank) else null

func tank_ref(t):
	return sim.unit_of(t) if is_instance_valid(t) else null

func life_mending(id:int)->Dictionary:
	return healing_by_life.get(id,{"hp":0.,"healers":{},"other_hp":0.})

func add_mending(book:Dictionary,key:String,amount:float):
	if amount<=0.: return
	book.hp+=amount
	if book.healers.has(key) or book.healers.size()<MAX_HEALERS_PER_UNIT:
		book.healers[key]=book.healers.get(key,0.)+amount
	else: book.other_hp+=amount

func episode_data(id:int):
	return episodes.get(id)

func tank_event(event:String,u,extra:Dictionary):
	if file==null or stopped: return
	var tank=tank_data(u)
	if tank.is_empty(): return
	var d={"event":event,"tank":tank}
	if event=="loss":
		# Last live hit is attribution evidence, not proof of cause/killer.
		d.last_hit=tank_data(crew_unit(extra.get("last_hit")))
		d.posthumous=extra.get("posthumous",[])
		d.state=extra.get("state","")
		d.pending=extra.get("pending",false)
		d.side_lost=sim.lost[u.team]
		d.healed=life_mending(u.id)
		d.episode=episode_data(u.id)
	elif event=="survivor":
		d.healed=life_mending(u.id)
		d.episode=episode_data(u.id)
	else: d.merge(extra)
	row("tank_life",u.team,"spectator_engine_event",d)
	if event=="loss":
		healing_by_life.erase(u.id)
		episodes.erase(u.id)
		seen.erase("isida_selection:%d"%u.id)

func isida_event(event:String,c,t,before:float,active:float,heat_before:float):
	if file==null or stopped or c==null or c.tank.turret_type!="isida": return
	var healer=crew_unit(c)
	if healer==null: return
	var patient=tank_ref(t)
	# Friends may be allied seats, but self-vampire healing and enemy damage never count.
	if patient!=null and (patient==healer or sim.hostile(healer.team,patient.team)): patient=null
	if event=="selection":
		var target_id:int=patient.id if patient!=null else -1
		if full or changed("isida_selection:%d"%healer.id,target_id):
			row("isida_selection",healer.team,"spectator_target_selected",{"healer":tank_data(healer),"patient":tank_data(patient)})
		return
	if event!="beam" or patient==null or active<=0.: return
	# Actual applied HP after RTS modifiers, capped by missing HP. Beam on full HP/temperature-only logs 0.
	var applied:=clampf(float(t.hp)-before,0.,maxf(0.,float(t.max_hp)-before))
	if full: row("isida_beam_exact",healer.team,"spectator_applied_friendly_beam",{"healer":healer.id,"patient":patient.id,"effective_hp":applied,"beam_seconds":active,"hp_before":before,"hp_after":t.hp,"thermal_reduction":maxf(0.,absf(heat_before)-absf(float(t.heat)))})
	var key="%d:%d"%[healer.id,patient.id]
	var bin=heal_bins.get(key)
	if bin!=null and int(bin.first_t)!=int(sim.clock):
		flush_heal(key)
		bin=null
	if bin==null:
		bin={"healer":tank_data(healer),"patient":tank_data(patient),"first_t":sim.clock,"first_tick":sim.ticks,"last_t":sim.clock,"last_tick":sim.ticks,
			"hp_before":before,"hp_after":t.hp,"effective_hp":0.,"beam_seconds":0.,"beam_count":0,"effective_count":0,"zero_hp_count":0,"thermal_reduction":0.}
		heal_bins[key]=bin
	bin.effective_hp+=applied
	bin.beam_seconds+=active
	bin.beam_count+=1
	bin.last_t=sim.clock
	bin.last_tick=sim.ticks
	bin.hp_after=t.hp
	bin.thermal_reduction+=maxf(0.,absf(heat_before)-absf(float(t.heat)))
	if applied>0.:
		bin.effective_count+=1
		if not healing_by_life.has(patient.id): healing_by_life[patient.id]=life_mending(patient.id)
		add_mending(healing_by_life[patient.id],str(healer.id),applied)
		if episodes.has(patient.id): add_mending(episodes[patient.id].mending,str(healer.id),applied)
	else: bin.zero_hp_count+=1

func flush_heal(key:String):
	var bin=heal_bins[key]
	row("isida_beam",int(bin.healer.team),"spectator_applied_friendly_beam",bin)
	heal_bins.erase(key)

func maneuver_event(event:String,c,goal,extra:Dictionary):
	if file==null or stopped: return
	var u=crew_unit(c)
	if u==null: return
	var tank=tank_data(u)
	if tank.is_empty(): return
	var ep=episode_data(u.id)
	var name_=event
	if event=="retreat":
		if ep==null:
			episode_serial+=1
			ep={"id":episode_serial,"retreat_t":sim.clock,"retreat_hp":tank.hp,"reason":extra.get("reason"),
				"wounded_gate":extra.get("wounded_gate",false),"mending":{"hp":0.,"healers":{},"other_hp":0.}}
			episodes[u.id]=ep
		else: name_="retreat_again"
	elif event=="return" and ep!=null:
		ep.return_t=sim.clock
		ep.return_hp=tank.hp
	var d={"event":name_,"tank":tank,"episode":ep,"goal":tank_data(tank_ref(goal)),
		"state":c.state,"pending":c.pending,"order":u.order.type,"manual":c.manual,
		"pos":c.m.p,"move_goal":c.m.goal,"move_reason":c.m.why}
	d.merge(extra)
	row("tank_tactics",u.team,"spectator_exact_tactical_branch",d)
	if event in ["reengage","reset"]: episodes.erase(u.id)

func step():
	if file==null or stopped: return
	if sim.clock<next_sample: return
	next_sample=sim.clock+1.
	for key in hq_bins.keys():
		if int(hq_bins[key].first_t)<int(sim.clock): flush_one(key)
	for key in heal_bins.keys():
		if int(heal_bins[key].first_t)<int(sim.clock): flush_heal(key)
	# Exact branch events are in callbacks above. The following observations are sampled, not inferred reasons.
	for b in bots:
		var team:int=b.team
		var wave=b.war.wave.keys()
		wave.sort()
		var war={"style":b.style,"state":b.war.state,"wave":wave,"aim":b.war.aim,"chosen":b.war.chosen,"scout":b.war.scout,"raiders":b.war.raiders.keys(),"pad":b.war.grab.pad}
		if changed("war:%d"%team,war): row("war_state",team,"observer_sample",war)
		for u in sim.units_of(team):
			if u.kind=="harvester":
				var d=worker_data(u)
				var dock=d.dock
				var signature=[d.state,d.order,d.dep,dock.id if dock!=null else null,dock.claimed if dock!=null else false]
				if changed("worker_sample:%d"%u.id,signature): row("worker_state",team,"observer_sample",d)
			elif u.kind=="factory":
				var q=u.job.queue
				var d={"id":u.id,"phase":u.job.phase,"progress":u.progress,"queue":q.map(func(x): return x.get("kind",x.get("hull","")+"/"+x.get("gun",""))),"level":u.job.get("level",1),"refit":u.job.get("refit")!=null,
					"deficit":b.view.purse.deficit(),"energy_free":b.view.purse.spare(),"first_left":u.job.left}
				if changed("gate:%d"%u.id,[d.phase,d.queue,d.level,d.refit,d.deficit,u.progress>=1.]): row("factory_state",team,"observer_sample",d)
		if sim.clock>=next_snapshot:
			var hp=sim.bases[team]
			var d=own(b)
			d.hq_hp=hp.hp_left if hp!=null else 0.
			d.live_tanks=sim.units_of(team).filter(func(u): return u.kind=="tank").size()
			row("snapshot",team,"observer_sample",d)
	if sim.clock>=next_snapshot:
		next_snapshot=sim.clock+5.
		# Spectator evidence: current direct attack order, actual siege aim and firing flag; not a claim of who hit.
		var targets={}
		for b in bots:
			for u in sim.units_of(b.team):
				if not u.combat(): continue
				var t=u.order.get("target") if u.order.type=="attack" else null
				var aimed=sim.fight.aims.get(u.c)
				for q in [t,aimed]:
					if q==null or q.kind!="hq": continue
					var k="%d:%d"%[b.team,q.team]
					if not targets.has(k): targets[k]={"attacker":b.team,"target":q.team,"ordered":[],"aimed":[],"firing":[]}
				if t!=null and t.kind=="hq": targets["%d:%d"%[b.team,t.team]].ordered.append(u.id)
				if aimed!=null and aimed.kind=="hq":
					var v=targets["%d:%d"%[b.team,aimed.team]]
					v.aimed.append(u.id)
					if u.c.firing: v.firing.append(u.id)
		row("hq_targets",-1,"spectator_sample",{"pairs":targets.values()})

func finish():
	if file==null: return
	for k in hq_bins.keys(): flush_one(k)
	for k in heal_bins.keys(): flush_heal(k)
	for u in sim.units.values():
		if u.kind=="tank" and u.body.alive: tank_event("survivor",u,{})
	row("end",-1,"metadata",{"winner":sim.winner,"integrity_complete":not stopped} if full else {"winner":sim.winner})
	if full:
		file.flush()
		if file.get_error()!=OK and not stopped: fail_full("final_flush_failed")
		if not stopped: status("complete")
		elif invalid_reason=="": status("incomplete","unknown_stop")
		sim.diagnostic_full=Callable()
		sim.fight.diagnostic_full_tactics=Callable()
		for p in sim.purses: p.diagnostic_ledger=Callable()
		for u in sim.units.values():
			if u.m!=null: u.m.diagnostic_motion=Callable()
	for b in bots:
		b.diagnostic_note=Callable()
		b.diagnostic_order=Callable()
	sim.diagnostic_hq=Callable()
	sim.diagnostic_worker=Callable()
	sim.diagnostic_tank=Callable()
	sim.diagnostic_isida=Callable()
	sim.fight.diagnostic_maneuver=Callable()
	file.close()
	file=null
