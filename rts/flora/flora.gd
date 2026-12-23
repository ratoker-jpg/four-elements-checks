extends RefCounted
# Painted plants (brief 62). Broadleaf trees and bushes: soft pads covered with brush strokes, each stroke one tone.
# Spruces: skirts of folded, torn sprays. Trunks and stones stay faceted, like the tanks.
const Sheaf=preload("res://rts/flora/sheaf.gd")
# Rows of rts/flora/ramps.png for each country: foliage of trees (the first for kinds 0 and 3), needles, bushes.
# A quarter added to the number says "needles": folded facets, the brush hardly seen (flora.gdshader).
const PAINTS={"green":[1,1,2,3],"snow":[4,4,5,6],"ash":[7,10,8,9],"sand":[11,11,12,13]}
const BARKS={"green":"77523a","snow":"66564f","ash":"4a3d3a","sand":"94704c"}
const BLADES={"green":["4f7a2a","86a835","c3cf52"],"snow":["5d6a62","8f9c92","dfe7ea"],"ash":["4a4038","7a6250","b08a5e"],"sand":["7d7036","ab9a4e","d8c67a"]}
static var land="green"      # the country the models are made for, set by rts/biomes.gd
static func leaves(k:=0)->int: return PAINTS[land][0 if k%3==0 else 1]
static func needles()->float: return PAINTS[land][2]+.25
static func bushes()->int: return PAINTS[land][3]
static func bark()->Color: return Color(BARKS[land])

static func shader()->Shader: return preload("res://rts/flora/flora.gdshader")
static func paint(m:ShaderMaterial):
	m.set_shader_parameter("brush",preload("res://rts/flora/brush.png"))
	m.set_shader_parameter("ramps",preload("res://rts/flora/ramps.png"))
static func material()->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=shader()
	paint(m)
	return m
static var made={}
static func model(kind:String,k:int)->ArrayMesh:
	var key=land+kind+str(k)
	if not made.has(key): made[key]=sheaf(kind,k).mesh()
	return made[key]
static func sheaf(kind:String,k:int)->Sheaf:
	match kind:
		"tree": return tree(k)
		"spruce": return spruce(k)
		"bush": return bush(k)
		"stone": return stone(k)
		"tuft": return tuft(k)
		"dead": return dead()
		"stump": return stump()
		"acacia": return acacia(k)
		"palm": return palm(k)
	return Sheaf.new()
static func tone(t:float)->Color: return Color(1,1,1,clampf(t,0.,1.))
static func dice(k:int)->RandomNumberGenerator:
	var rng=RandomNumberGenerator.new()
	rng.seed=6200+k*97
	return rng

# ---------- wood ----------
# Bent faceted pole through the points.
static func limb(s:Sheaf,path:Array,radii:Array,n:int,rng,col=null,till:=2,low:=.62):
	if col==null: col=bark()
	var rings=[]
	var axis=(path[-1]-path[0]).normalized()
	var x=axis.cross(Vector3.FORWARD if absf(axis.z)<.8 else Vector3.RIGHT).normalized()
	var z=x.cross(axis)
	var spin=rng.randf()*TAU
	for i in path.size():
		var ring=[]
		for j in n: ring.append(path[i]+(x*cos(spin+j*TAU/n)+z*sin(spin+j*TAU/n))*radii[i]*rng.randf_range(.88,1.12))
		rings.append(ring)
	for j in n:
		var j2=(j+1)%n
		var side=rng.randf_range(.84,1.2)
		for i in path.size()-1:
			var k=side*rng.randf_range(.93,1.08)
			var out=(rings[i][j]+rings[i][j2]+rings[i+1][j]+rings[i+1][j2])/4.-(path[i]+path[i+1])/2.
			var foot=Shapes.shade(col,k*lerpf(low,1.,minf(1.,path[i].y/1.1)))
			var head=Shapes.shade(col,k*lerpf(low,1.,minf(1.,path[i+1].y/1.1)))
			s.flat(rings[i][j],rings[i][j2],rings[i+1][j],out,foot,foot,head,till)
			s.flat(rings[i][j2],rings[i+1][j2],rings[i+1][j],out,foot,head,head,till)

static func roots(s:Sheaf,count:int,reach:float,thick:float,rng):
	var spin=rng.randf()*TAU
	for i in count:
		var a=spin+(i+rng.randf_range(-.2,.2))*TAU/count
		var v=Vector3(cos(a),0,sin(a))
		var r=reach*rng.randf_range(.8,1.2)
		limb(s,[Vector3.UP*thick*2.6+v*thick*.5,v*r*.52+Vector3.UP*thick*.55,v*r+Vector3.DOWN*.12],[thick*.8,thick*.74,thick*.2],5,rng,null,1,.8)

