extends RefCounted
# Economy round 2 (rules.json, economy.r2; off unless "on"). Raw is handed in at the headquarters and the outposts only,
# each with a few docks of its own, and lies in one heap of the side. A separator takes a whole portion out of the heap
# and turns it by its own mode into minerals and elements; its level changes only how fast. Every rule that differs from
# the old economy is one question here; the old code of each place is left as it was.
const Economy=preload("res://rts/economy.gd")
const MODES=["minerals","elements"]
const LATERAL=4.2          # metres between two docks of one face
const APART=4.             # two harvesters never back up to places nearer than this

static func on(econ:Dictionary)->bool: return bool(econ.get("r2",{}).get("on",false))

# ---------- unloading ----------
# May a harvester be sent to this building to hand in its load.
static func takes_raw(econ:Dictionary,kind:String)->bool: return kind=="hq" or (kind=="separator" and not on(econ))
static func slots(econ:Dictionary,kind:String)->int: return int(econ.r2.docks.get(kind,0))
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
static func places(b,front:Vector2)->Array:
	var out=[]
	var far:=8.6 if b.kind=="hq" else 6.34
	for face in [front,Vector2(front.y,-front.x),Vector2(-front.y,front.x),-front]:
		for n in ([0,-1,1,-2,2] if face==front else [0,-1,1]):
			out.append([b.at+face*far+Vector2(face.y,-face.x)*n*LATERAL,face])
	return out
# A dock of its own for this harvester, while one of the building's number is free. Sets job.spot and job.face.
static func claim(sim,u,b,front:Vector2)->bool:
	var q=holders(b)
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
	return ""
static func level_refusal(sim,b)->String:
	var n:=level(b)+1
	if n>3: return "Это уже T3"
	var purse=sim.purses[b.team]
	if n>Economy.top(sim.econ): return Economy.LATER
	if purse.tier<n: return "Нужен T%d"%n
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
		list=list.filter(func(b): return not works.tech.refitting(b))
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
		for b in list:
			if not busy(b): continue
			var long:=seconds(econ,b)
			b.job.part+=dt*works.tech.speed(b)/long
			purse.mode_s[b.job.batch]+=dt
			b.job.cycle=b.job.part*long
			if b.job.part<1.-1e-6: continue
			var made:=gives(econ,b.job.batch)
			give(purse,made.minerals*b.job.work/portion,made.elements*b.job.work/portion)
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
	purse.emergency_part+=dt/float(q.time)
	purse.emergency_s+=dt
	if purse.emergency_part<1.-1e-6: return
	purse.converted+=purse.emergency_work
	purse.emergency_work=0.
	purse.earn(float(q.minerals))

# ---------- for the screen ----------
static func facts(sim,b)->Dictionary:
	var made:=gives(sim.econ,mode(b))
	return {"facts":[["Сырьё в запасе",str(int(sim.purses[b.team].stock))],["Из %d сырья"%int(sim.econ.r2.portion),"%.1f мин. и %.1f эл."%[made.minerals,made.elements]],
		["Уровень T%d"%level(b),"%d в минуту"%int(speed(sim.econ,level(b)))]],"work":float(b.job.get("part",0.)) if busy(b) else 0.}
