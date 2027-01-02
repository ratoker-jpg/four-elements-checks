class_name LandMap
extends RefCounted
# Map file -> relief, queries and meshes. Distances in the file are cells (4 m), see map.json.
# Three sheets lie on a .5 m grid: low ground (with river beds), ramps, plateaus.
# A map with a "2" in its levels has a fourth one, the third floor: 8 m, its edge is `peak`, its outlines `crests`. Everything raised
# is `hi`, the third floor too; `peak` is empty on a map of two floors and nothing of the third is asked there.
# height_at() takes the highest sheet, the meshes are cut from the same numbers.
const CELL=4.
const STEP=.5
const TOP=4.
const WATER=-1.
const FAR=99.

var rotational:=false      # a big map made of equal parts, see `sym`
var legacy:=false          # the first such map: its noise is not symmetric by itself, one half is copied
var sym:Array[Transform2D]=[Transform2D.IDENTITY]   # what the map is equal to itself under
const SYMMETRY={"turn2":[[-1,0,0,-1]],"mirror":[[-1,0,0,1]],"turn4":[[-1,0,0,-1],[0,1,-1,0],[0,-1,1,0]],"cross":[[-1,0,0,-1],[-1,0,0,1],[1,0,0,-1]]}
var grey=Shapes.ink("rock",Shapes.ROCK)
var data:Dictionary
var org:Vector2
var cells:Vector2i
var gx:int
var gz:int
var count:int
var rng=RandomNumberGenerator.new()
var wave=FastNoiseLite.new()
var fine=FastNoiseLite.new()
var ramps=[]
var rivers=[]
var bridges=[]
var fords=[]
var shoal:PackedFloat32Array      # 1 on a ford, fades to 0 up and down the stream
var roads=[]
var rims=[]                      # plateau outlines, high ground on the right hand side of the walk
var hi:PackedFloat32Array        # distance to the plateau edge, positive on the plateau
var three:=false                 # the map has a third floor
var crests=[]                    # its outlines
var peak:PackedFloat32Array      # the same distance for it
var heel:PackedFloat32Array      # what `foot` is for the second floor: the dark line under the cliffs of the third
var low:PackedFloat32Array       # height of the low sheet
var slope_h:PackedFloat32Array   # height and extent of the ramp sheet
var slope_f:PackedFloat32Array
var wet:PackedFloat32Array       # distance to the water line, negative in water
var wet_s:PackedFloat32Array
var wet_t:PackedFloat32Array
var dirt:PackedFloat32Array      # distance to the edge of a road, negative on it
var dirt_top:PackedFloat32Array  # the same on the plateau: only the mouth of a ramp counts
var rut:PackedFloat32Array
var ao:PackedFloat32Array
var foot:PackedFloat32Array      # rock foot darkening, low sheet only
var solid:PackedByteArray        # 1 rock, 2 tree, 3 building, 4 ore
var shore=[]                     # stones standing in water: x, z, radius
var sheets={}                    # name -> ArrayMesh
# Every tree by itself: [x, z, blocked radius, name of its MultiMesh in the scenery, number in it, mesh kind].
# To fell one: hide that instance, clear kind 2 within the radius and occupy() its neighbours again.
var trees=[]
var bushes=[]            # the same list of bushes, see put_bush() of main.gd
var deck_faces=PackedVector3Array()
var turf:SurfaceTool

func _init(path:String,saved=null):
	data=JSON.parse_string(FileAccess.get_file_as_string(path))
	rotational=bool(data.get("rotation",false))
	legacy=rotational and not data.has("symmetry")
	if rotational:
		for q in SYMMETRY[data.get("symmetry","turn2")]: sym.append(Transform2D(Vector2(q[0],q[2]),Vector2(q[1],q[3]),Vector2.ZERO))
	rng.seed=int(data.get("seed",238))
	for f in [wave,fine]:
		f.seed=int(rng.seed)
		f.noise_type=FastNoiseLite.TYPE_SIMPLEX
		f.fractal_type=FastNoiseLite.FRACTAL_NONE
	wave.frequency=.085
	fine.frequency=.62
	cells=Vector2i(data.levels[0].length(),data.levels.size())
	org=Vector2(data.origin[0],data.origin[1])*CELL
	gx=int(cells.x*CELL/STEP)+1
	gz=int(cells.y*CELL/STEP)+1
	count=gx*gz
	three=data.levels.any(func(row): return row.contains("2"))
	for q in data.get("ramps",[]):
		var down={"+x":Vector2(1,0),"-x":Vector2(-1,0),"+z":Vector2(0,1),"-z":Vector2(0,-1)}[q.down]
		var size=Vector2(q.size[0],q.size[1])*CELL
		var mid=pt(q.cell)+size*.5
		var along=absf(size.dot(down))
		ramps.append({"top":mid-down*along*.5,"down":down,"side":Vector2(-down.y,down.x),"long":along,"half":absf(size.x*down.y)*.5+absf(size.y*down.x)*.5,"base":0.})
		if three and level_of(Vector2i(((mid-down*(along*.5+CELL*.5)-org)/CELL).floor()))=="2": ramps[-1].base=TOP

	for q in data.get("rivers",[]): rivers.append({"line":spline(q.points),"half":q.width*CELL*.5,"swell":[]})
	# wide places: `add` cells to each side, full within `inner` cells along the stream, gone at `outer`
	for q in data.get("rivers",[]):
		var r=rivers[data.rivers.find(q)]
		for w in q.get("swell",[]):
			var at=pt(w.at)
			r.swell.append([at,stream(r.line,at),w.add*CELL,w.inner*CELL,w.outer*CELL])
	for q in data.get("bridges",[]): add_bridge(q)
	for q in data.get("fords",[]): add_ford(q)
	for r in ramps: keep_gap(r)
	for q in data.get("roads",[]): roads.append({"line":spline(q.points if rotational else thread(q.points)),"half":q.get("width",.85)*CELL*.5})
	if saved:
		for k in KEEP: set(k,saved[k])
		if three: peak=saved.peak
		return
	fields()
	outline()
	relief()
# Everything the queries need. Saved next to the project, see main.gd stage().
const KEEP=["hi","low","slope_h","slope_f","wet","dirt","dirt_top","ao","shoal","solid","stones","trees","bushes"]
func memory()->Dictionary:
	var d={}
	for k in KEEP: d[k]=get(k)
	if three: d.peak=peak
	return d

func pt(q)->Vector2: return Vector2(q[0],q[1])*CELL
# A place and its twins on the other parts of the map, itself first.
func images(p:Vector2)->Array: return sym.map(func(t): return t*p)
# Noise that is the same at all twins and has no seam between the parts.
func waves(p:Vector2,k:=1.,off:=Vector2.ZERO)->float: return even_noise(wave,p,k,off)
func fines(p:Vector2,k:=1.,off:=Vector2.ZERO)->float: return even_noise(fine,p,k,off)
func even_noise(n:FastNoiseLite,p:Vector2,k:float,off:Vector2)->float:
	if legacy or sym.size()==1: return n.get_noise_2dv(p*k+off)
	var sum:=0.
	for t:Transform2D in sym: sum+=n.get_noise_2dv((t*p)*k+off+Vector2(37.,11.))
	return sum/sqrt(float(sym.size()))
func node(i:int)->Vector2: return org+Vector2(i%gx,i/gx)*STEP
# The same for the threads (see share): the place of a node by its column and row.
func spot(x:int,z:int)->Vector2: return org+Vector2(x,z)*STEP
# Direction of the stream next to a point.
func stream(line:PackedVector2Array,p:Vector2)->Vector2:
	var best=0
	for i in line.size()-1:
		if p.distance_squared_to(line[i])<p.distance_squared_to(line[best]): best=i
	return (line[mini(best+1,line.size()-1)]-line[maxi(best-1,0)]).normalized()
func nearest_on(line:PackedVector2Array,p:Vector2)->float:
	var d=INF
	for q in line: d=minf(d,p.distance_squared_to(q))
	return d
func river_half(r:Dictionary,p:Vector2)->float:
	var h:float=r.half
	for w:Array in r.swell:
		var at:Vector2=w[0]
		var way:Vector2=w[1]
		var add:float=w[2]
		var inner:float=w[3]
		var outer:float=w[4]
		if p.distance_to(at)<outer*1.6: h+=add*(1.-smoothstep(inner,outer,absf((p-at).dot(way))))
	return h
func filled(v:float)->PackedFloat32Array:
	var a=PackedFloat32Array()
	a.resize(count)
	a.fill(v)
	return a

# Catmull-Rom through the points, then even 0.8 m steps.
func spline(points)->PackedVector2Array:
	var p=[]
	for q in points: p.append(pt(q))
	var raw=PackedVector2Array()
	for i in p.size()-1:
		var a=p[maxi(i-1,0)]
		var d=p[mini(i+2,p.size()-1)]
		for k in 24: raw.append(p[i].cubic_interpolate(p[i+1],a,d,k/24.))
	raw.append(p[-1])
	return even(raw,.8)

func even(raw:PackedVector2Array,step:float)->PackedVector2Array:
	var out=PackedVector2Array([raw[0]])
	var left=step
	for i in raw.size()-1:
		var a=raw[i]
		var b=raw[i+1]
		var l=a.distance_to(b)
		var at=0.
		while l-at>=left:
			at+=left
			out.append(a.lerp(b,at/l))
			left=step
		left-=l-at
	if out[-1].distance_to(raw[-1])>.05: out.append(raw[-1])
	return out

# ---------- rules for the approach to a bridge ----------
const GAP=6.        # level ground between the end of a bridge and the foot of a ramp
const FLARE=7.      # the road widens to the deck over this length
const CLEAR=1.7     # no stones this close to the sides of a deck

# A ramp that ends too close to a bridge moves up the slope by whole cells; the cut in the plateau follows it.
func keep_gap(r):
	for b in bridges:
		if absf(b.dir.dot(r.down))<.9: continue
		var q=ramp_local(r,b.at)
		if absf(q.y)>r.half+b.half or q.x<r.long*.5: continue
		var gap=q.x-b.long*.5-r.long
		if gap<GAP:
			var n=ceilf((GAP-gap)/CELL)
			r.top-=r.down*n*CELL
			print("ramp moved ",n," cells up the slope: the bridge was ",snappedf(gap,.1)," m away")

# The road runs along the axis of every bridge and ramp it passes, and stays straight for a while on both sides.
func thread(points:Array)->Array:
	var p=[]
	for q in points: p.append(pt(q))
	var gates=[]
	for r in ramps: gates.append([r.top+r.down*r.long*.5,r.down,r.long*.5,r.half,1.5])
	for b in bridges: gates.append([b.at,b.dir,b.long*.5,b.half,FLARE+1.])
	for f in fords: gates.append([f.at,f.dir,f.reach,f.half,2.])
	for g in gates:
		var hit=-1
		for i in p.size()-1:
			var a=(p[i]-g[0]).dot(g[1])
			var b=(p[i+1]-g[0]).dot(g[1])
			if (a<0.)==(b<0.): continue
			var m=p[i].lerp(p[i+1],a/(a-b))
			if absf((m-g[0]).dot(g[1].orthogonal()))<g[3]+3.: hit=i
		if hit<0: continue
		var way=signf((p[hit+1]-p[hit]).dot(g[1]))
		var reach=g[2]+g[4]
		var near=func(v): return absf((v-g[0]).dot(g[1]))<reach+2. and absf((v-g[0]).dot(g[1].orthogonal()))<g[3]+6.
		var a=hit
		while a>0 and near.call(p[a]): a-=1
		var b=hit+1
		while b<p.size()-1 and near.call(p[b]): b+=1
		var mid=[]
		for t in [-reach,-g[2],0.,g[2],reach]: mid.append(g[0]+g[1]*way*t)
		# a road that starts or ends inside the gate keeps its own end
		var head=p.slice(0,a+1) if not near.call(p[a]) else []
		var tail=p.slice(b) if not near.call(p[b]) else []
		p=head+mid+tail
	var out=[]
	for v in p: out.append([v.x/CELL,v.y/CELL])
	return out

