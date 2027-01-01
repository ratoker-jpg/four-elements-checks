extends "res://rts/tests/kit.gd"
# The repair drone at the real houses, no picture: auto/run.ps1 check_drone [part,part]
#   hq powerplant factory workshop laboratory market separator outpost radar reactor shield
#              rings, nose and body against the walls: 72 ways to come, five points of the wall, the drone hanging and swaying;
#              the arms through a face (also at the bottom of the swaying) and the stings off the wall ahead
#   turret     the sting against the head of the turret, the barrel against arms and rings, the body against all the rest of
#              it (at T3 the shaft of its hoist goes round behind the gun); then a turret with a house close beside it
#   moves      the arm from one frame to the next: flight, coming in, from point to point, leaving
#   fall       shot down: where it comes to lie
#   gone       the house next door goes while a place is being looked for: no error
#   match      in a real match: mended from every side, a house that falls, a turret that grows, a house next door
#   cost       eight drones welding
# Every part runs the drone of the game and then the body of the new one: the boxes of its table, no model.
#
# BEFORE THE FIXES (drone.gd of fcc14f5), drone of the game / body of the new one:
#   into the walls, % of 360 positions: hq 16.1/34.7, powerplant 44.7/50.8, factory 40.8/58.3, workshop 30.3/54.4,
#     laboratory 52.5/66.4, market 47.2/57.5, separator 13.3/16.9, outpost 17.8/24.2
#   turret: the sting off the metal in every frame with sparks, both levels; level 1 barrel through arm or ring in
#     405/468 of 4560 frames
#   arm: a link turns 180 degrees in one frame, 138 flips
#   shot down: 0.75..0.85 m under the ground, up of the body -0.27 (not on its back), rotor discs left
# BEFORE 246 (drone.gd of 627da94), drone of the game / body of the new one:
#   an arm through a face, %: laboratory 31.9/2.5, shield 6.9/0.6, workshop 3.9/3.9, market 1.9/8.3, outpost 1.9/5.3,
#     reactor 1.4/6.9, hq 1.4/0, factory 0.3/0, powerplant 0/0.6, separator 0/0.3; the house next door gone: script error
const Drone=preload("res://rts/drone.gd")
const PARTS=["hq","powerplant","factory","workshop","laboratory","market","separator","outpost","radar","reactor","shield","turret","moves","fall","gone","match","cost"]
const HOUSES=["hq","powerplant","factory","workshop","laboratory","market","separator","outpost","radar","reactor","shield"]
# what assets/drone.json of the new drone will say
const NEW={"disc":.48,"pair":.52,"rest":[0.,-.30,.78],"fall":{"spin":5.1,"height":.60},"shoulder":[.26,-.42,.10],"links":[.62,.66],
	"motors":[[-.808,0.,-.396],[.808,0.,-.396],[-.808,0.,.396],[.808,0.,.396]],"beacon":[0.,.49,.10],"lift":3.0}
const LIFT=2.6
const DEEP=.02       # a part goes into a wall deeper than this: a fault
const ALLOWED={"workshop":2.0}      # per cent of the positions, the brief

class House:
	var body
	var half:float
	var tall:float
	var kind:String
	var alive=true
	var progress=1.

var sizes={}
var real_book={}
var real_mesh:Mesh
var new_mesh:ArrayMesh
var real_lamp:Mesh
var new_lamp:ArrayMesh
var volume:Array=[]      # the front of the drone, points in the frame of the body
var ring_r=.53
var ring_low=.08
var ring_high=.08
var solids={}            # Mesh -> TriangleMesh

func _initialize(): go.call_deferred()

func go():
	print("  drone check: ",OS.get_cmdline_user_args())
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	sizes=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).economy.size
	Drone.load_kit()
	real_book=Drone.book.duplicate(true)
	real_mesh=Drone.kit.Merged
	new_mesh=boxes()
	real_lamp=Drone.kit.Beacon
	new_lamp=lamp()
	for name in parts:
		var t=Time.get_ticks_msec()
		if name in HOUSES: walls(name)
		else: await call("part_"+name)
		print("  ",name,": ",(Time.get_ticks_msec()-t)/1000.," s")
	wear(false)
	print("END PASS ",passed," BAD ",failed)
	quit()

# ---------- the two drones ----------
func wear(new_:bool):
	var book:Dictionary=real_book.duplicate(true)
	if new_:
		for k in NEW: book[k]=NEW[k]
	Drone.book=book
	Drone.kit.Merged=new_mesh if new_ else real_mesh
	Drone.kit.Beacon=new_lamp if new_ else real_lamp
	Drone.kit.erase("probes")
	var disc=float(book.get("disc",1.06))
	Drone.kit.disc.size=Vector2(disc,disc)
	ring_r=.353 if new_ else disc*.5
	ring_low=.21 if new_ else .08
	ring_high=.075 if new_ else .08
	volume=front(new_)

func called(new_:bool)->String: return "new" if new_ else "old"

