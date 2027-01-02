extends RefCounted
# Moves every machine: routes over the whole width of a road, keeping right when somebody comes towards,
# overtaking, giving way, and soft contact instead of dead stops. Knows nothing about sides, guns or economy.
const Mover=preload("res://auto/mover.gd")
const Convoy=preload("res://auto/convoy.gd")
const THINK=.13
const ANGLES=[0.,.3,-.3,.65,-.65,1.05,-1.05,1.6,-1.6,2.4,-2.4]
const PATHS_PER_STEP=2
const Field=preload("res://auto/field.gd")
var field:Field
var map:LandMap
var units:Array=[]
var convoys=[]
var water                # rts/water.gd when the match has water, else nothing
var talk=false          # tell the log what the columns do
var of={}               # body -> mover
var rng=RandomNumberGenerator.new()
var budget=0
var jams=0
var worst=0.
var report=[]           # where and why somebody stood for more than 10 s

func _init(ground):
	field=ground
	map=field.map
	rng.seed=9

func add(body:Node3D,team:int,p:Vector2,dir:Vector2)->Mover:
	var m=Mover.new()
	m.body=body
	m.team=team
	m.p=p
	m.dir=dir
	m.anchor=p
	if body is Tank:
		m.tank=body
		m.half_w=body.width
		m.half_l=body.length_z
		m.mass=body.h.mass
		m.top=body.h.maxSpeed
		m.turn=body.h.maxTurnSpeed
	else:
		m.half_w=body.arm+body.width*.5
		m.half_l=body.reach
		m.mass=body.mass*1.6
		m.top=5.2
		m.turn=1.9
		m.accel=4.5
	m.keep=maxf(1.2,m.half_w+.15)
	m.left=rng.randf()*THINK
	units.append(m)
	of[body]=m
	place(m)
	return m

func remove(m:Mover):
	if m.convoy: m.convoy.drop(m)
	units.erase(m)
	of.erase(m.body)
	for u in m.near: u.near.erase(m)

func vacant(p:Vector2,gap:=3.6,but=null)->bool:
	var g:=gap*gap
	for m:Mover in units:
		if m.p.distance_squared_to(p)<g and m!=but: return false
	return true

func step(dt:float):
	begin(dt)
	some(false,dt)
	some(true,dt)

# A step in pieces: the decisions, then the driving of the first half of the machines and of the second (auto/battle.gd).
var cut:=0
func some(second:bool,dt:float):
	if not second: cut=units.size()/2
	for i in (range(cut,units.size()) if second else range(cut)): drive(units[i],dt)
func begin(dt:float):
	budget=PATHS_PER_STEP if dt>.02 else 1       # short steps come more often
	# as in fight.gd: those who are all due at once take turns
	var turns:=ceili(units.size()*dt/THINK*1.5)+1
	chart()
	for m:Mover in units:
		m.left-=dt
		if m.left<=0. and turns>0:
			turns-=1
			m.left+=THINK
			if m.left<0.: m.left=THINK
			think(m)
	squares.clear()
	for c in convoys: c.step(dt)
	if convoys.any(func(c): return c.over): convoys=convoys.filter(func(c): return not c.over)

# ---------- decisions ----------
# Nobody moves while the drivers think: who stands in which square of REACH metres is written down once for all of them,
# and a driver looks through nine squares instead of the whole fleet. The neighbours come in the order of the fleet, as
# they do without the chart: the order counts.
const REACH=11.
var squares={}           # square -> [numbers in the fleet, ascending]
func chart():
	squares.clear()
	if units.size()<24: return
	for i in units.size():
		var key:=Vector2i((units[i].p/REACH).floor())
		var list=squares.get(key)
		if list==null: squares[key]=[i]
		else: list.append(i)
func look(m:Mover):
	var near:Array=m.near
	near.clear()
	var x:=m.p.x
	var y:=m.p.y
	if not squares.is_empty():
		var c:=Vector2i((m.p/REACH).floor())
		var some_:=[]
		for j in range(-1,2): for i in range(-1,2):
			var list=squares.get(Vector2i(c.x+i,c.y+j))
			if list!=null: some_.append_array(list)
		some_.sort()
		for i:int in some_:
			var u:Mover=units[i]
			var q:=u.p
			if absf(q.x-x)<REACH and absf(q.y-y)<REACH and u!=m: near.append(u)
		return
	for u:Mover in units:
		var q:=u.p
		if absf(q.x-x)<11. and absf(q.y-y)<11. and u!=m: near.append(u)