# Bare ground in front of a bridge: as wide as the deck at the sill, then down to the road or up to a ramp ahead.
func approach(p:Vector2)->float:
	var best:=FAR
	for b:Dictionary in bridges:
		var at:Vector2=b.at
		var dir:Vector2=b.dir
		var side:Vector2=b.side
		var length:float=b.long
		var deck:float=b.half
		var q:=Vector2((p-at).dot(dir),(p-at).dot(side))
		var t:=absf(q.x)-length*.5
		if t<-2. or t>FLARE+2. or absf(q.y)>deck+6.: continue
		var end:Vector2=at+dir*signf(q.x)*length*.5
		var goal:=0.
		for r:Dictionary in roads:
			var h:float=r.half
			goal=maxf(goal,h)
		var long:=FLARE
		for r:Dictionary in ramps:
			var k:=ramp_local(r,end)
			var far:float=r.long
			var half:float=r.half
			var down:Vector2=r.down
			if k.x>far and k.x<far+FLARE*1.6 and absf(k.y)<half and absf(down.dot(dir))>.9 and (end-at).dot(down)<0.:
				goal=half+.4
				long=k.x-far
		var wide:=lerpf(deck-.3,goal,smoothstep(1.2,long,t))
		best=minf(best,maxf(absf(q.y)-wide,t-long))
	return best
func on_approach(p:Vector2,r:float)->bool:
	if ford_at(p,r*.6): return true
	for b in bridges:
		var q=Vector2((p-b.at).dot(b.dir),(p-b.at).dot(b.side))
		if absf(q.x)<b.long*.5+FLARE*.75 and absf(q.y)<b.half+CLEAR+r: return true
	return false

# ---------- ford ----------
const FORD_DEPTH=.35    # water over the stones
const FORD_SLOPE=8.     # length of the way down from the bank to the bed
const FORD_FADE=3.      # the raised bed falls off to the river bed over this length
func add_ford(q):
	var at=pt(q.at)
	var best=FAR
	var dir=Vector2.RIGHT
	var half=3.
	for r in rivers:
		for i in r.line.size()-1:
			var d=at.distance_to(r.line[i])
			if d<best:
				best=d
				at=r.line[i]
				dir=(r.line[i+1]-r.line[i]).normalized().orthogonal()
				half=r.half
				best=pt(q.at).distance_to(at)
	if q.has("angle"): dir=Vector2.from_angle(deg_to_rad(q.angle))
	if dir.y<0: dir=-dir
	if q.has("island"): at=pt(q.at)
	var flat=maxf(.8,half-1.6)
	var f={"at":at,"dir":dir,"side":Vector2(-dir.y,dir.x),"half":maxf(2.,q.get("width",2.))*CELL*.5,"flat":flat,"reach":flat+FORD_SLOPE,"shore":0.}
	# where the way down meets the water
	while ford_bed(f,f.shore)<WATER: f.shore+=.02
	f.pool=q.has("island")
	if f.pool:
		f.island=q.island*CELL
		var near_line=rivers[0].line
		for r in rivers: if nearest_on(r.line,f.at)<nearest_on(near_line,f.at)-.01: near_line=r.line
		f.along=stream(near_line,f.at)
		f.round=q.get("round",false)      # several streams meet here: the bed comes up all around
		f.across=q.get("across",0.)*CELL    # how far from the middle the raised bed may reach over the stream, 0: no limit
	fords.append(f)
func ford_local(f:Dictionary,p:Vector2)->Vector2:
	var at:Vector2=f.at
	var dir:Vector2=f.dir
	var side:Vector2=f.side
	return Vector2((p-at).dot(dir),(p-at).dot(side))
func ford_bed(f,t:float)->float:
	var x=clampf((absf(t)-f.flat)/FORD_SLOPE,0.,1.)
	var k=.2
	var y=x*x/(2*k) if x<k else (1-k-(1-x)*(1-x)/(2*k) if x>1-k else x-k*.5)
	return (WATER-FORD_DEPTH)*(1.-y/(1-k))
# The lane of a ford, dry ways down included.
func ford_at(p:Vector2,margin:=0.)->Variant:
	for f:Dictionary in fords:
		var q:=ford_local(f,p)
		var pool:bool=f.pool
		if pool:
			# open from bank to bank wherever the bed is fully raised, the island included
			if sample(shoal,p)>.9 and sample(wet,p)<1.+margin: return [f,q]
			continue
		var reach:float=f.reach
		var half:float=f.half
		if absf(q.x)<reach+margin and absf(q.y)<half+margin: return [f,q]
	return null
func ford_dirt(p:Vector2)->float:
	var best:=FAR
	if rotational: return best
	for f:Dictionary in fords:
		var q:=ford_local(f,p)
		var bank:float=f.shore
		var reach:float=f.reach
		var half:float=f.half
		var t:=absf(q.x)-bank
		if absf(q.x)>reach+3. or absf(q.y)>half+6.: continue
		var goal:=0.
		for r:Dictionary in roads:
			var h:float=r.half
			goal=maxf(goal,h)
		best=minf(best,maxf(absf(q.y)-lerpf(half-.2,goal,smoothstep(1.5,reach-bank+1.5,t)),absf(q.x)-reach-1.5))
	return best
# Raises the river bed and opens the banks; `wet` and the bed stay in step with the new water line.
func dig_fords():
	shoal=filled(0.)
	for f in fords:
		if f.pool:
			dig_pool(f)
			continue
		var reach=f.reach+f.half+FORD_FADE
		for i in count:
			var p=node(i)
			if p.distance_to(f.at)>reach*1.2: continue
			var q=ford_local(f,p)
			if absf(q.x)>f.reach: continue
			var m=1.-smoothstep(f.half,f.half+FORD_FADE,absf(q.y))
			if m<=0.: continue
			# an uneven water line, flat again at the top of the way down
			var t=absf(q.x)+waves(p,1.4,Vector2(50,0))*.62*(1.-smoothstep(f.shore,f.reach,absf(q.x)))
			low[i]=lerpf(low[i],ford_bed(f,t),m)
			wet[i]=lerpf(wet[i],t-f.shore,m)
			shoal[i]=maxf(shoal[i],m)
# The stream itself spreads (see `swell`), here only its bed comes up: the water line stays one smooth curve.
const POOL_FADE=6.5
func dig_pool(f):
	for i in count:
		var p=node(i)-f.at
		if wet[i]>14. or absf(p.x)>f.half*2.+(0. if legacy else 14.): continue
		var m=1.-smoothstep(f.half,f.half+POOL_FADE,p.length() if f.round else absf(p.dot(f.along)))
		if f.across>0.: m*=1.-smoothstep(f.across,f.across+3.,absf(p.dot(f.along.orthogonal())))
		if m<=0.: continue
		var w=wet[i]
		# beaches instead of steep banks
		low[i]=lerpf(bed(w),ford_bed(f,maxf(0.,f.shore+w)),m)
		if w>0.: w=lerpf(w,w*.8,m)
		var isle=-FAR
		if f.island>0.:
			isle=f.island-p.length()+(wave.get_noise_2d(p.x*1.3+90.,p.y*1.3) if legacy else waves(node(i),1.3,Vector2(90,0)))*1.1
			if isle>-5.: low[i]=maxf(low[i],WATER-FORD_DEPTH+.95*smoothstep(-3.3,4.2,isle))
		wet[i]=maxf(w,minf(isle,.62+.5*(fine.get_noise_2dv(p*.55) if legacy else fines(node(i),.55))))
		shoal[i]=maxf(shoal[i],m)
func pool_stones(st:SurfaceTool,f):
	var z=-f.half
	while z<f.half:
		var x=-f.half-2.
		while x<f.half+2.:
			var p=f.at+Vector2(x+rng.randf_range(-.6,.6),z+rng.randf_range(-.6,.6))
			x+=1.75
			var w=sample(wet,p)
			# drifts of flat stones with clean sand between them
			if w>-.5 or sample(shoal,p)<.85 or p.distance_to(f.at)<f.island-1.: continue
			if rng.randf()>.16+.75*smoothstep(-.05,.4,wave.get_noise_2d(p.x*1.1+30.,p.y*1.6)): continue
			var size=rng.randf_range(.75,1.7)
			plate(st,Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(p.x,sample(low,p),p.y)),size,size*rng.randf_range(.65,.95))
		z+=1.75
	# boulders: at both ends of the island and in the rapids where the deep water begins
	for s in [1.,-1.]:
		if f.island>0.:
			for q in [[7.6,.79,.7,7],[7.9,.62,.42,1]] if f.round else [[8.9,-.22,1.2,7],[9.3,.14,.85,0],[10.6,-.05,.6,1],[10.7,.3,.42,3],[9.5,-.5,.45,6]]:
				put_stone(f.at+Vector2.from_angle(q[1])*q[0]*s,q[2],q[3],rng.randf()*TAU)
				if f.round: put_stone(f.at+Vector2.from_angle(q[1]+PI*.5)*q[0]*s,q[2],q[3],rng.randf()*TAU)
		rapids(f,f.along*s)
		if f.round: rapids(f,f.along.orthogonal()*s)
func rapids(f,down:Vector2):
	var side=f.along.orthogonal() if not f.round else down.orthogonal()
	for k in 9:
		var a=f.at+down*(f.half+rng.randf_range(2.6,6.5))
		var p=a+side*((k-4)*1.9+rng.randf_range(-.6,.6))
		if sample(wet,p)<-.2 and sample(shoal,p)<.8:
			var size=rng.randf_range(.5,1.15)
			put_stone(p,size,[0,1,3,6,7][rng.randi()%5],rng.randf()*TAU)
			# they stand on others that nobody sees
			stones[-1][1]=WATER-.3*size
			shore.append(Vector3(p.x,p.y,size*.95))
