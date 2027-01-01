extends RefCounted
# One repair drone (drones.gd). The guns treat it like a worker that flies; it is no unit of the side:
# it takes no orders and no energy. The model is assets/drone.glb, its numbers assets/drone.json: a flying tool box with
# rotors, a beacon and arms of two links that weld points of the real wall. All drones share meshes and materials.
# Fields of the json that may be absent: disc (side of a rotor disc, 1.06), pair (a second arm this far to the -x of the
# first), rest (the sting of an idle arm, from the shoulder), fall {spin rad/s, height of the middle when it lies}.
const Structure=preload("res://structure.gd")
const AMBER=Color(1.,.56,.05)
const BREATH=2.6
const DWELL=4.6            # seconds at one point of the wall
const SPARKS=18            # of a drone; two stings share them
const LOOK=4               # frames between two looks along the lines to a house whose parts only slide
const STAND=1.02           # from the point of the wall to the middle of the body
const FARTHER=.22          # it may hang this much farther so that no ring and not the nose touches
const CLEAR=.05            # left between the drone and a wall
const ASIDE=[.5,1.3,.1,.9,-.4]       # the five points of a wall: along it
const UPWARD=[0.,.2,-.3,.3,-.1]      # and up
const ROUND=3.4            # rad/s, the fastest way round a house
const REST=[.02,-.62,.50]
const TUCK=Vector3(0,-.56,.46)   # the sting of an idle arm drawn in, when the resting one would be in a wall
const STOW=Vector3(0,-.62,.16)   # folded under the body, when even that would be
const PASS=1.              # from the ends of the barrels to the middle of the body when it has to go round before them
const HEED=.45             # rad: so far ahead of a turning table it looks for the houses next door
const NEAR_=.3
const MOVED=.06            # the wall has come so much nearer or gone so much farther with the pitch of the gun: another place
const SWAY=Vector3(.03,.06,.03)  # how far the body sways and bobs
# the corners of that sway an arm is felt at, the two cheapest to fail first
const SWAYS=[Vector3.ZERO,Vector3(0,-1,0),Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(-1,1,-1),Vector3(1,1,-1),Vector3(-1,1,1),Vector3(1,1,1)]
const CELL_=.07            # between the points of the front that are felt for walls
const PLACES=120.          # tried a second while looking for a point: a hard house costs no frame of its own
const FALL={"spin":5.1,"height":.62}
var team=0
var seat=0
var kind="drone"
var at=Vector2.ZERO
var lift=2.6
var hp_left=1.
var full=1.                # of the same name as a building's: whoever shoots asks whether it is whole
var alive=true
var target=null          # the building it flies to
var mending=false
var body:Node3D
var hull:MeshInstance3D
var upper:MeshInstance3D
var lower:MeshInstance3D
var roots=[]               # the shoulders in the frame of the body, and the lengths of the two links
var links:=Vector2()
var upper2:MeshInstance3D  # the second arm, when the model has one
var lower2:MeshInstance3D
var discs=[]
var beacon:MeshInstance3D
var weld:MultiMeshInstance3D
var glare:OmniLight3D
var halo:MeshInstance3D
var weld2:MultiMeshInstance3D
var halo2:MeshInstance3D
var point2=Vector3.INF
var heat2=0.
var home=null              # the house it hangs at or has just left: it flies round it, not through
var home_far=0.
var clock=0.
var heading=0.
var lean=Vector2.ZERO
var last=Vector3.INF
var drift=0.               # which way the table of the turret went last
var place=Vector3.INF     # where the body hangs, without the swaying
var point=Vector3.INF      # what the tip touches
var spot=-1
var goal={}                # where to hang and what to weld: house, out, place, the lines to the wall, p and p2 on it
var search={}              # the places still to be tried for the next point, while there are any
var heat=0.                # of the welding, 0..1
var fall=Vector3.ZERO      # shot down: its speed
var down=-1.               # seconds since it was shot
var landed=-1.
static var book={}
static var kit={}
static var solids={}       # Mesh -> TriangleMesh, built once for every house

func pos()->Vector2: return at
func combat()->bool: return false
func building()->bool: return false

static func load_kit():
	if kit: return
	book=JSON.parse_string(FileAccess.get_file_as_string("res://assets/drone.json"))
	var scene=load("res://assets/drone.glb").instantiate()
	for name in ["Merged","ArmA","ArmB","Beacon"]: kit[name]=scene.find_child(name).mesh
	scene.free()
	var paint=ShaderMaterial.new()
	paint.shader=preload("res://drone.gdshader")
	paint.set_shader_parameter("atlas",load("res://assets/drone_paint.png"))
	paint.set_shader_parameter("orm",load("res://assets/drone_orm.png"))
	kit.paint=paint
	kit.lamp=ShaderMaterial.new()
	kit.lamp.shader=preload("res://lamp.gdshader")
	kit.disc=PlaneMesh.new()
	var across:float=book.get("disc",1.06)
	kit.disc.size=Vector2(across,across)
	kit.disc.material=ShaderMaterial.new()
	kit.disc.material.shader=preload("res://rts/rotor.gdshader")
	kit.spark=BoxMesh.new()
	kit.spark.size=Vector3(.035,.035,1.)
	kit.spark.material=StandardMaterial3D.new()
	kit.spark.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	kit.spark.material.vertex_color_use_as_albedo=true

	# the soft shine around the weld
	var ramp=GradientTexture2D.new()
	ramp.gradient=Gradient.new()
	ramp.gradient.offsets=PackedFloat32Array([0.,.16,.42,1.])
	ramp.gradient.colors=PackedColorArray([Color(1,1,1),Color(.55,.80,1.),Color(.08,.20,.34),Color(0,0,0)])
	ramp.fill=GradientTexture2D.FILL_RADIAL
	ramp.fill_from=Vector2(.5,.5)
	ramp.fill_to=Vector2(1.,.5)
	kit.halo=QuadMesh.new()
	kit.halo.material=StandardMaterial3D.new()
	kit.halo.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	kit.halo.material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	kit.halo.material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	kit.halo.material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	kit.halo.material.billboard_keep_scale=true
	kit.halo.material.albedo_texture=ramp