func think(m:Mover):
	look(m)
	if m.convoy:
		if m.wait>worst: worst=m.wait
		return
	if m.pinned or m.goal==Vector2.INF or m.arrived:
		m.wait=0.
		if not m.pinned: make_room(m)
		return
	var p=m.p
	var to=p.distance_to(m.goal)
	if to<m.arrive:
		m.halt()
		return
	m.wait+=THINK
	if p.distance_squared_to(m.anchor)>1.:
		m.anchor=p
		m.wait=0.
		m.jammed=false
	elif m.tank and m.tank.down: m.wait=0.
	unstick(m)
	if m.due and budget>0:
		budget-=1
		m.due=false
		var blocks=[]
		if m.wait>2.:
			for u in m.near: if u.v.length()<.5 and u.p.distance_to(p)>2.5: blocks.append(u.p)
		m.path=field.route(p,m.goal,blocks)
		if m.diagnostic_motion.is_valid(): m.diagnostic_motion.call("route_computed",{"from":p,"goal":m.goal,"path":Array(m.path),"temporary_blocks":blocks,"path_empty":m.path.is_empty()})
		m.at=0
	var aim=target(m,to)
	# the point ahead jumps along the path and across the lane; the driver does not
	if m.detour<=0. and to>6. and m.ahead.is_finite() and m.ahead.distance_to(aim)<7. and m.ahead.distance_to(p)>4.: aim=m.ahead.lerp(aim,.3)
	m.ahead=aim
	choose(m,aim,to)

func target(m:Mover,to:float)->Vector2:
	if m.detour>0.:
		m.detour-=THINK
		if m.p.distance_to(m.detour_to)>1.: return m.detour_to
		m.detour=0.
	var n=m.path.size()
	if to<14. and field.straight(m.p,m.goal,m.keep) and not (water and n and water.cuts(m.p,m.goal,m.path,m.at,n-1)): return m.goal
	if n==0: return m.goal
	# the farthest point of the path in plain sight
	for i in 6:
		if m.at>=n-1: break
		var q=m.path[m.at+1]
		if m.p.distance_to(q)>13. or not field.straight(m.p,q,m.keep): break
		if water and water.cuts(m.p,q,m.path,m.at,m.at): break
		m.at+=1
	var q=m.path[m.at]
	if m.p.distance_to(q)>17.: m.due=true
	if m.at>=n-1: return q if to>6. else m.goal
	var along=(m.path[mini(m.at+1,n-1)]-m.path[maxi(m.at-1,0)]).normalized()
	var right=Vector2(-along.y,along.x)
	# how far the corridor reaches to both sides of the path here
	var l=0.
	var r=0.
	while r<7. and field.space(q+right*(r+.7))>m.keep+.15: r+=.7
	while l<7. and field.space(q-right*(l+.7))>m.keep+.15: l+=.7
	var low=-l
	for u in m.near:
		if u.v.dot(along)<-.8 and (u.p-m.p).dot(along)>0.:
			low=(r-l)*.5+minf(.9,(r+l)*.2)      # somebody comes towards: only the right half is ours
			break
	return q+right*lerpf(low,r,m.lane*.5+.5)*clampf(to/12.,0.,1.)

func choose(m:Mover,aim:Vector2,to:float):
	var p:=m.p
	var d:=aim-p
	var reach:=d.length()
	if reach<.05: return
	d/=reach
	var facing:=m.dir.dot(d)
	# a short way back is driven in reverse
	m.back=(facing<-.35 and to<9. and m.detour<=0.) or (m.back and facing<.2 and to<9.) or (m.detour>0. and facing<-.2)
	var speed:float=m.top*m.slow*m.wade
	if to<7. and m.detour<=0.: speed=minf(speed,1.2+sqrt(maxf(0.,to-m.arrive*.6)*m.accel))
	if m.back: speed=minf(speed,3.2)
	var best:=INF
	var pick:=d
	var pace:=speed
	var keep:float=m.keep
	var dir:Vector2=m.dir
	var wish:Vector2=m.wish
	# with a flank on a rock the way out counts most
	var room:=field.space(p)
	var off_wall:=field.outward(p)*clampf((keep-room)*4.,0.,2.) if room<keep else Vector2.ZERO
	# who is near enough to matter and how much room the two of them need: the same for every direction
	var rels:=PackedVector2Array()
	var goes:=PackedVector2Array()
	var dists:=PackedFloat64Array()
	var sizes:=PackedFloat64Array()
	for u:Mover in m.near:
		var rel:=u.p-p
		var dist:=rel.length()
		if dist>10.: continue
		var size:float=(m.half_w+u.half_w)*.5+(m.half_l+u.half_l)*.5+(.5 if u.team==m.team else .15)
		# Only the planned clearance changes. The hull and contact response stay fixed.
		size+=m.caution
		if m.wade<.999 or u.wade<.999: size+=.6      # at a ford the one ahead slows first: a longer interval
		rels.append(rel)
		goes.append(u.v)
		dists.append(dist)
		sizes.append(size)
	var n:=rels.size()
	for a:float in ANGLES:
		var c:=d.rotated(a)
		# a choice once made is kept, or a slow hull turns to and fro for ever
		var cost:float=-c.dot(off_wall)*1.5+absf(a)*.9-c.dot(wish)*.8-absf(c.dot(dir))*.25
		# whatever comes next only adds to the cost: a way that is already dearer than the best one is out
		if cost>=best: continue
		var wall:=field.space(p+c*1.6)
		if wall<keep-.25: cost+=5.*(keep-wall)
		if reach>3.:
			wall=field.space(p+c*3.4)
			if wall<keep-.1: cost+=2.
		if cost>=best: continue
		var limit:=speed
		for i in n:
			var rel:=rels[i]
			var ahead:=rel.dot(c)
			if ahead<-.4: continue
			var v:=goes[i]
			var rv:=c*speed-v
			var rv2:=rv.length_squared()
			if rv2<.01: continue
			var t:=clampf(rel.dot(rv)/rv2,0.,2.2)
			var size:=sizes[i]
			var miss:=(rel-rv*t).length()
			if miss<size:
				cost+=(1.-miss/size)*(2.6-t)*1.5
				var oncoming:=v.dot(c)<-.5
				if oncoming and a<0.: cost+=.45
				if not oncoming and ahead>0. and absf(rel.dot(Vector2(-c.y,c.x)))<size*.75:
					limit=minf(limit,maxf(.4,v.dot(c)+(dists[i]-size-.2)*2.))
				if cost>=best: break
		if cost>=best: continue
		cost+=.9*(1.-limit/speed)
		if cost<best:
			best=cost
			pick=c
			pace=limit
	m.wish=pick
	m.cap=pace/m.wade