# Broad flat stones on the bed. Nothing in the lane stands higher than 0.1 m.
func ford_stones(st:SurfaceTool):
	for f in fords:
		if f.pool:
			pool_stones(st,f)
			continue
		var long=f.shore+.9
		var t=-long
		var row=0
		while t<long:
			var deep=rng.randf_range(1.15,1.5)
			var s=-f.half+.25+rng.randf_range(0.,.5)
			while s<f.half-.6:
				var w=rng.randf_range(1.15,1.85)
				if s+w>f.half+.1: break
				var edge=absf(t+deep*.5)/long
				if rng.randf()>.16+.6*pow(edge,6.):
					var p=f.at+f.dir*(t+deep*.5+rng.randf_range(-.12,.12))+f.side*(s+w*.5)
					var a=sample(low,p)
					if rotational and a>WATER+.18:
						s+=w
						continue
					var tilt=(sample(low,p+f.dir*.45)-sample(low,p-f.dir*.45))/.9
					var along=Vector3(f.dir.x,tilt,f.dir.y).normalized()
					var across=Vector3(f.side.x,0,f.side.y)
					var up=along.cross(across)
					if up.y<0.: up=-up
					var b=Basis(across,up,across.cross(up))
					plate(st,Transform3D(b.rotated(up,rng.randf_range(-.12,.12)),Vector3(p.x,a,p.y)),w-.16,deep-.16)
				s+=w
			t+=deep
			row+=1
		# boulders mark both edges of the lane
		for e in [-1.,1.]:
			t=-f.shore-1.5
			while t<f.shore+1.5:
				var size=rng.randf_range(.45,.95)
				var p=f.at+f.dir*t+f.side*e*(f.half+size*1.25+rng.randf_range(.35,.9))
				if rng.randf()<.62 and not bridge_at(p,2.) and inside(p,1.3): put_stone(p,size,rng.randi()%Shapes.STONES,rng.randf()*TAU)
				t+=rng.randf_range(1.3,2.3)
func plate(st,xf:Transform3D,w:float,d:float):
	var planes=[Plane(Vector3.UP,rng.randf_range(.05,.08)),Plane(Vector3.DOWN,.25)]
	for i in 8:
		var a=i*TAU/8+rng.randf_range(-.16,.16)
		var n=Vector3(cos(a),0,sin(a))
		planes.append(Plane(n,Vector2(n.x*w*.5,n.z*d*.5).length()*rng.randf_range(.9,1.)))
		var m=(n+Vector3.UP*1.2).normalized()
		planes.append(Plane(m,m.dot(Vector3(n.x*w*.5,.07,n.z*d*.5))-.035))
	Shapes.cut(st,planes,xf,Shapes.ink("bed",Color("a89e96")).lerp(Shapes.ink("bed2",Color("8f8a8c")),rng.randf()),rng,{"dark":.9,"edge":.05,"gain":1.08,"spread":.09})

# ---------- many threads ----------
# The rows of the grid are shared out between the threads. work(z0,z1) returns the new pieces of the arrays for its rows
# and only reads what is common, so the result is the same to the last digit as one row after another.
# Whatever runs in there obeys two rules, or the game goes down once in some hundred maps:
#   every value that is reckoned with or compared has a type: a number out of a dictionary goes into a typed variable first;
#   no / and no % between whole numbers, not even typed ones.
# Any other operator is replaced in the code of the function by its fast form when it runs for the first time, and the engine (4.8,
# gdscript_vm.cpp, OPCODE_OPERATOR) marks it as ready before it writes the address: a second thread there at that moment calls
# nothing. tools/threads.py reads the functions named *_rows and all they call and says where a rule is broken.
func share(work:Callable)->Array:
	var bands:=mini(gz,OS.get_processor_count()*3)
	var edge:=PackedInt32Array()
	for i in bands+1: edge.append(gz*i/bands)
	var got:=[]
	got.resize(bands)
	var lock:=Mutex.new()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(share_rows.bind(work,edge,got,lock),bands,-1,true))
	var out:=[]
	for k in got[0].size():
		var whole=got[0][k]
		for i in range(1,bands): whole.append_array(got[i][k])
		out.append(whole)
	return out
func share_rows(i:int,work:Callable,edge:PackedInt32Array,got:Array,lock:Mutex):
	var z0:int=edge[i]
	var z1:int=edge[i+1]
	var piece:Array=work.call(z0,z1)
	lock.lock()
	got[i]=piece
	lock.unlock()
# Nearest distance, walked length and side offset of every grid node within `reach` of a line. `bias` is added to the
# distance: a number, or what a river says about the place (river_edge).
func stamp(line:PackedVector2Array,reach:float,dist:PackedFloat32Array,bias:float,river:={},along=null,across=null):
	var two:=along!=null
	var a:PackedFloat32Array=along if two else PackedFloat32Array()
	var b:PackedFloat32Array=across if two else PackedFloat32Array()
	var got=share(stamp_rows.bind(line,reach,dist,bias,river,two,a,b))
	return got if two else [got[0],null,null]
func river_edge(r:Dictionary,p:Vector2)->float: return -river_half(r,p)+waves(p,1.9)*.75
func stamp_rows(z0:int,z1:int,line:PackedVector2Array,reach:float,all_dist:PackedFloat32Array,bias:float,river:Dictionary,two:bool,all_along:PackedFloat32Array,all_across:PackedFloat32Array)->Array:
	var from:=z0*gx
	var dist:=all_dist.slice(from,z1*gx)
	var along:=all_along.slice(from,z1*gx) if two else PackedFloat32Array()
	var across:=all_across.slice(from,z1*gx) if two else PackedFloat32Array()
	var wild:=not river.is_empty()
	var walked:=0.
	for i:int in line.size()-1:
		var a:Vector2=line[i]
		var b:Vector2=line[i+1]
		var ab:=b-a
		var l2:=ab.length_squared()
		var box0:=((a.min(b)-org-Vector2(reach,reach))/STEP).floor()
		var box1:=((a.max(b)-org+Vector2(reach,reach))/STEP).ceil()
		for z:int in range(maxi(z0,int(box0.y)),mini(z1-1,int(box1.y))+1):
			for x:int in range(maxi(0,int(box0.x)),mini(gx-1,int(box1.x))+1):
				var p:=org+Vector2(x,z)*STEP
				var t:=clampf((p-a).dot(ab)/l2,0.,1.)
				var d:=p.distance_to(a+ab*t)
				if d>reach: continue
				var k:=z*gx+x-from
				var v:=d+(river_edge(river,p) if wild else bias)
				var old:float=dist[k]
				if v<old:
					dist[k]=v
					if two:
						along[k]=walked+sqrt(l2)*t
						across[k]=d*signf(ab.cross(p-a))
		walked+=sqrt(l2)
	return [dist,along,across] if two else [dist]

func ramp_local(r:Dictionary,p:Vector2)->Vector2:
	var top:Vector2=r.top
	var down:Vector2=r.down
	var side:Vector2=r.side
	return Vector2((p-top).dot(down),(p-top).dot(side))
func ramp_height(r:Dictionary,a:float)->float:
	var long:float=r.long
	var t:=clampf(a/long,0.,1.)
	var k:=.15
	var s:float=t*t/(2.*k) if t<k else (1.-k-(1.-t)*(1.-t)/(2.*k) if t>1.-k else t-k*.5)
	var base:float=r.base
	return lerpf(TOP-.02,-.02,s/(1.-k))+base
func ramp_box(r:Dictionary,p:Vector2,more:=0.)->float:
	var q:=ramp_local(r,p)
	var half:float=r.half
	var long:float=r.long
	var d:=Vector2(absf(q.y)-half-more,absf(q.x-long*.5)-long*.5-1.2)
	return Vector2(maxf(d.x,0.),maxf(d.y,0.)).length()+minf(maxf(d.x,d.y),0.)

# Walls keep clear of the drive, elsewhere the edge wanders.
func wander(p:Vector2)->float:
	if legacy and p.y>0.: p=-p
	var v:=waves(p)*1.15
	for r:Dictionary in ramps:
		var box:=ramp_box(r,p)
		v=lerpf(-1.,v,smoothstep(.6,2.8,absf(box)) if box>0. else 0.)
	return v

func fields():
	wet=filled(FAR); wet_s=filled(0.); wet_t=filled(0.)
	dirt=filled(FAR); rut=filled(FAR)
	var spare=filled(0.)
	for r in rivers:
		var widest=0.
		for w in r.swell: widest=maxf(widest,w[2])
		var got=stamp(r.line,r.half+widest+7.,wet,0.,r,wet_s,wet_t)
		wet=got[0]; wet_s=got[1]; wet_t=got[2]
	for r in roads:
		var got=stamp(r.line,r.half+6.,dirt,-r.half,{},spare,rut)
		dirt=got[0]; spare=got[1]; rut=got[2]
	dirt=share(sill_rows)[0]
	# trampled yards: where a road ends, machines turn
	for y in data.get("yards",[]):
		var at=pt(y.at)
		var size=pt(y.size)
		var a=((at-org-size-Vector2(6,6))/STEP).floor().clamp(Vector2.ZERO,Vector2(gx-1,gz-1))
		var b=((at-org+size+Vector2(6,6))/STEP).ceil().clamp(Vector2.ZERO,Vector2(gx-1,gz-1))
		for z in range(a.y,b.y+1):
			for x in range(a.x,b.x+1):
				var k=z*gx+x
				var p=node(k)
				var q=-p if legacy and at.y>=0. else p
				dirt[k]=minf(dirt[k],(((p-at)/size).length()-1.)*minf(size.x,size.y)+waves(q,1.6)*.8)
	# without a sign the side offset stays continuous where two roads meet
	for i in count: rut[i]=absf(rut[i])
	var bare=share(mouth_rows)
	dirt=bare[0]
	dirt_top=bare[1]
func sill_rows(z0:int,z1:int)->Array:
	var part:=dirt.slice(z0*gx,z1*gx)
	var k:=0
	for z:int in range(z0,z1):
		for x:int in range(gx):
			var p:=spot(x,z)
			part[k]=minf(part[k],minf(approach(p),ford_dirt(p)))
			k+=1
	return [part]
func mouth_rows(z0:int,z1:int)->Array:
	var part:=dirt.slice(z0*gx,z1*gx)
	var top:=part.duplicate()
	var k:=0
	for z:int in range(z0,z1):
		for x:int in range(gx):
			var p:=spot(x,z)
			for r:Dictionary in ramps:
				# the mouth narrows towards the road, below it the whole width is bare
				var q:=ramp_local(r,p)
				var d:=ramp_box(r,p,lerpf(-3.4,.9,smoothstep(-1.,6.5,q.x)))
				part[k]=minf(part[k],d)
				# the foot of a way to the third floor lies on the second
				var base:float=r.base
				top[k]=minf(top[k],d if base>0. else maxf(d,q.x-2.5))
			k+=1
	return [part,top]

func level_of(c:Vector2i)->String:
	c=c.clamp(Vector2i.ZERO,cells-Vector2i.ONE)
	return data.levels[c.y][c.x]
# Does the cell stand above `base`: 0 the second floor and the third, TOP the third alone. A ramp is cut out of the floor it leads to.
func is_high(c:Vector2i,base:=0.)->bool:
	if c.x< -2 or c.y< -2 or c.x>cells.x+1 or c.y>cells.y+1: return false
	c=c.clamp(Vector2i.ZERO,cells-Vector2i.ONE)
	var mid=org+(Vector2(c)+Vector2(.5,.5))*CELL
	for r in ramps:
		if r.base!=base: continue
		var q=ramp_local(r,mid)
		if q.x>0 and q.x<r.long and absf(q.y)<r.half: return false
	return level_of(c)>=("1" if base==0. else "2")