static func v(a)->Vector3: return Vector3(a[0],a[1],a[2])

func piece(mesh:Mesh,material:Material,at_:=Vector3.ZERO)->MeshInstance3D:
	var n=MeshInstance3D.new()
	n.mesh=mesh
	if material: n.material_override=material
	n.position=at_
	body.add_child(n)
	return n

# side: 0..3, the faction.
func build(side:int)->Node3D:
	load_kit()
	body=Node3D.new()
	var ink=Structure.coat(side)
	hull=piece(kit.Merged,kit.paint,Vector3(0,-book.lift,0))
	upper=piece(kit.ArmA,kit.paint)
	lower=piece(kit.ArmB,kit.paint)
	if book.has("pair"):
		upper2=piece(kit.ArmA,kit.paint)
		lower2=piece(kit.ArmB,kit.paint)
	for n in [hull,upper,lower,upper2,lower2]:
		if n==null: continue
		n.set_instance_shader_parameter("faction",ink)
		n.set_instance_shader_parameter("plate",Tank.OWN_SIDES[["cyan","green","yellow","purple"][side]])
		n.set_instance_shader_parameter("glow",.8)
	beacon=piece(kit.Beacon,kit.lamp,v(book.beacon))
	beacon.set_instance_shader_parameter("faction",AMBER)
	discs=[]
	for m in book.motors:
		discs.append(piece(kit.disc,null,v(m)))
		discs[-1].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clock=seat*1.3+team*.7
	roots=[shoulder(0),shoulder(1)]
	links=Vector2(book.links[0],book.links[1])
	reach(rest(0))
	if upper2: reach(rest(1),1)
	return body

# Arm 0 sits where the json says, arm 1 the same, `pair` to the -x of the body.
static func shoulder(k:int)->Vector3: return v(book.shoulder)-Vector3(float(book.get("pair",0.))*k,0,0)
static func rest(k:int)->Vector3: return shoulder(k)+v(book.get("rest",REST))

# Both links towards a point in the frame of the body, the elbow hangs out below: elbow, sting, the axis of the joints.
static func pose(s:Vector3,to:Vector3,a:float,b:float)->Array:
	var way=to-s
	var long=clampf(way.length(),.12,a+b-.01)
	way=way.normalized()
	var side=way.cross(Vector3.DOWN)
	side=side.normalized() if side.length()>.05 else Vector3.RIGHT
	var bend=side.cross(way).normalized()
	if bend.y>0.: bend=-bend
	var k=(a*a-b*b+long*long)/(2.*long)
	return [s+way*k+bend*sqrt(maxf(0.,a*a-k*k)),s+way*long,side]

# The x of both links is the axis of the joints itself, so a link never turns over when it points back past the upright.
func reach(to:Vector3,arm_:=0):
	var s:Vector3=roots[arm_]
	var q=pose(s,to,links.x,links.y)
	var elbow:Vector3=q[0]
	var side:Vector3=q[2]
	var one=(elbow-s).normalized()
	var two:Vector3=(q[1]-elbow).normalized()
	var root:MeshInstance3D=upper if arm_==0 else upper2
	var fore:MeshInstance3D=lower if arm_==0 else lower2
	root.transform=Transform3D(Basis(side,one.cross(side),one),s)
	fore.transform=Transform3D(Basis(side,two.cross(side),two),elbow)

static func along(d:Vector3)->Basis:
	d=d.normalized()
	var x=Vector3.UP.cross(d)
	x=x.normalized() if x.length()>.05 else Vector3.RIGHT
	return Basis(x,d.cross(x),d)

# ---------- the walls ----------
static func solid(mesh:Mesh)->TriangleMesh:
	if not solids.has(mesh): solids[mesh]=mesh.generate_triangle_mesh()
	return solids[mesh]

# What is seen of a house: the baked body and the parts that stay separate. guns: the barrels too.
# Not the wave of a radar: it is light, no wall, and its mesh is made for this one radar, so solids would keep it for good.
static func seen(house,guns:=true)->Array:
	var out=[]
	var m=house.get("merged")
	if m is MeshInstance3D and m.mesh: out.append(m)
	var moving=house.get("moving")
	if moving:
		for name in moving:
			var n=moving[name]
			if n is MeshInstance3D and n!=m and n.mesh and n.visible and name!="Wave" and (guns or not String(name).begins_with("Gun")): out.append(n)
	return out

# The houses next door.
static func near(b)->Array:
	var out=[]
	var stage=b.body.get_parent()
	if stage==null: return out
	for n in stage.get_children():
		if n==b.body or not n is Node3D or not n.visible or not n.get("merged") is MeshInstance3D: continue
		if n.global_position.distance_to(b.body.global_position)<b.half+9.: out.append_array(seen(n))
	return out