# The front of body, rings and beacon: in every column of the grid the point that is nearest to the nose.
func front(new_:bool)->Array:
	var book:Dictionary=Drone.book
	var tris=PackedVector3Array()
	var mesh:Mesh=Drone.kit.Merged
	for v in mesh.get_faces(): tris.append(v-Vector3(0,float(book.lift),0))
	var lamp_at=Vector3(book.beacon[0],book.beacon[1],book.beacon[2])
	var lamp_mesh:Mesh=Drone.kit.Beacon
	for v in lamp_mesh.get_faces(): tris.append(v+lamp_at)
	var gap=.06
	var best={}
	for i in range(0,tris.size(),3):
		var a:Vector3=tris[i]
		var b:Vector3=tris[i+1]
		var c:Vector3=tris[i+2]
		var det=(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x)
		if absf(det)<1e-7: continue
		for gx in range(int(ceil(minf(a.x,minf(b.x,c.x))/gap)),int(floor(maxf(a.x,maxf(b.x,c.x))/gap))+1):
			for gy in range(int(ceil(minf(a.y,minf(b.y,c.y))/gap)),int(floor(maxf(a.y,maxf(b.y,c.y))/gap))+1):
				var x=gx*gap
				var y=gy*gap
				var u=((x-a.x)*(c.y-a.y)-(y-a.y)*(c.x-a.x))/det
				var w=((b.x-a.x)*(y-a.y)-(b.y-a.y)*(x-a.x))/det
				if u<-1e-5 or w<-1e-5 or u+w>1.00001: continue
				var z=a.z+u*(b.z-a.z)+w*(c.z-a.z)
				var here=Vector2i(gx,gy)
				if not best.has(here) or z>best[here]: best[here]=z
	var out=[]
	for here in best: out.append(Vector3(here.x*gap,here.y*gap,best[here]))
	# a rotor disc is flat, seen from the front it is a line: its front edge
	if not new_:
		var r=float(book.get("disc",1.06))*.5
		for m in book.motors:
			for k in 17:
				var t=PI*k/16.
				out.append(Vector3(m[0]+cos(t)*r,m[1],m[2]+sin(t)*r))
	return out

# ---------- the body of the new drone, the table of its passport ----------
var made=PackedVector3Array()
func tri(a:Vector3,b:Vector3,c:Vector3):
	made.append(a)
	made.append(b)
	made.append(c)
func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3):
	tri(a,b,c)
	tri(a,c,d)
func box(x0:float,x1:float,y0:float,y1:float,z0:float,z1:float):
	var p=[]
	for i in 8: p.append(Vector3(x1 if i&1 else x0,y1 if i&2 else y0,z1 if i&4 else z0))
	for f in [[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]]: quad(p[f[0]],p[f[1]],p[f[2]],p[f[3]])
# rings [radius, height along the axis], round `axis` through `at`
func lathe(rings:Array,n:int,at:Vector3,axis:Vector3):
	var u=Vector3.RIGHT if absf(axis.x)<.5 else Vector3.UP
	u=(u-axis*u.dot(axis)).normalized()
	var w=axis.cross(u)
	var spot=func(i,k): return at+axis*rings[i][1]+(u*cos(TAU*k/n)+w*sin(TAU*k/n))*rings[i][0]
	for k in n:
		for i in rings.size()-1: quad(spot.call(i,k),spot.call(i,k+1),spot.call(i+1,k+1),spot.call(i+1,k))
		tri(at+axis*rings[0][1],spot.call(0,k+1),spot.call(0,k))
		var last=rings.size()-1
		tri(at+axis*rings[last][1],spot.call(last,k),spot.call(last,k+1))
func beam(a:Vector3,b:Vector3,wide:float):
	var d=(b-a).normalized()
	var s=d.cross(Vector3.UP).normalized()*wide*.5
	var h=Vector3.UP*wide*.5
	var p=[a-s-h,a+s-h,a+s+h,a-s+h,b-s-h,b+s-h,b+s+h,b-s+h]
	for f in [[0,1,2,3],[5,4,7,6],[4,0,3,7],[1,5,6,2],[3,2,6,7],[4,5,1,0]]: quad(p[f[0]],p[f[1]],p[f[2]],p[f[3]])

