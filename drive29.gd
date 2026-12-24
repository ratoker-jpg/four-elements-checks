extends RefCounted

var map
var cfg
var grids=[]
var cars={}
var zones={}
func rebuild():
	zones.clear()
	for t in cars: index_car(t)

func index_car(t):
	var c=Vector2i((xy(t)/10.).floor())
	for x in range(-1,2):
		for y in range(-1,2):
			var k=c+Vector2i(x,y)
			if not zones.has(k): zones[k]=[]
			zones[k].append(t)

func nearby(p):
	return zones.get(Vector2i((p/10.).floor()),[])
var jams=0
var worst=0.
const DIRS=[Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2(.71,.71),Vector2(.71,-.71),Vector2(-.71,.71),Vector2(-.71,-.71)]

func _init(terrain,settings):
	map=terrain
	cfg=settings
	for radius in [1.03,1.28]:
		var g=AStarGrid2D.new()
		g.region=Rect2i(-55,-55,111,111)
		g.cell_size=Vector2(2,2)
		g.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
		g.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
		g.update()
		for x in range(-55,56):
			for y in range(-55,56):
				var c=Vector2i(x,y)
				var p=Vector2(c)*2.
				if not clear(p,radius): g.set_point_solid(c)
				elif map.surface_at(p)=="grass": g.set_point_weight_scale(c,1.35)
		grids.append(g)

func clear(p:Vector2,r:float)->bool:
	if maxf(absf(p.x),absf(p.y))>110 or not map.open_at(p): return false
	var h=map.height_at(p)
	for v in DIRS:
		var q=p+v*r
		if not map.open_at(q) or absf(map.height_at(q)-h)>.87: return false
	return true

func xy(t)->Vector2: return Vector2(t.position.x,t.position.z)

func register(t,route):
	cars[t]=dict_state(t,route)
	index_car(t)

func dict_state(t,route):
	return {"road":route,"g":grids[int(t.width>.94)],"path":PackedVector2Array(),
		"goal":Vector2.INF,"anchor":xy(t),"wait":0.,"avoid":0.,"sign":1.,"cool":0.,
		"backtrack":[], "retreat":0., "manual":false,"focus":null,"hold":false,"side":0.}

func nearest(g,p):
	var c=Vector2i((p*.5).round())
	for r in 8:
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				var k=c+Vector2i(x,y)
				if g.is_in_boundsv(k) and not g.is_point_solid(k): return k
	return c

func plan(t,s,p,goal):
	var g=s.g
	var a=nearest(g,p)
	var b=nearest(g,goal)
	var temp=[]
	var obstacles=map.wrecks.values()
	for u in nearby(p):
		if u!=t and u.speed<1. and cars.has(u) and (cars[u].hold or cars[u].wait>.8 or cars[u].road.is_empty()):
			obstacles.append(xy(u))
	for q in obstacles:
		var c=Vector2i((q*.5).round())
		for off in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var k=c+off
			if k!=a and k!=b and g.is_in_boundsv(k) and not g.is_point_solid(k) and Vector2(k).distance_to(Vector2(a))>1.:
				g.set_point_solid(k)
				temp.append(k)
	s.path=g.get_point_path(a,b,true)
	for k in temp: g.set_point_solid(k,false)
	s.goal=goal
	s.cool=.9