# ---------- strokes ----------
# One dab of the brush on a soft shape. at: its middle, n: normal the light sees, down: where the hair of the brush runs,
# ball: radius of the shape under it, the dab bends round it; long, wide: size, teeth: points of the torn end, t: tone, lift: how far the end stands off, row: paint.
static func dab(s:Sheaf,at:Vector3,face_n:Vector3,n:Vector3,down:Vector3,long:float,wide:float,teeth:int,t:float,lift:float,row:float,rng,till:=0,contrast:=.12,ball:=1e3):
	var side=down.cross(face_n).normalized()
	var grain=Vector2(rng.randf(),rng.randf())
	var root=[]
	var put=func(u:float,v:float,h:float,k:float,loose:float):
		var far=Vector2(u*wide,v*long)
		var p=at+side*far.x+down*far.y+face_n*(h-far.length_squared()/(2.*ball))
		return s.dot(p,(n+side*u*.3+down*v*.3).normalized(),tone(t+k),grain+Vector2(u*wide,v*long)*.62,Vector2(row,loose))
	var a=put.call(-.30,-.5,-.02,-contrast,0.)
	var b=put.call(.30,-.5,-.02,-contrast,0.)
	var mid=put.call(0.,-.05,lift*.75,.0,.3)
	var left=put.call(-.52,-.02,lift*.1,-contrast*.3,.3)
	var right=put.call(.52,-.02,lift*.1,-contrast*.3,.3)
	s.face(a,b,mid,face_n,till)
	s.face(a,mid,left,face_n,till)
	s.face(b,right,mid,face_n,till)
	var last=left
	var step=1.04/teeth
	for i in teeth:
		var q=((i+.5)/teeth-.5)*1.04
		var bow=.5*(1.-q*q*2.)+rng.randf_range(-.07,.09)
		var up=lift*rng.randf_range(.5,1.1)
		var one=put.call(q-step*.27,bow-.05,up,contrast*.5,1.)
		var two=put.call(q+step*.24,bow+rng.randf_range(-.03,.03),up,contrast*.5,1.)
		var gap=right
		if i<teeth-1:
			var g=((i+1.)/teeth-.5)*1.04
			gap=put.call(g,.5*(1.-g*g*2.)-.17,lift*.6,contrast*.1,.7)
		s.face(last,mid,one,face_n,till)
		s.face(one,mid,two,face_n,till)
		s.face(two,mid,gap,face_n,till)
		last=gap

# A soft pad: dark smooth body and rows of strokes over it like shingles.
# r: half sizes, crown: how high it sits in the crown (0..1) and so how much light it gets.
static func pad(s:Sheaf,c:Vector3,r:Vector3,crown:float,row:float,size:float,rng,o:={}):
	var teeth=o.get("teeth",3)
	var under=o.get("under",.72)
	var ph=[rng.randf()*TAU,rng.randf()*TAU,rng.randf()*TAU]
	var lump=func(d:Vector3):
		var a=atan2(d.z,d.x)
		return (.5*sin(2.*a+ph[0])+.6*sin(3.*a+ph[1]+d.y*2.)+.45*sin(5.*a+ph[2]-d.y*3.))*sqrt(maxf(0.,1.-d.y*d.y*.9))
	var on=func(d:Vector3): return c+Vector3(d.x*r.x,d.y*r.y*(1. if d.y>0. else under),d.z*r.z)*(1.+.12*lump.call(d))
	var nor=func(d:Vector3): return Vector3(d.x/r.x,d.y/r.y,d.z/r.z).normalized()
	var light=func(d:Vector3): return lerpf(.17,.55,smoothstep(-.45,.95,d.y))+crown*.20*smoothstep(-.2,.8,d.y)+.15*lump.call(d)
	# body
	var cols=11
	var rows=5
	var net=[]
	for i in rows+1:
		var y=lerpf(1.,-1.,float(i)/rows)
		var w=sqrt(maxf(0.,1.-y*y))
		var ring=[]
		for j in cols+1:       # the last column stands on the first one: the strokes do not squeeze into the seam
			var a=(j+.5*(i%2))*TAU/cols
			var d=Vector3(cos(a)*w,y,sin(a)*w)
			ring.append(s.dot(c+(on.call(d)-c)*1.01,nor.call(d),tone(light.call(d)-.10),Vector2(a*r.x*.62,y*r.y),Vector2(row,.2)))
		net.append(ring)
	for i in rows:
		for j in cols:
			var j2=j+1
			var out=(s.points[net[i][j]]+s.points[net[i+1][j]]+s.points[net[i][j2]]+s.points[net[i+1][j2]])/4.-c
			var q=[net[i][j],net[i][j2],net[i+1][j],net[i+1][j2]]
			if i>0: s.face(q[0],q[1],q[2] if i%2==0 else q[3],out)
			if i<rows-1:
				if i%2==0: s.face(q[1],q[3],q[2],out)
				else: s.face(q[0],q[3],q[2],out)
	# strokes, the lowest row first: it hangs over the edge
	var arc=(r.x+r.z)*.5
	var steps=maxi(3,roundi(arc*1.9/size))
	# all strokes of a crown are swept the same way, so they do not run from the top like the ribs of an umbrella
	var pull:Vector3=Vector3.DOWN+o.get("sweep",Vector3.ZERO)
	for i in steps:
		var polar=lerpf(2.0,.16,float(i)/(steps-1))
		var count=maxi(3,roundi(TAU*arc*sin(polar)/(size*.88)))
		var spin=rng.randf()*TAU
		for j in count:
			var a=spin+(j+rng.randf_range(-.25,.25))*TAU/count
			var q=polar+rng.randf_range(-.2,.2)
			var d=Vector3(cos(a)*sin(q),cos(q),sin(a)*sin(q))
			var n=nor.call(d)
			var down=(pull-n*n.dot(pull))
			down=down.normalized() if down.length()>.05 else Vector3(cos(a),0,sin(a))
			down=down.rotated(n,rng.randf_range(-.45,.45))
			var big=size*rng.randf_range(.72,1.3)
			var t=light.call(d)+rng.randf_range(-.04,.04)
			dab(s,on.call(d)+n*rng.randf_range(0.,.05),n,(n+Vector3.UP*.25).normalized(),down,big*o.get("long",.95),big*1.15,teeth,t,big*.16,row,rng,1 if j%2==0 else 0,o.get("contrast",.10),minf(r.y*1.1,arc)*1.2)