func boxes()->ArrayMesh:
	made=PackedVector3Array()
	lathe([[.22,-.20],[.435,.03],[.435,.10],[.472,.13],[.465,.25],[.335,.405],[.18,.47]],12,Vector3.ZERO,Vector3.UP)      # body
	lathe([[.185,.45],[.185,.505]],10,Vector3.ZERO,Vector3.UP)                          # hatch
	box(-.111,.111,.50,.593,-.061,-.039)                                                # handle
	lathe([[.16,.37],[.235,.50],[.19,.62]],10,Vector3(0,.24,0),Vector3.BACK)            # eye housing
	lathe([[.165,.58],[.165,.70]],10,Vector3(0,.24,0),Vector3.BACK)                     # eye ring
	lathe([[.11,.68],[.06,.75]],8,Vector3(0,.24,0),Vector3.BACK)                        # eye
	box(-.435,.435,.03,.21,.18,.50)                                                     # front block
	box(-.17,.17,-.16,.08,.14,.46)                                                      # chin
	for s in [-1.,1.]:
		box(minf(s*.40,s*.62),maxf(s*.40,s*.62),-.03,.17,-.10,.10)                      # side box
		for z in [-1.,1.]:
			var ring=Vector3(s*.808,0,z*.396)
			var from=Vector3(s*.53,.03,z*.03)
			beam(from,ring+(from-ring).normalized()*.30,.10)
			lathe([[.308,-.21],[.353,-.12],[.353,-.01],[.308,.075]],12,ring,Vector3.UP)  # ring
		box(minf(s*.40,s*.51),maxf(s*.40,s*.51),-.11,.09,.33,.46)                       # bracket
		box(minf(s*.17,s*.28),maxf(s*.17,s*.28),-.20,-.09,-.81,-.14)                    # rear beam
		box(minf(s*.13,s*.21),maxf(s*.13,s*.21),-.08,.28,-1.04,-.68)                    # clamp of the tank
		box(minf(s*.10,s*.165),maxf(s*.10,s*.165),-.51,-.33,.01,.19)                    # shoulder box
		box(minf(s*.11,s*.335),maxf(s*.11,s*.335),-.452,-.388,.068,.132)                # shoulder axle
	box(-.53,.53,-.25,-.08,-1.01,-.76)                                                  # rear block
	lathe([[.080,-.335],[.158,-.255],[.158,.255],[.080,.335]],10,Vector3(0,.10,-.86),Vector3.RIGHT)    # tank
	box(-.13,.13,-.60,-.12,-.18,.20)                                                    # gondola
	box(-.145,.145,-.64,-.57,-.24,.25)                                                  # bottom plate
	for i in made.size(): made[i]+=Vector3(0,3.0,0)
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=made
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

# 0.045 of radius to 0.07 over its foot, the tip at 0.10
func lamp()->ArrayMesh:
	made=PackedVector3Array()
	lathe([[.045,0.],[.045,.07],[.022,.10]],7,Vector3.ZERO,Vector3.UP)
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=made
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

# ---------- houses ----------
# tier: of its side; a turret of T3 has another table, barrels and a hoist
func house(kind:String,tier:=1)->House:
	var n=load("res://"+kind+".tscn").instantiate()
	root.add_child(n)
	n.set_process(false)
	if tier>1: n.set_tier(tier)
	var h=House.new()
	h.body=n
	h.kind=kind
	h.half=float(sizes[kind][0])
	h.tall=float(sizes[kind][1])
	return h

# What is seen of a house: the baked body and the parts that stay separate.
func obstacles(n)->Array:
	var out=[n.merged]
	var moving=n.get("moving")
	if moving:
		for name in moving:
			if moving[name].visible and moving[name]!=n.merged: out.append(moving[name])
	return out

func solid(mesh:Mesh)->TriangleMesh:
	if not solids.has(mesh): solids[mesh]=mesh.generate_triangle_mesh()
	return solids[mesh]

# How deep the front of the drone is in the faces of these meshes, metres.
func depth(d,obs:Array)->float:
	var body:Transform3D=d.body.global_transform
	var ahead=body.basis.z.normalized()
	var around=AABB(body.origin-Vector3(2.2,1.3,2.2),Vector3(4.4,2.6,4.4))
	var list=[]
	for n in obs:
		if not (n.global_transform*n.get_aabb()).intersects(around): continue
		var back:Transform3D=n.global_transform.affine_inverse()
		list.append([solid(n.mesh),back,n.global_transform,(back.basis*ahead).normalized()])
	var worst=0.
	if list.is_empty(): return 0.
	for p in volume:
		var from:Vector3=body*Vector3(p.x,p.y,-1.3)
		for q in list:
			var hit=q[0].intersect_ray(q[1]*from,q[3])
			if hit:
				var far:float=(q[2]*hit.position-from).dot(ahead)
				worst=maxf(worst,p.z+1.3-far)
	return worst

# How far the sting is short of the wall straight ahead of it (negative: it is inside).
func sting_gap(d,obs:Array,k:=0)->float:
	var ahead:Vector3=d.body.global_basis.z.normalized()
	var from:Vector3=d.tip(k)-ahead*.6
	var best=INF
	for n in obs:
		var back:Transform3D=n.global_transform.affine_inverse()
		var hit=solid(n.mesh).intersect_ray(back*from,(back.basis*ahead).normalized())
		if hit: best=minf(best,(n.global_transform*hit.position-from).dot(ahead))
	return best-.6

# The sting is off the metal: more than 8 cm from the nearest face, or behind the face ahead by as much. A ray straight
# ahead alone lies where the sting rests on an edge: it slips past and meets the wall a metre behind.
func off_wall(d,obs:Array,k:=0)->bool:
	return distance_to_faces(d.tip(k),obs)>.08 or sting_gap(d,obs,k)<-.08

