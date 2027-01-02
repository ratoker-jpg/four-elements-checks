extends RefCounted
# Everything the battle asks about the ground, baked once on the half-metre grid of the map:
# distance to the nearest obstacle, the top of whatever stops a shell, plain squares. Plus the path grid.
const KEEP_FROM_RIM=2.2
# Marks what bake() below and the ground functions of traffic27.gd write into cache/field_*.dat. Change it whenever THEY change
# their answers; edits that only make the code faster leave it alone, or every map would be prepared again.
const BAKED="62-bare-7501f257508efe3143f107fc733b3157db876b73106436735e669c7e3"
const MapCache=preload("res://rts/map_cache.gd")
const HULL=1.35       # a path is at least this far from obstacles
var map:LandMap
var gx:int
var gz:int
var ox:float
var oz:float
var room:PackedFloat32Array
var cover:PackedFloat32Array
var paths:AStarGrid2D
var pockets=0
# The same ground for a machine that fells trees: as if there were none. flip() swaps the two, and everything here
# (space, straight, route) answers for the other kind until it is called again.
var bare:PackedFloat32Array
var bare_paths:AStarGrid2D
var flipped:=false
var water                # rts/water.gd where the match has it: the price of a node
const RAM=2.5            # how much dearer than open grass the way through a tree is
var span=55          # nodes of the path grid to each side of the middle
var file="res://cache/field.dat"

# `common`: the same in the folder of all work copies (rts/map_cache.gd), looked for second and written to first.
func _init(terrain=null,plots:Array=[],key:="",cache_file:="res://cache/field.dat",common:=""):
	if terrain==null: return          # bare ground of a check (auto/guns_test.gd)
	file=cache_file
	map=terrain
	gx=map.gx
	gz=map.gz
	ox=map.org.x
	oz=map.org.y
	map.ox=ox
	map.oz=oz
	map.fast=PackedFloat32Array()
	var stamp=key+BAKED+("-brow" if map.three else "")+str(plots)
	if not recall(stamp):
		if common!="": file=common
		if common=="" or not recall(stamp): bake(plots,stamp)
		else: MapCache.used(file)
	grid()

func recall(stamp)->bool:
	var f=FileAccess.open(file,FileAccess.READ)
	if f==null: return false
	var d=f.get_var()
	if d==null or d.stamp!=stamp: return false
	room=d.room
	bare=d.bare
	cover=d.cover
	map.plain=d.plain
	map.ground_kind=d.foot
	map.fast=d.fast
	return true

func bake(plots,stamp):
	var got=map.share(floor_rows)
	var fast:PackedFloat32Array=got[0]
	var foot:PackedByteArray=got[1]
	got=map.share(room_rows.bind(fast,foot,plots))
	room=got[0]
	bare=got[1]
	cover=got[2]
	var plain:PackedByteArray=got[3]
	# two fields that know nothing of each other
	var both=[room,bare]
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(sweep_rows.bind(both),2,-1,true))
	room=both[0]
	bare=both[1]
	map.plain=plain
	map.ground_kind=foot
	map.fast=fast
	MapCache.ready(file)
	preload("res://main.gd").store(file,{"stamp":stamp,"room":room,"bare":bare,"cover":cover,"plain":plain,"foot":foot,"fast":fast})

# These run on all threads at once: the two rules of "many threads" in land_map.gd hold here and in all they call.
func floor_rows(z0:int,z1:int)->Array:
	var fast_:=PackedFloat32Array()
	var foot_:=PackedByteArray()
	fast_.resize((z1-z0)*gx)
	foot_.resize((z1-z0)*gx)
	var i:=0
	for z:int in range(z0,z1):
		for x:int in range(gx):
			var p:=Vector2(ox+x*.5,oz+z*.5)
			fast_[i]=map.height_at(p)
			foot_[i]=map.FOOT.find(map.footing(p))
			i+=1
	return [fast_,foot_]
