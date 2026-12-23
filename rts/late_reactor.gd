extends RefCounted
# The overdrive reactor. Once lit it cannot be put out: it drives every building of its side near by, then blows up and hurts all
# around, friend and foe, and what it drove is overheated for a while. Shot down while it burns it blows up at once.
# job.fire: seconds it has burned; on the buildings around: job.boost (their speed now), job.chill (seconds of overheating left).
const Overload=preload("res://rts/overload.gd")
const EVERY=.25
var late
var sim
var cfg:Dictionary
var owed=0.
var quiet={}               # sides that gave up: their houses fall without a blast

func _init(late_):
	late=late_
	sim=late.sim
	cfg=late.cfg.reactor
	sim.surrendered.connect(func(team): quiet[team]=true)

static func burning(u)->bool: return u.kind=="reactor" and u.job.get("fire",-1.)>=0.
func left(u)->float: return maxf(0.,float(cfg.time)-u.job.get("fire",0.))
# From the middle of the reactor to the nearest wall.
func far(u,b)->float: return u.at.distance_to(sim.fight.edge(b,u.at))
func reached(u)->Array:
	return sim.units.values().filter(func(b): return b!=u and b.building() and b.alive and b.team==u.team and b.progress>=1. and b.kind!="reactor" and far(u,b)<=float(cfg.radius))

func ignite(u)->String:
	if not cfg.on: return "Реактор выключен правилами"
	if u.progress<1.: return "Ещё строится"
	if burning(u): return "Реактор уже горит"
	u.job.fire=0.
	owed=EVERY
	late.event.emit(u.team,"ignited",u)
	return ""

# How fast a building works: the greater of its own pace and the drive, a quarter while it is overheated.
func speed(b,own:float)->float:
	if b.job.get("chill",0.)>0.: return own*chilled(b.team)
	return maxf(own,b.job.get("boost",0.))
func chilled(team:int)->float: return 1.-(1.-float(cfg.chill.speed))*sim.traits.num(team,"reactor_heat",1.)

func step(dt:float):
	var fires=[]
	for u in sim.units.values():
		if not u.building(): continue
		if u.job.get("chill",0.)>0.: u.job.chill-=dt
		if burning(u): fires.append(u)
	for u in fires:
		if not u.alive: continue            # a neighbour took it along
		var was:float=left(u)
		u.job.fire+=dt
		if was>float(cfg.warn) and left(u)<=float(cfg.warn):
			sim.note_at=u.at
			sim.note.emit(u.team,"Реактор взорвётся через %d секунд: уводи машины"%int(cfg.warn))
			late.event.emit(u.team,"warn",u)
		if left(u)<=0.: sim.fall(u)
	owed+=dt
	if owed<EVERY: return
	owed=0.
	drive(fires.filter(func(u): return u.alive))

func drive(fires:Array):
	var on={}
	for u in fires: for b in reached(u): on[b.id]=true
	for b in sim.units.values():
		if not b.building(): continue
		if on.has(b.id): b.job.boost=float(cfg.speed)
		elif b.job.has("boost"): b.job.erase("boost")

# match.gd, fall(): a building has just gone. True when it was a burning reactor: the blast is here, no ordinary ruin.
func fell(u)->bool:
	if not burning(u) or quiet.has(u.team) or sim.written_off(u.team): return false
	var hot=reached(u)
	u.job.fire=-1.
	for b in hot:
		b.job.erase("boost")
		b.job.chill=float(cfg.chill.time)
	if not sim.blind:
		u.body.explode()
		u.body.set_process(true)
		sim.retired.append([u.body,sim.clock+float(cfg.ruin)])
	else: u.body.hide()
	late.event.emit(u.team,"blast",u)
	var q=cfg.blast
	sim.woods.blast(u.at,float(q.machine))
	for v in sim.units.values():
		if not v.alive: continue
		var d:float=far(u,v) if v.building() else u.at.distance_to(v.pos())
		var k=strength(d)
		if k<=0.: continue
		if v.combat(): sim.fight.damage(v.body,float(q.machine)*k,null)
		else: sim.hurt(v,float(q.building if v.building() else q.machine)*k)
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
			u.body.danger(clampf(inverse_lerp(.5,1.,u.job.fire/float(cfg.time)),0.,1.))
		return
	var now="hot" if u.job.has("boost") else ("cold" if u.job.get("chill",0.)>0. else "")
	if u.body.get_meta("driven","")==now: return
	match now:
		"hot": Overload.on(u.body,1.)
		"cold": Overload.cool(u.body,maxf(1.,u.job.chill))
		_: Overload.on(u.body,0.)
	u.body.set_meta("driven",now)

func view(u)->Dictionary:
	var out={"kind":"reactor","fire":burning(u)}
	if u.team==sim.player: out.merge({"left":left(u),"time":float(cfg.time),"warn":float(cfg.warn),"near":reached(u).size(),"speed":float(cfg.speed)})
	return out
