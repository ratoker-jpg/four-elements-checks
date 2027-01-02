extends RefCounted
# The overdrive reactor. Once lit it cannot be put out: it drives every building of its side near by, then blows up and hurts all
# around, friend and foe, and what it drove is overheated for a while. Shot down while it burns it blows up at once.
# A building that is held back to save energy is not driven until it is set to its usual pace again.
# job.fire: seconds it has burned; on the buildings around: job.boost (their speed now), job.driven (by which reactors),
# job.chill (seconds of overheating left).
const Overload=preload("res://rts/overload.gd")
const EVERY=.25
const KEPT=32               # so many of the last blasts are remembered in full
var late
var sim
var cfg:Dictionary
var owed=0.
var quiet={}               # sides that gave up: their houses fall without a blast
var blasts=[]              # for the journal of a match: {"at","team","burned", and what each blast took: "own","foe"}
# Team-level deadlines survive a destroyed/demolished/rebuilt reactor. They never reserve resources.
var ready_at={}
var chill_until={}

func _init(late_):
	late=late_
	sim=late.sim
	cfg=late.cfg.reactor
	sim.surrendered.connect(func(team): quiet[team]=true)

static func burning(u)->bool: return u.kind=="reactor" and u.job.get("fire",-1.)>=0.
func reusable_on()->bool: return bool(cfg.get("reusable",{}).get("on",false))
func construction_refusal(count:int)->String: return "Только один форсажный реактор" if reusable_on() and count>=1 else ""
func rest(team:int)->float:
	var seconds:=maxf(0.,float(ready_at.get(team,0.))-sim.clock)
	return seconds if seconds>.000001 else 0.
func chill_left(team:int)->float: return maxf(0.,float(chill_until.get(team,0.))-sim.clock)
# The reactor's pair: it burns longer or drives harder. The blast and what follows are the same.
func span(u)->float: return sim.works.tech.built_gain(u,"time",float(cfg.time))
func strong(u)->float: return 1.+sim.works.tech.built_gain(u,"boost",float(cfg.speed)-1.)
func left(u)->float: return maxf(0.,span(u)-u.job.get("fire",0.))
# From the middle of the reactor to the nearest wall.
func far(u,b)->float: return u.at.distance_to(sim.fight.edge(b,u.at))
func reached(u)->Array:
	return sim.units.values().filter(func(b): return b!=u and b.building() and b.alive and b.team==u.team and b.progress>=1. and b.kind!="reactor" and far(u,b)<=float(cfg.radius))

func can_ignite(u)->String:
	if not cfg.on: return "Реактор выключен правилами"
	if u.progress<1.: return "Ещё строится"
	if burning(u): return "Реактор уже горит"
	if sim.works.tech.refitting(u): return "Идёт перестройка"      # it would grow longer while it burns
	if reusable_on():
		if sim.units.values().any(func(b): return b!=u and b.alive and b.team==u.team and burning(b)): return "Другой реактор уже работает"
		if rest(u.team)>0.: return "Реактор перезаряжается: ещё %d с"%ceili(rest(u.team))
	return ""

func ignite(u)->String:
	var refusal:=can_ignite(u)
	if refusal!="": return refusal
	u.job.fire=0.
	if reusable_on():
		# Reserve the full cycle immediately, including post-debuff cooldown, even if it is destroyed early.
		ready_at[u.team]=sim.clock+span(u)+float(cfg.reusable.chill_seconds)+float(cfg.reusable.cooldown_seconds)
	owed=EVERY
	sim.works.log_once(u.team,"ignited")
	late.event.emit(u.team,"ignited",u)
	if "diagnostic_full" in sim and sim.diagnostic_full.is_valid(): sim.diagnostic_event("reactor_ignited",u.team,"LateReactor.ignite",{"building":u.id,"reusable":reusable_on(),"boost_seconds":span(u),"ready_at":ready_at.get(u.team,0.) if reusable_on() else 0.})
	return ""

# How fast a building works: the greater of its own pace and the drive, a quarter while it is overheated.
func speed(b,own:float)->float:
	if b.job.get("chill",0.)>0.: return own*chilled(b.team)
	return own if held(b) else maxf(own,b.job.get("boost",0.))