func room_rows(z0:int,z1:int,fast:PackedFloat32Array,foot:PackedByteArray,plots:Array)->Array:
	var hi:PackedFloat32Array=map.hi
	var slope:PackedFloat32Array=map.slope_f
	var three:bool=map.three
	var peak:PackedFloat32Array=map.peak
	var solid:PackedByteArray=map.solid
	var room_:=PackedFloat32Array()
	var bare_:=PackedFloat32Array()
	var cover_:=PackedFloat32Array()
	var plain_:=PackedByteArray()
	var size:=(z1-z0)*gx
	room_.resize(size)
	bare_.resize(size)
	cover_.resize(size)
	plain_.resize(size)
	var i:=-1
	for z:int in range(z0,z1):
		for x:int in range(gx):
			i+=1
			var k:=z*gx+x
			var p:=Vector2(ox+x*.5,oz+z*.5)
			var kind:int=solid[k]
			var here:float=fast[k]
			cover_[i]=maxf(here,LandMap.WATER)+(5. if kind==3 else (1.8 if kind==1 or kind==4 else 0.))
			# the rocks of a cliff end level with the floor above: over them a tank at the edge shoots down. Maps of two floors
			# were balanced with the edge as a wall and keep it.
			if three and kind==1 and brow(k,peak[k]): cover_[i]=maxf(here,LandMap.WATER)
			var rim:=x<5 or z<5 or x>gx-6 or z>gz-6
			var shut:bool=rim or not map.open_at(p)
			for plot:Vector2 in plots:
				if maxf(absf(p.x-plot.x),absf(p.y-plot.y))<4.6: shut=true
			var wooded:=shut
			if kind==2 and shut and not rim:
				wooded=not open_without_tree(p)
				for plot:Vector2 in plots:
					if maxf(absf(p.x-plot.x),absf(p.y-plot.y))<4.6: wooded=true
			if x==0 or z==0 or x==gx-1 or z==gz-1: continue
			if absf(fast[k+1]-here)>.5 or absf(fast[k-1]-here)>.5 or absf(fast[k+gx]-here)>.5 or absf(fast[k-gx]-here)>.5:
				shut=true
				wooded=true
			room_[i]=0. if shut else 1e6
			bare_[i]=0. if wooded else 1e6
			var high:=hi[k]>0.
			var ramp:=slope[k]>0.
			var mixed:=(hi[k+1]>0.)!=high or (hi[k+gx]>0.)!=high or (hi[k+gx+1]>0.)!=high or (slope[k+1]>0.)!=ramp or (slope[k+gx]>0.)!=ramp or (slope[k+gx+1]>0.)!=ramp
			if three and not mixed:
				var crown:=peak[k]>0.
				mixed=(peak[k+1]>0.)!=crown or (peak[k+gx]>0.)!=crown or (peak[k+gx+1]>0.)!=crown
			if not mixed and map.bridge_at(p+Vector2(.25,.25),1.): mixed=true
			if not mixed: plain_[i]=2 if foot[k]==foot[k+1] and foot[k]==foot[k+gx] and foot[k]==foot[k+gx+1] else 1
	return [room_,bare_,cover_,plain_]
# On the upper side of an edge, no farther from it than its rocks reach.
func brow(k:int,crown:float)->bool:
	if crown>0.: return crown<1.9
	var up:float=map.hi[k]
	return up>0. and up<1.9
# map.open_at() as it would be with the tree gone.
func open_without_tree(p:Vector2)->bool:
	if map.bridge_at(p): return true
	if map.bridge_at(p,.6): return false
	if map.ford_at(p): return true
	return map.sample(map.wet,p)>.8 or map.sample(map.hi,p)>0. or map.sample(map.slope_f,p)>0.