func arms_of(d)->Array:
	var out=[[d.upper,d.lower]]
	var u=d.get("upper2")
	if u: out.append([u,d.get("lower2")])
	return out

# Does an arm pass through a face: shoulder to elbow, elbow to a little before the sting.
func arm_in_wall(d,obs:Array)->bool:
	for pair in arms_of(d):
		var s:Vector3=pair[0].global_position
		var e:Vector3=pair[1].global_position
		var t:Vector3=pair[1].global_transform*Vector3(0,0,float(Drone.book.links[1]))
		for seg in [[s,e,0.],[e,t,.07]]:
			var long:float=seg[0].distance_to(seg[1])-seg[2]
			var way:Vector3=(seg[1]-seg[0]).normalized()
			for n in obs:
				var back:Transform3D=n.global_transform.affine_inverse()
				var hit=solid(n.mesh).intersect_ray(back*seg[0],(back.basis*way).normalized())
				if hit and (n.global_transform*hit.position-seg[0]).dot(way)<long: return true
	return false

# The same drone at the lowest moment of its swaying, still at the same point of the wall.
func sink(d,i:int,ground:Vector3):
	var turn=TAU/2.3
	var low=fposmod(.75*turn-i*Drone.DWELL,turn)+i*Drone.DWELL
	for k in 30:
		d.clock=low-1./60.
		d.show(1./60.,ground)

func fresh(h:House,az:float,i:int):
	var d=Drone.new()
	d.lift=LIFT
	d.at=Vector2(sin(az),cos(az))*(h.half*1.42+.5)
	root.add_child(d.build(1))
	d.target=h
	d.mending=true
	d.clock=i*Drone.DWELL+.02
	return d

func drop_(d):
	d.body.free()

# ---------- 1: the walls ----------
func walls(kind:String):
	var h=house(kind)
	var obs=obstacles(h.body)
	for new_ in [false,true]:
		wear(new_)
		var total=0
		var bad=0
		var worst=0.
		var welds=0
		var off=0
		var arm=0
		var sunk=0
		var far=0.
		var second=0
		for a in 72:
			var az=TAU*a/72.
			for i in 5:
				var d=fresh(h,az,i)
				var ground=Vector3(d.at.x,0,d.at.y)
				for k in 25: d.show(.1,ground)
				var deep=0.
				for k in 6:
					for j in 3: d.show(1./12.,ground)
					deep=maxf(deep,depth(d,obs))
				total+=1
				bad+=int(deep>DEEP)
				worst=maxf(worst,deep)
				var away=false
				if d.heat>=.5:
					welds+=1
					away=off_wall(d,obs)
				if d.get("upper2") and d.get("heat2")>=.5: away=away or off_wall(d,obs,1)
				var through=arm_in_wall(d,obs)
				far=maxf(far,Vector2(d.body.position.x,d.body.position.z).distance_to(d.at))
				var u2=d.get("upper2")
				if u2 and d.get("heat2")>=.5: second+=1
				sink(d,i,ground)
				var low=arm_in_wall(d,obs)
				sunk+=int(low)
				arm+=int(through or low)
				off+=int(away)
				drop_(d)
		var share=100.*bad/total
		ok("%s, %s drone: rings, nose and body keep out of the walls"%[kind,called(new_)],share<=ALLOWED.get(kind,0.),"%.1f%% of %d positions, deepest %.2f m"%[share,total,worst])
		ok("%s, %s drone: it welds wherever it came from"%[kind,called(new_)],welds>=total*.98,"sparks at %.1f%% of the positions"%(100.*welds/total))
		ok("%s, %s drone: the arms go through no face, also at the bottom of the swaying"%[kind,called(new_)],arm==0,"%.1f%% of %d positions (at the bottom %.1f%%)"%[100.*arm/total,total,100.*sunk/total])
		ok("%s, %s drone: the stings are at the wall (8 cm)"%[kind,called(new_)],off==0,"off it in %.1f%% of welds"%(100.*off/maxi(1,welds)))
		print("  %s %s: body up to %.1f m from where the rules have it, second sting welds %.1f%%"%[kind,called(new_),far,100.*second/total])
	h.body.free()

