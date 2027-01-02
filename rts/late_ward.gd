extends RefCounted
# The shield generator. The player names the tanks, a charged generator gives each a store of strength over its hull. It is not
# mended, it goes when it is used up or its time is over. Then the generator gathers strength for the next time.
const Shield=preload("res://rts/shield.gd")
var late
var sim
var cfg:Dictionary
var on={}                  # crew -> {"left","full","till"}
var worn={}                # crews whose shield has been hit while the hull stayed whole: they are not "untouched" any more

func _init(late_):
	late=late_
	sim=late.sim
	cfg=late.cfg.shield

# Untouched: a whole hull and, if it has a shield, a whole shield. A shield that was shot off leaves it touched.
func whole(c)->bool: return c.tank.hp>=c.tank.max_hp-.01 and not worn.has(c)
# The generator's pair: one tank more, or a stronger shield.
func tanks_of(b)->int:
	var base:=3 if bool(cfg.get("three_targets",false)) else int(cfg.tanks)
	return base+int(sim.works.tech.built_gain(b,"tanks"))
func strength_of(b)->float: return float(cfg.strength)*(1.+sim.works.tech.built_gain(b,"strength"))
func share(u)->float:
	var q=on.get(u.c) if u.c else null
	return q.left/q.full if q else 0.
func ready(team:int)->Array: return late.standing(team,"shield").filter(func(b): return b.job.get("rest",0.)<=0. and not sim.works.tech.refitting(b))
func rest(team:int)->float:
	var list=late.standing(team,"shield").map(func(b): return b.job.get("rest",0.)/sim.works.tech.speed(b))
	return list.min() if list else INF

# only: the generators the player has selected, all of the side with none.
func can(team:int,only:=[])->String:
	if not cfg.on or late.standing(team,"shield").is_empty(): return "Нужен генератор щита"
	if sim.purses[team].deficit(): return "Нет энергии: генератор стоит"
	if late.standing(team,"shield").all(func(b): return sim.works.tech.refitting(b)): return "Генератор перестраивается"
	if ready(team).is_empty(): return "Генератор набирает силу: ещё %d с"%ceili(rest(team))
	if not only.is_empty() and not ready(team).any(func(b): return b in only): return "Этот генератор ещё набирает силу"
	return ""

# Too many named: the dearest ones get it. `only`: generators the player has selected.
func give(team:int,tanks:Array,only:=[])->Dictionary:
	var out={"done":[],"reason":can(team,only)}
	if out.reason!="": return out
	var gens=ready(team).filter(func(b): return only.is_empty() or b in only)
	# The command may name the same own tank in both actors and targets.
	var list=[]
	var seen={}
	for u in tanks:
		if not u.alive or not u.combat() or u.team!=team or on.has(u.c) or seen.has(u.id): continue
		seen[u.id]=true
		list.append(u)
	if list.is_empty():
		out.reason="Щит у них уже есть" if tanks.any(func(u): return u.combat()) else "Щит дают танкам"
		return out
	var worth=func(u): return sim.purses[team].tank_price(u.body.hull_type,u.body.turret_type)*(1.+.12*(u.body.hull_mod+u.body.turret_mod))
	list.sort_custom(func(a,b):
		var x=worth.call(a)
		var y=worth.call(b)
		return x>y or (x==y and a.id<b.id))
	# the one that gives the most to those named: a generator with the stronger half before a plain one
	var gives=func(b): return strength_of(b)*mini(tanks_of(b),list.size())
	var g=gens[0]
	for b in gens: if gives.call(b)>gives.call(g): g=b
	g.job.rest=float(cfg.pause)
	if not sim.blind: g.body.give()
	var full:=strength_of(g)
	for u in list.slice(0,tanks_of(g)):
		on[u.c]={"left":full,"full":full,"till":sim.clock+float(cfg.life)}
		worn.erase(u.c)
		if not sim.blind: Shield.on(u.body,sim.color(team))
		out.done.append(u)
	late.event.emit(team,"warded",g)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("ward_applied",team,"LateWard.give",{"generator":g.id,"units":out.done.map(func(u): return u.id),"strength":full,"till":sim.clock+float(cfg.life),"cooldown":g.job.rest})
	return out

# duel_fight.gd, damage(): what is left of a blow for the hull.
func soak(c,value:float,by)->float:
	var q=on.get(c)
	if q==null or value<=0.: return value
	var took=minf(value,q.left)
	q.left-=took
	worn[c]=true
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("ward_absorbed",c.team,"LateWard.soak",{"unit":sim.diagnostic_ref(sim.unit_of(c.tank)),"absorbed":took,"remaining":q.left})
	if q.left<=.001: on.erase(c)
	if not sim.blind:
		var s=Shield.of(c.tank)
		var from:Vector3=by.tank.global_position if by else c.tank.global_position+Vector3.UP*4.
		if s: s.hit(c.tank.global_position+c.tank.global_position.direction_to(from)*1.5+Vector3.UP*.8,shell(c))
	return value-took
# The store of the generator and the own one of a Dictator hold one shell between them: what is left of it, 0..1,
# 0 when both are empty and it bursts.
func shell(c)->float:
	var a=on.get(c)
	var b=sim.works.tech.perks.shields.get(c)
	return maxf(a.left/a.full if a else 0.,b.left/b.full if b else 0.)
func removed(c):
	on.erase(c)
	worn.erase(c)

func step(dt:float):
	for b in sim.units.values():
		if b.kind=="shield" and b.job.get("rest",0.)>0. and late.works(b) and not sim.works.tech.refitting(b): b.job.rest=maxf(0.,b.job.rest-dt*sim.works.tech.speed(b))
	for c in on.keys():
		if sim.clock<on[c].till: continue
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("ward_expired",c.team,"LateWard.step",{"unit":sim.diagnostic_ref(sim.unit_of(c.tank)),"remaining":on[c].left})
		on.erase(c)
		worn.erase(c)          # it went by itself, the hull under it is as it was
		if not sim.blind and shell(c)<=0. and is_instance_valid(c.tank) and Shield.of(c.tank): Shield.of(c.tank).pop()

func view(u)->Dictionary:
	var left_:float=u.job.get("rest",0.)
	return {"kind":"shield","rest":left_/sim.works.tech.speed(u),"share":1.-left_/float(cfg.pause),"tanks":tanks_of(u),"strength":roundi(strength_of(u)),"life":int(cfg.life),
		"stopped":"Нет энергии" if sim.purses[u.team].deficit() else ("Перестраивается" if sim.works.tech.refitting(u) else ""),
		"worn":on.keys().filter(func(c): return c.team==u.team).size()}
