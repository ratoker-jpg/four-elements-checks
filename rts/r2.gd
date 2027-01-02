extends RefCounted
# Economy round 2 (rules.json, economy.r2; off unless "on"). Raw is handed in at the headquarters and the outposts only,
# each with a few docks of its own, and lies in one heap of the side. A separator takes a whole portion out of the heap
# and turns it by its own mode into minerals and elements; its level changes only how fast. Every rule that differs from
# the old economy is one question here; the old code of each place is left as it was.
const Economy=preload("res://rts/economy.gd")
const SRules=preload("res://rts/s_rules.gd")
const MODES=["minerals","elements"]
const LATERAL=4.2          # metres between two docks of one face
const APART=4.             # two harvesters never back up to places nearer than this

static func on(econ:Dictionary)->bool: return bool(econ.get("r2",{}).get("on",false))

# Fixed carrying capacity is a separate rule; stock, acquisition speed and recipes are untouched.
static func fixed_cargo(econ:Dictionary)->bool: return on(econ) and bool(econ.r2.get("fixed_cargo",false))
static func cargo_limit(rich:bool)->float: return 160. if rich else 80.
# Optional/no-pay companion. Fixed capacity alone does not remove any research entry.
static func cargo_study_disabled(econ:Dictionary)->bool: return fixed_cargo(econ) and bool(econ.r2.get("disable_cargo_study",false))

# ---------- unloading ----------
# May a harvester be sent to this building to hand in its load.
static func takes_raw(econ:Dictionary,kind:String)->bool: return kind=="hq" or (kind=="separator" and not on(econ))
static func fixed_docks(econ:Dictionary)->bool: return on(econ) and bool(econ.get("k4",{}).get("fixed_docks",{}).get("on",false))
static func slots(econ:Dictionary,kind:String)->int:
	if fixed_docks(econ): return 5 if kind=="hq" else 3 if kind=="outpost" else 0
	return int(econ.r2.docks.get(kind,0))
# unit id -> [spot, way out of the dock, unit]; whoever has left or gone is struck off.
static func holders(b)->Dictionary:
	if not b.job.has("slots"): b.job.slots={}
	var q:Dictionary=b.job.slots
	for id in q.keys():
		var h=q[id][2]
		if not h.alive or h.job.dock!=b: q.erase(id)
	return q
static func full(econ:Dictionary,b)->bool: return holders(b).size()>=slots(econ,b.kind)
# Where one may back up to: the face with the gate first, then the sides and the back. No places on the model.
static func places(b,front:Vector2,econ:Dictionary={})->Array:
	var out=[]
	var far:=8.6 if b.kind=="hq" else 6.34
	if fixed_docks(econ):
		var n:=slots(econ,b.kind)
		if n<=0: return out
		var forward:=front.normalized() if not front.is_zero_approx() else Vector2.DOWN
		# Exactly n radial positions, starting at the visual gate, without adding mesh receivers.
		# The building footprint is axis-aligned square. Projection keeps all points outside its
		# walls at the old normal clearance, including oblique approaches; not n arbitrary free sites.
		for i in n:
			var face:=forward.rotated(TAU*float(i)/float(n))
			var distance:float=(float(b.half)+(2.6 if b.kind=="hq" else 2.34))/maxf(absf(face.x),absf(face.y))
			out.append([b.at+face*distance,face])
		return out
	for face in [front,Vector2(front.y,-front.x),Vector2(-front.y,front.x),-front]:
		for n in ([0,-1,1,-2,2] if face==front else [0,-1,1]):
			out.append([b.at+face*far+Vector2(face.y,-face.x)*n*LATERAL,face])
	return out
# Check fixed docking segment too, not only its ends: Crawl backs up directly, so a clear
# approach point with a wall between it and the unloading point must not reserve a place.
static func fixed_clear(sim,u,p:Array)->bool:
	var line:Vector2=p[0]+p[1]*6.2
	var width:=maxf(1.2,float(u.m.half_w)+.1)
	return sim.field.space(p[0])>=width and sim.field.space(line)>=maxf(1.7,width) and sim.field.straight(line,p[0],width)
static func fixed_available(sim,u,b,front:Vector2)->Array:
	var q:=holders(b)
	if q.has(u.id): return [q[u.id].slice(0,2)] if fixed_clear(sim,u,q[u.id]) else []
	if q.size()>=slots(sim.econ,b.kind): return []
	var out=[]
	for p in places(b,front,sim.econ):
		if q.values().any(func(h): return h[0].distance_to(p[0])<APART): continue
		if b.job.get("bad",[]).any(func(x): return x[1]>sim.clock and x[0].distance_to(p[0])<1.): continue
		if not fixed_clear(sim,u,p): continue
		out.append(p)
	# Fewer crossing paths: prefer the nearest approach, deterministic for a fixed state.
	out.sort_custom(func(a,b_): return u.m.p.distance_squared_to(a[0]+a[1]*6.2)<u.m.p.distance_squared_to(b_[0]+b_[1]*6.2))
	return out