# ---------- 2: the turret ----------
func nearest_on(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->float:
	var ab=b-a
	var ac=c-a
	var ap=p-a
	var d1=ab.dot(ap)
	var d2=ac.dot(ap)
	if d1<=0. and d2<=0.: return p.distance_to(a)
	var bp=p-b
	var d3=ab.dot(bp)
	var d4=ac.dot(bp)
	if d3>=0. and d4<=d3: return p.distance_to(b)
	var vc=d1*d4-d3*d2
	if vc<=0. and d1>=0. and d3<=0.: return p.distance_to(a+ab*(d1/(d1-d3)))
	var cp=p-c
	var d5=ab.dot(cp)
	var d6=ac.dot(cp)
	if d6>=0. and d5<=d6: return p.distance_to(c)
	var vb=d5*d2-d1*d6
	if vb<=0. and d2>=0. and d6<=0.: return p.distance_to(a+ac*(d2/(d2-d6)))
	var va=d3*d6-d5*d4
	if va<=0. and d4-d3>=0. and d5-d6>=0.: return p.distance_to(b+(c-b)*((d4-d3)/((d4-d3)+(d5-d6))))
	var k=1./(va+vb+vc)
	return p.distance_to(a+ab*(vb*k)+ac*(vc*k))

# Triangles of a mesh by cells of 30 cm, so that the nearest one is found at once when it is near.
var grids={}
func cells_of(mesh:Mesh)->Dictionary:
	if grids.has(mesh): return grids[mesh]
	var faces=mesh.get_faces()
	var cells={}
	for i in range(0,faces.size(),3):
		var low=faces[i].min(faces[i+1]).min(faces[i+2])-Vector3.ONE*.1
		var high=faces[i].max(faces[i+1]).max(faces[i+2])+Vector3.ONE*.1
		for x in range(floori(low.x/.3),floori(high.x/.3)+1):
			for y in range(floori(low.y/.3),floori(high.y/.3)+1):
				for z in range(floori(low.z/.3),floori(high.z/.3)+1):
					var here=Vector3i(x,y,z)
					if not cells.has(here): cells[here]=[]
					cells[here].append(i)
	grids[mesh]={"faces":faces,"cells":cells}
	return grids[mesh]

# Distance from a point to the seen faces; anything over 10 cm comes back as 1.
func distance_to_faces(p:Vector3,obs:Array)->float:
	var best=1.
	for n in obs:
		var q=n.global_transform.affine_inverse()*p
		var g=cells_of(n.mesh)
		for i in g.cells.get(Vector3i((q/.3).floor()),[]):
			var d=nearest_on(q,g.faces[i],g.faces[i+1],g.faces[i+2])
			if d<=.1: best=minf(best,d)
	return best

# Points all over a barrel, 8 cm apart.
var skins_={}
func skin(mesh:Mesh)->PackedVector3Array:
	if skins_.has(mesh): return skins_[mesh]
	var seen={}
	var faces=mesh.get_faces()
	for i in range(0,faces.size(),3):
		var a=faces[i]
		var b=faces[i+1]
		var c=faces[i+2]
		var n=clampi(ceili(maxf(a.distance_to(b),maxf(b.distance_to(c),c.distance_to(a)))/.08),1,40)
		for u in n+1:
			for v in n+1-u:
				var p=a+(b-a)*(float(u)/n)+(c-a)*(float(v)/n)
				seen[Vector3i((p/.05).round())]=p
	var out=PackedVector3Array(seen.values())
	skins_[mesh]=out
	return out

func off_segment(p:Vector3,a:Vector3,b:Vector3)->float:
	var ab=b-a
	var t=clampf((p-a).dot(ab)/maxf(ab.length_squared(),1e-6),0.,1.)
	return p.distance_to(a+ab*t)

func barrel_hits(d,guns:Array)->bool:
	var back:Transform3D=d.body.global_transform.affine_inverse()
	var arms=[]
	for pair in arms_of(d):
		var s:Vector3=d.body.global_transform*pair[0].position
		var e:Vector3=d.body.global_transform*pair[1].position
		var t:Vector3=d.body.global_transform*(pair[1].transform*Vector3(0,0,float(Drone.book.links[1])))
		arms.append([s,e])
		arms.append([e,t])
	for g in guns:
		var around:AABB=g.global_transform*g.get_aabb()
		if not around.grow(.1).intersects(AABB(d.body.global_position-Vector3(1.8,1.4,1.8),Vector3(3.6,2.8,3.6))): continue
		var frame:Transform3D=g.global_transform
		for q in skin(g.mesh):
			var w:Vector3=frame*q
			var p:Vector3=back*w
			for m in Drone.book.motors:
				if Vector2(p.x-m[0],p.z-m[2]).length()<ring_r and p.y>m[1]-ring_low and p.y<m[1]+ring_high: return true
			for s in arms:
				if off_segment(w,s[0],s[1])<.06: return true
	return false

# [tier of the side, level]. The public copy has no turret of T3.
func turrets()->Array:
	var out=[[1,1],[1,2]]
	if ResourceLoader.exists("res://assets/turret_t3_fine.glb") and OS.get_environment("RTS_NEW_TURRET")!="0": out.append([3,2])
	return out

func part_turret():
	for new_ in [false,true]:
		wear(new_)
		for which in turrets():
			var level:int=which[1]
			var frames=0
			var hits=0
			var sparks=0
			var far=0
			var worst=0.
			var guard_frames=0
			var guard_sparks=0
			var in_wall=0
			var checked=0
			var deepest=0.
			var arm=0
			for a in 4:
				var h=house("turret",which[0])
				var t=h.body
				if level==2: t.set_level(2)
				if which[0]==3: assert(t.moving.has("Tray"))
				var az=TAU*a/4.+.3
				var d=fresh(h,az,0)
				var ground=Vector3(d.at.x,0,d.at.y)
				var guns=[t.moving["GunL%d"%level],t.moving["GunR%d"%level]] if t.young() else ([t.moving.GunA] if level==1 else [t.moving.GunL,t.moving.GunR])
				var dt=1./30.
				# 16 s on guard, then aimed by turns: straight at the drone, past it, behind, ahead, to a flank
				var aims=[null,2.4,-1.9,0.,null,PI*.5,-PI*.5,null]
				for f in 1200:
					var clock=f*dt
					if f>=480 and (f-480)%100==0:
						var k=int((f-480)/100)
						var yaw=aims[k]
						if typeof(yaw)==TYPE_NIL: yaw=atan2(d.body.position.x,d.body.position.z)
						t.aim(Vector2(yaw,[.5,-.1,.2,0.,-.1,.4,.1,0.][k]))
					t.advance(dt)
					d.show(dt,ground)
					if clock<2.: continue
					frames+=1
					hits+=int(barrel_hits(d,guns))
					var lit:bool=d.heat>0.
					if f<480:
						guard_frames+=1
						guard_sparks+=int(lit)
					if lit:
						sparks+=1
						var seen=obstacles(t).filter(func(n): return not n in guns)
						var gap=distance_to_faces(d.tip(),seen)
						far+=int(gap>.08)
						worst=maxf(worst,gap)
					if f%6==0:
						checked+=1
						var rest=obstacles(t).filter(func(n): return not n in guns)
						var deep=depth(d,rest)
						deepest=maxf(deepest,deep)
						in_wall+=int(deep>DEEP)
						arm+=int(arm_in_wall(d,rest))
				drop_(d)
				t.free()
			var who="turret %s, %s drone: "%[level if which[0]<3 else "T3",called(new_)]
			ok(who+"sparks only with the sting at the metal (8 cm)",sparks>0 and far==0,"off it in %d of %d frames with sparks, worst %s"%[far,sparks,"over 0.10 m" if worst>=1. else "%.2f m"%worst])
			ok(who+"the barrel never touches an arm or a ring",hits==0,"%d of %d frames"%[hits,frames])
			ok(who+"it welds while the turret stands guard",guard_sparks>guard_frames*.6,"%.0f%% of the time"%(100.*guard_sparks/maxi(1,guard_frames)))
			ok(who+"body and arms keep out of the table, the head and the hoist",in_wall==0 and arm==0,"body in %d, arms in %d of %d looks, deepest %.2f m"%[in_wall,arm,checked,deepest])
	beside()

# A house close beside a turret that looks all round: the drone goes with the table as far as the house lets it.
func beside():
	wear(false)
	for which in turrets():
		var h=house("turret",which[0])
		if which[1]==2: h.body.set_level(2)
		var other=house("laboratory")
		other.body.position=Vector3(h.half+other.half,0,0)
		var guns=["GunA","GunL","GunR","GunL1","GunR1","GunL2","GunR2"].filter(func(k): return h.body.moving.has(k) and h.body.moving[k].visible).map(func(k): return h.body.moving[k])
		var walls_=obstacles(other.body)
		var d=fresh(h,-PI*.5,0)
		var ground=Vector3(d.at.x,0,d.at.y)
		var looks=0
		var inside=0
		var hits=0
		var lit=0
		var deepest=0.
		var dt=1./30.
		for f in 1800:
			# a target that goes round it, then jumps to and fro
			h.body.aim(Vector2(wrapf(f*dt*.35,-PI,PI) if f<1100 else [2.8,-1.2,.6,-2.6][f/90%4],.1))
			h.body.advance(dt)
			d.show(dt,ground)
			if f<60: continue
			looks+=1
			hits+=int(barrel_hits(d,guns))
			lit+=int(d.heat>0.)
			var deep=depth(d,walls_)
			deepest=maxf(deepest,deep)
			inside+=int(deep>DEEP)
		drop_(d)
		h.body.free()
		other.body.free()
		var who="turret %s with a house beside it: "%(which[1] if which[0]<3 else "T3")
		ok(who+"the drone keeps out of that house",inside==0,"in its walls in %d of %d frames, deepest %.2f m"%[inside,looks,deepest])
		ok(who+"the barrel never touches it and it welds",hits==0 and lit>looks*.3,"touched in %d frames, sparks in %.0f%%"%[hits,100.*lit/looks])

# ---------- 3: the arm from frame to frame ----------
func turned(a:Basis,b:Basis)->float:
	return rad_to_deg(a.orthonormalized().get_rotation_quaternion().angle_to(b.orthonormalized().get_rotation_quaternion()))

func part_moves():
	var speed=float(JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).drones.speed)
	for new_ in [false,true]:
		wear(new_)
		var worst=0.
		var flips=0
		var looks=0
		var inside=0
		var links=0
		for kind in ["factory","hq","outpost","turret","turret T3"]:
			if kind=="turret T3" and turrets().size()<3: continue
			var h=house(kind.get_slice(" ",0),3 if kind=="turret T3" else 1)
			var obs=obstacles(h.body)
			for a in 8:
				var az=TAU*a/8.+.1
				var way=Vector2(sin(az),cos(az))
				var side=h.half*1.42+.5
				var d=fresh(h,az,0)
				d.clock=a*1.7
				d.target=null
				d.mending=false
				d.at=way*(side+10.)
				var old=[]
				var dt=1./60.
				# comes in, mends for 25 s, leaves
				for f in 1980:
					var clock=f*dt
					if clock<28.:
						d.target=h
						d.at=d.at.move_toward(way*side,speed*dt)
						d.mending=d.at.distance_to(way*side)<1.
					else:
						d.target=null
						d.mending=false
						d.at=d.at.move_toward(way.rotated(2.2)*(side+12.),speed*dt)
					d.show(dt,Vector3(d.at.x,0,d.at.y))
					var now=[]
					for pair in arms_of(d):
						now.append(pair[0].transform.basis)
						now.append(pair[1].transform.basis)
					links=now.size()
					for k in old.size():
						worst=maxf(worst,turned(old[k],now[k]))
						flips+=int(old[k].x.dot(now[k].x)<0.)
					old=now
					if f%8==0:
						looks+=1
						inside+=int(depth(d,obs)>DEEP)
				drop_(d)
			h.body.free()
		ok("%s drone: no link turns more than 20 degrees in a frame"%called(new_),worst<=20.,"worst %.1f, %d links"%[worst,links])
		ok("%s drone: no link flips over"%called(new_),flips==0,"%d flips"%flips)
		print("  moves %s: in a wall while coming, mending, going: %.2f%% of %d looks"%[called(new_),100.*inside/looks,looks])