# Standing machines step aside when a stuck one needs to pass.
func make_room(m:Mover):
	if m.goal!=Vector2.INF and not m.arrived: return
	for u in m.near:
		if u.wait<.8 or u.arrived: continue
		var rel=m.p-u.p
		var d=u.wish
		if rel.length()>4.8 or rel.dot(d)<.3: continue
		var right=Vector2(-d.y,d.x)
		var side=1. if rel.dot(right)>=0. else -1.
		for k in [side,-side]:
			var q=m.p+right*k*3.4+d*.8
			if field.space(q)>m.keep and field.straight(m.p,q,m.keep*.8) and vacant(q,2.4,m):
				m.go(q,.8)
				m.why="aside"
				return

func unstick(m:Mover):
	if m.wait>worst: worst=m.wait
	if m.wait>10. and not m.jammed:
		m.jammed=true
		jams+=1
		if report.size()<60: report.append({"at":m.p.snappedf(.1),"goal":m.goal.snappedf(.1),"room":snappedf(field.space(m.p),.01),"tank":m.tank!=null,"why":m.why,"v":snappedf(m.v.length(),.01),"wish":m.wish.snappedf(.1),"dir":m.dir.snappedf(.1),"cap":snappedf(m.cap,.1),"back":m.back,"detour":m.detour>0.,"path":m.path.size(),"t":[m.tank.speed,m.tank.ordered,m.tank.down,m.tank.roll,m.tank.omega,m.tank.yaw_rate,m.tank.yaw_kick,m.tank.drift,m.tank.spin,m.tank.heat,m.tank.hull_type,m.tank.hull_mod,m.tank.goal-m.tank.position,m.tank.cruise] if m.tank else [],"near":m.near.filter(func(u): return u.p.distance_to(m.p)<4.).size()})
	if m.detour>0.: return
	# every few seconds another way out
	var phase=fposmod(m.wait,4.)
	if m.wait>1.8 and phase<THINK: m.due=true
	if m.wait>3. and phase<THINK:
		for i in 10:
			# along the hull, forward or back: a half turn on the spot would eat all the time
			var q=m.p+(m.dir if i%2==int(m.wait/4.)%2 else -m.dir).rotated(rng.randf_range(-.8,.8))*rng.randf_range(2.5,6.)
			if field.space(q)>m.keep and field.straight(m.p,q,m.keep*.8) and vacant(q,2.6,m):
				m.detour_to=q
				m.detour=2.8
				return