# The first face of these on the way from one point to another: {"p"}, or nothing.
static func first(nodes:Array,from:Vector3,to:Vector3)->Dictionary:
	var best={}
	var far=from.distance_to(to)
	for n in nodes:
		if not is_instance_valid(n) or not n.visible: continue
		var back:Transform3D=n.global_transform.affine_inverse()
		var a=back*from
		var mesh=solid(n.mesh)
		if mesh==null: continue
		var hit=mesh.intersect_ray(a,(back*to-a).normalized())
		if hit:
			var p:Vector3=n.global_transform*hit.position
			if from.distance_to(p)<far:
				far=from.distance_to(p)
				best={"p":p}
	return best

# Is any face of these on the way from one point to another: stops at the first one found.
static func crosses(nodes:Array,from:Vector3,to:Vector3)->bool:
	for n in nodes:
		if not is_instance_valid(n) or not n.visible or solid(n.mesh)==null: continue
		var back:Transform3D=n.global_transform.affine_inverse()
		if solid(n.mesh).intersect_segment(back*from,back*to): return true
	return false

# The front of the drone as points in the frame of the body: body, rings and nose out of the mesh, the discs. The front
# is widened by one cell to every side, for the drone sways and bobs and an edge between two points must not slip into a
# wall. list: the points farthest ahead first; grid: the same by column, from lo to hi; ahead: the farthest of all.
static func probes()->Dictionary:
	if kit.has("probes"): return kit.probes
	var cell=CELL_
	var front={}
	var faces:PackedVector3Array=kit.Merged.get_faces()
	var down=Vector3(0,book.lift,0)
	for i in range(0,faces.size(),3):
		var a=faces[i]-down
		var b=faces[i+1]-down
		var c=faces[i+2]-down
		var det=(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x)
		if absf(det)<1e-7: continue
		for gx in range(ceili(minf(a.x,minf(b.x,c.x))/cell),floori(maxf(a.x,maxf(b.x,c.x))/cell)+1):
			for gy in range(ceili(minf(a.y,minf(b.y,c.y))/cell),floori(maxf(a.y,maxf(b.y,c.y))/cell)+1):
				var u=((gx*cell-a.x)*(c.y-a.y)-(gy*cell-a.y)*(c.x-a.x))/det
				var w=((b.x-a.x)*(gy*cell-a.y)-(b.y-a.y)*(gx*cell-a.x))/det
				if u<-1e-5 or w<-1e-5 or u+w>1.00001: continue
				var q=Vector2i(gx,gy)
				front[q]=maxf(front.get(q,-9.),a.z+u*(b.z-a.z)+w*(c.z-a.z))
	var r=float(book.get("disc",1.06))*.5
	for m in book.motors:
		for k in 17:
			var q=Vector2i(roundi((m[0]+cos(PI*k/16.)*r)/cell),roundi(m[1]/cell))
			front[q]=maxf(front.get(q,-9.),m[2]+sin(PI*k/16.)*r)
	var wide={}
	for q in front:
		for x in [-1,0,1]:
			for y in [-1,0,1]:
				var o=q+Vector2i(x,y)
				wide[o]=maxf(wide.get(o,-9.),front[q])
	var list=[]
	var lo=Vector2i(999,999)
	var hi=-lo
	for q in wide:
		list.append(Vector3(q.x*cell,q.y*cell,wide[q]))
		lo=lo.min(q)
		hi=hi.max(q)
	list.sort_custom(func(a,b): return a.z>b.z)
	kit.probes={"list":list,"grid":wide,"lo":lo,"hi":hi,"ahead":list[0].z}
	return kit.probes

# How much farther than `frame` the body must hang to leave CLEAR before these faces; stops once it is more than `most`.
# Only the columns of the front that a part covers are felt against it, and none it cannot reach: a house has a dozen
# parts, and every ray against every part made a frame of the game three thousandths of a second longer.
static func wanted(nodes:Array,frame:Transform3D,most:float)->float:
	var ahead=frame.basis.z
	var around=AABB(frame.origin-Vector3(2.4,1.4,2.4),Vector3(4.8,2.8,4.8))
	var front:Dictionary=probes()
	var grid:Dictionary=front.grid
	var into:Transform3D=frame.affine_inverse()
	var push=0.
	for n in nodes:
		if not is_instance_valid(n): continue
		var size:AABB=n.get_aabb()
		if not (n.global_transform*size).intersects(around): continue
		var box:AABB=(into*n.global_transform)*size      # in the frame of the body
		if box.position.z>=front.ahead+CLEAR-push or solid(n.mesh)==null: continue
		var mesh:TriangleMesh=solid(n.mesh)
		var back:Transform3D=n.global_transform.affine_inverse()
		var way:Vector3=(back.basis*ahead).normalized()
		for gx in range(maxi(front.lo.x,ceili(box.position.x/CELL_-.01)),mini(front.hi.x,floori(box.end.x/CELL_+.01))+1):
			for gy in range(maxi(front.lo.y,ceili(box.position.y/CELL_-.01)),mini(front.hi.y,floori(box.end.y/CELL_+.01))+1):
				var z=grid.get(Vector2i(gx,gy))
				if z==null or box.position.z>=z+CLEAR-push: continue
				var from:Vector3=frame*Vector3(gx*CELL_,gy*CELL_,-1.3)
				var hit=mesh.intersect_ray(back*from,way)
				if not hit: continue
				var gap:float=(n.global_transform*hit.position-from).dot(ahead)-(z+1.3)
				if gap<CLEAR-push:
					push=CLEAR-gap
					if push>most: return push
	return push