# ---------- 4: shot down ----------
func lowest(d)->float:
	var low=INF
	for n in d.body.get_children():
		if not n is MeshInstance3D or not n.visible or n.mesh==Drone.kit.disc: continue
		var frame:Transform3D=n.global_transform
		for v in n.mesh.get_faces(): low=minf(low,(frame*v).y)
	return low

func part_fall():
	for new_ in [false,true]:
		wear(new_)
		var h=house("factory")
		var low=INF
		var high=-INF
		var back=-1.
		var discs=0
		var falls=0
		for a in 8:
			for mode in ["weld","fly","idle"]:
				for dt in [1./60.,1./25.]:
					var d=fresh(h,TAU*a/8.+.2,a%5)
					var ground=Vector3(d.at.x,0,d.at.y)
					if mode!="weld":
						d.target=null
						d.mending=false
					for f in 90:
						if mode=="fly": d.at+=Vector2.from_angle(a*.9)*9./30.
						d.show(1./30.,Vector3(d.at.x,0,d.at.y))
					var gone=0
					while d.landed<1. and gone<600:
						d.tumble(dt,0.)
						gone+=1
					falls+=1
					var y=lowest(d)
					low=minf(low,y)
					high=maxf(high,y)
					back=maxf(back,d.body.global_basis.y.normalized().dot(Vector3.UP))
					for n in d.body.get_children():
						if n is MeshInstance3D and n.mesh==Drone.kit.disc and n.visible: discs+=1
					drop_(d)
		h.body.free()
		ok("%s drone, shot down: nothing under the ground"%called(new_),low>=-.05,"lowest point from %.2f to %.2f m over %d falls"%[low,high,falls])
		ok("%s drone, shot down: it lies on its back"%called(new_),back<-.95,"its up against the up of the world %.2f at the worst"%back)
		ok("%s drone, shot down: the rotor discs are gone"%called(new_),discs==0,"%d left"%discs)

