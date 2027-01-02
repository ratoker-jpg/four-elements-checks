class_name Shapes
# Faceted solids cut by planes: every facet is a flat polygon with a lighter worn edge.
# Used by cliffs, stones, ore beds and leaf clumps, so the whole scene shares one hand.
const ROCK=Color("8f868a")
# Colours and plants of the country, set before a map is built (rts/biomes.gd). Empty: the green one.
static var paint={}
static func ink(name:String,usual:Color)->Color: return paint.get(name,usual)

static func begin()->SurfaceTool:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func vert(st,p,n,c):
	st.set_color(c)
	st.set_normal(n)
	st.add_vertex(p)

# Flat triangle turned towards `out`.
static func tri(st,a,b,c,out,ca,cb=null,cc=null):
	if cb==null: cb=ca
	if cc==null: cc=ca
	var n=(c-a).cross(b-a)
	if n.length_squared()<1e-12: return
	n=n.normalized()
	if n.dot(out)<0.:
		vert(st,a,-n,ca); vert(st,c,-n,cc); vert(st,b,-n,cb)
	else:
		vert(st,a,n,ca); vert(st,b,n,cb); vert(st,c,n,cc)

static func quad(st,a,b,c,d,out,col,low=null):
	if low==null: low=col
	tri(st,a,b,c,out,col,col,low)
	tri(st,a,c,d,out,col,low,low)

static func shade(c:Color,k:float)->Color:
	return Color(c.r*k,c.g*k,c.b*k)

# o: edge (m), gain (edge light), low/high (y range of the gradient), dark (factor at the foot),
#    back (darken where local z is below 0), top (colour of facets that look up), spread (facet contrast)
static func cut(st:SurfaceTool,planes:Array,xf:Transform3D,col:Color,rng:RandomNumberGenerator,o:={}):
	var typed:Array[Plane]=[]
	typed.assign(planes)
	# one shared list of corners keeps neighbouring facets watertight
	var pts=[]
	for p in Geometry3D.compute_convex_mesh_points(typed):
		var fresh=true
		for q in pts:
			if q.distance_squared_to(p)<2.5e-5:
				fresh=false
				break
		if fresh: pts.append(p)
	if pts.size()<4: return
	var lo=1e9
	var hi=-1e9
	for p in pts:
		lo=minf(lo,p.y)
		hi=maxf(hi,p.y)
	lo=o.get("low",lo)
	hi=o.get("high",hi)
	var dark=o.get("dark",.7)
	var width=o.get("edge",.055)
	var gain=o.get("gain",1.2)
	var spread=o.get("spread",.1)
	var back=o.get("back",false)
	for pl in typed:
		var face=[]
		for p in pts:
			if absf(pl.distance_to(p))<.0055: face.append(p)
		if face.size()<3: continue
		if pl.normal.y<-.9: continue
		var mid=Vector3.ZERO
		for p in face: mid+=p/face.size()
		var ax=(face[0]-mid).normalized()
		var ay=pl.normal.cross(ax)
		face.sort_custom(func(a,b): return atan2((a-mid).dot(ay),(a-mid).dot(ax))<atan2((b-mid).dot(ay),(b-mid).dot(ax)))
		var base=col
		var up=pl.normal.y
		if o.has("top") and up>.72: base=o.top
		base=shade(base,rng.randf_range(1.-spread,1.+spread)*(1.07 if up>.6 else 1.))
		var n=(xf.basis*pl.normal).normalized()
		var outer=[]
		var inner=[]
		var tone=[]
		# linear in height and depth, so the fan of triangles never shows inside a facet
		var light=func(p): return lerpf(dark,1.,clampf((p.y-lo)/maxf(.01,hi-lo),0.,1.))*(1.+(minf(0.,maxf(-.8,p.z))*.55 if back else 0.))
		for p in face:
			tone.append(light.call(p))
			var to=mid-p
			outer.append(xf*p)
			inner.append(xf*(p+to*minf(.3,width*1.2/maxf(.01,to.length()))))
		for i in face.size():
			var j=(i+1)%face.size()
			var ca=shade(base,tone[i])
			var cb=shade(base,tone[j])
			var m=xf*mid
			tri(st,m,inner[i],inner[j],n,shade(base,light.call(mid)),ca,cb)
			tri(st,outer[i],outer[j],inner[j],n,shade(ca,gain),shade(cb,gain),shade(cb,gain))
			tri(st,outer[i],inner[j],inner[i],n,shade(ca,gain),shade(cb,gain),shade(ca,gain))

