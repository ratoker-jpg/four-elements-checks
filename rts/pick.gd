extends RefCounted
# Which unit is under the cursor, which are in a box. Works on the screen outline of each model, with a margin.
var sim
var cam              # rts/camera.gd

func _init(match_,camera):
	sim=match_
	cam=camera

# Screen rectangle of the model.
func rect(u)->Rect2:
	var xf:Transform3D
	var half:Vector3
	if u.building():
		xf=Transform3D(u.body.global_basis.orthonormalized(),u.body.global_position)
		half=Vector3(u.half,u.tall*.5,u.half)
	else:
		xf=u.body.global_transform
		if u.c: half=Vector3(u.body.width,(u.body.height+.4)*.5,u.body.length_z)
		else: half=Vector3(u.body.see_arm+.35,1.25,u.body.see_reach) if "see_reach" in u.body else Vector3(u.body.arm+.35,1.25,u.body.reach)
	var out=Rect2(cam.project(xf*Vector3(0,half.y,0)),Vector2.ZERO)
	for x in [-1,1]:
		for y in [0,2]:
			for z in [-1,1]: out=out.expand(cam.project(xf*Vector3(half.x*x,half.y*y,half.z*z)))
	return out

func shown(u,team:int)->bool: return u.alive and u.body.visible and sim.seen(team,u)

# The unit under a screen point: inside its outline plus a margin, the nearest middle wins.
func at(p:Vector2,team:=0):
	var best=null
	var near:=INF
	var margin:float=sim.book.select.margin
	var pixels:float=cam.screen().y/cam.size      # of a metre
	# the rays of this camera are parallel: how far a point is from the ray of the cursor in metres is how far it is from
	# the cursor on the screen, and nothing has to be projected to know it
	var from:Vector3=cam.stage.cam.project_ray_origin(p)
	var ray:Vector3=cam.stage.cam.project_ray_normal(p)
	for u in sim.units.values():
		if not u.alive or not u.body.visible: continue
		# far from the point whatever its outline is: the eight corners are not worked out
		var body:Node3D=u.body
		var house:bool=u.m==null
		var high:float=u.tall*.5 if house else 1.6
		var wide:float=u.half*1.5 if house else 3.6
		var gap:=body.position-from
		var most:=wide+high*2.5+(margin*2.+4.)/pixels+(wide+high)*.25
		if gap.length_squared()-pow(gap.dot(ray),2.)>most*most: continue
		var middle:Vector2=cam.project(body.global_transform*Vector3(0,high,0))
		var reach:=(wide+high)*pixels*1.25+margin*2.
		if middle.distance_squared_to(p)>reach*reach or not shown(u,team): continue
		var r:=rect(u)
		if not r.grow(margin).has_point(p): continue
		# a building is big: a machine standing in front of it wins
		var d:=r.get_center().distance_to(p)+(10000. if u.building() else 0.)
		if d<near:
			near=d
			best=u
	return best

func inside(area:Rect2,team:=0)->Array:
	return sim.units.values().filter(func(u):
		if not shown(u,team): return false
		var r=rect(u)
		return area.has_point(r.get_center()) or area.intersects(r.grow(-minf(r.size.x,r.size.y)*.3)))

# Every unit of the same type that is on the screen now.
func same(u,own:int)->Array:
	if u.team!=own: return [u]
	var screen=Rect2(Vector2.ZERO,cam.screen())
	return sim.units_of(u.team).filter(func(v): return v.type()==u.type() and shown(v,u.team) and screen.has_point(rect(v).get_center()))