# Neither link of an arm that welds `to` (in the frame of the body) goes through a face.
static func arm_free(nodes:Array,frame:Transform3D,k:int,to:Vector3)->bool:
	var s=shoulder(k)
	var q=pose(s,to,book.links[0],book.links[1])
	var elbow:Vector3=frame*q[0]
	var sting:Vector3=frame*q[1]
	return not crosses(nodes,frame*s,elbow) and not crosses(nodes,elbow,sting.move_toward(elbow,.07))

# The same wherever the body sways and bobs. held: the sting stays on the metal it welds, else it goes with the body.
static func arm_clear(nodes:Array,frame:Transform3D,k:int,to:Vector3,held:=true)->bool:
	var on:Vector3=frame*to
	# only the parts the arm can meet
	var around=AABB(frame*shoulder(k),Vector3.ZERO).grow(float(book.links[0])+.1).expand(on)
	var close=nodes.filter(func(n): return is_instance_valid(n) and (n.global_transform*n.get_aabb()).intersects(around))
	for s in SWAYS:
		var moved=frame.translated(s*SWAY)
		if not arm_free(close,moved,k,moved.affine_inverse()*on if held else to): return false
	return true

# ---------- the turret: its table, or its neck, turns right where the drone hangs ----------
# The drone goes round with the table: of all the turret only the pitch of the gun moves against it then. It hangs behind the
# gun or at a side of the table, never before the barrels, and finds what it welds in the frame of the table as at any house.
static func turning(house)->bool: return house.has_method("gun_reach")

# The house as the drone has it: here its walls stand still.
static func frame_of(house)->Transform3D: return house.global_transform*Transform3D(Basis(Vector3.UP,house.yaw),Vector3.ZERO) if turning(house) else house.global_transform

# Changes when the turret becomes another one under the drone: it starts to grow, it has grown.
static func stance(house)->int: return int(house.grow>=0.)+2*house.rank if turning(house) else 0

# How far ahead of the table to look: as far as it still goes, no farther than HEED. A target that creeps gives it no way to
# go at any moment and turns it all the same, so never less than NEAR_ the way it went last.
func heed(house)->float:
	var by:float=clampf(angle_difference(house.yaw,house.goal.x),-HEED,HEED)
	return by if absf(by)>NEAR_ else NEAR_*drift

# A place found at one turn of the table, brought to where the table is now: how far that was.
static func carry(q:Dictionary,house)->float:
	if not q.gun: return 0.
	var by:=angle_difference(q.yaw,house.yaw)
	if by==0.: return 0.
	var turn:=Basis(Vector3.UP,by)
	var c:Vector3=house.global_position
	for k in ["place","from","to","p","mark","from2","to2"]: if q.has(k): q[k]=c+turn*(q[k]-c)
	q.out=turn*q.out
	q.yaw=house.yaw
	return by

# Is a house next door in the way when the table has gone on by `by`.
static func shut(q:Dictionary,house,next_door:Array,by:float)->bool:
	if next_door.is_empty(): return false
	var turn:=Basis(Vector3.UP,by)
	var c:Vector3=house.global_position
	return wanted(next_door,Transform3D(turn*Basis(Vector3.UP,atan2(-q.out.x,-q.out.z)),c+turn*(q.place-c)),0.)>0.

# The point is no good any more, before its time: the turret has changed, or its table takes the drone into the house next door.
func stale(house)->bool:
	if goal.stance!=stance(house): return true
	if not goal.gun: return false
	if absf((goal.p-goal.mark).dot(goal.out))>MOVED: return true
	if absf(angle_difference(goal.felt,house.yaw))<.08: return false
	goal.felt=house.yaw
	return shut(goal,house,goal.next_door,heed(house))

# On the way round the table by `turn` from this angle: is it through a house next door.
func barred(frame:Transform3D,from:float,turn:float,near_:float,far:float)->bool:
	var next_door:Array=goal.get("next_door",[])
	if next_door.is_empty(): return false
	for s in [.3,.55,.8]:
		var a:float=from+turn*s
		var q:=Vector3(sin(a),0,cos(a))
		q*=lerpf(near_,far,s)/maxf(absf(q.x),absf(q.z))
		q.y=(frame.affine_inverse()*place).y
		if wanted(next_door,Transform3D(frame.basis*Basis(Vector3.UP,a+PI),frame*q),0.)>0.: return true
	return false

# No place at the turret will do: out of the reach of its barrels, on the side the rules have the drone on, the arms at rest.
func wait_(b,ground:Vector3)->Dictionary:
	var c:Vector3=b.body.global_position
	var out:=Vector3(at.x-c.x,0,at.y-c.z).normalized()
	var p:Vector3=Vector3(c.x,ground.y+lift,c.z)+out*(b.body.gun_reach()+PASS)
	return {"side":out,"out":out,"place":p,"from":p,"to":p,"p":p,"push":0.,"fits":false,"gun":false,"yaw":0.,"wait":true}