# Ellipsoid chipped by `count` planes.
static func blob(st,xf,radii:Vector3,count:int,jitter:float,col,rng,o:={},extra:=[]):
	var planes=[]
	for i in count:
		var y=1.-2.*(i+.5)/count
		var a=i*2.39996+rng.randf_range(-.3,.3)
		var r=sqrt(1.-y*y)
		var n=Vector3(cos(a)*r,y+rng.randf_range(-.12,.12),sin(a)*r).normalized()
		var m=n/radii
		planes.append(Plane(m.normalized(),rng.randf_range(1.-jitter,1.+jitter*.3)/m.length()))
	planes.append_array(extra)
	cut(st,planes,xf,col,rng,o)

# Chiselled block, origin in the middle of the base, bevelled at the top and on upright corners.
static func block(st,xf,size:Vector3,bevel:float,col,rng,o:={}):
	var h=size*.5
	var planes=[Plane(Vector3.DOWN,0.),Plane(Vector3(rng.randf_range(-.1,.1),1,rng.randf_range(-.1,.1)).normalized(),size.y)]
	for s in [-1,1]:
		planes.append(Plane(Vector3(s,rng.randf_range(.02,.16),rng.randf_range(-.12,.12)).normalized(),h.x))
		planes.append(Plane(Vector3(rng.randf_range(-.12,.12),rng.randf_range(.02,.16),s).normalized(),h.z))
		for q in [-1,1]:
			var n=Vector3(s,rng.randf_range(0.,.3),q*rng.randf_range(.7,1.3)).normalized()
			planes.append(Plane(n,n.dot(Vector3(s*h.x,size.y*.5,q*h.z))-bevel*rng.randf_range(.5,1.5)))
		for n in [Vector3(s,1.1,0),Vector3(0,1.1,s)]:
			n=n.normalized()
			planes.append(Plane(n,n.dot(Vector3(s*h.x*absf(signf(n.x)),size.y,s*h.z*absf(signf(n.z))))-bevel*rng.randf_range(.5,1.1)))
	cut(st,planes,xf,col,rng,o)

# Exact box with a small chamfer, for masonry.
static func brick(st,xf,size:Vector3,c:float,col,rng,o:={}):
	var h=size*.5
	var planes=[]
	for s in [-1,1]:
		planes.append(Plane(Vector3(s,0,0),h.x))
		planes.append(Plane(Vector3(0,0,s),h.z))
		planes.append(Plane(Vector3(0,s,0),size.y if s>0 else 0.))
		for n in [Vector3(s,1,0).normalized(),Vector3(0,1,s).normalized()]:
			planes.append(Plane(n,n.dot(Vector3(s*h.x*absf(signf(n.x)),size.y,s*h.z*absf(signf(n.z))))-c*.7))
		for q in [-1,1]:
			var n=Vector3(s,0,q).normalized()
			planes.append(Plane(n,n.dot(Vector3(s*h.x,0,q*h.z))-c*.7))
	cut(st,planes,xf,col,rng,o)

static func at(p:Vector3,yaw:=0.,tilt:=Vector3.ZERO)->Transform3D:
	return Transform3D(Basis.from_euler(Vector3(tilt.x,yaw,tilt.z)),p)