static func fixed_reserved_clear(sim,u,b)->bool:
	var q:=holders(b)
	return q.has(u.id) and fixed_clear(sim,u,q[u.id])
# A dock of its own for this harvester, while one of the building's number is free. Sets job.spot and job.face.
static func claim(sim,u,b,front:Vector2)->bool:
	var q=holders(b)
	if fixed_docks(sim.econ):
		if not b.alive or b.progress<1. or b.team!=u.team: return false
		if not q.has(u.id):
			var options:=fixed_available(sim,u,b,front)
			if options.is_empty(): return false
			var p=options[0]
			q[u.id]=[p[0],p[1],u]
		elif not fixed_reserved_clear(sim,u,b): return false
		u.job.spot=q[u.id][0]
		u.job.face=q[u.id][1]
		return true
	if not q.has(u.id):
		if q.size()>=slots(sim.econ,b.kind): return false
		for p in places(b,front):
			if q.values().any(func(h): return h[0].distance_to(p[0])<APART): continue
			if b.job.get("bad",[]).any(func(x): return x[1]>sim.clock and x[0].distance_to(p[0])<1.): continue
			if sim.field.space(p[0])<1.2 or sim.field.space(p[0]+p[1]*6.2)<1.7: continue
			q[u.id]=[p[0],p[1],u]
			break
		if not q.has(u.id): return false
	u.job.spot=q[u.id][0]
	u.job.face=q[u.id][1]
	return true

# ---------- the separators ----------
static func level(b)->int: return int(b.job.get("level",1))
static func mode(b)->int: return int(b.job.get("mode",0))
static func speed(econ:Dictionary,n:int)->float: return float(econ.r2.speeds[n-1])      # raw a minute
static func seconds(econ:Dictionary,b)->float: return float(econ.r2.portion)/speed(econ,level(b))*60.
# What a portion gives in this mode: {minerals, elements}, not whole numbers.
static func gives(econ:Dictionary,m:int)->Dictionary:
	var r:Dictionary=econ.r2.modes[MODES[m]]
	var k:=float(econ.r2.portion)/float(econ.r2.recipe_raw)
	return {"minerals":float(r.minerals)*k,"elements":float(r.elements)*k}
# What a raw of the ground is worth in minerals, for the reckoning of the side that is behind (comeback.gd).
static func raw_value(econ:Dictionary,element:float)->float:
	var r:Dictionary=econ.r2.modes.minerals
	return (float(r.minerals)+float(r.elements)*element)/float(econ.r2.recipe_raw)
# Profile S: a separator that grows a level goes on working meanwhile.
static func grows_on(econ:Dictionary,b)->bool: return SRules.free_levels(econ) and b.job.get("refit")!=null and b.job.refit.id=="level"
static func busy(b)->bool: return float(b.job.get("work",0.))>0.
# Would this separator start or go on now.
static func fed(sim,b)->bool: return busy(b) or sim.purses[b.team].stock>=float(sim.econ.r2.portion)-.001

static func set_mode(b,to:int)->String:
	if to<0 or to>=MODES.size(): return "Такого режима нет"
	b.job.mode=to          # the portion in work keeps the mode it was taken in (job.batch)
	return ""

# Why the next level may not be ordered, "" if it may; the price is paid and the works begin.
static func order_level(sim,b)->String:
	if b.progress<1.: return "Ещё строится"
	if b.job.get("refit")!=null: return "Уже улучшается"
	var why:=level_refusal(sim,b)
	if why!="": return why
	var q:Dictionary=sim.econ.r2.upgrade[str(level(b)+1)]
	sim.purses[b.team].pay(float(q.minerals),float(q.elements))
	b.job.refit={"id":"level","level":level(b)+1,"left":float(q.time),"time":float(q.time),"minerals":float(q.minerals),"elements":float(q.elements)}
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("refit_enqueued",b.team,"R2.order_level",{"building":b.id,"refit":b.job.refit})
	return ""
static func level_refusal(sim,b)->String:
	var n:=level(b)+1
	if n>3: return "Это уже T3"
	var purse=sim.purses[b.team]
	if n>Economy.top(sim.econ): return Economy.LATER
	if purse.tier<n and not SRules.free_levels(sim.econ): return "Нужен T%d"%n
	var q:Dictionary=sim.econ.r2.upgrade[str(n)]
	return purse.shortage(float(q.minerals),float(q.elements))