# ---------- where to hang ----------
# Once for every point of the wall (DWELL), and again when the turret changes or takes it to the house next door. The drone turns its nose
# square to the nearest side of the house; the next of the five points if a ring or the nose would be in the wall there;
# then the five moved along the same wall (nearer its middle, then farther to either end), so that it stays on the side the
# rules have it on; the next side only if nothing on this one will do. A few places a frame: until one is found the drone
# keeps the point it has.
func choose(b,ground:Vector3,dt:float):
	var i=int(clock/DWELL)
	var house=b.body
	if goal and (goal.house!=house or goal.made!=house.get("made")): goal={}
	if search and (search.house!=house or search.made!=house.get("made") or search.stance!=stance(house)): search={}
	if search.is_empty():
		if i==spot and goal and not stale(house): return
		spot=i
		begin(b,i,turning(house))
	var tries=clampi(roundi(dt*PLACES),1,12)
	while search.next<search.list.size() and search.left>0 and tries>0:
		var c:Array=search.list[search.next]
		search.next+=1
		var q=aim_at(b,c[0],c[2],c[1],ground,search.gun,search.welded,search.solid,search.next_door)
		if q.is_empty(): continue
		tries-=1
		if search.spare and search.spare[1].parked: search.left-=1
		if q.push<=FARTHER and q.fits:
			var arms=arms_at(q,house,search.welded,search.solid)
			if arms.clean:
				take(q,house,search.welded,arms)
				search={}
				return
			# good for the body, but the second arm would be in something: a few more places are tried
			if not search.spare or arms.parked and not search.spare[1].parked: search.spare=[q,arms]
		elif q.push<search.least:
			search.least=q.push
			search.best=q
	if search.next<search.list.size() and search.left>0: return
	if search.spare: take(search.spare[0],house,search.welded,search.spare[1])
	elif search.gun: take(wait_(b,ground),house,[],{"idle":[rest(0),rest(1)],"second":false,"clean":true,"parked":true})
	else:
		var best:Dictionary=search.best
		if best.is_empty(): best=boxed(b,search.list[0][0],spot%5,ground)
		take(best,house,search.welded,arms_at(best,house,search.welded,search.solid))
	search={}

# The places for one point of the wall, the most wanted first: [side, place of the middle, one of the five points].
func begin(b,i:int,gun:bool):
	var house=b.body
	var frame:Transform3D=frame_of(house)
	var local:Vector3=frame.affine_inverse()*(place if gun and place.is_finite() else Vector3(at.x,frame.origin.y,at.y))
	var sides=[Vector3.BACK,Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD]
	if gun: sides=[Vector3.FORWARD,Vector3.RIGHT,Vector3.LEFT] if local.x>0. else [Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]      # behind the gun first
	else: sides.sort_custom(func(p,q): return p.dot(local)>q.dot(local))
	var list=[]
	for side in sides:
		for middle in (1 if gun else 5):
			for k in 5: list.append([side,middle,(i+k)%5])
	var next_door=near(b)
	search={"house":house,"made":house.get("made"),"stance":stance(house),"gun":gun,"list":list,"next":0,"welded":seen(house,false),"next_door":next_door,"solid":seen(house)+next_door,"best":{},"least":INF,"spare":[],"left":5}

# One point of one side: where the body would hang, the line to the wall, how much farther it would have to be.
# shift_: which of the five places of the middle of the five points.
func aim_at(b,side:Vector3,k:int,shift_:int,ground:Vector3,gun:bool,welded:Array,solid_:Array,next_door:Array)->Dictionary:
	var house=b.body
	var c:Vector3=house.global_position
	var out:Vector3=(frame_of(house).basis*side).normalized()
	var along_=Vector3(out.z,0,-out.x)      # the -x of a body that looks at this side
	# the drum of a turret hangs over its table: it is met only higher than the rules say a turret is
	var high=ground.y+(lift-.45+UPWARD[k] if gun else minf(lift-.45+UPWARD[k],b.tall*.75))
	var from:Vector3
	var to:Vector3
	if gun: from=c+along_*clampf(ASIDE[k]*.3,-.35,.35)
	else:
		# more often on the flank that the camera sees
		var flank=along_ if along_.x+along_.z>=0. else -along_
		var lim=maxf(0.,b.half-1.)
		var middle=clampf(Vector3(at.x-c.x,0,at.y-c.z).dot(flank),minf(0.,.4-lim),maxf(0.,lim-1.3))
		var spread=clampf(lim-1.2,0.,1.8)
		from=c+flank*([middle,middle*.5,0.,spread,-spread][shift_]+ASIDE[k])
	from.y=high
	to=from
	from+=out*(b.half+3.)
	var hit=first(welded,from,to if gun else to-out*.5)
	if hit.is_empty(): return {}
	var p:Vector3=hit.p
	var place:Vector3=p+out*STAND+along_*.26
	place.y=ground.y+lift
	var frame=Transform3D(Basis(Vector3.UP,atan2(-out.x,-out.z)),place)
	var push:=wanted(solid_,frame,FARTHER)
	if push<=FARTHER:
		place+=out*push
		frame.origin=place
	var tip_=frame.affine_inverse()*p
	var fits=push<=FARTHER and tip_.distance_to(shoulder(0))<=float(book.links[0])+float(book.links[1])-.015 and arm_clear(solid_,frame,0,tip_)
	var q={"side":side,"out":out,"place":place,"from":from,"to":to,"p":p,"push":push,"fits":fits,"gun":gun,"yaw":house.yaw if gun else 0.}
	if gun and fits: q.fits=not shut(q,house,next_door,heed(house))
	return q