# ---------- trees ----------
# pads: [x, y, z, half width, half height]
const SIZE=.82           # as large as the trees before them: a tank behind a crown is still seen
const TREES=[
	{"tall":1.9,"thick":.40,"lean":[.12,.05],"pads":[[-.25,4.35,-.25,1.12,.86],[.75,4.05,.05,1.0,.74],[-1.50,3.40,.25,1.05,.72],[1.60,3.20,.25,1.02,.66],[.35,3.05,1.35,1.05,.64],[-.75,3.75,-1.25,1.0,.72],[-.85,2.95,1.25,.74,.5],[.95,3.65,-1.15,.92,.68],[-.35,3.75,.75,.85,.62]]},
	{"tall":2.7,"thick":.50,"lean":[-.25,.1],"pads":[[-.15,5.35,-.35,1.25,.86],[1.0,5.10,.15,1.08,.72],[-1.2,4.90,-.35,1.0,.68],[-2.35,4.00,.45,1.12,.58],[-1.45,4.20,1.15,.88,.52],[2.45,3.70,.30,1.10,.52],[1.60,3.60,1.20,.85,.45],[.25,4.75,1.05,1.0,.6]]},
	# a small round one
	{"tall":1.6,"thick":.32,"lean":[-.08,.04],"pads":[[0,3.95,0,1.12,.90],[-.95,3.15,.25,.92,.74],[.95,3.25,.05,.92,.74],[.05,2.95,.95,.92,.70],[0,3.25,-.95,.92,.74],[-.55,3.75,.55,.72,.56]]},
	# tall and narrow
	{"tall":2.0,"thick":.38,"lean":[.05,-.05],"pads":[[.05,6.05,0,.82,.82],[-.35,5.25,.15,.98,.80],[.50,4.95,-.10,.95,.78],[-.45,4.25,-.35,1.05,.78],[.40,4.05,.45,1.08,.76],[-.55,3.25,.45,1.0,.70],[.60,3.10,-.35,.95,.66]]},
	# leaning, with three plates of leaves apart from each other
	{"tall":2.5,"thick":.42,"lean":[.75,.15],"pads":[[1.35,5.05,-.10,1.30,.74],[.55,4.95,.45,.95,.62],[2.0,4.65,.55,.86,.52],[-1.15,3.75,.15,1.25,.60],[-1.85,3.55,.65,.78,.42],[2.55,3.20,-.25,1.02,.50],[2.05,3.05,.55,.70,.38]]},
	# old, low and wide on a thick trunk
	{"tall":1.6,"thick":.62,"lean":[-.10,.10],"pads":[[-.10,3.85,-.20,1.40,.86],[-1.75,3.25,-.15,1.22,.72],[1.75,3.35,-.10,1.24,.74],[.75,3.05,1.45,1.12,.64],[-1.0,2.95,1.45,1.05,.60],[.80,3.55,-1.40,1.10,.70],[-.95,3.50,-1.35,1.05,.68],[2.60,2.75,.70,.80,.46],[-2.65,2.65,.60,.82,.46]]},
]
static func tree(k:int)->Sheaf:
	var rng=dice(k)
	var s=Sheaf.new()
	var q=TREES[k]
	var w:float=q.thick
	var fork=Vector3(q.lean[0],q.tall,q.lean[1])
	limb(s,[Vector3.DOWN*.12,Vector3(fork.x*-.5,q.tall*.22,fork.z*-.4),Vector3(fork.x*.2,q.tall*.6,0),fork],[w*1.35,w*.98,w*.80,w*.82],7,rng)
	roots(s,5,w*2.7,w*.62,rng)
	var top=0.
	for p in q.pads: top=maxf(top,p[1])
	for p in q.pads:
		var goal=Vector3(p[0]*.86,p[1]-p[4]*.25,p[2]*.86)
		var knee=fork.lerp(goal,.5)+Vector3(p[0]*.12,-.10-absf(p[0])*.10,p[2]*.12)
		limb(s,[fork+Vector3.DOWN*.22,knee,goal],[w*.55,w*.36,w*.2],5,rng,null,1,1.)
	var sweep=Vector3(-.75,0,.55).rotated(Vector3.UP,k*1.1)
	for p in q.pads: pad(s,Vector3(p[0],p[1],p[2]),Vector3(p[3]*1.10,p[4]*1.08,p[3]*rng.randf_range(1.02,1.16)),clampf(1.-(top-p[1])*.55,0.,1.),leaves(k),.56 if k!=2 else .50,rng,{"sweep":sweep})
	s.shrink(SIZE)
	return s

