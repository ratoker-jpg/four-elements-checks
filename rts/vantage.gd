extends RefCounted
# From where can this gun hit that target? Asked when a tank is near enough and still has no line: the target is under the cliff
# it stands on, behind a rock, or the barrel does not bend so low. First a few steps aside, then along the road to the target:
# the first place on it with a line is the nearest one to drive to. No dice here, so a match repeats.
const NEAR=.9                 # of the range: not from its very end
const DROP=.88                # of the angle the barrel can take, the ground is never quite level
const STEPS=[2.5,5.,8.,11.]
const AROUND=16
var sim
# for the checks: how often it was asked, how often in vain, microseconds
var asked:=0
var lost:=0
var spent:=0
var worst:=0

func _init(match_): sim=match_

# Where the shell goes: the body of a tank, the wall of a building that looks at q.
func mark(target,q:Vector2)->Vector3:
	if target.combat(): return sim.fight.body(target.body)
	var p:Vector2=sim.fight.edge(target,q)
	if target.building(): p+=p.direction_to(q)*.8
	return Vector3(p.x,sim.field.map.height_at(p)+(1.8 if target.building() else 1.),p.y)

# Does the barrel bend that far where the tank stands now? The same sum as in fight.gd, update().
func level(c,end:Vector3)->bool:
	var t=c.tank
	var local:Vector3=t.visual.global_basis.orthonormalized().inverse()*(end-t.rule_pivot())
	return absf(atan2(local.y-t.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length()))<=deg_to_rad(sim.fight.cfg.elevation)

func hits(c,target,q:Vector2,high:bool)->bool:
	var t=c.tank
	var field=sim.field
	if field.space(q)<c.m.keep: return false
	var end:=mark(target,q)
	var d:=q.distance_to(Vector2(end.x,end.z))
	if d>t.weapon_range*NEAR or d<1.5: return false
	if t.turret_type=="thunder" and d<Tank.rules.blast+3.: return false
	var h:float=field.map.height_at(q)
	# who stands high is seen from below only while a friend is up there (fight.gd, spotted)
	if high and h<sim.fight.floor_line(target.body.position.y): return false
	if absf(atan2(end.y-h-t.height,d))>deg_to_rad(sim.fight.cfg.elevation)*DROP: return false
	return not field.blocked(Vector3(q.x,h+t.height+.25,q.y),end).is_finite()

# INF: from nowhere. "bad": places already tried in vain.
func find(c,target,bad:=[])->Vector2:
	var from:=Time.get_ticks_usec()
	var q:=search(c,target,bad)
	var took:=Time.get_ticks_usec()-from
	asked+=1
	lost+=int(not q.is_finite())
	spent+=took
	worst=maxi(worst,took)
	return q
func search(c,target,bad:Array)->Vector2:
	var m=c.m
	var field=sim.field
	var high:bool=target.combat() and target.body.position.y>=3.8 and not sim.fight.spotted(c,target.c)
	var fresh=func(q): return bad.all(func(b): return b.distance_to(q)>2.)
	# nobody stands there, and no friend is on the way to it
	var free=func(q:Vector2): return sim.fleet.vacant(q,3.,m) and sim.fleet.units.all(func(a): return a==m or a.team!=m.team or a.arrived or not a.goal.is_finite() or a.goal.distance_squared_to(q)>9.)
	for r in STEPS:
		for i in AROUND:
			var q:Vector2=m.p+Vector2.RIGHT.rotated(TAU*i/AROUND)*r
			if fresh.call(q) and hits(c,target,q,high) and field.straight(m.p,q,m.keep) and free.call(q): return q
	var taken=Vector2.INF
	for q in field.route(m.p,target.pos()):
		if not fresh.call(q) or not hits(c,target,q,high): continue
		if free.call(q): return q
		if not taken.is_finite(): taken=q
	return taken