# No mesh anywhere: the box of the building.
func boxed(b,side:Vector3,k:int,ground:Vector3)->Dictionary:
	var out:Vector3=(b.body.global_basis*side).normalized()
	var p:Vector3=b.body.global_position+out*b.half*.9+Vector3(out.z,0,-out.x)*ASIDE[k]
	p.y=ground.y+minf(lift-.45+UPWARD[k],b.tall*.75)
	var place=p+out*STAND+Vector3(out.z,0,-out.x)*.26
	place.y=ground.y+lift
	return {"side":side,"out":out,"place":place,"from":p+out,"to":p-out,"p":p,"push":0.,"fits":false,"gun":false}

# What both arms do at this place: the second welds a point of its own or idles; an idle arm is drawn in where its
# resting place would be in a wall. parked: every idle arm has a pose that goes through nothing. clean: so it has, and
# the second arm welds or idles without being folded away.
func arms_at(q:Dictionary,house,welded:Array,solid_:Array)->Dictionary:
	var shift:Vector3=Vector3(q.out.z,0,-q.out.x)*float(book.get("pair",0.))
	var a={"idle":[rest(0),rest(1)],"from2":q.from+shift,"to2":q.to+shift,"second":false,"clean":true,"parked":true}
	var frame=Transform3D(Basis(Vector3.UP,atan2(-q.out.x,-q.out.z)),q.place)
	var free=true
	for k in (2 if upper2 else 1):
		# the resting arm with some air ahead of the sting, then the whole of its sway
		var ahead=rest(k)+Vector3(0,0,.09)
		if arm_free(solid_,frame,k,ahead) and arm_free(solid_,frame.translated(Vector3.DOWN*.06),k,ahead) and arm_clear(solid_,frame,k,rest(k),false): continue
		a.idle[k]=shoulder(k)+TUCK
		if not arm_clear(solid_,frame,k,a.idle[k],false):
			a.idle[k]=shoulder(k)+STOW
			# not a place to stay at if a better one is near: a few more are tried
			if k==1: free=false
			if not arm_clear(solid_,frame,k,a.idle[k],false): a.parked=false
	a.clean=a.parked
	if upper2==null: return a
	var hit=first(welded,a.from2,a.to2)
	if hit:
		var tip_:Vector3=frame.affine_inverse()*hit.p
		a.second=tip_.z>=.92 and tip_.z<=1.25 and tip_.distance_to(shoulder(1))<=float(book.links[0])+float(book.links[1])-.015 and arm_clear(solid_,frame,1,tip_)
	a.clean=a.parked and (a.second or free)
	return a

# The parts a line can meet: a metre wider than they are, for a door slides while the point is kept. The line of a
# point is looked along again every frame, and most parts of a house are nowhere near it.
static func on_the_way(nodes:Array,q:Dictionary)->Array:
	var out=[]
	for n in nodes:
		var box:AABB=(n.global_transform*n.get_aabb()).grow(1.)
		if box.intersects_segment(q.from,q.to)!=null or q.second and box.intersects_segment(q.from2,q.to2)!=null: out.append(n)
	return out

# The point is chosen: keep the lines to the wall.
func take(q:Dictionary,house,welded:Array,arms:Dictionary):
	goal=q
	goal.merge(arms)
	goal.house=house
	goal.made=house.get("made")
	goal.stance=stance(house)
	goal.next_door=search.next_door
	if goal.gun:
		# the lines go round with the table, so all of it is looked along
		goal.felt=goal.yaw
		goal.mark=goal.p
		goal.still=[]
		goal.nodes=on_the_way(welded,goal)
		return
	# the body of a house never moves: where the lines meet it is found once, only the other parts are looked along again
	var shell=house.get("merged")
	goal.still=[shell] if shell in welded else []
	goal.nodes=on_the_way(welded.filter(func(n): return n!=shell),goal)

# The nearer of two hits on a line that starts at `from`.
static func nearer(a:Dictionary,b:Dictionary,from:Vector3)->Dictionary:
	if a.is_empty(): return b
	if b.is_empty() or from.distance_squared_to(a.p)<=from.distance_squared_to(b.p): return a
	return b

# Where the lines meet the wall now: a door slides, the head or the neck of a turret turns under the stings. A turret, of
# either level, is looked at every frame; a door moves a hand in four frames, and the sting is eased to its point anyway.
func track():
	goal.since=goal.get("since",-1)+1
	if goal.has("wait"):
		goal.wall=false
		return
	if goal.since%LOOK and not goal.house.has_method("aim"): return
	var mesh=goal.still[0].mesh if goal.still and is_instance_valid(goal.still[0]) else null
	if mesh!=goal.get("mesh"):
		goal.mesh=mesh
		goal.fixed=first(goal.still,goal.from,goal.to)
		goal.fixed2=first(goal.still,goal.from2,goal.to2) if goal.second else {}
	var hit=nearer(goal.get("fixed",{}),first(goal.nodes,goal.from,goal.to),goal.from)
	goal.wall=not hit.is_empty()
	if goal.wall: goal.p=hit.p
	goal.erase("p2")
	if goal.second:
		var other=nearer(goal.get("fixed2",{}),first(goal.nodes,goal.from2,goal.to2),goal.from2)
		if not other.is_empty(): goal.p2=other.p