# Cell borders between levels -> closed outlines -> rounded corners -> distance field.
func outline():
	rims=outlines(0.)
	hi=edge_of(rims)
	if three:
		crests=outlines(TOP)
		peak=edge_of(crests)
func edge_of(loops:Array)->PackedFloat32Array:
	var field=filled(9.)
	for rim in loops: field=stamp(rim,9.,field,0.)[0]
	# inside or outside: crossings along each row
	return share(inside_rows.bind(field,loops))[0]
func outlines(base:float)->Array:
	var loops=[]
	var next={}
	for z in range(-2,cells.y+2):
		for x in range(-2,cells.x+2):
			var c=Vector2i(x,z)
			if not is_high(c,base): continue
			for e in [[Vector2i(0,-1),c,c+Vector2i(1,0)],[Vector2i(1,0),c+Vector2i(1,0),c+Vector2i(1,1)],[Vector2i(0,1),c+Vector2i(1,1),c+Vector2i(0,1)],[Vector2i(-1,0),c+Vector2i(0,1),c]]:
				if not is_high(c+e[0],base):
					if not next.has(e[1]): next[e[1]]=[]
					next[e[1]].append(e[2])
	while next:
		var start=next.keys()[0]
		var loop=[start]
		var dir=Vector2i.ZERO
		while true:
			var here=loop[-1]
			var ways=next[here]
			var pick=0
			# Plateaus that only touch at a corner stay separate.
			for i in ways.size():
				if dir!=Vector2i.ZERO and (ways[i]-here)==Vector2i(-dir.y,dir.x): pick=i
			var to=ways[pick]
			ways.remove_at(pick)
			if ways.is_empty(): next.erase(here)
			dir=to-here
			if to==start: break
			loop.append(to)
		var corners=[]
		var n=loop.size()
		for i in n:
			if (loop[i]-loop[i-1])!=(loop[(i+1)%n]-loop[i]): corners.append(org+Vector2(loop[i])*CELL)
		var raw=PackedVector2Array()
		n=corners.size()
		for i in n:
			var c=corners[i]
			var a=corners[i-1]
			var b=corners[(i+1)%n]
			a=c.move_toward(a,minf(2.,a.distance_to(c)*.49))
			b=c.move_toward(b,minf(2.,b.distance_to(c)*.49))
			for k in 5: raw.append(a.lerp(c,k/4.).lerp(c.lerp(b,k/4.),k/4.))
		raw.append(raw[0])
		var rim=even(raw,.5)
		# closed to the last digit: a row of the grid that slips through the gap turns inside out
		if not legacy: rim[-1]=raw[0]
		loops.append(rim)
	return loops
func inside_rows(z0:int,z1:int,field:PackedFloat32Array,loops:Array)->Array:
	var part:=field.slice(z0*gx,z1*gx)
	for z:int in range(z0,z1):
		var pz:=org.y+z*STEP+.0007
		var hits:=PackedFloat64Array()
		for rim:PackedVector2Array in loops:
			for i:int in rim.size()-1:
				var a:Vector2=rim[i]
				var b:Vector2=rim[i+1]
				var before:=a.y>pz
				var after:=b.y>pz
				if before!=after: hits.append(a.x+(pz-a.y)/(b.y-a.y)*(b.x-a.x))
		hits.sort()
		var j:=0
		var out:=true
		for x:int in range(gx):
			var px:=org.x+x*STEP
			while j<hits.size():
				var at:float=hits[j]
				if at>px: break
				j+=1
				out=not out
			if out:
				var k:=(z-z0)*gx+x
				part[k]=part[k]*-1.
	return [part]

func bed(d:float)->float:
	if d>0.: return -(1.-smoothstep(0.,1.15,d))
	return -1.-1.*smoothstep(0.,2.6,-d)

func relief():
	low=filled(0.); slope_h=filled(-9.); slope_f=filled(-9.); ao=filled(1.); foot=filled(1.)
	solid=PackedByteArray()
	solid.resize(count)
	var got=share(relief_rows)
	low=got[0]; hi=got[1]; slope_f=got[2]; slope_h=got[3]
	if three:
		peak=got[4]
		heel=filled(1.)
	dig_fords()
	if rotational:
		var fields_to_copy=[low,wet,hi,slope_h,slope_f,shoal,dirt,dirt_top,rut]
		if legacy:
			for i in count/2+1:
				var j=count-1-i
				for field in fields_to_copy:
					field[j]=field[i]
		else:
			# the parts are equal by construction, this only takes away the last digits
			var first=share(first_rows)[0]
			for name_ in ["low","wet","hi","slope_h","slope_f","shoal","dirt","dirt_top","rut"]+(["peak"] if three else []): set(name_,share(copy_rows.bind(get(name_),first))[0])
func relief_rows(z0:int,z1:int)->Array:
	var from:=z0*gx
	var low_:=low.slice(from,z1*gx)
	var hi_:=hi.slice(from,z1*gx)
	var form:=slope_f.slice(from,z1*gx)
	var rise:=slope_h.slice(from,z1*gx)
	var tall:=three
	var peak_:=peak.slice(from,z1*gx) if tall else PackedFloat32Array()
	var k:=0
	for z:int in range(z0,z1):
		for x:int in range(gx):
			var p:=spot(x,z)
			low_[k]=bed(wet[from+k])
			var top:float=hi_[k]
			if top>-8.9: hi_[k]=top+(wander(p)+fines(p)*.32)
			if tall:
				var crown:float=peak_[k]
				# the same wandering as below: where both edges are one wall they stay one
				if crown>-8.9: peak_[k]=crown+(wander(p)+fines(p)*.32)
			for r:Dictionary in ramps:
				var q:=ramp_local(r,p)
				var half:float=r.half
				var long:float=r.long
				if absf(q.y)>half+3. or q.x<-3. or q.x>long+3.: continue
				var base:float=r.base
				var edge:float=hi_[k] if base==0. else peak_[k]
				var f:=minf(half+lerpf(.75,2.4,smoothstep(-.75,-.2,edge))+fines(p)*.2-absf(q.y),minf(q.x+2.2,long+1.-q.x))
				var old:float=form[k]
				if f>old:
					form[k]=f
					rise[k]=ramp_height(r,q.x)
			k+=1
	return [low_,hi_,form,rise,peak_] if tall else [low_,hi_,form,rise]
# Which of the twins of a node comes first; what it has the others get.
func first_rows(z0:int,z1:int)->Array:
	var part:=PackedFloat32Array()
	part.resize((z1-z0)*gx)
	var k:=0
	for z:int in range(z0,z1):
		for x:int in range(gx):
			var from:=z*gx+x
			var c:=Vector2(2*x-gx+1,2*z-gz+1)
			for t:int in range(1,sym.size()):
				var turn:Transform2D=sym[t]
				var q:=turn*c
				from=mini(from,((roundi(q.y)+gz-1)>>1)*gx+((roundi(q.x)+gx-1)>>1))
			part[k]=from          # whole numbers up to 16 million are exact in it
			k+=1
	return [part]
func copy_rows(z0:int,z1:int,field:PackedFloat32Array,first:PackedFloat32Array)->Array:
	var part:=PackedFloat32Array()
	part.resize((z1-z0)*gx)
	var from:=z0*gx
	for k:int in range(part.size()): part[k]=field[int(first[from+k])]
	return [part]

# ---------- queries ----------
func sample(a:PackedFloat32Array,p:Vector2)->float:
	var q:=((p-org)/STEP).clamp(Vector2.ZERO,Vector2(gx-1.001,gz-1.001))
	var c:=q.floor()
	var u:=q-c
	var k:=int(c.y)*gx+int(c.x)
	if u.x>u.y: return a[k]*(1.-u.x)+a[k+1]*(u.x-u.y)+a[k+gx+1]*u.y
	return a[k]*(1.-u.y)+a[k+gx]*(u.y-u.x)+a[k+gx+1]*u.x
func nearest(p:Vector2)->int:
	var q:=((p-org)/STEP).round().clamp(Vector2.ZERO,Vector2(gx-1,gz-1))
	return int(q.y)*gx+int(q.x)

func bridge_at(p:Vector2,margin:=0.)->Variant:
	for b:Dictionary in bridges:
		var at:Vector2=b.at
		var dir:Vector2=b.dir
		var side:Vector2=b.side
		var long:float=b.long
		var half:float=b.half
		var q:=Vector2((p-at).dot(dir),(p-at).dot(side))
		if absf(q.x)<long*.5 and absf(q.y)<half+margin: return [b,q]
	return null
func ground(p:Vector2)->float:
	if three and sample(peak,p)>0.: return TOP*2.
	if sample(hi,p)>0.: return maxf(TOP,sample(slope_h,p)) if three and sample(slope_f,p)>0. else TOP
	var h:=sample(low,p)
	if sample(slope_f,p)>0.: h=maxf(h,sample(slope_h,p))
	return h
func height_at(p:Vector2)->float:
	if rotational:
		var k:=nearest(p)
		var top:float=hi[k]
		var ramp:float=slope_f[k]
		var shore_:float=wet[k]
		var under:float=low[k]
		if three and top>0.:
			var crown:float=peak[k]
			if crown>1.: return TOP*2.
			if crown> -1. or ramp> -1.: return ground(p)
		if top>1.: return TOP
		if top< -1. and ramp< -1. and shore_>8. and under==0.: return 0.
	var on:Variant=bridge_at(p)
	if on:
		var b:Dictionary=on[0]
		var q:Vector2=on[1]
		return maxf(ground(p),arch(b,q.x))
	return ground(p)
func surface_at(p:Vector2)->String:
	if bridge_at(p): return "bridge"
	var kind:int=solid[nearest(p)]
	if kind==1 or kind==4: return "stone"
	if sample(hi,p)<0. and sample(wet,p)<0. and sample(slope_f,p)<0.: return "ford" if ford_at(p) else "water"
	return "road" if sample(dirt_top if sample(hi,p)>0. else dirt,p)<0. else "grass"
func open_at(p:Vector2)->bool:
	if bridge_at(p): return true
	if bridge_at(p,.6): return false
	var kind:int=solid[nearest(p)]
	if kind>0: return false
	if ford_at(p): return true
	return sample(wet,p)>.8 or sample(hi,p)>0. or sample(slope_f,p)>0.
func passable(cell:Vector2i)->bool:
	var local=cell-Vector2i(org/CELL)
	if local.x<0 or local.y<0 or local.x>=cells.x or local.y>=cells.y: return false
	var p=(Vector2(cell)+Vector2(.5,.5))*CELL
	# Cells on a deck are measured from the axis, including its outer lanes.
	var deck=bridge_at(p)
	if deck and absf(deck[1].y)<=deck[0].half-1.12: return true
	if not rotational: return compact_clearance(cell)
	for i in range(1,sym.size()): if not clear_cell(sym[i]*p,true): return false
	return clear_cell(p)