# What is left of a felled one until it grows again.
static func stump()->Sheaf:
	var rng=dice(33)
	var s=Sheaf.new()
	limb(s,[Vector3.DOWN*.12,Vector3.UP*.18,Vector3.UP*.42],[.46,.36,.33],8,rng)
	roots(s,5,.85,.2,rng)
	for i in 8:
		var a=i*TAU/8
		var b=(i+1)*TAU/8
		s.flat(Vector3(0,.46,0),Vector3(cos(a)*.36,.43,sin(a)*.36),Vector3(cos(b)*.36,.43,sin(b)*.36),Vector3.UP,Color("c9a26c"),Color("a87c4c"),Color("a87c4c"))
	return s

# A dry one: the bare crown of a broadleaf tree.
static func dead()->Sheaf:
	var rng=dice(34)
	var s=Sheaf.new()
	var col=bark().lerp(Color("8d8078"),.35)
	var fork=Vector3(.10,1.7,0)
	limb(s,[Vector3.DOWN*.12,Vector3(-.05,.5,0),Vector3(.02,1.1,0),fork],[.52,.38,.30,.30],7,rng,col)
	roots(s,5,1.0,.24,rng)
	for q in [[1.05,3.5,.2,.21],[-1.1,3.2,-.1,.22],[.15,4.2,-.35,.24],[.25,3.0,1.0,.15],[-.35,2.9,-1.0,.15]]:
		var tip=Vector3(q[0],q[1],q[2])
		var elbow=fork.lerp(tip,.48)+Vector3(q[0]*.22,-.16,q[2]*.22)
		limb(s,[fork+Vector3.DOWN*.15,elbow,tip],[q[3],q[3]*.66,.03],5,rng,col,2,1.)
		for w in [[.55,1.2],[.8,-1.0]]:
			var from=elbow.lerp(tip,w[0]-.35)
			var out=(tip-elbow).rotated(Vector3.UP,w[1])*.55
			limb(s,[from,from+out*.6+Vector3.UP*.12,from+out+Vector3.UP*.42],[q[3]*.42,q[3]*.28,.015],4,rng,col,1,1.)
	return s