# On to `want`, round the house and not through its corners: the way is measured round the square of the footprint.
func glide_to(want:Vector3,k:float,dt:float)->Vector3:
	if place.distance_squared_to(want)<.000004: return want      # there, to two millimetres
	if home==null or not is_instance_valid(home): return place.lerp(want,k)
	var frame:Transform3D=frame_of(home)
	var back=frame.affine_inverse()
	var a:Vector3=back*place
	var b:Vector3=back*want
	var near_=maxf(absf(a.x),absf(a.z))
	if near_>home_far:
		home=null
		return place.lerp(want,k)
	var from=atan2(a.x,a.z)
	var turn=angle_difference(from,atan2(b.x,b.z))
	var far:float=maxf(absf(b.x),absf(b.z))
	if turning(home):
		# not through the barrels: the other way round. If a house next door is in that way, past the ends of the barrels.
		var gun:float=angle_difference(from,0.)
		var clear:float=home.gun_reach()+PASS
		var before:bool=gun*turn>0. and absf(gun)<absf(turn)
		if absf(turn)>.5:
			var other:float=turn-signf(turn)*TAU
			var bad:int=2*int(barred(frame,from,turn,near_,clear if before else far))+int(before)
			if bad>0 and 2*int(barred(frame,from,other,near_,far if before else clear))+int(not before)<bad:
				turn=other
				before=not before
		if before or absf(gun)<1.1: far=maxf(far,clear)
		if before and near_<clear-.1: turn=signf(turn)*clampf(absf(gun)-1.,0.,absf(turn))      # out first
	var angle=from+clampf(turn*k,-ROUND*dt,ROUND*dt)
	var q=Vector3(sin(angle),0,cos(angle))
	q*=lerpf(near_,far,k)/maxf(absf(q.x),absf(q.z))
	q.y=lerpf(a.y,b.y,k)
	return frame*q

# ground: under the drone. The body hangs where the arm reaches the wall, up to a metre or two nearer than the rules have it.
func show(dt:float,ground:Vector3):
	clock+=dt
	var want=ground+Vector3.UP*lift
	var busy:bool=mending and target!=null and is_instance_valid(target.body)
	if busy:
		home=target.body
		home_far=target.half*1.42+1.2
		choose(target,ground,dt)
		busy=not goal.is_empty()       # nothing found yet: a few frames more
	else:
		goal={}
		search={}
		spot=-1
	if not place.is_finite(): place=want
	var was=place
	if busy:
		# with the table of a turret, all of it once the drone is there
		var there:=clampf(1.5-Vector2(place.x-goal.place.x,place.z-goal.place.z).length(),0.,1.)
		var by:=carry(goal,goal.house)*there
		if by!=0.:
			var c:Vector3=goal.house.global_position
			place=c+Basis(Vector3.UP,by)*(place-c)
			heading+=by
			drift=signf(by)
		track()
		want=Vector3(goal.place.x,want.y,goal.place.z)
	place=glide_to(want,1.-exp(-dt*(5. if busy else 14.)),dt)
	var speed=(place-was)/maxf(dt,.001)
	var flat=Vector2(speed.x,speed.z)
	var look=heading
	var off=0.
	if busy:
		look=atan2(-goal.out.x,-goal.out.z)
		off=Vector2(place.x-want.x,place.z-want.z).length()
		# on its way round it keeps the nose to the house
		if off>.8: look=atan2(target.body.global_position.x-place.x,target.body.global_position.z-place.z)
	elif flat.length()>.4: look=atan2(flat.x,flat.y)
	heading=lerp_angle(heading,look,1.-exp(-dt*5.))
	# leans the way it flies
	var own=flat.rotated(heading)
	lean=lean.lerp(own.limit_length(9.)*.035,1.-exp(-dt*4.))
	body.position=place+SWAY*Vector3(sin(clock*1.7),sin(clock*2.3),cos(clock*1.3))
	body.basis=Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,lean.y)*Basis(Vector3.BACK,-lean.x)
	beacon.set_instance_shader_parameter("glow",.62+.38*sin(clock*TAU/BREATH))
	arm(dt,busy and off<.3 and absf(angle_difference(heading,look))<.2)

# ready: it has arrived and turned to the wall; only then do the arms go out.
func arm(dt:float,ready:bool):
	var back=body.transform.affine_inverse()
	var hot=false
	var hot2=false
	for k in (2 if upper2 else 1):
		var on:bool=ready and (goal.wall if k==0 else goal.has("p2"))
		var idle:Vector3=goal.idle[k] if goal else rest(k)
		var to:Vector3=back*(goal.p if k==0 else goal.p2) if on else idle
		var tip_:Vector3=point if k==0 else point2
		if not tip_.is_finite(): tip_=idle
		tip_=tip_.lerp(to,1.-exp(-dt*(30. if on and tip_.distance_to(to)<.15 else 10.)))
		if on: tip_.z=minf(tip_.z,to.z)      # never into the wall
		reach(tip_,k)
		var touches=on and ((lower if k==0 else lower2).transform*Vector3(0,0,links.y)).distance_to(to)<.07
		if k==0:
			point=tip_
			hot=touches
		else:
			point2=tip_
			hot2=touches
	# the arc strikes as the sting comes to the metal and breaks as it leaves
	heat=move_toward(heat,1.,dt*4.) if hot else 0.
	heat2=move_toward(heat2,1.,dt*4.) if hot2 else 0.
	if heat>0. or heat2>0.: burn()
	elif weld and weld.visible: douse()