func navigate(t,dt):
	var s=cars[t]
	var p=xy(t)
	s.cool-=dt
	s.avoid-=dt
	if p.distance_to(s.anchor)>1.:
		s.anchor=p
		s.wait=0.
	while not s.road.is_empty() and p.distance_to(s.road.front())<3.: s.road.pop_front()
	var goal=p if s.road.is_empty() else s.road.front()
	var fighting=is_instance_valid(t.target) and t.target.alive
	if fighting:
		var q=xy(t.target)
		var d=p.distance_to(q)
		var out=q.direction_to(p)
		if d<t.weapon_range*cfg.close:
			goal=p+out*4.
		elif d<t.weapon_range*cfg.far:
			goal=p
			# Turn broadside near cover, leaving the barrel free to track.
			for v in DIRS:
				if map.solid[map.nearest(p+v*3.)]==1:
					var side=out.orthogonal()
					if side.dot(-Vector2(t.basis.z.x,t.basis.z.z))<0: side=-side
					t.steer(wrapf(atan2(-side.x,-side.y)-t.rotation.y,-PI,PI),dt)
					break
		else: goal=q
	if s.hold or goal==p or t.down:
		s.avoid=0.
		s.retreat=0.
		t.ordered=false
		s.wait=0.
		return
	s.wait+=dt
	worst=maxf(worst,s.wait)
	if s.wait-dt<=20 and s.wait>20:
		print("long ",p," goal ",goal," yaw ",t.rotation.y," speed ",t.speed," ordered ",t.ordered," escape ",s.get("escape")," dir ",-t.basis.z," avoid ",s.avoid," path ",s.path.slice(0,2)," clear ",clear(p,t.width+.1)," free ",vacant(p,t))
	if s.wait-dt<=10 and s.wait>10:
		jams+=1
		print("jam ",p," goal ",goal," width ",t.width," path ",s.path.slice(0,2))
	if s.wait-dt<=4. and s.wait>4. and not s.backtrack.is_empty():
		s.retreat=2.
		s.until=2.2
	if s.retreat>0.:
		s.until-=dt
		if s.until<=0.: s.retreat=0.
		s.avoid=0.
		t.ordered=false
		return
	if s.wait>1.4 and s.avoid<=-.4:
		s.sign*=-1.
		s.avoid=2.3
		s.escape=p.direction_to(goal)
		var forward=-Vector2(t.basis.z.x,t.basis.z.z).normalized()
		var angles=[.85,-.85,1.55,-1.55,2.4,-2.4,PI]
		if s.wait>3.:
			angles.clear()
			for i in 36: angles.append((i+int(s.wait)*13)*TAU/36.)
		for a in angles:
			var v=forward.rotated(a*s.sign)
			if escape_clear(t,p,v,s.wait>3.):
				s.escape=v
				break
		s.cool=0.
		s.path.clear()
	if (s.path.is_empty() or goal.distance_to(s.goal)>3.) and s.cool<=0: plan(t,s,p,goal)
	while not s.path.is_empty() and p.distance_to(s.path[0])<2.1: s.path.remove_at(0)
	var next=goal if s.path.is_empty() else s.path[0]
	var dir=p.direction_to(next)
	# Straight stretches retain the continuous lane centre between grid points.
	var direct=p.direction_to(goal)
	if direct.dot(dir)>.78 and clear(p+direct*3.,t.width+.1) and clear(p+direct*5.,t.width+.1):
		dir=direct
	var right=Vector2(-dir.y,dir.x)
	var steer=0.
	var cap=t.h.maxSpeed*t.mobility()
	for u in nearby(p):
		if u==t: continue
		var rel=xy(u)-p
		var ahead=dir.dot(rel)
		var lateral=right.dot(rel)
		if ahead<.05 or ahead>8. or absf(lateral)>3.2: continue
		var oncoming=dir.dot(Vector2(u.basis.z.x,u.basis.z.z))>.25
		var passing=cap>u.h.maxSpeed+.4 or (u.speed<1. and (not u.ordered or s.wait>.65))
		if not oncoming and ahead<6. and absf(lateral)<2.6 and not passing:
			cap=minf(cap,maxf(.25,u.speed+(ahead-4.)*2.))
		if oncoming or passing:
			var sign_side=1. if oncoming or lateral<-.3 else -1.
			steer+=sign_side*(1.-absf(lateral)/3.6)*clampf((9.-ahead)/4.,0.,1.)
			if ahead<4.2 and absf(lateral)<2.6: cap=minf(cap,maxf(1.6,u.speed))
	s.side=move_toward(s.side,clampf(steer,-1.,1.),dt*4.)
	var heading=(dir+right*s.side*1.35).normalized()
	if s.avoid>0:
		heading=s.escape
	elif s.wait<.8 and absf(s.side)<.1: heading=dir
	for angle in [0.,.65,-.65,1.3,-1.3,2.,-2.,PI]:
		var v=heading.rotated(angle)
		if clear(p+v*1.65,t.width+.1):
			var dest=p+v*6.
			t.order(Vector3(dest.x,t.position.y,dest.y),cap)
			return
	t.ordered=false