static func held(b)->bool: return int(b.job.get("pace",0))<0
func chilled(team:int)->float:
	var base:=float(cfg.reusable.chill_speed) if reusable_on() else float(cfg.chill.speed)
	return 1.-(1.-base)*sim.traits.num(team,"reactor_heat",1.)

# End the repeatable cycle without damage, regardless of how the reactor stopped.
func stop_cycle(u,debuff:=true):
	if not burning(u): return
	var duration:float=u.job.fire
	u.job.fire=-1.
	var chill:=float(cfg.reusable.chill_seconds) if debuff else 0.
	if debuff:
		chill_until[u.team]=maxf(float(chill_until.get(u.team,0.)),sim.clock+chill)
		ready_at[u.team]=maxf(float(ready_at.get(u.team,0.)),sim.clock+chill+float(cfg.reusable.cooldown_seconds))
	for b in sim.units.values():
		if not b.building() or not b.job.get("driven",{}).has(u.id): continue
		b.job.driven.erase(u.id)
		b.job.erase("boost")
		if debuff:
			b.job.chill=maxf(float(b.job.get("chill",0.)),chill)
			if "diagnostic_full" in sim and sim.diagnostic_full.is_valid(): sim.diagnostic_event("reactor_chill_applied",b.team,"LateReactor.stop_cycle",{"reactor":u.id,"building":b.id,"seconds":b.job.chill,"reusable":true})
	if not sim.blind: u.body.reset()
	owed=EVERY
	if debuff: late.event.emit(u.team,"cooled",u)
	if "diagnostic_full" in sim and sim.diagnostic_full.is_valid(): sim.diagnostic_event("reactor_cycle_stopped",u.team,"LateReactor.stop_cycle",{"reactor":u.id,"elapsed":duration,"debuff":debuff,"chill_seconds":chill,"ready_at":ready_at.get(u.team,0.)})

func step(dt:float):
	var fires=[]
	for u in sim.units.values():
		if not u.building(): continue
		if u.job.get("chill",0.)>0.:
			u.job.chill-=dt
			if reusable_on() and u.job.chill<=.000001:
				u.job.chill=0.
				if "diagnostic_full" in sim and sim.diagnostic_full.is_valid(): sim.diagnostic_event("reactor_chill_ended",u.team,"LateReactor.step",{"building":u.id})
		if burning(u): fires.append(u)
	for u in fires:
		if not u.alive: continue            # a neighbour took it along
		if sim.out(u.team):
			put_out(u)
			continue
		var was:float=left(u)
		u.job.fire+=dt
		if reusable_on():
			if left(u)<=.000001: stop_cycle(u)
			continue
		if was>float(cfg.warn) and left(u)<=float(cfg.warn):
			sim.note_at=u.at
			sim.note.emit(u.team,"Реактор взорвётся через %d секунд: уводи машины"%int(cfg.warn))
			late.event.emit(u.team,"warn",u)
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("reactor_warning",u.team,"LateReactor.step",{"building":u.id})
		if left(u)<=0.: sim.fall(u)
	owed+=dt
	if owed<EVERY: return
	owed=0.
	drive(fires.filter(func(u): return u.alive and burning(u)))

# Its side is out of the game: it goes out with everything else, without a blast of its own.
func put_out(u):
	if reusable_on():
		stop_cycle(u,false)
		return
	u.job.fire=-1.
	if not sim.blind: u.body.reset()
	owed=EVERY

func drive(fires:Array):
	var on={}
	for u in fires:
		for b in reached(u):
			if held(b): continue
			on[b.id]=maxf(on.get(b.id,0.),strong(u))
			if not b.job.has("driven"): b.job.driven={}
			b.job.driven[u.id]=true
	for b in sim.units.values():
		if not b.building(): continue
		var previous:float=float(b.job.get("boost",0.))
		if on.has(b.id): b.job.boost=on[b.id]
		elif b.job.has("boost"): b.job.erase("boost")
		if "diagnostic_full" in sim and sim.diagnostic_full.is_valid() and previous!=float(b.job.get("boost",0.)): sim.diagnostic_event("reactor_boost_changed",b.team,"LateReactor.drive",{"building":b.id,"previous":previous,"current":float(b.job.get("boost",0.))})