# ---------- every step ----------
func drive(m:Mover,dt:float):
	if water: water.step(m,dt)
	if m.pinned: return
	var old:=m.p
	var t:Tank=m.tank
	var moving:bool=m.wish!=Vector2.ZERO and (m.convoy!=null or (not m.arrived and m.goal!=Vector2.INF))
	if moving and m.convoy:
		m.aim=m.wish
		moving=m.cap>.04
		m.face=m.wish
	if moving and m.convoy==null:
		if m.aim==Vector2.ZERO or m.aim.dot(m.wish)<-.2: m.aim=m.wish
		else: m.aim=m.aim.lerp(m.wish,1.-exp(-dt*5.)).normalized()
	if t:
		if moving:
			var aim:=old+(-m.aim if m.back else m.aim)*8.
			t.order(Vector3(aim.x,t.position.y,aim.y),m.cap if m.convoy else maxf(.3,m.cap*t.mobility()))
		else:
			t.ordered=false
			if m.face!=Vector2.ZERO and not t.down:
				var turn:=wrapf(m.face.angle()-m.dir.angle(),-PI,PI)
				if absf(turn)>.12 or t.yaw_rate!=0.: t.steer(-turn,dt)
		t.tick(dt)
		if m.back:
			t.position+=t.basis.z*t.speed*dt*2.
			t.track_speed*=-1.
		var here:=t.position
		m.p=Vector2(here.x,here.z)
		if not t.down or t.speed!=0.:
			var f:=t.basis.z
			m.dir=-Vector2(f.x,f.z).normalized()
	else: roll(m,moving,dt)
	if not m.near.is_empty(): contact(m,dt)
	var q:=m.p
	var s:=field.space(q)
	var keep:float=m.keep
	if s<keep:
		# slide along the obstacle, never deeper into it
		q+=field.outward(q)*minf(keep-s,dt*2.5)
		var now:=field.space(q)
		if now<keep-.3 and now<=field.space(old):
			q=old+field.outward(old)*dt*.8
			if t:
				t.speed*=.5
				t.drift=Vector3.ZERO
			else: m.speed*=.5
	m.p=q
	m.v=(q-old)/dt
	if t==null or q!=old or not moving or t.yaw_rate!=0. or t.yaw_kick!=0.: place(m)

func roll(m:Mover,moving:bool,dt:float):
	var want=0.
	var error=0.
	if moving:
		var aim=-m.aim if m.back else m.aim
		error=wrapf(aim.angle()-m.dir.angle(),-PI,PI)
		if absf(error)<.6: want=m.cap*(-1. if m.back else 1.)*(m.body.speed_factor() if not m.back else 1.)
	want*=m.wade
	m.speed=move_toward(m.speed,want,m.accel*dt)
	if m.wade<1.: m.speed=clampf(m.speed,-m.top*m.wade,m.top*m.wade)
	var rate=clampf(error*4.,-m.turn,m.turn)
	m.spin=move_toward(m.spin,rate,dt*7.)
	if not moving and absf(m.spin)<.01: m.spin=0.
	m.dir=m.dir.rotated(m.spin*dt)
	m.p+=m.dir*m.speed*dt

# Two hulls are fat segments. Overlap is worked out of them by weight, gently.
func contact(m:Mover,dt:float):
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
		var share:float=1. if u.pinned else u.mass/(u.mass+m.mass)
		push+=n*deep*share
		var inward:=-m.v.dot(n)
		if inward>.3:
			var limit:=maxf(.4,absf(u.v.dot(n)))
			if m.tank: m.tank.speed=minf(m.tank.speed,limit) if not m.back else minf(m.tank.speed,maxf(limit,1.))
			else: m.speed=clampf(m.speed,-limit,limit)
	if push==Vector2.ZERO: return
	var q:=p+push.limit_length(dt*2.6)
	if field.space(q)>minf(m.keep-.2,field.space(p)-.001): m.p=q

func place(m:Mover):
	# four contact points give height, pitch and roll
	var p:=m.p
	var dir:Vector2=m.dir
	if m.tank and map.level_at(p):         # its four points are within a metre and a half
		m.body.transform=Transform3D(Basis(Vector3(-dir.y,0,dir.x),Vector3.UP,Vector3(-dir.x,0,-dir.y)),Vector3(p.x,.01,p.y))
		return
	var f:=dir*(1.05 if m.tank else m.half_l*.7)
	var w:=Vector2(-dir.y,dir.x)*(.75 if m.tank else m.half_w*.8)
	var fr:=map.height_at(p+f+w)
	var fl:=map.height_at(p+f-w)
	var br:=map.height_at(p-f+w)
	var bl:=map.height_at(p-f-w)
	if fr==fl and br==bl and fr==br:
		m.body.transform=Transform3D(Basis(Vector3(-dir.y,0,dir.x),Vector3.UP,Vector3(-dir.x,0,-dir.y)),Vector3(p.x,fr+.01,p.y))
		return
	var a:=(fr+fl)*.5
	var b:=(br+bl)*.5
	var ahead:=Vector3(f.x*2.,a-b,f.y*2.).normalized()
	var right:=Vector3(w.x*2.,(fr+br-fl-bl)*.5,w.y*2.).normalized()
	var up:=right.cross(ahead).normalized()
	m.body.transform=Transform3D(Basis(ahead.cross(up).normalized(),up,-ahead),Vector3(p.x,((a+b)*.5+map.height_at(p))*.5+.01,p.y))