# ---------- a house next door goes in the middle of the search ----------
func part_gone():
	wear(false)
	var h=house("factory")
	var other=house("laboratory")
	other.body.position=Vector3(12,0,0)
	var d=fresh(h,PI*.5,0)
	var ground=Vector3(d.at.x,0,d.at.y)
	d.begin(h,0,false)
	d.spot=0
	var next_door:int=d.search.next_door.size()
	other.body.free()
	for k in 60: d.show(1./60.,ground)
	ok("the house next door goes while a place is looked for: the drone finds its place all the same",next_door>0 and d.search.is_empty() and not d.goal.is_empty(),"parts next door %d"%next_door)
	drop_(d)
	h.body.free()

# ---------- in a match ----------
func steps(seconds:float,done:=Callable())->float:
	var t=0.
	while t<seconds:
		sim.clock+=DT
		sim.drones.step(DT)
		sim.drones.animate(DT)
		for u in sim.units.values():
			if u.m==null and u.alive and u.body.has_method("advance"): u.body.advance(DT)
		t+=DT
		if done.is_valid() and done.call(): break
	return t

func hurt_house(u,share:float):
	u.hp_left=u.full*share
	u.seen_hp=u.hp_left
	u.hit_at=-999.

func heated()->bool: return sim.drones.list.any(func(d): return d.heat>.5)
func welding(u)->bool: return sim.drones.list.any(func(d): return d.target==u and d.heat>.5)

