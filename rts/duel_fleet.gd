extends "res://auto/fleet.gd"
# The same driving, plus one stance: an anchored machine neither steps aside nor is carried away.
var play=.4      # how far recoil may rock an anchored tank from its stake

var woods                # rts/woods.gd
var ram:=Callable()      # rts/perks.gd: func(mover, whom it hit, how fast)

func add(body:Node3D,team:int,p:Vector2,dir:Vector2)->Mover:
	var m:=super.add(body,team,p,dir)
	m.heavy=woods!=null and m.tank!=null and woods.heavy(body.hull_type)
	return m

func think(m:Mover):
	if m.anchored:
		look(m)
		m.wait=0.
		return
	if not m.heavy:
		super.think(m)
		return
	# the heavy ones plan over the ground without trees, and drive over it where trees stand on their way
	var through:=m.due or m.plough
	if through: field.flip()
	super.think(m)
	if through: field.flip()
	m.plough=wood_ahead(m)

# On the ground with trees: does the path go through any within the next dozen metres, or is it among them already?
func wood_ahead(m:Mover)->bool:
	if m.goal==Vector2.INF or m.arrived or m.pinned: return false
	if field.space(m.p)<m.keep-.1: return true
	for i in range(maxi(0,m.at-1),mini(m.at+6,m.path.size())): if field.space(m.path[i])<Field.HULL: return true
	return false

func drive(m:Mover,dt:float):
	if m.plough:
		field.flip()
		super.drive(m,dt)
		field.flip()
		woods.ram(m)
	else: super.drive(m,dt)
	if not m.anchored or m.tank==null: return
	var off=m.p-m.stake
	if off.length()<=play: return
	m.p=m.stake+off.limit_length(play)
	m.tank.drift=Vector3.ZERO
	m.tank.speed=0.
	m.v=Vector2.ZERO
	place(m)

# Straight at the prey, no way round it and no slowing down.
func choose(m:Mover,aim:Vector2,to:float):
	if m.prey==null:
		super.choose(m,aim,to)
		return
	m.back=false
	m.wish=m.p.direction_to(m.prey.p+m.prey.v*.25)
	m.cap=m.top

# As in the base, but an anchored hull counts as a wall for the others and is not pushed itself.
func contact(m:Mover,dt:float):
	if m.anchored: return
	var push:=Vector2.ZERO
	var p:=m.p
	var a:=m.dir*(m.half_l-m.half_w*.8)
	for u:Mover in m.near:
		var size:float=m.half_l+u.half_l+.3
		if p.distance_squared_to(u.p)>size*size: continue
		var b:=u.dir*(u.half_l-u.half_w*.8)
		var pair:=Geometry2D.get_closest_points_between_segments(p-a,p+a,u.p-b,u.p+b)
		var gap:=pair[0]-pair[1]
		var dist:=gap.length()
		var deep:float=m.half_w+u.half_w-dist
		if deep<=0.: continue
		var rel:=p-u.p
		var n:=gap/dist if dist>.02 else (rel.normalized() if rel!=Vector2.ZERO else Vector2.RIGHT)
		var share:float=1. if u.pinned or u.anchored else u.mass/(u.mass+m.mass)
		push+=n*deep*share
		if m.ram and u.team!=m.team:
			var closing:=(u.v-m.v).dot(n)
			if closing>1. and m.v.dot(n)<-1.: ram.call(m,u,closing)
		var inward:=-m.v.dot(n)
		if inward>.3:
			var limit:=maxf(.4,absf(u.v.dot(n)))
			if m.tank: m.tank.speed=minf(m.tank.speed,limit) if not m.back else minf(m.tank.speed,maxf(limit,1.))
			else: m.speed=clampf(m.speed,-limit,limit)
	if push==Vector2.ZERO: return
	var q:=p+push.limit_length(dt*2.6)
	if field.space(q)>minf(m.keep-.2,field.space(p)-.001): m.p=q

