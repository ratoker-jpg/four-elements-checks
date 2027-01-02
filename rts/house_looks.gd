extends RefCounted
# What the rules have done to the buildings, told to the picture (rts/house_state.gd): the level of a headquarters, the level
# and the pair of a factory or a separator, how fast it works, a refit under way. The lamp of the laboratory is set in works.gd.
# Only buildings in sight are asked about, so in the fog a foreign one stays as it was seen the last time.
const State=preload("res://rts/house_state.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const SRules=preload("res://rts/s_rules.gd")
const STEPS=50.            # a share is told in steps of a fiftieth, not every frame
var works
var told={}                # unit id -> {name: share}
var leaving=[]             # [unit, name, when]: a study given up sinks back before it is taken off
var looked={}              # unit id of a headquarters -> when it was last looked at

func _init(works_): works=works_

# {name: share} as it ought to look now.
func want(u)->Dictionary:
	var tech=works.tech
	var out={}
	if u.kind=="hq":
		# a newer house has no place for the storeys of the older one: nothing is told while it stands
		if u.body.has_method("young") and u.body.young(): return out
		var g:float=tech.grown(u.team)
		if g>0.: out.tier_2=minf(g,1.)
		if g>1.: out.tier_3=g-1.
		return out
	if u.kind=="factory" and not FactoryLevels.on(works.cfg) and tech.sides[u.team].mod>0: out["factory_m%d"%tech.sides[u.team].mod]=1.
	if tech.fit(u)!="": out[tech.fit(u)]=1.
	elif tech.refitting(u):
		var q=u.job.refit
		var done:=clampf(1.-q.left/q.time,0.,1.)
		if q.id!="factory_level": out[q.id]=done
		out.refit=done
	var pace=int(u.job.get("pace",0))
	if pace!=0: out["fast" if pace>0 else "slow"]=1.
	return out

# Which house stands on this level of its side: rts/tiered.gd. Watched as it happens, it changes under a flash, and on the older
# headquarters the storey is made on top; found changed (it was in the fog), it is simply there.
func grow(u):
	var g:float=works.tech.grown(u.team)
	var tier:=FactoryLevels.level(u) if u.kind=="factory" and FactoryLevels.on(works.cfg) else (1 if g<1. else (2 if g<2. else 3))
	# Profile S: the headquarters shows its own levels, every other house the T the side has studied
	if u.kind!="hq" and SRules.hq_levels(works.cfg): tier=works.sim.purses[u.team].tier
	var watched:bool=works.sim.clock-looked.get(u.id,-10.)<1.
	looked[u.id]=works.sim.clock
	if tier==u.body.tier: return
	var was:int=u.body.tier
	var other:bool=u.body.set_tier(tier)
	if other: told.erase(u.id)
	if u.kind!="hq" or u.body.young():          # no storeys to make: watched, another house comes under the same flash of the lamps
		if tier==1 or (other and u.kind=="hq"): State.clear(u.body)      # the storeys were of the older house
		if watched and other and tier>was: u.body.flare=1.
		return
	if tier==1:
		State.clear(u.body)
		return
	if was!=1: return
	if watched and tier==2:
		u.body.flare=1.
		u.body.advance(0.)      # the flash is there in the very frame of the change
		State.hatch(u.body,"tier_2")
	else: State.put(u.body,"tier_2")
	told[u.id]={"tier_2":1.}

func show(u):
	if u.body.has_method("set_tier"): grow(u)
	var now:=want(u)
	for k in now: now[k]=ceilf(now[k]*STEPS)/STEPS
	var was:Dictionary=told.get(u.id,{})
	if now==was: return
	for k in was:
		if now.has(k): continue
		if k.begins_with("tier_") and was[k]<1.:
			State.put(u.body,k,0.,true)
			leaving.append([u,k,works.sim.clock+1.2])
		else: State.off(u.body,k)
	for k in now: if was.get(k,-1.)!=now[k]: State.put(u.body,k,now[k],true)
	told[u.id]=now

# A building that has left the match: nothing more is told of it.
func forget(u):
	told.erase(u.id)
	looked.erase(u.id)

func step():
	for i in range(leaving.size()-1,-1,-1):
		var q=leaving[i]
		if works.sim.clock<q[2]: continue
		leaving.remove_at(i)
		if q[0].alive and not told.get(q[0].id,{}).has(q[1]): State.off(q[0].body,q[1])