# Two sweeps of nearest obstacle points give distances good to a few centimetres.
func sweep_rows(which:int,both:Array):
	var dist:PackedFloat32Array=both[which]      # the array itself, not a copy: it is changed in place
	var wide:=gx
	# the obstacle nearest to a node so far, its column and row; no column: none yet
	var nx:=PackedInt32Array()
	var nz:=PackedInt32Array()
	nx.resize(wide*gz)
	nz.resize(wide*gz)
	var k:=0
	for z:int in range(gz):
		for x:int in range(wide):
			nx[k]=x if dist[k]==0. else -1
			nz[k]=z
			k+=1
	for back:int in range(2):
		var step:=1 if back==0 else -1
		var a:=-1*step
		var b:=-wide*step
		var c:=(-wide-1)*step
		var d:=(-wide+1)*step
		for rep:int in range(2):
			k=0 if back==0 else wide*gz-1
			for row:int in range(gz):
				var z:=row if back==0 else gz-1-row
				for col:int in range(wide):
					var best:float=dist[k]
					if best!=0.:
						var x:=col if back==0 else wide-1-col
						for s:int in range(4):
							var o:=k+(a if s==0 else (b if s==1 else (c if s==2 else d)))
							var sx:int=nx[o]
							if sx<0: continue
							var sz:int=nz[o]
							var v:=Vector2(x-sx,z-sz).length()*.5
							if v<best:
								best=v
								dist[k]=v
								nx[k]=sx
								nz[k]=sz
					k+=step

func flip():
	var a:=room
	room=bare
	bare=a
	var b:=paths
	paths=bare_paths
	bare_paths=b
	flipped=not flipped

# What a step onto a node costs: narrow places, grass and water, and for the one who fells trees the trees.
func price(p:Vector2,r:float)->float:
	var w:=1.+.35*maxf(0.,3.-r)
	if map.footing(p)=="grass": w+=.3
	if water: w=water.price(p,w)
	if flipped and wooded(p): w*=RAM
	return w
# Is it a tree and nothing else that shuts this place? Asked while flipped.
func wooded(p:Vector2)->bool:
	var k:=clampi(roundi((p.y-oz)*2.),0,gz-1)*gx+clampi(roundi((p.x-ox)*2.),0,gx-1)
	return bare[k]<HULL and room[k]>=HULL

func grid():
	lay()
	flip()
	lay()
	flip()

func lay():
	paths=AStarGrid2D.new()
	span=int(-ox*.5)-1
	paths.region=Rect2i(-span,-span,span*2+1,span*2+1)
	paths.cell_size=Vector2(2,2)
	paths.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	paths.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	paths.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	paths.update()
	for x in range(-span,span+1):
		for y in range(-span,span+1):
			var c=Vector2i(x,y)
			var p=Vector2(c)*2.
			var r=space(p)
			if r<HULL: paths.set_point_solid(c)
			else: paths.set_point_weight_scale(c,price(p,r))

	# pockets cut off from the rest of the map are not places to go to or to plan from
	var home=node_near(gate())
	var seen={home:true}
	var edge=[home]
	while edge:
		var c=edge.pop_back()
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var k=c+d
			if seen.has(k) or not paths.is_in_boundsv(k) or paths.is_point_solid(k): continue
			seen[k]=true
			edge.append(k)
	for x in range(-span,span+1):
		for y in range(-span,span+1):
			var c=Vector2i(x,y)
			if not paths.is_point_solid(c) and not seen.has(c):
				paths.set_point_solid(c)
				pockets+=1

# Open ground before the first headquarters.
func gate()->Vector2:
	var seats=map.data.get("seats",[])
	if seats.is_empty(): return Vector2(-54,-30)
	return map.pt(seats[0].at)+Vector2(sin(deg_to_rad(seats[0].yaw)),cos(deg_to_rad(seats[0].yaw)))*11.

# Distance to the nearest obstacle, smooth between the grid points.
func space(p:Vector2)->float:
	var fx:=(p.x-ox)*2.
	var fz:=(p.y-oz)*2.
	if fx<1. or fz<1. or fx>gx-3. or fz>gz-3.: return 0.
	var x:=int(fx)
	var z:=int(fz)
	var k:=z*gx+x
	fx-=x
	fz-=z
	return lerpf(lerpf(room[k],room[k+1],fx),lerpf(room[k+gx],room[k+gx+1],fx),fz)