func vacant(p,t=null):
	for u in nearby(p):
		if t==u: continue
		var gap=3.8 if t==null else maxf(2.85,(u.length_z+t.length_z)*.96)
		if xy(u).distance_squared_to(p)<gap*gap: return false
	return true

func escape_clear(t,p,v,tight):
	for d in ([.1,.4,.8,1.12] if tight else [.25,.75,1.35,2.1]):
		var q=p+v*d
		if not vacant(q,t) or not clear(q,t.width+.1): return false
	return true

func advance(stage,t,dt):
	var old=xy(t)
	var s=cars[t]
	# Follow the recent traversable track out of a pocket, checking each
	# step again because another vehicle may have occupied it meanwhile.
	if s.retreat>0. and not t.down:
		while not s.backtrack.is_empty() and old.distance_to(s.backtrack.back())<.025:
			s.backtrack.pop_back()
		if not s.backtrack.is_empty():
			var q=old.move_toward(s.backtrack.back(),dt*2.6)
			if vacant(q,t) and clear(q,t.width+.1):
				var v=old.direction_to(q)
				var facing=-Vector2(t.basis.z.x,t.basis.z.z).normalized()
				var aim=v if v.dot(facing)>=0. else -v
				var error=wrapf(atan2(-aim.x,-aim.y)-t.rotation.y,-PI,PI)
				t.ordered=false
				t.speed=0.
				t.steer(error,dt)
				t.tick(dt)
				if absf(error)<.23:
					s.retreat-=q.distance_to(old)
					stage.stand(t,q,aim)
				else:
					stage.stand(t,old,-Vector2(t.basis.z.x,t.basis.z.z).normalized())
				s.path.clear()
				s.cool=0.
				return
			else:
				s.backtrack.clear()
		s.retreat=0.
	var reverse=false
	if s.avoid>0 and not t.down:
		var forward=-Vector2(t.basis.z.x,t.basis.z.z).normalized()
		if s.wait>3.:
			var aim=s.escape*signf(forward.dot(s.escape))
			var err=wrapf(atan2(-aim.x,-aim.y)-t.rotation.y,-PI,PI)
			if absf(err)>.045:
				t.steer(err,dt)
				t.ordered=false
			else:
				var point=old+aim*4.
				t.order(Vector3(point.x,t.position.y,point.y),2.5)
				reverse=forward.dot(s.escape)<0.
		elif forward.dot(s.escape)<-.1:
			var back=old-s.escape*4.
			t.order(Vector3(back.x,t.position.y,back.y),2.5)
			reverse=true
	t.tick(dt)
	if reverse:
		t.position+=t.basis.z*t.speed*dt*2.
		t.track_speed*=-1.
	var p=xy(t)
	var dir=-Vector2(t.basis.z.x,t.basis.z.z).normalized()
	if not vacant(p,t) or (p!=old and not clear(p,t.width+.1)):
		p=old
		t.speed=0.
		t.drift=Vector3.ZERO
	if p!=old and (s.backtrack.is_empty() or s.backtrack.back().distance_to(old)>.08):
		s.backtrack.append(old)
		if s.backtrack.size()>64: s.backtrack.pop_front()
	stage.stand(t,p,dir)