# Eight different silhouettes, about 1 m radius, sunk .15 m into the ground.
const STONES=8
static func stone(k:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=410+k*17
	var st=begin()
	var c=ink("rock",ROCK).lerp(ink("rock3",Color("93877f")),[.0,.6,.2,0.,.1,.9,.3,.5][k])
	var foot=[Plane(Vector3.DOWN,.16)]
	var o={"low":-.16,"dark":.66}
	match k:
		0: # round boulder
			blob(st,at(Vector3(0,.55,0)),Vector3(.95,.8,.9),15,.12,c,rng,{"low":-.7,"dark":.66},[Plane(Vector3.DOWN,.7)])
		1: # low wide dome with a broken side
			blob(st,at(Vector3(0,.2,0)),Vector3(1.25,.78,.9),13,.14,c,rng,{"low":-.36,"dark":.66},[Plane(Vector3.DOWN,.36),Plane(Vector3(.9,.45,.2).normalized(),.8)])
		2: # long slab that leans on the ground
			block(st,at(Vector3(.1,-.35,0),.2,Vector3(0,0,.36)),Vector3(2.3,.82,1.05),.3,c,rng,o)
		3: # split in two
			blob(st,at(Vector3(-.4,.45,0),0.,Vector3(0,0,.1)),Vector3(.72,1.15,.8),12,.1,c,rng,{"low":-.6},[Plane(Vector3.DOWN,.62),Plane(Vector3(1,.12,.1).normalized(),.3)])
			blob(st,at(Vector3(.55,.2,.12),0.,Vector3(0,0,-.22)),Vector3(.66,.78,.74),12,.1,c,rng,{"low":-.4},[Plane(Vector3.DOWN,.4),Plane(Vector3(-1,.1,-.1).normalized(),.3)])
		4: # fang
			cut(st,[Plane(Vector3.DOWN,.16),Plane(Vector3(-1,.34,.1).normalized(),.62),Plane(Vector3(1,.1,.25).normalized(),.52),Plane(Vector3(.1,.22,1).normalized(),.62),Plane(Vector3(0,.2,-1).normalized(),.6),Plane(Vector3(-.75,.5,.75).normalized(),.86),Plane(Vector3(.8,.25,-.7).normalized(),.66),Plane(Vector3(-.8,1.,.1).normalized(),1.42),Plane(Vector3(.55,1.,-.2).normalized(),1.85)],at(Vector3.ZERO),c,rng,o)
			blob(st,at(Vector3(.75,.1,.3)),Vector3(.45,.42,.42),11,.1,c,rng,o)
		5: # flat plate
			block(st,at(Vector3(0,-.12,0),.4),Vector3(2.25,.52,1.75),.42,c,rng,{"low":0.,"dark":.6})
		6: # pile of three
			blob(st,at(Vector3(-.5,.3,.1)),Vector3(.72,.6,.7),13,.1,c,rng,{"low":-.4},[Plane(Vector3.DOWN,.45)])
			blob(st,at(Vector3(.58,.25,.28)),Vector3(.6,.5,.56),12,.1,shade(c,.95),rng,{"low":-.4},[Plane(Vector3.DOWN,.4)])
			blob(st,at(Vector3(.08,.85,-.14)),Vector3(.62,.6,.6),13,.1,shade(c,1.05),rng,{"dark":.75})
		7: # two steps
			blob(st,at(Vector3(-.3,.5,-.15),.3),Vector3(.95,1.,.8),13,.16,c,rng,{"low":-.6,"dark":.62},[Plane(Vector3.DOWN,.66),Plane(Vector3(.12,1,.1).normalized(),.62)])
			blob(st,at(Vector3(.6,.25,.3),-.2),Vector3(.85,.7,.8),12,.14,c,rng,{"low":-.4,"dark":.62},[Plane(Vector3.DOWN,.41),Plane(Vector3(.1,1,-.06).normalized(),.3)])
	return st.commit()

static func stem(st,a:Vector3,b:Vector3,ra:float,rb:float,col:Color,rng,n:=6):
	var axis=(b-a).normalized()
	var x=axis.cross(Vector3.FORWARD if absf(axis.z)<.8 else Vector3.RIGHT).normalized()
	var z=x.cross(axis)
	var spin=rng.randf()*TAU
	for i in n:
		var d0=x*cos(spin+i*TAU/n)+z*sin(spin+i*TAU/n)
		var d1=x*cos(spin+(i+1)*TAU/n)+z*sin(spin+(i+1)*TAU/n)
		quad(st,b+d0*rb,b+d1*rb,a+d1*ra,a+d0*ra,d0+d1,shade(col,rng.randf_range(.85,1.15)),shade(col,.72))

# Conifer: torn skirts of pointed sprays. One calm green, darker under each tier.
static func pine(k:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=70+k*31
	var st=begin()
	var tiers=[5,4,6,5,4,6][k]
	var tall=[5.6,3.5,7.0,6.2,4.6,6.4][k]
	var wide=[1.75,1.3,1.65,2.15,1.55,1.4][k]
	var bole=[.85,.5,1.1,.9,.75,1.2][k]
	var green=Color("617f2e").lerp(Color("557a31"),[.0,.3,.7,.5,.2,.8][k])
	var wood=Color("6b4630")
	stem(st,Vector3(0,-.1,0),Vector3(0,bole+.6,0),.27+.02*tall,.16,wood,rng,7)
	for i in 5:
		var a=i*TAU/5+rng.randf()*.5
		stem(st,Vector3(cos(a),0,sin(a))*(.3+.035*tall)+Vector3.DOWN*.12,Vector3(0,.5,0),.1,.1,wood,rng,4)
	for j in tiers:
		var q=float(j)/tiers
		var r=wide*pow(1.-q,.82)*rng.randf_range(.94,1.06)+.1
		var foot=bole+(tall-bole)*q
		var peak=foot+(tall-bole)/tiers*lerpf(1.75,1.35,q)
		if j==tiers-1: peak=tall
		var n=9 if r>1. else 7
		var spin=rng.randf()*TAU
		var lean=Vector3(rng.randf_range(-.05,.05),0,rng.randf_range(-.05,.05))
		var tips=[]
		var gaps=[]
		for i in n:
			var a=spin+(i+rng.randf_range(-.17,.17))*TAU/n
			var b=spin+(i+.5+rng.randf_range(-.1,.1))*TAU/n
			var reach=r*rng.randf_range(.88,1.14)
			tips.append(Vector3(cos(a)*reach,foot-.17*r*rng.randf_range(.6,1.5),sin(a)*reach)+lean)
			gaps.append(Vector3(cos(b),0,sin(b))*r*rng.randf_range(.62,.74)+Vector3.UP*(foot+.16*r)+lean)
		var top=Vector3(0,peak,0)
		var heart=Vector3(0,foot+.3*r,0)
		for i in n:
			var i2=(i+1)%n
			var out=(tips[i]+gaps[i])*Vector3(1,0,1)+Vector3.UP
			var t=shade(green,rng.randf_range(.93,1.08))
			tri(st,top,tips[i],gaps[i],out,shade(t,.86),shade(t,1.2),shade(t,.8))
			out=(tips[i2]+gaps[i])*Vector3(1,0,1)+Vector3.UP
			t=shade(green,rng.randf_range(.9,1.03))
			tri(st,top,gaps[i],tips[i2],out,shade(t,.86),shade(t,.76),shade(t,1.14))
			tri(st,heart,tips[i],gaps[i],Vector3.DOWN,shade(green,.35),shade(green,.55),shade(green,.45))
			tri(st,heart,gaps[i],tips[i2],Vector3.DOWN,shade(green,.35),shade(green,.45),shade(green,.55))
	return st.commit()

static func clump(st,p,radii,col,rng):
	blob(st,at(p,rng.randf()*TAU),radii,19,.07,col,rng,{"dark":.6,"edge":.035,"gain":1.07,"spread":.07})

# 0 round, 1 umbrella, 2 tall, 3 two crowns, 4 dead tree, 5 stump, 6..9 bushes
static func wood(k:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=900+k*13
	var st=begin()
	var bark=Color("74492c")
	var leaf=Color("6f8f2f")
	if k>=6:
		for q in [[[0,.38,0,.68],[.62,.28,.2,.48],[-.5,.26,.35,.45]],
				[[0,.55,0,.66],[-.55,.34,.1,.5],[.5,.4,-.2,.55],[.2,.25,.55,.42]],
				[[0,.3,0,.6],[.75,.25,.05,.5],[-.75,.28,-.05,.52],[.1,.24,.5,.4]],
				[[0,.5,0,.55],[.05,1.,-.05,.42],[.45,.3,.25,.42]]][k-6]:
			clump(st,Vector3(q[0],q[1],q[2]),Vector3(q[3],q[3]*.86,q[3]),leaf.lerp(Color("5f8534"),(k-6)*.22),rng)
		return st.commit()
	if k==5:
		stem(st,Vector3(0,-.1,0),Vector3(.03,.62,0),.5,.4,bark,rng,9)
		for i in 5:
			var a=i*TAU/5
			stem(st,Vector3(cos(a),-.08,sin(a))*.78,Vector3(cos(a)*.2,.4,sin(a)*.2),.1,.16,bark,rng,4)
		var ring=[]
		for i in 9: ring.append(Vector3(.03+cos(i*TAU/9)*.41,.63,sin(i*TAU/9)*.41))
		for i in 9:
			tri(st,Vector3(.03,.6,0),ring[i],ring[(i+1)%9],Vector3.UP,Color("a77b4a"),Color("d0a36a"))
		return st.commit()
	var crown=[
		[[0,3.5,0,1.45],[1.1,3.,.3,1.1],[-1.05,3.05,.35,1.15],[.2,2.95,1.1,1.1],[-.1,3.1,-1.05,1.1],[.35,4.3,-.1,1.]],
		[[0,3.8,0,1.35],[1.45,3.6,.2,1.1],[-1.5,3.55,.1,1.15],[.35,3.55,1.35,1.05],[-.3,3.6,-1.3,1.05],[2.35,3.4,-.2,.7],[-2.3,3.35,.3,.7]],
		[[0,2.2,0,1.05],[.35,2.9,.2,.95],[-.3,3.5,-.1,.95],[.1,4.3,.05,.82],[0,5.,0,.55],[-.35,2.5,.45,.75]],
		[[-1.1,3.6,0,1.25],[-1.8,3.2,.5,.85],[-.5,3.35,.7,.9],[1.35,2.9,.1,1.0],[1.9,2.65,.45,.65],[.9,2.65,.5,.65]],[]][k]
	var split=Vector3(.06,1.5,0)
	stem(st,Vector3(0,-.12,0),split,.42,.27,bark,rng,8)
	for i in 5:
		var a=i*TAU/5+.3
		stem(st,Vector3(cos(a),-.06,sin(a))*.66,Vector3(0,.6,0),.09,.16,bark,rng,4)
	if k==4:
		for q in [[.9,3.4,.2,.19],[-1.,3.1,-.1,.2],[.1,4.1,-.3,.22],[.2,2.9,.9,.13]]:
			var tip=Vector3(q[0],q[1],q[2])
			var elbow=split.lerp(tip,.5)+Vector3(0,-.12,0)
			stem(st,split+Vector3.DOWN*.1,elbow,q[3],q[3]*.7,bark,rng,5)
			stem(st,elbow,tip,q[3]*.7,.03,bark,rng,5)
			stem(st,elbow,elbow+Vector3(tip.z*.7+.3*signf(tip.x),.75,-tip.x*.5),q[3]*.5,.02,bark,rng,4)
		return st.commit()
	for i in mini(4,crown.size()):
		stem(st,split+Vector3.DOWN*.12,Vector3(crown[i][0],crown[i][1]-crown[i][3]*.4,crown[i][2]),.17,.1,bark,rng,5)
	for q in crown: clump(st,Vector3(q[0],q[1],q[2]),Vector3(q[3],q[3]*(.62 if k==1 else .82),q[3]),leaf,rng)
	return st.commit()

static func tuft(flower:bool)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=5
	var st=begin()
	for j in 6:
		var a=j*2.4
		var v=Vector3(cos(a),0,sin(a))
		var side=v.cross(Vector3.UP)*.06
		var tip=v*.24+Vector3.UP*rng.randf_range(.14,.28)
		for out in [v+Vector3.UP,-v-Vector3.UP]: tri(st,v*.04-side,v*.04+side,tip,out,Color("66852a"),Color("66852a"),Color("9bb244"))
	if flower:
		for j in 4:
			var p=Vector3(cos(j*2.1),0,sin(j*2.1))*.2+Vector3.UP*(.24+.05*(j%2))
			for k in 5:
				var a=k*TAU/5+j
				var v=Vector3(cos(a),.22,sin(a))*.084
				var w=v.cross(Vector3.UP)*.38
				quad(st,p+v*.18,p+v*.73+w,p+v*1.18,p+v*.73-w,Vector3.UP,Color("fffaed"))
				tri(st,p,p+v*.36-w*.4,p+v*.36+w*.4,Vector3.UP,Color("ffc537"))
	return st.commit()

# Tall grass, knee high to a tank. 0 green, 1 dry with ears.
static func reed(dry:bool)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=31 if dry else 17
	var st=begin()
	var foot=Color("8a7a35") if dry else Color("54752a")
	var tip_ink=Color("d2bd6c") if dry else Color("a3b94c")
	for j in 7:
		var a=j*2.4+rng.randf_range(-.3,.3)
		var v=Vector3(cos(a),0,sin(a))
		var side=v.cross(Vector3.UP)*rng.randf_range(.05,.08)
		var base=v*rng.randf_range(.03,.2)
		var tall=rng.randf_range(.55,1.15)
		var knee=base+v*tall*.14+Vector3.UP*tall*.6
		var tip=base+v*tall*rng.randf_range(.34,.6)+Vector3.UP*tall
		var mid=foot.lerp(tip_ink,.55)
		for out in [v+Vector3.UP,-v-Vector3.UP]:
			quad(st,knee-side*.8,knee+side*.8,base+side,base-side,out,mid,foot)
			tri(st,knee-side*.8,knee+side*.8,tip,out,mid,mid,tip_ink)
	return st.commit()