# Away from the nearest obstacle.
func outward(p:Vector2)->Vector2:
	return Vector2(space(p+Vector2(.5,0))-space(p-Vector2(.5,0)),space(p+Vector2(0,.5))-space(p-Vector2(0,.5))).normalized()

# Can a body of this radius go straight from a to b?
func straight(a:Vector2,b:Vector2,r:float)->bool:
	var d:=b-a
	var length:=d.length()
	if length<.01: return true
	d/=length
	var s:=0.
	while s<length:
		var q:=space(a+d*s)
		if q<r: return false
		s+=maxf(.5,q-r)
	return space(b)>=r

# Free ground closest to p.
func settle(p:Vector2,r:float)->Vector2:
	if space(p)>=r: return p
	for i in range(1,90):
		var q=p+Vector2.RIGHT.rotated(i*2.4)*sqrt(i)*.9
		if space(q)>=r: return q
	return p

func node_near(p:Vector2)->Vector2i:
	var c=Vector2i((p*.5).round())
	if space(p)>.9:
		# the closest node that can be reached in a straight line
		var best=1e9
		var pick=null
		for x in range(-4,5):
			for y in range(-4,5):
				var k=c+Vector2i(x,y)
				var q=Vector2(k)*2.
				var d=q.distance_squared_to(p)
				if d>=best or not paths.is_in_boundsv(k) or paths.is_point_solid(k): continue
				if d>3. and not straight(p,q,.9): continue
				best=d
				pick=k
		if pick!=null: return pick
	for r in 7:
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				if maxi(absi(x),absi(y))<r: continue
				var k=c+Vector2i(x,y)
				if paths.is_in_boundsv(k) and not paths.is_point_solid(k): return k
	return c.clamp(Vector2i(-span,-span),Vector2i(span,span))

func route(a:Vector2,b:Vector2,blocks:=[])->PackedVector2Array:
	var from=node_near(a)
	var to=node_near(b)
	var shut=[]
	for q in blocks:
		var c=Vector2i((q*.5).round())
		for off in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var k=c+off
			if k!=from and k!=to and paths.is_in_boundsv(k) and not paths.is_point_solid(k):
				paths.set_point_solid(k)
				shut.append(k)
	var line=paths.get_point_path(from,to,true)
	for k in shut: paths.set_point_solid(k,false)
	return line

# First point where rock, a building or the ground itself stops a shell. Trees do not.
func blocked(a:Vector3,b:Vector3)->Vector3:
	var v:=b-a
	var n:=ceili(v.length()*2.)
	v/=n
	for i in range(1,n):
		a+=v
		var x:=int((a.x-ox)*2.+.5)
		var z:=int((a.z-oz)*2.+.5)
		if x<0 or z<0 or x>=gx or z>=gz or cover[z*gx+x]>a.y: return a
	return Vector3.INF

func normal(p:Vector3,d:Vector3)->Vector3:
	var x=clampi(roundi((p.x-ox)*2.),1,gx-2)
	var z=clampi(roundi((p.z-oz)*2.),1,gz-2)
	var k=z*gx+x
	var n=Vector3(cover[k-1]-cover[k+1],0.,cover[k-gx]-cover[k+gx])
	return n.normalized() if n.length_squared()>.0001 else -d

# Include the endpoint even for a frame shorter than one terrain cell.
func cast(a:Vector3,b:Vector3)->Vector3:
	var n:=maxi(1,ceili(a.distance_to(b)*2.))
	for i in range(1,n+1):
		var p:=a.lerp(b,float(i)/n)
		var x:=roundi((p.x-ox)*2.)
		var z:=roundi((p.z-oz)*2.)
		if x<0 or z<0 or x>=gx or z>=gz or cover[z*gx+x]>p.y: return p
	return Vector3.INF