func part_match():
	await stage()
	wear(false)
	open("duel")
	sim.blind=false
	sim.drones.on=true
	rich(0,4000.,300.)
	sim.purses[0].tier=3
	steps(1.)
	ok("match: the drones are there",sim.drones.of(0).size()==2)
	var u=put(0,"factory",cell("factory"),37.)
	var times=[]
	var welded=0
	for k in 8:
		for d in sim.drones.of(0):
			d.target=null
			d.at=u.at+Vector2.from_angle(TAU*k/8.+.2)*sim.drones.beside(u)
			d.place=Vector3.INF
		hurt_house(u,.9)
		var hot=[0]
		var whole=func():
			if heated(): hot[0]+=1
			return u.hp_left>=u.full-.01
		var t=steps(30.,whole)
		times.append(t)
		welded+=int(hot[0]>0)
	var spread:float=times.max()-times.min()
	ok("match: a house is mended in the same time from every side",spread<.1 and u.hp_left>=u.full-.01,"%.2f to %.2f s, a tenth of its strength"%[times.min(),times.max()])
	ok("match: welding is seen from every side",welded==8,"%d of 8"%welded)
	# a house next door
	var v=put(0,"laboratory",cell("laboratory",0,u.at),90.)
	var obs=obstacles(v.body)
	var near=0
	var looks=0
	for k in 8:
		for d in sim.drones.of(0):
			d.target=null
			d.at=u.at+Vector2.from_angle(TAU*k/8.)*sim.drones.beside(u)
			d.place=Vector3.INF
		hurt_house(u,.6)
		steps(3.)
		for n in 30:
			steps(.2)
			for d in sim.drones.of(0):
				if d.target==u and d.mending:
					looks+=1
					near+=int(depth(d,obs)>DEEP)
	ok("match: the house next door stands near",u.at.distance_to(v.at)<20.,"%.1f m"%u.at.distance_to(v.at))
	print("  match: the house next door is %.1f m away; the drone was in its walls in %d of %d looks"%[u.at.distance_to(v.at),near,looks])
	# the turret grows while it is welded
	var t2=put(0,"turret",cell("turret"),0.)
	hurt_house(u,1.)
	hurt_house(v,1.)
	hurt_house(t2,.3)
	steps(20.,welding.bind(t2))
	var lit:bool=welding(t2)
	t2.body.upgrade()
	hurt_house(t2,.3)
	var while_:int=0
	var grew:int=0
	for n in 270:
		steps(DT)
		if t2.body.grow<0.: continue
		grew+=1
		while_+=int(welding(t2))
	ok("match: a turret is welded while it grows",lit and t2.body.rank==2 and while_>0,"at it before: %s, tier %d, sparks in %d of %d frames of the growing"%[lit,t2.body.rank,while_,grew])
	# the house falls in the middle of the welding
	hurt_house(t2,1.)
	hurt_house(u,.3)
	steps(20.,welding.bind(u))
	lit=welding(u)
	sim.hurt(u,1e9)
	steps(3.)
	ok("match: the house falls while it is welded, the drone lets go",lit and not u.alive and not sim.drones.list.any(func(d): return d.target==u))
	# shot down over the house next door
	hurt_house(v,.3)
	steps(20.,welding.bind(v))
	var one=sim.drones.list.filter(func(d): return d.target==v)
	if not one.is_empty(): sim.drones.hurt(one[0],1e9)
	steps(5.)
	ok("match: a drone shot down at work is gone",not one.is_empty() and sim.drones.fallen.is_empty())
	await close()

# ---------- what it costs ----------
func part_cost():
	var h=house("factory")
	for new_ in [false,true]:
		wear(new_)
		var list=[]
		for i in 8:
			var d=fresh(h,TAU*i/8.+.15,i%5)
			d.seat=i
			list.append(d)
		var dt=1./60.
		var spent=0
		var worst=0
		var lit=0
		for f in 1260:
			var t=Time.get_ticks_usec()
			for d in list: d.show(dt,Vector3(d.at.x,0,d.at.y))
			t=Time.get_ticks_usec()-t
			if f<60: continue
			spent+=t
			worst=maxi(worst,t)
			for d in list: lit+=int(d.heat>.5)
		print("  COST eight drones welding, %s drone: %.3f ms of script a frame, worst frame %.2f ms, welding %.0f%% of the time"%[called(new_),spent/1200000.,worst/1000.,100.*lit/9600.])
		ok("eight %s drones: they weld"%called(new_),lit>9600*.6)
		for d in list: drop_(d)
	h.body.free()