# ---------- hot country ----------
# Flat plates of leaves high over a thin forked trunk.
const ACACIAS=[
	{"tall":2.0,"thick":.27,"pads":[[0,4.55,0,1.75,.46],[-1.75,4.25,.30,1.05,.34],[1.75,4.20,.25,1.10,.34],[.30,4.20,1.35,1.05,.32],[-.25,4.35,-1.30,1.10,.36]]},
	{"tall":1.6,"thick":.24,"pads":[[.55,3.95,0,1.45,.42],[-1.15,3.25,.25,1.15,.36],[1.75,3.45,.45,.85,.28],[-.25,3.60,-.95,.95,.32]]},
	{"tall":2.6,"thick":.30,"pads":[[-.35,5.55,0,1.30,.42],[1.15,4.75,.20,1.35,.38],[-1.70,4.35,.35,1.15,.34],[.45,4.40,1.25,.85,.28]]},
]
static func acacia(k:int)->Sheaf:
	var rng=dice(110+k)
	var s=Sheaf.new()
	var q=ACACIAS[k]
	var w:float=q.thick
	var fork=Vector3(.18,q.tall,-.05)
	limb(s,[Vector3.DOWN*.12,Vector3(-.10,q.tall*.35,0),Vector3(.02,q.tall*.7,.03),fork],[w*1.45,w*.95,w*.85,w*.9],6,rng)
	roots(s,4,w*2.6,w*.6,rng)
	for p in q.pads:
		var goal=Vector3(p[0]*.8,p[1]-p[4]*.3,p[2]*.8)
		limb(s,[fork+Vector3.DOWN*.15,fork.lerp(goal,.55)+Vector3(p[0]*.10,-.22,p[2]*.10),goal],[w*.62,w*.42,w*.22],5,rng,null,1,1.)
	for p in q.pads: pad(s,Vector3(p[0],p[1],p[2]),Vector3(p[3],p[4],p[3]*rng.randf_range(.9,1.05)),1.,leaves(),.50,rng,{"sweep":Vector3(-.6,0,.4),"under":.6})
	return s

# Trunks: [height, how far the top leans, where to]
const PALMS=[
	{"trunks":[[5.0,.9,0.]],"long":2.35,"blades":9},
	{"trunks":[[4.6,1.5,.4],[3.3,1.3,3.3]],"long":2.0,"blades":8},
	{"trunks":[[3.6,.4,1.]],"long":2.6,"blades":11},
	{"trunks":[[6.0,1.3,2.2]],"long":2.15,"blades":9},
]
static func palm(k:int)->Sheaf:
	var rng=dice(130+k)
	var s=Sheaf.new()
	var q=PALMS[k]
	for t in q.trunks:
		var way=Vector3(cos(t[2]),0,sin(t[2]))*t[1]
		var at=Vector3(0,-.12,0)
		# rings: every piece of the trunk is wider at its foot than the end of the one below
		for i in 6:
			var f=(i+1.)/6.
			var to=way*f*f+Vector3.UP*t[0]*f
			limb(s,[at,to],[lerpf(.33,.19,f)*(1.2 if i==0 else 1.),lerpf(.25,.14,f)],6,rng,Shapes.shade(bark(),1.08 if i%2 else .92),2,.8)
			at=to
		for i in q.blades:
			var a=(i+rng.randf_range(-.2,.2))*TAU/q.blades
			frond(s,at,Vector3(cos(a),0,sin(a)),q.long*rng.randf_range(.88,1.1),[.66,.30,.50][i%3],rng.randf_range(.46,.62),rng,2 if i%2==0 else 1)
		for i in 4:
			var a=i*TAU/4+.4
			var nut=Shapes.begin()
			Shapes.blob(nut,Shapes.at(at+Vector3(cos(a)*.2,-.17,sin(a)*.2)),Vector3(.13,.15,.13),8,.05,Color("7a5230"),rng,{})
			s.take(nut,Transform3D.IDENTITY,0)
	return s
# A leaf of a palm: up, over and down, its edge torn into fingers. Dark at the stem and below, light at the ends.
static func frond(s:Sheaf,root:Vector3,out:Vector3,long:float,lift:float,t:float,rng,till:=2):
	var side=Vector3(-out.z,0,out.x)
	var spine=[]
	for i in 6:
		var q=i/5.
		spine.append(root+out*long*q*(1.-.12*q)+Vector3.UP*(lift*sin(q*PI*.75)*1.35-1.15*q*q*long*.42))
	var wide=[.08,.36,.46,.42,.28,.02]
	var u=Vector2(needles(),.8)
	for i in 5:
		for d in [-1.,1.]:
			var a=spine[i]
			var b=spine[i+1]
			var a2=a+side*d*wide[i]+Vector3.DOWN*wide[i]*.6
			var b2=a.lerp(b,.72)+side*d*wide[i+1]+Vector3.DOWN*wide[i+1]*.6
			var finger=b+out*.16+side*d*(wide[i+1]+.10)+Vector3.DOWN*(wide[i+1]*.75+.08)
			var k:float=t+lerpf(-.20,.14,i/4.)+(.05 if d<0. else -.06)
			var up=Vector3.UP+side*d*.6
			var g=Vector2(rng.randf(),rng.randf())
			s.flat(a,b,a2,up,tone(k-.10),tone(k),tone(k),till,u,g)
			s.flat(b,b2,a2,up,tone(k),tone(k+.10),tone(k),till,u,g)
			s.flat(b,finger,b2,up,tone(k),tone(k+.30),tone(k+.10),mini(till,1),u,g)
			s.flat(a,b,a2,-up,tone(.10),tone(.16),tone(.18),till,u,g)
			s.flat(b,b2,a2,-up,tone(.16),tone(.2),tone(.18),till,u,g)