# `mirror`: the twin cell. Deposits and trees stand in exact pairs, so they are judged only on their own side:
# one felled tree opens its cell at once.
func clear_cell(center:Vector2,mirror:=false)->bool:
	var h=height_at(center)
	for v in [Vector2.ZERO,Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		var at=center+v*1.12
		if absf(height_at(at)-h)>.65: return false
		if not open_at(at) and not (mirror and solid[nearest(at)] in [2,4]): return false
	return true

func compact_clearance(cell:Vector2i)->bool:
	var mid=(Vector2(cell)+Vector2(.5,.5))*CELL
	for q in [Vector2.ZERO,Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		if not open_at(mid+q*.9): return false
	return true

# Contact shade of an object and the blocked disc under it.
func occupy(p:Vector2,r:float,kind:int,shadow:=.42,body:=1.):
	var reach=r*1.9+.3
	var a=((p-org-Vector2(reach,reach))/STEP).ceil()
	var b=((p-org+Vector2(reach,reach))/STEP).floor()
	for z in range(maxi(0,int(a.y)),mini(gz-1,int(b.y))+1):
		for x in range(maxi(0,int(a.x)),mini(gx-1,int(b.x))+1):
			var k=z*gx+x
			var d=p.distance_to(org+Vector2(x,z)*STEP)
			ao[k]=minf(ao[k],lerpf(shadow,1.,smoothstep(r*.55,reach,d)))
			if d<r*body and kind: solid[k]=kind

# Rocks fall by chance, so every part of the map has its own edge along the cliffs. For driving all parts get the same one:
# where one seat has a rock in the way, so do the others. It moves the edge by a metre at most and nobody is luckier.
func even_out():
	if legacy or sym.size()==1: return
	var rock=PackedInt32Array()
	for i in count: if solid[i]==1: rock.append(i)
	for i in rock:
		var c=Vector2(2*(i%gx)-gx+1,2*(i/gx)-gz+1)
		for t in range(1,sym.size()):
			var q=sym[t]*c
			var k=(roundi(q.y)+gz-1)/2*gx+(roundi(q.x)+gx-1)/2
			if solid[k]==0: solid[k]=1

# ---------- ore ----------
# Shade and bare soil of a deposit are drawn by the ground shader, not baked, because the deposit goes away.
const MAX_SPOTS=96
const SPOT_CELL=4.   # the shader looks up to four deposits for each such square instead of going through all
const REGROW=25.     # seconds until grass has covered the bare spot
var ores=[]          # {at, r, shade, bare, gone}
var skin:ShaderMaterial
func add_ore(p:Vector2,r:float,node=null)->Dictionary:
	var o={"at":p,"r":r,"node":node,"big":node!=null and node.klass in ["medium","large","huge","endless"],"shade":1.,"bare":0.,"gone":false}
	ores.append(o)
	laid=false
	occupy(p,r,4,1.)
	if node:
		node.crumbling.connect(func(q):
			o.shade=1.-smoothstep(.1,.9,q)
			o.bare=smoothstep(0.,.55,q)
			paint_ores())
		node.depleted.connect(func(): release(o))
	paint_ores()
	return o
# The place is free again: drive and build. Another deposit that overlaps keeps its own cells.
func release(o:Dictionary):
	o.gone=true
	o.shade=0.
	o.bare=1.
	var a=((o.at-org-Vector2.ONE*o.r)/STEP).ceil().max(Vector2.ZERO)
	var b=((o.at-org+Vector2.ONE*o.r)/STEP).floor().min(Vector2(gx-1,gz-1))
	for z in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var k=z*gx+x
			if solid[k]!=4: continue
			var p=node(k)
			if p.distance_to(o.at)>o.r: continue
			var held=false
			for other in ores:
				if not other.gone and p.distance_to(other.at)<other.r: held=true
			if not held: solid[k]=0
	paint_ores()
func tick(dt:float):
	var dirty=false
	for i in range(ores.size()-1,-1,-1):
		var o=ores[i]
		if not o.gone: continue
		o.bare-=dt/REGROW
		dirty=true
		if o.bare<=0.: 
			ores.remove_at(i)
			laid=false
	if dirty: paint_ores()
# Room around deposits, the same on both halves: machines must reach the rich ones.
func near_ore(p:Vector2,r:float)->bool:
	for o in ores:
		var keep=o.r+r+(3.6 if o.big else 1.6)
		if p.distance_squared_to(o.at)<keep*keep or (legacy and p.distance_squared_to(-o.at)<keep*keep): return true
	return false
var laid=false
var bald=[]     # only those with bare soil: machines ask about them at every step
func lay_ores():
	laid=true
	var size=Vector2i(cells)
	var img=Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
	var lists={}
	for i in mini(ores.size(),MAX_SPOTS):
		var o=ores[i]
		var reach=o.r*1.9+.1
		var a=((o.at-org-Vector2.ONE*reach)/SPOT_CELL).floor().max(Vector2.ZERO)
		var b=((o.at-org+Vector2.ONE*reach)/SPOT_CELL).floor().min(Vector2(size)-Vector2.ONE)
		for z in range(a.y,b.y+1):
			for x in range(a.x,b.x+1):
				var c=org+Vector2(x,z)*SPOT_CELL
				var gap=o.at.distance_to(o.at.clamp(c,c+Vector2.ONE*SPOT_CELL))/o.r
				if gap>1.9: continue
				var key=Vector2i(x,z)
				if not lists.has(key): lists[key]=[]
				lists[key].append([gap,i+1])
	for key in lists:
		var l=lists[key]
		l.sort_custom(func(u,v): return u[0]<v[0])
		var c=[0,0,0,0]
		for k in mini(4,l.size()): c[k]=l[k][1]
		img.set_pixel(key.x,key.y,Color8(c[0],c[1],c[2],c[3]))
	skin.set_shader_parameter("spot_map",ImageTexture.create_from_image(img))
	skin.set_shader_parameter("spot_grid",Vector4(org.x,org.y,SPOT_CELL,1.))
func paint_ores():
	if not skin: return
	if not laid: lay_ores()
	bald=ores.filter(func(o): return o.bare>.1)
	var a=PackedVector4Array()
	a.resize(MAX_SPOTS)
	for i in mini(ores.size(),MAX_SPOTS): a[i]=Vector4(ores[i].at.x,ores[i].at.y,ores[i].r,0.)
	var b=PackedVector2Array()
	b.resize(MAX_SPOTS)
	for i in mini(ores.size(),MAX_SPOTS): b[i]=Vector2(ores[i].shade,ores[i].bare)
	skin.set_shader_parameter("spots",a)
	skin.set_shader_parameter("spot_state",b)
	skin.set_shader_parameter("spot_count",mini(ores.size(),MAX_SPOTS))

# ---------- cliffs ----------
# One upright faceted pillar. p: foot of its front on the plan, out: where it faces.
func pillar(st,p:Vector2,out:Vector2,y0:float,y1:float,w:float,deep:float,push:float,o:={}):
	var h=y1-y0
	var xf=Transform3D(Basis(Vector3(out.y,0,-out.x),Vector3.UP,Vector3(out.x,0,out.y)),Vector3(p.x,y0,p.y))
	var lean=rng.randf_range(.03,.12)
	var turn=rng.randf_range(-.25,.25)
	var planes=[Plane(Vector3.DOWN,.35),Plane(Vector3(0,0,-1),deep),Plane(Vector3(rng.randf_range(-.07,.07),1,rng.randf_range(.0,.14)).normalized(),h)]
	planes.append(Plane(Vector3(sin(turn),lean,cos(turn)).normalized(),push+lean*h*.45))
	for s in [-1,1]:
		planes.append(Plane(Vector3(s,rng.randf_range(0,.05),rng.randf_range(-.1,.12)).normalized(),w*.5+.03*h))
		var a=s*rng.randf_range(.75,1.1)
		var n=Vector3(sin(a),rng.randf_range(.03,.16),cos(a)).normalized()
		planes.append(Plane(n,n.dot(Vector3(s*w*rng.randf_range(.2,.4),h*.5,push))))
		n=Vector3(s*rng.randf_range(.5,.9),rng.randf_range(.7,1.2),rng.randf_range(.4,.9)).normalized()
		planes.append(Plane(n,n.dot(Vector3(s*w*.42,h,push*.8))-rng.randf_range(.05,.16)*minf(h,2.5)))
	var n=Vector3(rng.randf_range(-.3,.3),rng.randf_range(.7,1.),1).normalized()
	planes.append(Plane(n,n.dot(Vector3(0,h,push))-rng.randf_range(.06,.2)*minf(h,2.2)))
	# cut flush with the rim of the map
	var far=org+Vector2(gx-1,gz-1)*STEP
	for c in [[Vector3(1,0,0),far.x-p.x],[Vector3(-1,0,0),p.x-org.x],[Vector3(0,0,1),far.y-p.y],[Vector3(0,0,-1),p.y-org.y]]:
		if c[1]<4.: planes.append(Plane(xf.basis.transposed()*c[0],c[1]-.02))
	if o.has("cap"): planes.append(Plane(Vector3.UP,o.cap-y0))
	var opt={"low":-.2,"high":h,"dark":.60,"back":true,"edge":.045,"gain":1.13,"spread":.12}
	if Shapes.paint.has("cap"): opt.top=Shapes.paint.cap
	opt.merge(o,true)
	Shapes.cut(st,planes,xf,grey.lerp(Shapes.ink("rock2",Color("83797f")),rng.randf()),rng,opt)

# Ragged piece of sod on a rock ledge.
func sod(p:Vector3,ra:float,rb:float,yaw:float):
	if not inside(Vector2(p.x,p.z),maxf(ra,rb)+.3): return
	var n=11
	var ring=[]
	for i in n:
		var a=i*TAU/n
		var r=rng.randf_range(.78,1.1)
		ring.append(p+Vector3(cos(a)*ra*r,0,sin(a)*rb*r).rotated(Vector3.UP,yaw))
	for i in n:
		var a=ring[i]
		var b=ring[(i+1)%n]
		leaf_tri(p+Vector3.UP*.1,a+Vector3.UP*.05,b+Vector3.UP*.05,Vector3.UP,1.,1.,1.)
		fringe(a+Vector3.UP*.05,b+Vector3.UP*.05,((a+b)*.5-p).normalized())
var turf_floor:=1.       # the floor the sod hangs from, for its colour
func leaf_tri(a,b,c,out,ka,kb,kc):
	var n=(c-a).cross(b-a).normalized()
	if n.dot(out)<0.:
		var t=b; b=c; c=t
		t=kb; kb=kc; kc=t
	# both sides: blades are seen from behind in free flight
	for order in [[0,1,2],[0,2,1]]:
		for i in order:
			turf.set_color(Color([ka,kb,kc][i],1,1))
			turf.set_uv(Vector2(FAR,FAR))
			turf.set_uv2(Vector2(FAR,turf_floor))
			turf.set_normal(out.normalized())
			turf.add_vertex([a,b,c][i])
# Hanging blades along a turf edge a-b.
func fringe(a:Vector3,b:Vector3,out:Vector3):
	var n=maxi(1,int(round(a.distance_to(b)/.34)))
	for i in n:
		var p=a.lerp(b,float(i)/n)
		var q=a.lerp(b,float(i+1)/n)
		var m=p.lerp(q,rng.randf_range(.3,.7))+out*rng.randf_range(.08,.2)+Vector3.DOWN*rng.randf_range(.24,.52)
		var dp=p+out*.07+Vector3.DOWN*.13
		var dq=q+out*.07+Vector3.DOWN*.13
		var face=out+Vector3.UP*1.3
		leaf_tri(p,q,dp,face,1.,1.,.86)
		leaf_tri(q,dq,dp,face,1.,.86,.86)
		leaf_tri(dp,dq,m,face,.86,.86,.66)

func rim_clamp(p:Vector2)->Vector2: return p.clamp(org+Vector2(.01,.01),org+Vector2(gx-1,gz-1)*STEP-Vector2(.01,.01))
func inside(p:Vector2,m:=.6)->bool:
	return p.x>org.x+m and p.y>org.y+m and p.x<org.x+(gx-1)*STEP-m and p.y<org.y+(gz-1)*STEP-m
func below(p:Vector2)->float:
	var h=sample(low,p)
	return maxf(h,sample(slope_h,p)) if sample(slope_f,p)>0. else h
# What lies under the edge of a floor: `top` is the height of that floor.
func beneath(p:Vector2,top:float)->float:
	if top==TOP or sample(hi,p)<=0.: return below(p)
	return maxf(TOP,sample(slope_h,p)) if sample(slope_f,p)>0. else TOP
# Here the third floor goes down to the lowest ground in one wall: the edge of the second is inside it.
func one_wall(p:Vector2)->bool: return three and sample(peak,p)>-.9
func clear_of_bridge(p:Vector2,m:=1.7)->bool:
	for b in bridges:
		var q=Vector2((p-b.at).dot(b.dir),(p-b.at).dot(b.side))
		if absf(q.x)<b.long*.5+1. and absf(q.y)<b.half+m: return false
	return true

func cliffs(st:SurfaceTool):
	turf=SurfaceTool.new()
	turf.begin(Mesh.PRIMITIVE_TRIANGLES)
	edge_rocks(st,rims,TOP)
	if three:
		turf_floor=2.
		edge_rocks(st,crests,TOP*2.)
		turf_floor=1.
	ramp_rocks(st)
func edge_rocks(st:SurfaceTool,loops:Array,top:float):
	for rim in loops:
		var i=0.
		var last:Variant=null
		while i<rim.size()-1:
			var k=int(i)
			var p0=rim[k]
			var t=(rim[mini(k+2,rim.size()-1)]-rim[maxi(k-2,0)]).normalized()
			var out=Vector2(t.y,-t.x)
			if not inside(p0,-.5):
				i+=1.
				last=null
				continue
			var p=p0+out*wander(p0)
			if top==TOP and one_wall(p):
				i+=1.
				last=null
				continue
			# dark core behind the pillars, so no gap ever shows through
			var floor_y=beneath(p+out*1.7,top)
			if last!=null:
				var a=last[0]
				var b=rim_clamp(p-out*.75)
				var y0=minf(last[1],floor_y)-.4
				Shapes.quad(st,Vector3(a.x,top-.12,a.y),Vector3(b.x,top-.12,b.y),Vector3(b.x,y0,b.y),Vector3(a.x,y0,a.y),Vector3(out.x,.1,out.y),Shapes.ink("rock_core",Color("4c464f")))
			last=[rim_clamp(p-out*.75),floor_y]
			if not inside(p0,-.4):
				i+=1.
				continue
			var h=top-floor_y
			if h<.16:
				i+=1.
				continue
			var w=minf(rng.randf_range(1.5,2.9),.75+h*.65)
			var push=rng.randf_range(.45,1.15)*minf(1.,.35+h*.22)
			pillar(st,p,out,floor_y,top-rng.randf_range(.04,.3)*minf(1.,h*.4),w,1.6,push,{"cap":top-.05})
			occupy(p+out*.1,1.15,1,1.)
			if h>2. and rng.randf()<.34:
				var m=p+out*push*.45+t*rng.randf_range(-.4,.4)
				sod(Vector3(m.x,top-.10,m.y),rng.randf_range(.7,1.15),push*.5+.3,atan2(-t.y,t.x))
			shade_foot(p+out*push,1.5,floor_y)
			# lower step in front, often with sod on it
			var ramp_side=sample(slope_f,p+out*1.7)>0.
			if h>2.2 and rng.randf()<(.15 if ramp_side else (.8 if wave.get_noise_2dv(p0*2.3)>.05 else .16)):
				var k2=rng.randf_range(.26,.74)
				var w2=w*rng.randf_range(.8,1.35)
				var away=.35 if ramp_side else rng.randf_range(.9,1.5)
				var f=p+out*away
				pillar(st,f,out,floor_y,floor_y+h*k2,w2,1.6,.75)
				if not ramp_side: occupy(f,1.1,1,1.)
				shade_foot(f+out*.6,1.5,floor_y)
				if k2>.38 and not ramp_side and rng.randf()<.75:
					var m=f+out*.12
					sod(Vector3(m.x,floor_y+h*k2-.03,m.y),w2*.46,.52,atan2(-t.y,t.x))
			elif rng.randf()<.5:
				var f=p+out*(push+rng.randf_range(.3,.9))
				if not ramp_side or push<.5:
					stone_at(f,rng.randf_range(.35,.85)*(.55 if ramp_side else 1.))
			i+=w*.6/.5
func ramp_rocks(st:SurfaceTool):
	# sides of ramps that stand out of the cliff
	for r in ramps:
		for s in [-1.,1.]:
			# Continuous rock face behind the irregular outer facets.
			var normal=Vector3(r.side.x*s,0.,r.side.y*s)
			for k in ceili(r.long):
				var pa=r.top+r.down*k+r.side*s*(r.half+.52)
				var pb=pa+r.down
				if sample(hi if r.base==0. else peak,pa+r.side*s)>.5: continue
				var a0=Vector3(pa.x,ramp_height(r,k)-.045,pa.y)
				var b0=Vector3(pb.x,ramp_height(r,k+1)-.045,pb.y)
				Shapes.quad(st,a0,b0,Vector3(pb.x,r.base-.3,pb.y),Vector3(pa.x,r.base-.3,pa.y),normal,Shapes.ink("rock_low",Color("766d70")),Shapes.ink("rock_dark",Color("534d55")))
			var a=.4
			while a<r.long+.6:
				var h=ramp_height(r,a)
				var out=r.side*s
				var p=r.top+r.down*a+out*(r.half+.7)
				if sample(hi if r.base==0. else peak,p+out*.9)>-.6 or on_approach(p,.6):
					a+=.6
					continue
				var y0=sample(low,p+out*1.3) if r.base==0. else r.base
				var w=clampf(.8+(h-y0)*.45,.8,2.2)
				# Keep the old decorative random sequence on the two small maps.
				var rise=minf((h-r.base)*.25,rng.randf_range(.08,.38)) if rotational else rng.randf_range(.0,.75)*rng.randf_range(.4,1.)
				pillar(st,p+out*rng.randf_range(-.1,.35),out.rotated(rng.randf_range(-.35,.35)),y0,h+rise,w,.55,rng.randf_range(.4,.8)*minf(1.,.5+(h-r.base)*.3),{"back":false})
				occupy(p,.85,1,.6)
				shade_foot(p+out*.5,1.3,y0)
				if (not rotational or h-r.base>1.6) and rng.randf()<.45:
					var f=p+out*rng.randf_range(1.,1.7)+r.down*rng.randf_range(-.5,.5)
					if h-r.base>1.6: pillar(st,f,out,y0,y0+(h-y0)*rng.randf_range(.35,.65),w*.9,1.2,.5)
					else: stone_at(f,rng.randf_range(.35,.7))
					occupy(f,.8,1,.7)
				a+=w*.62

func shade_foot(p:Vector2,r:float,level:=0.):
	if three and level>TOP-.5:
		darken(heel,p,r)
		return
	darken(foot,p,r)
func darken(field:PackedFloat32Array,p:Vector2,r:float):
	var a=((p-org-Vector2(r,r)*1.6)/STEP).ceil()
	var b=((p-org+Vector2(r,r)*1.6)/STEP).floor()
	for z in range(maxi(0,int(a.y)),mini(gz-1,int(b.y))+1):
		for x in range(maxi(0,int(a.x)),mini(gx-1,int(b.x))+1):
			var k=z*gx+x
			field[k]=minf(field[k],lerpf(.5,1.,smoothstep(.3,r*1.6,p.distance_to(org+Vector2(x,z)*STEP))))

var stones=[]     # x, y, z, size, kind, yaw for the instanced stones
func stone_at(p:Vector2,size:float,kind:=-1,yaw:=INF):
	if kind<0: kind=rng.randi()%Shapes.STONES
	if yaw==INF: yaw=rng.randf()*TAU
	if not inside(p,size*1.3) or near_ore(p,size): return
	if rotational and (sample(dirt,p)<size+1. or sample(dirt,-p)<size+1.): return
	# wheels first: nothing on a road, a ramp or beside a bridge
	if sample(dirt_top if sample(hi,p)>0. else dirt,p)<size+.25 or on_approach(p,size): return
	put_stone(p,size,kind,yaw)
func put_stone(p:Vector2,size:float,kind:int,yaw:float):
	var y=height_at(p)
	stones.append([p.x,y-.04*size,p.y,size,kind,yaw])
	occupy(p,size*1.05,1,.5)
	# a drowned stone makes no foam
	if y<WATER+.5 and (not rotational or y+size*[1.2,.85,.8,1.3,1.4,.3,1.2,1.05][kind]>WATER+.25): shore.append(Vector3(p.x,p.y,size*.95))

# ---------- river ----------
func banks(st:SurfaceTool):
	for r in rivers:
		for s in [-1.,1.]:
			var i=0.
			while i<r.line.size()-1:
				var k=int(i)
				var p0=r.line[k]
				var t=(r.line[k+1]-p0).normalized()
				var out=Vector2(-t.y,t.x)*s
				# walk out to the real water line
				var full=river_half(r,p0)
				var d=full-1.
				while d<full+2.5 and sample(wet,p0+out*d)<.1: d+=.12
				var p=p0+out*(d+.45)
				i+=rng.randf_range(.7,1.5)
				if not inside(p) or on_approach(p,.9): continue
				if not legacy and sample(wet,p)<-.6: continue      # where streams meet, one's bank is the other's middle
				if rotational and sample(dirt,p)<1.9: continue
				if sample(hi,p)>-1.5 or sample(slope_f,p)>-.6 or sample(dirt,p)<.6: continue
				var rocky=wave.get_noise_2d(p.x*.9+40*s,p.y*.9)
				if rocky>-.12:
					if rng.randf()<.6:
						var w=rng.randf_range(.8,1.7)
						var y1=rng.randf_range(-.55,.28)
						pillar(st,p-out*rng.randf_range(-.1,.5),-out.rotated(rng.randf_range(-.5,.5)),-1.8,y1,w,.8,rng.randf_range(.25,.7),{"dark":.5,"low":.3})
						occupy(p,.8,1,.72)
						shore.append(Vector3(p.x,p.y,.62))
					else: stone_at(p-out*rng.randf_range(0.,.7),rng.randf_range(.7,1.25),[0,1,3,6,7][rng.randi()%5])
					if rng.randf()<.3: stone_at(p-out*rng.randf_range(1.,1.9),rng.randf_range(.45,.9))
				elif rng.randf()<.35: stone_at(p-out*rng.randf_range(.1,1.5),rng.randf_range(.3,.75))

# ---------- bridge ----------
func add_bridge(q):
	var at=pt(q.at)
	var best=FAR
	var dir=Vector2.RIGHT
	var half=3.
	for r in rivers:
		for i in r.line.size()-1:
			var d=at.distance_to(r.line[i])
			if d<best:
				best=d
				dir=(r.line[i+1]-r.line[i]).normalized().orthogonal()
				half=river_half(r,at)
	if q.has("angle"): dir=Vector2.from_angle(deg_to_rad(q.angle))
	if dir.y<0: dir=-dir
	var long=q.get("length",4.)*CELL
	bridges.append({"at":at,"dir":dir,"side":Vector2(-dir.y,dir.x),"long":long,"half":q.get("width",2.)*CELL*.5,"hump":q.get("hump",.95),"span":half+.35})
func arch(b:Dictionary,t:float)->float:
	var hump:float=b.hump
	var long:float=b.long
	return .015+hump*.5*(1.+cos(TAU*clampf(t/long,-.5,.5)))
func vault(b,t:float)->float: return lerpf(-2.1,b.hump-.42,sqrt(maxf(0.,1.-pow(t/b.span,2))))
func on_bridge(b,t:float,s:float,y:float)->Vector3:
	var p=b.at+b.dir*t+b.side*s
	return Vector3(p.x,y,p.y)

func masonry(st:SurfaceTool):
	var pale=Color("c9bda8")
	for b in bridges:
		var up=Vector3.UP
		var long=Vector3(b.dir.x,0,b.dir.y)
		var side=Vector3(b.side.x,0,b.side.y)
		var base=Basis(side,up,long)
		if base.determinant()<0: base=Basis(-side,up,long)
		# paving: broad slabs with dark joints
		var rows=int(round(b.long/1.))
		for i in rows:
			var t0=-b.long*.5+i*b.long/rows
			var t1=t0+b.long/rows
			var edges=[-b.half,-b.half*.5,0.,b.half*.5,b.half] if i%2 else [-b.half,-b.half*.75,-b.half*.25,b.half*.25,b.half*.75,b.half]
			for j in edges.size()-1:
				var c=Shapes.shade(pale.lerp(Color("b5a894"),rng.randf()),rng.randf_range(.95,1.03))
				var outer=[on_bridge(b,t0,edges[j],arch(b,t0)),on_bridge(b,t1,edges[j],arch(b,t1)),on_bridge(b,t1,edges[j+1],arch(b,t1)),on_bridge(b,t0,edges[j+1],arch(b,t0))]
				var m=(outer[0]+outer[1]+outer[2]+outer[3])*.25
				var inner=[]
				for p in outer:
					var local=p-m
					inner.append(m+local-long*signf(local.dot(long))*.035-side*signf(local.dot(side))*.035)
				# keep the inset on the slab plane
				for k in 4: inner[k].y=outer[k].y
				Shapes.quad(st,inner[0],inner[1],inner[2],inner[3],up,c)
				for k in 4: Shapes.quad(st,outer[k],outer[(k+1)%4],inner[(k+1)%4],inner[k],up,Shapes.shade(c,.74))
				for v in [outer[0],outer[1],outer[2],outer[0],outer[2],outer[3]]: deck_faces.append(v)
		for e in [-1.,1.]: sill(st,b,e,pale)
		var wall=b.half+.5
		var n=26
		for s in [-1.,1.]:
			var out=side*s
			# spandrel in courses, dark vault ring in relief
			var cut_at=[]
			var m=int(ceil(b.long/1.1))
			for i in m+1: cut_at.append(-b.long*.5+i*b.long/m)
			for v in [-b.span,b.span]: cut_at.append(v)
			for i in 12: cut_at.append(-b.span+2*b.span*(i+.5)/12)
			cut_at.sort()
			for i in cut_at.size()-1:
				var t0=cut_at[i]
				var t1=cut_at[i+1]
				if t1-t0<.01: continue
				var y0=vault(b,t0) if absf(t0)<b.span-.001 else -2.1
				var y1=vault(b,t1) if absf(t1)<b.span-.001 else -2.1
				var c=Shapes.shade(Color("a89c8a"),rng.randf_range(.95,1.05))
				Shapes.quad(st,on_bridge(b,t0,s*wall,arch(b,t0)),on_bridge(b,t1,s*wall,arch(b,t1)),on_bridge(b,t1,s*wall,y1),on_bridge(b,t0,s*wall,y0),out,c,Shapes.shade(c,.72))
			for i in n:
				var a0=PI*i/n
				var a1=PI*(i+1)/n
				var t0=-cos(a0)*b.span
				var t1=-cos(a1)*b.span
				var p0=on_bridge(b,t0,s*(wall+.09),vault(b,t0))
				var p1=on_bridge(b,t1,s*(wall+.09),vault(b,t1))
				var grow0=(long*-cos(a0)*.34+up*(.16+.2*sin(a0)))
				var grow1=(long*-cos(a1)*.34+up*(.16+.2*sin(a1)))
				var c=Shapes.shade(pale,[.9,1.02][i%2])
				Shapes.quad(st,p0+grow0,p1+grow1,p1,p0,out,c)
				Shapes.quad(st,p0+grow0,p1+grow1,p1+grow1-out*.09,p0+grow0-out*.09,up,Shapes.shade(c,1.1))
				if s>0:
					Shapes.quad(st,p0,p1,on_bridge(b,t1,-wall-.09,vault(b,t1)),on_bridge(b,t0,-wall-.09,vault(b,t0)),up*-sin(a0)+long*cos(a0)*.4,Color("5a5350"))
			# solid parapet that follows the hump
			rows=10
			for i in rows:
				var t0=-b.long*.5+i*b.long/rows
				var t1=t0+b.long/rows
				var c=Shapes.shade(pale,rng.randf_range(.97,1.05))
				for q in [[-.35,-.02,.46,.56,c],[.46,-.04,.62,.64,Shapes.shade(pale,1.12)]]:
					var a=s*(b.half+q[1])
					var e=s*(b.half+q[3])
					var l0=arch(b,t0)+q[0]
					var l1=arch(b,t1)+q[0]
					var h0=arch(b,t0)+q[2]
					var h1=arch(b,t1)+q[2]
					Shapes.quad(st,on_bridge(b,t0,a,h0),on_bridge(b,t1,a,h1),on_bridge(b,t1,e,h1),on_bridge(b,t0,e,h0),up,q[4])
					Shapes.quad(st,on_bridge(b,t0,a,h0),on_bridge(b,t1,a,h1),on_bridge(b,t1,a,l1),on_bridge(b,t0,a,l0),-out,q[4],Shapes.shade(q[4],.82))
					Shapes.quad(st,on_bridge(b,t0,e,h0),on_bridge(b,t1,e,h1),on_bridge(b,t1,e,l1),on_bridge(b,t0,e,l0),out,q[4],Shapes.shade(q[4],.82))
			for t in [-.5,-.235,0.,.235,.5]:
				var ends=absf(t)==.5
				var size=Vector3(1.05,1.2,1.05) if ends else Vector3(.82,.86,.8)
				var y=arch(b,t*b.long)-.08
				var foot_y=1.4 if ends else 0.
				Shapes.brick(st,Transform3D(base,on_bridge(b,t*b.long,s*(b.half+.36),y-foot_y)),size+Vector3(0,foot_y,0),.1,pale,rng,{"dark":.85,"edge":.05,"gain":1.1,"spread":.04})
				Shapes.brick(st,Transform3D(base,on_bridge(b,t*b.long,s*(b.half+.36),y+size.y-.02)),Vector3(size.x+.2,.22,size.z+.2),.09,Shapes.shade(pale,1.1),rng,{"dark":.9,"edge":.04,"gain":1.07,"spread":.03})
				occupy(b.at+b.dir*t*b.long+b.side*s*(b.half+.4),.6,0,.65 if ends else 1.)
			# piers standing in the water at the springing of the vault
			for t in [-1.,1.]:
				Shapes.brick(st,Transform3D(base,on_bridge(b,t*(b.span+.3),s*(wall+.12),-2.4)),Vector3(.5,2.4+.35,1.5),.14,Shapes.shade(pale,.86),rng,{"dark":.6,"edge":.06,"gain":1.12,"spread":.04})
				for d in [-.4,.4]:
					var w=b.at+b.dir*t*(b.span-.05)+b.side*s*(b.half+d)
					shore.append(Vector3(w.x,w.y,.55))

# End of the deck: a row of broad uneven stones, with the earth of the road creeping over them.
func sill(st,b,e:float,pale:Color):
	var s=-b.half
	var edge=b.long*.5
	while s<b.half-.05:
		var w=rng.randf_range(1.1,1.9)
		if b.half-s-w<.9: w=b.half-s
		var far=edge+rng.randf_range(.75,1.35)
		var c=Shapes.shade(pale.lerp(Color("a3978a"),rng.randf_range(.45,.9)),rng.randf_range(.93,1.02))
		var gap=.035
		var cut=rng.randf_range(.1,.3)
		var top=[[edge+gap,s+gap],[far-cut,s+gap],[far,s+gap+cut],[far,s+w-gap-cut],[far-cut,s+w-gap],[edge+gap,s+w-gap]]
		var mid=on_bridge(b,e*(edge+far)*.5,s+w*.5,.016)
		for i in 6:
			var v0=on_bridge(b,e*top[i][0],top[i][1],.016)
			var v1=on_bridge(b,e*top[(i+1)%6][0],top[(i+1)%6][1],.016)
			Shapes.tri(st,mid,v0,v1,Vector3.UP,c)
			for v in [mid,v0,v1]: deck_faces.append(v)
		s+=w
	# dark bed under the joints
	Shapes.quad(st,on_bridge(b,e*(edge-.02),-b.half,.008),on_bridge(b,e*(edge+.7),-b.half,.008),on_bridge(b,e*(edge+.7),b.half,.008),on_bridge(b,e*(edge-.02),b.half,.008),Vector3.UP,Color("7d705f"))
	# earth: same colour as the ground below it, so only its torn inner edge is seen
	var n=int(b.half*2./.22)
	var inner=[]
	for i in n+1:
		var x=-b.half+i*b.half*2./n
		var v=wave.get_noise_2d(x*7.+edge*e*3.+b.at.x,b.at.y*5.)*.55+fine.get_noise_2d(x*2.6,b.at.x+e*9.)*.28
		inner.append(Vector2(edge+clampf(.55+v,.04,1.2),x))
	for i in n:
		for k in 4:
			var q=[]
			for c in [[i,k],[i+1,k],[i+1,k+1],[i,k+1]]:
				var a=inner[c[0]]
				q.append([e*(lerpf(a.x,edge+1.45,c[1]/3.) if c[1]<4 else edge+1.9),a.y,.025 if c[1]<4 else .002])
			for tr in [[0,1,2],[0,2,3]]: earth.append([b,q[tr[0]],q[tr[1]],q[tr[2]]])
var earth=[]
func earth_mesh():
	for f in earth:
		var v=[]
		for k in [1,2,3]: v.append(on_bridge(f[0],f[k][0],f[k][1],f[k][2]))
		if (v[2]-v[0]).cross(v[1]-v[0]).y<0.: v.reverse()
		for p3 in v:
			var p=Vector2(p3.x,p3.z)
			var k=sample(ao,p)*sample(foot,p)
			turf.set_color(Color(k,0,1))
			turf.set_uv(Vector2(sample(dirt,p),sample(rut,p)))
			turf.set_uv2(Vector2(FAR,0))
			turf.set_normal(Vector3.UP)
			turf.add_vertex(p3)
			deck_faces.append(p3)

# ---------- border ----------
# Neat cut of the ground along the rim of the map: sod, soil, rock, and a closed bottom.
const DEEP=-6.5
func border(st:SurfaceTool):
	var sizes=Vector2(gx-1,gz-1)*STEP
	for side in [[org,Vector2(1,0),gx,Vector3(0,0,-1)],[org+Vector2(0,sizes.y),Vector2(1,0),gx,Vector3(0,0,1)],[org,Vector2(0,1),gz,Vector3(-1,0,0)],[org+Vector2(sizes.x,0),Vector2(0,1),gz,Vector3(1,0,0)]]:
		for i in side[2]-1:
			var a=side[0]+side[1]*i*STEP
			var b=a+side[1]*STEP
			var ha=hi[nearest(a)]
			var hb=hi[nearest(b)]
			var parts=[]
			if (ha>0.)==(hb>0.): parts=[[a,b,ha>0.]]
			else:
				var m=a.lerp(b,ha/(ha-hb))
				parts=[[a,m,ha>0.],[m,b,hb>0.]]
			if three: parts=rim_parts(a,b)
			for q in parts:
				var y0=TOP if q[2] else below(q[0])
				var y1=TOP if q[2] else below(q[1])
				if three and q[2]:
					y0=q[3]
					y1=q[3]
				var wa=.5+.5*fine.get_noise_2dv(q[0]*.8)
				var wb=.5+.5*fine.get_noise_2dv(q[1]*.8)
				var watery=not q[2] and minf(y0,y1)<-.9
				var ends=func(d0,d1): return [Vector3(q[0].x,maxf(DEEP,y0-d0),q[0].y),Vector3(q[1].x,maxf(DEEP,y1-d1),q[1].y)]
				var rows=[ends.call(0.,0.),ends.call(.16+.16*wa,.16+.16*wb),ends.call(1.+.7*wa,1.+.7*wb),[Vector3(q[0].x,DEEP,q[0].y),Vector3(q[1].x,DEEP,q[1].y)]]
				var ink=[Color("8d8264") if watery else Shapes.ink("rim",Color("5f7a2c")),Shapes.ink("soil",Color("8a6642")),Shapes.ink("rock_low",Color("766d70"))]
				var foot_ink=[Color("7d7358") if watery else Shapes.ink("rim",Color("5f7a2c")).darkened(.09),Shapes.ink("soil",Color("8a6642")).darkened(.17),Shapes.ink("rock_core",Color("4a444c"))]
				for k in 3: Shapes.quad(st,rows[k][0],rows[k][1],rows[k+1][1],rows[k+1][0],side[3],ink[k],foot_ink[k])
				# the river is cut like glass
				if not q[2] and minf(y0,y1)<WATER:
					Shapes.quad(st,Vector3(q[0].x,maxf(WATER,y0),q[0].y),Vector3(q[1].x,maxf(WATER,y1),q[1].y),rows[0][1],rows[0][0],side[3],Color("3f9fae"),Color("1f6c84"))
	var c=[org,org+Vector2(sizes.x,0),org+sizes,org+Vector2(0,sizes.y)]
	var v=c.map(func(p): return Vector3(p.x,DEEP,p.y))
	Shapes.quad(st,v[0],v[1],v[2],v[3],Vector3.DOWN,Color("3a353c"))

# A piece of the rim of the map cut where the edges of the floors cross it: [from, to, raised, height].
func rim_parts(a:Vector2,b:Vector2)->Array:
	var cuts=[0.,1.]
	for f in [hi,peak]:
		var u:float=f[nearest(a)]
		var v:float=f[nearest(b)]
		if (u>0.)!=(v>0.): cuts.append(u/(u-v))
	cuts.sort()
	var out=[]
	for i in cuts.size()-1:
		if cuts[i+1]-cuts[i]<.0001: continue
		var m=a.lerp(b,(cuts[i]+cuts[i+1])*.5)
		var up=sample(hi,m)>0. or sample(peak,m)>0.
		out.append([a.lerp(b,cuts[i]),a.lerp(b,cuts[i+1]),up,TOP*2. if sample(peak,m)>0. else TOP])
	return out

# ---------- meshes ----------
func sheet(heights:PackedFloat32Array,field,upper:bool)->ArrayMesh:
	var second:bool=upper and three and heights[0]==TOP          # the second floor of three: the third stands on it
	var V=PackedVector3Array()
	var N=PackedVector3Array()
	var C=PackedColorArray()
	var U=PackedVector2Array()
	var W=PackedVector2Array()
	var I=PackedInt32Array()
	V.resize(count); N.resize(count); C.resize(count); U.resize(count); W.resize(count)
	for k in count:
		var x=k%gx
		var z=k/gx
		var h=heights[k]
		V[k]=Vector3(org.x+x*STEP,h,org.y+z*STEP)
		var x0=heights[k-1] if x>0 else h
		var x1=heights[k+1] if x<gx-1 else h
		var z0=heights[k-gx] if z>0 else h
		var z1=heights[k+gx] if z<gz-1 else h
		N[k]=Vector3(x0-x1,2*STEP,z0-z1).normalized() if maxf(absf(x0-x1),absf(z0-z1))<3. else Vector3.UP
		C[k]=Color(ao[k]*((heel[k] if second else 1.) if upper else foot[k]),1. if upper else 0.,0. if field==null else 1.)
		U[k]=Vector2(dirt_top[k] if upper else dirt[k],rut[k])
		W[k]=Vector2(wet[k] if not upper else FAR,h/TOP)
	for z in gz-1:
		for x in gx-1:
			var k=z*gx+x
			var q=[k,k+1,k+gx+1,k+gx]
			if field==null:
				if hi[q[0]]>5. and hi[q[1]]>5. and hi[q[2]]>5. and hi[q[3]]>5.: continue
				I.append_array([q[0],q[1],q[2],q[0],q[2],q[3]])
				continue
			var ins=0
			for v in q: ins+=int(field[v]>0.)
			if ins==0: continue
			if second and peak[q[0]]>3. and peak[q[1]]>3. and peak[q[2]]>3. and peak[q[3]]>3.: continue
			if ins==4:
				I.append_array([q[0],q[1],q[2],q[0],q[2],q[3]])
				continue
			for tr in [[q[0],q[1],q[2]],[q[0],q[2],q[3]]]:
				var poly=[]
				var rip=[]
				for i in 3:
					var a=tr[i]
					var b=tr[(i+1)%3]
					if field[a]>0.: poly.append(a)
					if (field[a]>0.)!=(field[b]>0.):
						# same order of ends for both neighbours, so the cut points coincide
						var lo=mini(a,b)
						var up=maxi(a,b)
						var t=field[lo]/(field[lo]-field[up])
						V.append(V[lo].lerp(V[up],t)); N.append(N[lo].lerp(N[up],t)); C.append(C[lo].lerp(C[up],t))
						U.append(U[lo].lerp(U[up],t)); W.append(W[lo].lerp(W[up],t))
						poly.append(V.size()-1)
						rip.append(V.size()-1)
				for i in range(1,poly.size()-1): I.append_array([poly[0],poly[i],poly[i+1]])
				if rip.size()==2: hem(V[rip[0]],V[rip[1]],field,upper)
	# a map with no slope or no height at all has nothing to show here
	if I.is_empty(): return null
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=V
	arrays[Mesh.ARRAY_NORMAL]=N
	arrays[Mesh.ARRAY_COLOR]=C
	arrays[Mesh.ARRAY_TEX_UV]=U
	arrays[Mesh.ARRAY_TEX_UV2]=W
	arrays[Mesh.ARRAY_INDEX]=I
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# Sod that hangs over the rock along a cut edge.
func hem(a:Vector3,b:Vector3,field,upper:bool):
	if not upper or a.distance_to(b)<.02: return
	var m=Vector2(a.x+b.x,a.z+b.z)*.5
	var g=Vector2(sample(field,m+Vector2(.4,0))-sample(field,m-Vector2(.4,0)),sample(field,m+Vector2(0,.4))-sample(field,m-Vector2(0,.4)))
	var out=-g.normalized()
	if three and a.y<TOP+.1 and one_wall(m): return
	if a.y-beneath(m+out*1.2,a.y if three else TOP)<.14: return
	fringe(a,b,Vector3(out.x,0,out.y))

func build():
	sheets.low=sheet(low,null,false)
	sheets.ramp=sheet(slope_h,slope_f,false) if ramps else null
	sheets.top=sheet(filled(TOP),hi,true)
	if three:
		turf_floor=2.
		sheets.peak=sheet(filled(TOP*2.),peak,true)
		turf_floor=1.
	earth_mesh()
	sheets.turf=turf.commit()
	if rivers: sheets.water=flood()

func flood()->ArrayMesh:
	var V=PackedVector3Array()
	var U=PackedVector2Array()
	var W=PackedVector2Array()
	var I=PackedInt32Array()
	var C=PackedColorArray()
	var ids={}
	var fx=(gx-1)*2+1
	var near={}     # stones standing in water by 4 m squares
	for q in shore:
		var c=Vector2i((Vector2(q.x,q.y)/4.).floor())
		for dz in range(-1,2):
			for dx in range(-1,2):
				var key=c+Vector2i(dx,dz)
				if not near.has(key): near[key]=[]
				near[key].append(q)
	for z in gz-1:
		for x in gx-1:
			var k=z*gx+x
			if minf(minf(wet[k],wet[k+1]),minf(wet[k+gx],wet[k+gx+1]))>.5 or hi[k]>2.: continue
			for q in 4:
				var ids4=[]
				for c in [[0,0],[1,0],[1,1],[0,1]]:
					var ix=x*2+q%2+c[0]
					var iz=z*2+q/2+c[1]
					var id=iz*fx+ix
					if not ids.has(id):
						ids[id]=V.size()
						var p=org+Vector2(ix,iz)*STEP*.5
						V.append(Vector3(p.x,WATER,p.y))
						C.append(Color(sample(shoal,p) if fords else 0.,clampf((WATER-sample(low,p))*.5,0.,1.),0.))
						U.append(Vector2(sample(wet_s,p),sample(wet_t,p)))
						var d=5.     # further away it makes no difference
						for s in near.get(Vector2i((p/4.).floor()),[]): d=minf(d,p.distance_to(Vector2(s.x,s.y))-s.z)
						W.append(Vector2(-sample(wet,p),d))
					ids4.append(ids[id])
				I.append_array([ids4[0],ids4[1],ids4[2],ids4[0],ids4[2],ids4[3]])
	if I.is_empty(): return null
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=V
	arrays[Mesh.ARRAY_COLOR]=C
	arrays[Mesh.ARRAY_TEX_UV]=U
	arrays[Mesh.ARRAY_TEX_UV2]=W
	arrays[Mesh.ARRAY_INDEX]=I
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