func douse():
	for n in [weld,weld2,halo,halo2,glare]:
		if n: n.visible=false

func tip(k:=0)->Vector3: return body.transform*((lower if k==0 else lower2).transform*Vector3(0,0,links.y))

# A small star at each sting, sparks that fall from it, a soft light on the wall (one for both).
func spray()->MultiMeshInstance3D:
	var n=MultiMeshInstance3D.new()
	n.multimesh=MultiMesh.new()
	n.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	n.multimesh.use_colors=true
	n.multimesh.mesh=kit.spark
	n.multimesh.instance_count=(SPARKS/2 if upper2 else SPARKS)+3
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level=true
	n.extra_cull_margin=3.
	body.add_child(n)
	return n

func shine()->MeshInstance3D:
	var n=piece(kit.halo,null)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level=true
	return n

func burn():
	if weld==null:
		weld=spray()
		glare=OmniLight3D.new()
		glare.light_color=Color(.62,.84,1.)
		glare.light_specular=0.
		glare.omni_range=3.4
		glare.top_level=true
		body.add_child(glare)
		halo=shine()
		if upper2:
			weld2=spray()
			halo2=shine()
	var out:Vector3=goal.out if goal else body.global_basis*Vector3.FORWARD
	var middle=Vector3.ZERO
	var lit=0
	for k in (2 if upper2 else 1):
		var hot=heat if k==0 else heat2
		var sparks=weld if k==0 else weld2
		var ring=halo if k==0 else halo2
		sparks.visible=hot>0.
		ring.visible=hot>0.
		if hot<=0.: continue
		var p=body.get_parent_node_3d().global_transform*tip(k) if body.get_parent_node_3d() else tip(k)
		middle+=p
		lit+=1
		sparks.global_transform=Transform3D(Basis(),p)
		ring.global_transform=Transform3D(Basis.from_scale(Vector3.ONE*hot*(.95+.08*sin(clock*19.+k*2.)+.05*sin(clock*31.))),p+out*.16+Vector3.UP*.06)
		fly_sparks(sparks.multimesh,out,hot,k*.37)
	glare.visible=lit>0
	if lit>0:
		glare.global_position=middle/lit+out*.35
		glare.light_energy=maxf(heat,heat2)*(2.4+.22*sin(clock*17.)+.16*sin(clock*29.))

# later: how far behind the other sting its sparks come, so the two do not move as one.
func fly_sparks(mm:MultiMesh,out:Vector3,hot:float,later:float):
	var time=clock+later
	for i in 3:
		var b=Basis(Vector3.UP,time*2.+i*2.1)*Basis(Vector3.RIGHT,i*1.1)
		mm.set_instance_transform(i,Transform3D(b.scaled_local(Vector3(2.4,2.4,.46)*hot*(1.+.12*sin(time*21.+i*2.))),Vector3.ZERO))
		mm.set_instance_color(i,Color(1.5,2.1,2.6))
	var side=Vector3(-out.z,0,out.x)
	for i in mm.instance_count-3:
		var life=.46+.07*(i%5)
		var t=fposmod(time+i*.0913,life)
		var run=int((time+i*.0913)/life)
		var a=sin(run*12.9898+i*78.233+later*9.)
		var c=sin(run*39.346+i*11.135+later*5.)
		var u=out*(1.2+.9*absf(a))+side*c*1.3+Vector3.UP*(.6+1.1*a)
		var speed=u+Vector3.DOWN*10.*t
		var q=u*t+Vector3.DOWN*5.*t*t
		var fade=1.-t/life
		var d=speed.normalized()                # along(speed), written out
		var x=Vector3.UP.cross(d)
		x=x.normalized() if x.length_squared()>.0025 else Vector3.RIGHT
		mm.set_instance_transform(3+i,Transform3D(Basis(x,d.cross(x),d).scaled_local(Vector3(1.25,1.25,.06+.045*speed.length())*hot*sqrt(fade)),q))
		mm.set_instance_color(3+i,Color(2.4,1.25,.28).lerp(Color(1.3,.28,.03),t/life))

# Shot down: it turns over, falls on its back, lies a little and is gone. False when nothing is left of it.
func tumble(dt:float,ground:float)->bool:
	var how:Dictionary=book.get("fall",FALL)
	if down<0.:
		down=0.
		fall=-Vector3(sin(heading),0,cos(heading))*1.8+Vector3.UP*1.4
		douse()
		for n in discs: n.visible=false
		for n in [hull,upper,lower,upper2,lower2]:
			if n: n.set_instance_shader_parameter("glow",0.)
		beacon.set_instance_shader_parameter("glow",0.)
	down+=dt
	if landed<0.:
		fall.y-=15.*dt
		body.position+=fall*dt
		body.basis=Basis(Vector3.UP,2.6*dt)*body.basis*Basis(Vector3.BACK,float(how.spin)*dt)
		if body.position.y<ground+float(how.height):
			body.position.y=ground+float(how.height)
			landed=0.
	else:
		landed+=dt
		if landed>3.: body.scale=Vector3.ONE*maxf(.01,1.-(landed-3.)/.7)
		else:
			# whatever lean it had when it was hit, it comes to rest flat on its back
			var ahead=body.basis.z
			var over=Basis(Vector3.UP,atan2(ahead.x,ahead.z))*Basis(Vector3.BACK,PI)
			body.basis=body.basis.orthonormalized().slerp(over,1.-exp(-dt*18.))
	return landed<3.7