# [x, y, z, half width, half height]; "bloom": how many blossoms
const BUSHES=[
	{"pads":[[0,.52,0,.68,.52],[.62,.34,.2,.50,.38],[-.58,.36,.22,.52,.40],[.05,.32,.6,.5,.36]]},
	{"pads":[[-.25,.62,0,.66,.60],[.5,.42,-.1,.58,.46],[.15,.3,.5,.52,.36],[-.8,.3,.2,.42,.34],[.95,.26,.25,.36,.28]]},
	{"pads":[[-1.0,.34,.05,.56,.40],[-.25,.46,-.05,.62,.50],[.50,.38,.05,.58,.44],[1.10,.26,.10,.44,.32]]},
	{"pads":[[0,.72,0,.74,.74],[.38,.36,.38,.46,.38],[-.40,.34,.30,.46,.36]],"bloom":34},
	{"pads":[[-.42,.26,.10,.42,.32],[.40,.30,-.05,.46,.36],[.10,.22,.50,.38,.28]]},
	{"pads":[[-.55,.56,-.05,.66,.58],[.62,.48,0,.62,.52],[.05,.28,.55,.56,.34],[1.15,.24,.30,.40,.28],[-1.1,.26,.25,.42,.30]],"bloom":30},
]
static func bush(k:int)->Sheaf:
	var rng=dice(40+k)
	var s=Sheaf.new()
	var q=BUSHES[k]
	for p in q.pads: pad(s,Vector3(p[0],p[1],p[2]),Vector3(p[3],p[4],p[3]),clampf(p[1]*1.1,0.,1.)*.75,bushes(),.40,rng,{"contrast":.18,"long":.9,"under":.9})
	# blossoms, berries under the snow; none in the burnt country
	var ink={"green":Color("fff3e6"),"snow":Color("c2453a"),"sand":Color("e59a4a")}.get(land)
	if ink==null: return s
	for i in q.get("bloom",0):
		var p=q.pads[i%q.pads.size()]
		var a=rng.randf()*TAU
		var up=rng.randf_range(.15,.95)
		var d=Vector3(cos(a)*sqrt(1.-up*up),up,sin(a)*sqrt(1.-up*up))
		var c=Vector3(p[0],p[1],p[2])+Vector3(d.x*p[3],d.y*p[4],d.z*p[3])*1.05+d*.03
		if q.pads.any(func(o): return o!=p and ((c-Vector3(o[0],o[1],o[2]))/Vector3(o[3],o[4],o[3])).length()<1.1): continue
		var x=d.cross(Vector3.FORWARD if absf(d.z)<.8 else Vector3.RIGHT).normalized()*rng.randf_range(.06,.09)
		var z=x.cross(d)
		for j in 4:
			var v=[x,z,-x,-z]
			s.flat(c+d*.05,c+v[j],c+v[(j+1)%4],d,Shapes.shade(ink,.86),ink,ink,1)
	return s