# ---------- time ----------
static func step(works,dt:float):
	var sim=works.sim
	var econ:Dictionary=sim.econ
	var portion:=float(econ.r2.portion)
	for team in sim.sides.size():
		if sim.out(team): continue
		var purse=sim.purses[team]
		var list:Array=works.finished(team,"separator")
		emergency(sim,team,list.is_empty(),dt)
		if purse.deficit(): continue
		list=list.filter(func(b): return not works.tech.refitting(b) or grows_on(econ,b))
		# those without a portion take one in turns: who has waited longest is first
		var waiting:=list.filter(func(b): return not busy(b))
		for b in waiting:
			if not b.job.has("since"): b.job.since=sim.clock
		waiting.sort_custom(func(a,b): return a.job.since<b.job.since or (a.job.since==b.job.since and a.id<b.id))
		for b in waiting:
			if purse.stock<portion-.001:
				purse.sep_wait+=dt
				continue
			b.job.work=minf(portion,purse.stock)      # never below nothing by the last bit of a float
			purse.stock-=b.job.work
			b.job.batch=mode(b)
			b.job.part=0.
			b.job.erase("since")
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("separator_batch_started",team,"R2.step",{"separator":b.id,"raw":b.job.work,"mode":b.job.batch,"level":level(b),"remaining_raw":purse.stock})
		for b in list:
			if not busy(b): continue
			var long:=seconds(econ,b)
			b.job.part+=dt*works.tech.speed(b)/long
			purse.mode_s[b.job.batch]+=dt
			b.job.cycle=b.job.part*long
			if b.job.part<1.-1e-6: continue
			var made:=gives(econ,b.job.batch)
			var before_m=purse.minerals
			var before_e=purse.elements
			give(purse,made.minerals*b.job.work/portion,made.elements*b.job.work/portion)
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("separator_batch_completed",team,"R2.step",{"separator":b.id,"raw":b.job.work,"mode":b.job.batch,"minerals":purse.minerals-before_m,"elements":purse.elements-before_e,"fraction_m":purse.part_minerals,"fraction_e":purse.part_elements})
			purse.converted+=b.job.work
			b.job.work=0.
			b.job.cycle=0.

# Whole numbers go out, the fractions stay with the side for the next time.
static func give(purse,minerals:float,elements:float):
	purse.part_minerals+=minerals
	var m:=floorf(purse.part_minerals+1e-6)
	if m>0.:
		purse.earn(m)
		purse.part_minerals-=m
	purse.part_elements+=elements
	var e:=floorf(purse.part_elements+1e-6)
	if e>0.:
		purse.elements+=e
		purse.made_elements+=e
		purse.part_elements-=e

# Only while the side has no finished separator: the headquarters sorts a little out of the heap, minerals only.
static func emergency(sim,team:int,none:bool,dt:float):
	var purse=sim.purses[team]
	var q:Dictionary=sim.econ.r2.emergency
	if not none:
		if purse.emergency_work>0. and sim.diagnostic_full.is_valid(): sim.diagnostic_event("hq_emergency_aborted",team,"R2.emergency",{"raw_returned":purse.emergency_work,"reason":"finished_separator_available"})
		purse.stock+=purse.emergency_work      # what was not sorted yet goes back to the heap
		purse.emergency_work=0.
		return
	var hq=sim.bases[team]
	if hq==null or not hq.alive: return
	if purse.emergency_work<=0.:
		if purse.stock<float(q.raw)-.001: return
		purse.emergency_work=minf(float(q.raw),purse.stock)
		purse.stock-=purse.emergency_work
		purse.emergency_part=0.
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("hq_emergency_started",team,"R2.emergency",{"hq":hq.id,"raw":purse.emergency_work})
	purse.emergency_part+=dt/float(q.time)
	purse.emergency_s+=dt
	if purse.emergency_part<1.-1e-6: return
	purse.converted+=purse.emergency_work
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("hq_emergency_completed",team,"R2.emergency",{"hq":hq.id,"raw":purse.emergency_work,"minerals":q.minerals})
	purse.emergency_work=0.
	purse.earn(float(q.minerals))

# ---------- for the screen ----------
static func comma(v:float)->String: return str(snappedf(v,.1)).trim_suffix(".0").replace(".",",")
static func facts(sim,b)->Dictionary:
	var made:=gives(sim.econ,mode(b))
	return {"facts":[["Сырьё в запасе",str(int(sim.purses[b.team].stock))],["Из %d сырья"%int(sim.econ.r2.portion),"%s М и %s Э"%[comma(made.minerals),comma(made.elements)]],
		[("Уровень %d" if SRules.free_levels(sim.econ) else "Уровень T%d")%level(b),"%d в минуту"%int(speed(sim.econ,level(b)))]],"work":float(b.job.get("part",0.)) if busy(b) else 0.}
