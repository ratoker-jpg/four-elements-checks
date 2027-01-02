extends RefCounted
# What a building is busy with and how many seconds are left, for the plates over the houses (rts/ui/house_bars.gd) and the
# row of factories and laboratories on the screen (rts/ui/yards.gd). It only reads: no rule asks here (brief 474).
#   of(sim, u, team) -> {} nothing to tell, or
#     what   tank | worker | study | tier | site | refit | idle
#     face   the pictures (skin.gd): ["hull_..", "gun_.."], ["builder"], ["gun_smoky"] ..; name: the same in words
#     done   0..1;   left   seconds at the speed the house has now, -1 when it is not for this side to know
#     more   how many orders wait behind this one
#     stop   "" it goes on | energy | builder (nobody is sent to the site) | coming (the builder is on his way)
# A tank is ready when it has driven out of the gate and obeys, so the gate and the way out are counted too.
# Of others only the site is told, and no seconds: how fast they build is one of their studies.
const SRules=preload("res://rts/s_rules.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const Produce=preload("res://rts/produce.gd")
const Names=preload("res://rts/names.gd")
const Study=preload("res://rts/ui/study.gd")
const DEEP=[.3,.75]                  # how far behind the middle the tank stands in the hall: produce.gd, "make"
const MAKERS=["factory","laboratory","hq","outpost"]

static func of(sim,u,team:int)->Dictionary:
	if not u.building() or not u.alive: return {}
	if u.progress<1.: return site(sim,u,team)
	if u.team!=team or sim.out(team): return {}
	var j:Dictionary=u.job
	var dark:bool=sim.purses[u.team].deficit()
	# a factory that is rebuilt still lets a tank out of its gate, then the work on the house is what counts
	if j.get("refit")!=null: return refit(u,j)
	if u.kind=="turret" and j.get("growing",0.)>0.:
		var whole:=float(sim.traits.rule("turret").upgrade.time)
		return pack("refit",["turret2"],"Вторая пушка",1.-j.growing/maxf(.1,whole),j.growing,0,"energy" if dark else "")
	if not u.kind in MAKERS: return {}
	var line:Array=j.queue
	if line.is_empty():
		if u.kind=="hq" and sim.works.research[u.team]!=null: return research(sim,u)
		return pack("idle",[u.kind],idle_words(u.kind),0.,0.,0,"") if wants_work(sim,u) else {}
	var q:Dictionary=line[0]
	var more:=line.size()-1
	match u.kind:
		"factory": return factory(sim,u,q,more,dark and not sim.works.produce.urgent(u))
		"laboratory":
			var it:Dictionary=sim.works.tech.book[q.study]
			return pack("tier" if it.kind=="tier" else "study",[Study.portrait(it)],Study.title(it),1.-q.left/q.time,q.left/maxf(.001,sim.works.tech.study_speed(u)),more,"energy" if dark else "")
	# the headquarters and the outposts: their workers stand without energy only under Profile S, all but the one nobody can do without
	var stands:bool=dark and SRules.local_workers(sim.econ) and not q.get("rescue",false) and not sim.works.produce.urgent(u)
	return worker(sim,u,q,more,stands)

static func pack(what:String,face:Array,name_:String,done:float,left:float,more:int,stop:String)->Dictionary:
	return {"what":what,"face":face,"name":name_,"done":clampf(done,0.,1.),"left":left,"more":more,"stop":stop}

# ---------- the makers ----------
static func worker(sim,u,q:Dictionary,more:int,stands:bool)->Dictionary:
	var rate:float=sim.works.tech.speed(u)*sim.objects.mult(u.team,"production")
	return pack("worker",[q.kind],Names.WORKERS[q.kind],1.-q.left/q.time,q.left/maxf(.001,rate),more,"energy" if stands else "")

static func factory(sim,u,q:Dictionary,more:int,stands:bool)->Dictionary:
	if q.has("kind"): return worker(sim,u,q,more,stands)
	var j:Dictionary=u.job
	var tech=sim.works.tech
	var rate:float=maxf(.001,tech.speed(u)/tech.belt(u)*sim.objects.mult(u.team,"production")*sim.comeback.haste(u.team))
	var make:float=q.time-Produce.GATE
	var deep:float=DEEP[int(u.body.has_method("young") and u.body.young())]
	var top:float=minf(4.,float(Tank.cfg.hulls[q.hull][str(int(q.get("hull_mod",q.get("mod",0))))].maxSpeed)*.7)
	var out:=drive(deep+Produce.GATE_RUN,0.,top)
	var left:=out
	match j.phase:
		"make": left+=maxf(0.,j.left)/rate+Produce.GATE
		"open": left+=maxf(0.,j.left)
		"exit": left=drive(j.mover.p.distance_to(u.at+sim.works.build.front(j.yaw)*Produce.GATE_RUN),j.mover.speed,top) if j.mover!=null else 0.
		_: left+=make/rate+Produce.GATE
	return pack("tank",["hull_"+q.hull,"gun_"+q.gun],Names.HULLS[q.hull]+" + "+Names.GUNS[q.gun],1.-left/(make/rate+Produce.GATE+out),left,more,"energy" if stands else "")

# Seconds of the way out of the gate: crawl.gd by the same steps. Whole ways are kept, there are few of them.
static var ways:={}
static func drive(far:float,speed:float,top:float)->float:
	var key:=[far,top]
	if speed==0. and ways.has(key): return ways[key]
	const DT:=1./30.
	var v:=absf(speed)
	var left:=far
	var t:=0.
	while left>.01 and t<20.:
		v=move_toward(v,minf(top,.12+sqrt(left*3.)),DT*3.)
		left-=minf(left,v*DT)
		t+=DT
	if speed==0.: ways[key]=t
	return t

static func research(sim,u)->Dictionary:
	var r:Dictionary=sim.works.research[u.team]
	return pack("tier",["hq%d"%r.tier],"Изучается T%d"%r.tier,1.-r.left/r.time,r.left/maxf(.001,sim.objects.mult(u.team,"research")),0,"")

# ---------- the walls ----------
static func refit(u,j:Dictionary)->Dictionary:
	var r:Dictionary=j.refit
	return pack("refit",[u.kind],"Улучшение" if r.id in ["level","factory_level"] else "Перестройка",1.-r.left/maxf(.1,r.time),r.left,j.queue.size(),"")

static func site(sim,u,team:int)->Dictionary:
	var out:=pack("site",["build"],"Стройка",u.progress,-1.,0,"")
	if u.team!=team: return out
	var n:=0
	var sent:=false
	for w in sim.units.values():
		if w.kind!="builder" or w.team!=u.team or not w.alive: continue
		if w.order.get("target")==u:
			sent=true
			if w.job.state=="build": n+=1
		elif w.queue.any(func(o): return o.get("target")==u): sent=true
	var rate:float=sim.objects.mult(u.team,"construction")*sim.works.tech.build_rate(u.team)*maxi(1,n)
	out.left=(1.-u.progress)*float(sim.econ.time[u.kind])/maxf(.001,rate)
	out.stop="" if n else ("coming" if sent else "builder")
	return out

# ---------- idle ----------
static func idle_words(kind:String)->String: return {"factory":"Завод стоит","laboratory":"Лаборатория свободна","hq":"Штаб никого не собирает"}.get(kind,"")
static func wants_work(sim,u)->bool:
	match u.kind:
		"factory": return u.job.phase=="idle"
		"hq": return SRules.local_workers(sim.econ)
		"laboratory": return open_studies(sim,u.team)
	return false
# Is there anything this side could study, money aside. Looked at once a second: the book is long.
static var known:={}                 # team -> [match, clock, answer]
static func open_studies(sim,team:int)->bool:
	var was=known.get(team)
	if was!=null and was[0]==sim.get_instance_id() and absf(sim.clock-was[1])<1.: return was[2]
	var tech=sim.works.tech
	var line:Dictionary=tech.ordered(team)
	var any:bool=not tech.free and tech.book.values().any(func(it): return not tech.known(team,it.id) and not (it.rival!="" and tech.known(team,it.rival)) and not tech.percents.lost(team,it) and not line.has(it.id) and tech.conditions(team,it,line).is_empty())
	known[team]=[sim.get_instance_id(),sim.clock,any]
	return any

# "7 с", "1:05". Rounded up: nothing is at zero before it is over.
static func clock(left:float)->String:
	var s:=maxi(1,ceili(left-.05))
	return "%d с"%s if s<60 else "%d:%02d"%[s/60,s%60]
