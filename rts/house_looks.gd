extends RefCounted
# What the rules have done to the buildings, told to the picture (rts/house_state.gd): the level of a headquarters, the level
# and the pair of a factory or a separator, how fast it works, a refit under way. The lamp of the laboratory is set in works.gd.
# Only buildings in sight are asked about, so in the fog a foreign one stays as it was seen the last time.
const State=preload("res://rts/house_state.gd")
const STEPS=50.            # a share is told in steps of a fiftieth, not every frame
var works
var told={}                # unit id -> {name: share}
var leaving=[]             # [unit, name, when]: a study given up sinks back before it is taken off

func _init(works_): works=works_

# {name: share} as it ought to look now.
func want(u)->Dictionary:
	var tech=works.tech
	var out={}
	if u.kind=="hq":
		var g:float=tech.grown(u.team)
		if g>0.: out.tier_2=minf(g,1.)
		if g>1.: out.tier_3=g-1.
		return out
	if u.kind=="factory" and tech.sides[u.team].mod>0: out["factory_m%d"%tech.sides[u.team].mod]=1.
	if tech.fit(u)!="": out[tech.fit(u)]=1.
	elif tech.refitting(u):
		var q=u.job.refit
		var done:=clampf(1.-q.left/q.time,0.,1.)
		out[q.id]=done
		out.refit=done
	var pace=int(u.job.get("pace",0))
	if pace!=0: out["fast" if pace>0 else "slow"]=1.
	return out

func show(u):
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

func step():
	for i in range(leaving.size()-1,-1,-1):
		var q=leaving[i]
		if works.sim.clock<q[2]: continue
		leaving.remove_at(i)
		if q[0].alive and not told.get(q[0].id,{}).has(q[1]): State.off(q[0].body,q[1])
