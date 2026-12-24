extends RefCounted
# Exact driving at a dock, moved from auto/economy_battle.gd: the owner moves the machine, others give way.

static func turn(fleet,m,to:Vector2,dt:float)->bool:
	m.pinned=true
	m.v=Vector2.ZERO
	m.speed=0.
	var error=wrapf(to.angle()-m.dir.angle(),-PI,PI)
	m.spin=move_toward(m.spin,clampf(error*3.5,-1.7,1.7),dt*5.)
	m.dir=m.dir.rotated(m.spin*dt)
	if absf(error)<.012:
		m.dir=to
		m.spin=0.
	fleet.place(m)
	return m.dir==to

# Somebody stands where the hull is about to go. Of two that wait for each other the younger goes first.
static func barred(fleet,m,d:Vector2)->bool:
	for u in fleet.units:
		if u==m or u.p.distance_squared_to(m.p)>30. or (u.p-m.p).dot(d)<.5: continue
		if u.pinned and u.v==Vector2.ZERO and u.held and u.get_instance_id()<m.get_instance_id(): continue
		var a=m.dir*(m.half_l-m.half_w*.8)
		var b=u.dir*(u.half_l-u.half_w*.8)
		var q=Geometry2D.get_closest_points_between_segments(m.p-a+d*.8,m.p+a+d*.8,u.p-b,u.p+b)
		if q[0].distance_to(q[1])<m.half_w+u.half_w+.2: return true
	return false

static func crawl(fleet,m,to:Vector2,top:float,dt:float)->bool:
	m.pinned=true
	var d=to-m.p
	var left=d.length()
	m.held=left>.3 and barred(fleet,m,d/left)
	m.arrived=not m.held
	m.wait=1. if m.held else 0.       # those who stand in the way see it and step aside
	m.wish=d/left if m.held else Vector2.ZERO
	if m.held:
		m.speed=move_toward(absf(m.speed),0.,dt*6.)
		m.v=Vector2.ZERO
		return false
	m.speed=move_toward(absf(m.speed),minf(top,.12+sqrt(left*3.))*m.wade,dt*3.)
	var go=minf(left,m.speed*dt)
	var old=m.p
	if left>.0001: m.p+=d/left*go
	m.v=(m.p-old)/dt
	fleet.place(m)
	if left-go>.01: return false
	m.speed=0.
	m.v=Vector2.ZERO
	return true

static func release(m):
	m.pinned=false
	m.held=false
	m.speed=0.
	m.spin=0.
	m.halt()