# ---------- spruces ----------
const SPRUCES=[
	{"tall":7.0,"wide":2.15,"bole":1.25,"tiers":6,"thick":.40},
	{"tall":5.4,"wide":1.65,"bole":1.0,"tiers":5,"thick":.32},
	{"tall":7.8,"wide":1.55,"bole":1.35,"tiers":7,"thick":.36},
	{"tall":3.7,"wide":1.40,"bole":.55,"tiers":4,"thick":.24},
]
# A folded spray: from the stem outwards and down, its end torn into points.
static func spray(s:Sheaf,from:Vector3,v:Vector3,long:float,wide:float,drop:float,t:float,rng,till:=0):
	var side=v.cross(Vector3.UP)
	var along=func(q:float): return from+v*long*q+Vector3.DOWN*drop*(1.45*q-.45*q*q)
	var fold=wide*.17
	var spine=[along.call(0.),along.call(.55)+Vector3.UP*fold,along.call(1.)]
	var dim=tone(t-.34)
	var half=tone(t)
	var tip=tone(t+.33)
	for q in [-1.,1.]:
		var k=.05 if q<0. else -.07
		var shift=func(c:Color): return tone(c.a+k)
		var edge=func(f:float,w:float,up:=0.): return along.call(f)+side*q*wide*w+Vector3.UP*up
		var root=edge.call(.02,.24)
		var hip=edge.call(.46,.47,-.02)
		var tooth=edge.call(rng.randf_range(.68,.80),rng.randf_range(.56,.66),-fold*.9)
		var notch=edge.call(.68,.30)
		var tooth2=edge.call(rng.randf_range(.88,.97),rng.randf_range(.30,.38),-fold*.6)
		var notch2=edge.call(.85,.13)
		var g=Vector2(rng.randf(),rng.randf())
		var u=Vector2(needles(),.6)
		s.flat(spine[0],root,spine[1],Vector3.UP,shift.call(dim),shift.call(dim),shift.call(half),till,u,g)
		s.flat(root,hip,spine[1],Vector3.UP,shift.call(dim),shift.call(half),shift.call(half),till,u,g)
		s.flat(spine[1],hip,notch,Vector3.UP,shift.call(half),shift.call(half),shift.call(half),till,u,g)
		s.flat(hip,tooth,notch,Vector3.UP,shift.call(half),shift.call(tip),shift.call(half),till,u,g)
		s.flat(spine[1],notch,notch2,Vector3.UP,shift.call(half),shift.call(half),shift.call(tip),till,u,g)
		s.flat(notch,tooth2,notch2,Vector3.UP,shift.call(half),shift.call(tip),shift.call(tip),till,u,g)
		s.flat(spine[1],notch2,spine[2],Vector3.UP,shift.call(half),shift.call(tip),shift.call(tip),till,u,g)

static func spruce(k:int)->Sheaf:
	var rng=dice(20+k)
	var s=Sheaf.new()
	var q=SPRUCES[k]
	limb(s,[Vector3.DOWN*.12,Vector3.UP*q.bole*.4,Vector3.UP*(q.bole+.9)],[q.thick*1.3,q.thick*.85,q.thick*.6],7,rng)
	roots(s,5,q.thick*2.7,q.thick*.62,rng)
	var span:float=q.tall-q.bole
	# dark heart: no light comes through between the sprays
	var n=8
	for i in n:
		var a=i*TAU/n
		var b=(i+1)*TAU/n
		var foot=q.bole+.42
		var r:float=q.wide*.58
		s.flat(Vector3(cos(a)*r,foot,sin(a)*r),Vector3(cos(b)*r,foot,sin(b)*r),Vector3.UP*(q.tall-.25),Vector3(cos(a)+cos(b),.3,sin(a)+sin(b)),tone(.06),tone(.06),tone(.3),2,Vector2(needles(),0))
		s.flat(Vector3(cos(a)*r,foot,sin(a)*r),Vector3(cos(b)*r,foot,sin(b)*r),Vector3.UP*(foot+.3),Vector3.DOWN,tone(0.),tone(0.),tone(0.),2,Vector2(needles(),0))
	for j in q.tiers:
		var f=float(j)/q.tiers
		var r:float=q.wide*pow(1.-f,.88)*rng.randf_range(.95,1.05)+.10
		var drop:float=lerpf(.46,.80,f)*r+.16
		var foot:float=q.bole+span*f*.97-.05
		var count=clampi(roundi(TAU*r/1.12),5,11)
		var spin=rng.randf()*TAU
		for i in count:
			var a=spin+(i+rng.randf_range(-.16,.16))*TAU/count
			var v=Vector3(cos(a),0,sin(a))
			var long=r*rng.randf_range(.86,1.12)
			spray(s,Vector3.UP*(foot+drop)+v*.04,v,long,minf(1.45,TAU*r/count*1.30),drop*rng.randf_range(.92,1.12),lerpf(.30,.50,f)+rng.randf_range(-.11,.11),rng,1 if i%2==0 else 0)
	# the top bud
	for i in 5:
		var a=i*TAU/5
		var b=(i+1)*TAU/5
		s.flat(Vector3(cos(a)*.15,q.tall-.55,sin(a)*.15),Vector3(cos(b)*.15,q.tall-.55,sin(b)*.15),Vector3.UP*(q.tall+.12),Vector3(cos(a)+cos(b),.2,sin(a)+sin(b)),tone(.55),tone(.55),tone(.9),2,Vector2(needles(),.5))
	return s