# match.gd, fall(): a building has just gone. True when it was a burning reactor: the blast is here, no ordinary ruin.
func fell(u)->bool:
	if reusable_on():
		# An ordinary ruin, never a blast. Keep the team's already reserved recharge deadline.
		if burning(u): stop_cycle(u,not quiet.has(u.team) and not sim.out(u.team))
		return false
	if not burning(u) or quiet.has(u.team) or sim.out(u.team): return false
	var note={"at":snappedf(sim.clock,.1),"team":u.team,"burned":snappedf(u.job.fire,.1),"own":{"buildings":0.,"machines":0.,"fell":[]},"foe":{"buildings":0.,"machines":0.,"fell":[]}}
	blasts.append(note)
	if blasts.size()>KEPT: blasts.pop_front()
	u.job.fire=-1.
	# whatever it has driven, also what was held back at the last moment
	for b in sim.units.values():
		if not b.building() or not b.job.get("driven",{}).has(u.id): continue
		b.job.driven.erase(u.id)
		b.job.erase("boost")
		b.job.chill=float(cfg.chill.time)
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("reactor_chill_applied",b.team,"LateReactor.fell",{"reactor":u.id,"building":b.id,"seconds":b.job.chill})
	if not sim.blind:
		u.body.explode()
		u.body.set_process(true)
		sim.retired.append([u.body,sim.clock+float(cfg.ruin),true])      # true: goes at its time though it is in sight
	else: u.body.hide()
	late.event.emit(u.team,"blast",u)
	var q=cfg.blast
	sim.woods.blast(u.at,float(q.machine))
	for v in sim.units.values():
		if not v.alive: continue
		var d:float=far(u,v) if v.building() else u.at.distance_to(v.pos())
		var k=strength(d)
		if k<=0.: continue
		var had:float=v.hp()
		if v.combat(): sim.fight.damage(v.body,float(q.machine)*k,null)
		else: sim.hurt(v,float(q.building if v.building() else q.machine)*k)
		if v.team<0 or v.kind=="tree": continue
		# an ally counts as its own
		var row=note.foe if sim.hostile(u.team,v.team) else note.own
		row["buildings" if v.building() else "machines"]+=maxf(0.,had-maxf(0.,v.hp()))
		if v.hp()<=0.: row.fell.append(v.kind)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("reactor_blast",u.team,"LateReactor.fell",{"reactor":u.id,"actual_summary":note})
	return true
# 1 at the reactor itself, "rim" at the edge of the circle, nothing beyond it.
func strength(d:float)->float:
	var q=cfg.blast
	if d>float(q.radius): return 0.
	return lerpf(1.,float(q.rim),clampf(inverse_lerp(float(q.core),float(q.radius),d),0.,1.))

# ---------- for the eye ----------
# Only buildings in sight come here, so in the fog a burning reactor looks as it did when it was seen last.
func show(u):
	if u.kind=="reactor":
		u.body.working=true
		if burning(u):
			u.body.ignite()
			u.body.danger(0. if reusable_on() else clampf(inverse_lerp(.5,1.,u.job.fire/span(u)),0.,1.))
		return
	var now="hot" if u.job.has("boost") else ("cold" if u.job.get("chill",0.)>0. else "")
	if u.body.get_meta("driven","")==now: return
	match now:
		"hot": Overload.on(u.body,1.)
		"cold": Overload.cool(u.body,maxf(1.,u.job.chill))
		_: Overload.on(u.body,0.)
	u.body.set_meta("driven",now)

func view(u)->Dictionary:
	var out={"kind":"reactor","fire":burning(u),"time":float(cfg.time)}
	if u.team==sim.player: out.merge({"left":left(u),"time":span(u),"warn":float(cfg.warn),"near":reached(u).filter(func(b): return not held(b)).size(),"speed":strong(u)},true)
	if reusable_on():
		out.reusable=true
		if u.team==sim.player: out.merge({"rest":rest(u.team),"chill_left":chill_left(u.team),"chill_seconds":float(cfg.reusable.chill_seconds),"cooldown_seconds":float(cfg.reusable.cooldown_seconds)})
	return out