# ---------- stones and grass ----------
# Eight silhouettes about a metre in radius. Their heights are known to land_map.gd (put_stone), keep them.
static func stone(k:int)->Sheaf:
	var rng=dice(60+k)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var base=Shapes.ink("rock",Shapes.ROCK).lerp(Shapes.ink("rock3",Color("93877f")),[0.,.5,.2,.1,0.,.8,.3,.5][k])
	var moss=Shapes.ink("moss",Color("7f9a37")).lerp(base,.30)
	var o={"dark":.62,"edge":.045,"gain":1.13,"spread":.13}
	var bit=func(x,y,z,rx,ry,rz,count,low,extra:=[],top:=false):
		var p=o.duplicate()
		p.low=-low
		if top: p.top=moss
		Shapes.blob(st,Shapes.at(Vector3(x,y,z),rng.randf()*TAU if extra.is_empty() else 0.),Vector3(rx,ry,rz),count,.13,Shapes.shade(base,rng.randf_range(.93,1.06)),rng,p,[Plane(Vector3.DOWN,low)]+extra)
	match k:
		0: # boulder with a chip beside it
			bit.call(0.,.46,0.,.90,.78,.82,14,.62)
			bit.call(.92,.10,.40,.30,.27,.28,10,.26)
		1: # low dome under moss
			bit.call(0.,.20,0.,1.18,.66,.90,14,.36,[],true)
			bit.call(-1.0,.08,.45,.30,.24,.28,9,.24)
		2: # slab that leans on the ground
			Shapes.block(st,Shapes.at(Vector3(.1,-.33,0),.2,Vector3(0,0,.36)),Vector3(2.2,.78,1.05),.3,base,rng,{"low":-.16,"dark":.62,"edge":.045,"gain":1.13,"spread":.13})
			bit.call(-.72,.10,.62,.32,.28,.30,10,.26)
		3: # split in two
			bit.call(-.42,.46,0.,.74,1.12,.80,13,.62,[Plane(Vector3(1,.14,.1).normalized(),.30)])
			bit.call(.52,.22,.10,.66,.76,.72,12,.42,[Plane(Vector3(-1,.12,-.1).normalized(),.28)])
			bit.call(.15,.05,.92,.24,.20,.22,9,.2)
		4: # tooth with a shorter one at its foot
			bit.call(-.12,.55,0.,.62,1.26,.56,12,.7,[Plane(Vector3(.75,.55,.2).normalized(),.62)])
			bit.call(.62,.20,.22,.46,.60,.44,11,.36)
		5: # flat plate
			bit.call(0.,.02,0.,1.15,.38,.92,13,.18,[Plane(Vector3(.05,1,.03).normalized(),.27)])
			bit.call(.78,.0,.52,.52,.26,.42,11,.16,[],true)
		6: # heap
			bit.call(-.50,.30,.10,.70,.58,.66,13,.45)
			bit.call(.56,.24,.28,.58,.48,.54,12,.40)
			bit.call(.06,.80,-.14,.56,.54,.54,13,.5)
			bit.call(-.05,.05,.98,.24,.20,.24,9,.2)
		7: # two steps, moss on the lower one
			bit.call(-.30,.48,-.15,.92,.96,.78,13,.66,[Plane(Vector3(.12,1,.1).normalized(),.56)])
			bit.call(.60,.22,.32,.80,.62,.72,12,.41,[Plane(Vector3(.1,1,-.06).normalized(),.30)],true)
	s.take(st)
	return s

static func tuft(k:int)->Sheaf:
	var rng=dice(80+k)
	var s=Sheaf.new()
	var count=[8,6][k]
	for j in count:
		var a=j*2.4+rng.randf_range(-.3,.3)
		var v=Vector3(cos(a),0,sin(a))
		var side=v.cross(Vector3.UP)*rng.randf_range(.055,.08)
		var tall=rng.randf_range(.34,.72)*[1.,.7][k]*(1.15 if j<3 else 1.)
		var out=tall*rng.randf_range(.25,.75)*(.5 if j<3 else 1.)
		var base=v*.05
		var knee=base+v*out*.45+Vector3.UP*tall*.62
		var tip=base+v*out+Vector3.UP*tall
		var c=BLADES[land].map(func(q): return Color(q))
		for up in [1.,-1.]:
			var w=(v*-.4+Vector3.UP)*up
			var k2=1. if up>0. else .72
			s.flat(base-side*.7,base+side*.7,knee+side,w,Shapes.shade(c[0],k2),Shapes.shade(c[0],k2),Shapes.shade(c[1],k2),1,Vector2(0,0))
			s.flat(base-side*.7,knee+side,knee-side,w,Shapes.shade(c[0],k2),Shapes.shade(c[1],k2),Shapes.shade(c[1],k2),1,Vector2(0,0))
			s.flat(knee-side,knee+side,tip,w,Shapes.shade(c[1],k2),Shapes.shade(c[1],k2),Shapes.shade(c[2],k2),1,Vector2(0,0))
	return s
