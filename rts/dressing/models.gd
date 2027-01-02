extends RefCounted
# Things of the country that nobody drives round: boulders in place of the plain ones, what falls off rocks and trees, and what
# people have left behind. The same hand as the plants (rts/flora): facets for stone, wood and iron, strokes of the brush for moss.
# Whatever lies in the open is lower than the belly of a tank (.35 m).
const Flora=preload("res://rts/flora/flora.gd")
const Sheaf=preload("res://rts/flora/sheaf.gd")
const Biomes=preload("res://rts/biomes.gd")
const BOULDERS=5
const SNOW=Color("e6edf4")
# Fallen leaves, needles and twigs of each country.
const FALLEN={"green":["8a6a2c","a9812f","6f7a2b","b5652a"],"snow":["6b5a48","7d6a50","55604a","8b7a64"],"sand":["b59a52","9c8146","c7b071","8a7440"],"ash":["5a4a44","8b5a3a","453b3a","a06a40"]}
# The colours of the ground as land.gdshader has them; the other countries bring their own (rts/biomes.json).
const GROUND={"land_deep":[.188,.270,.038],"land_light":[.292,.356,.058],"road_deep":[.43,.275,.128],"road_light":[.565,.385,.195],"soil_deep":[.36,.245,.125],"soil_light":[.47,.335,.18]}
static func of_ground(kind:String)->Color:
	const Looks=preload("res://rts/nature/looks.gd")
	var own:Dictionary=Biomes.table()[land()].get("ground",{})
	var a=own.get(kind+"_deep",GROUND[kind+"_deep"])
	var b=own.get(kind+"_light",GROUND[kind+"_light"])
	if OS.get_environment("RTS_NATURE")!="off":
		var new_=Looks.of(land(),"ground",{})          # the land as it is seen, not as the baked maps know it
		a=new_.get(kind+"_deep",a)
		b=new_.get(kind+"_light",b)
	return Color((a[0]+b[0])*.5,(a[1]+b[1])*.5,(a[2]+b[2])*.5).linear_to_srgb()
# Wider than a plate of a faction's floor: see rts/undergrowth.gd.
const WIDE=["hulk","dug","crater","spoil","links","planks","tread","stripe","ice","pebbles","scree"]
static var made={}
static func land()->String: return Flora.land
static func model(kind:String,k:=0)->ArrayMesh:
	var key=land()+kind+str(k)
	if not made.has(key):
		var s:Sheaf=load("res://rts/dressing/models.gd").call(kind,k)
		# the brush runs along what stands and in all directions over what lies
		for i in s.points.size():
			var p:Vector3=s.points[i]
			if s.uv2s[i].x<.5 and s.normals[i].y>.55 and s.uvs[i]!=Vector2.ZERO: s.uvs[i]=Vector2.ZERO if kind in ["dug","crater","spoil","tread","stripe","ice"] else Vector2(p.x*.62+p.z*.21,p.z*.62-p.x*.17)+Vector2(.31,.17)
		if kind in WIDE: for i in s.uv2s.size(): s.uv2s[i]=Vector2(-1.,0.)
		made[key]=still(s).mesh()
	return made[key]
# Built of wood, iron or stone, or lying dead: it does not sway, though it wears the paint of the plants (flora.gdshader).
static func still(s:Sheaf)->Sheaf:
	for i in s.uv2s.size(): s.uv2s[i]=Vector2(s.uv2s[i].x,-1.)
	return s
static func dice(k:int)->RandomNumberGenerator:
	var rng=RandomNumberGenerator.new()
	rng.seed=10700+k*131
	return rng
static func soil()->Color: return Shapes.shade(of_ground("soil"),.90)
static func rock(k:=0.)->Color: return Shapes.ink("rock",Shapes.ROCK).lerp(Shapes.ink("rock3",Color("93877f")),k)
static func white()->bool: return land()=="snow"

# A small stone, clod or lump: two rings and a top, no bevels. r: half sizes.
static func lump(s:Sheaf,c:Vector3,r:Vector3,col:Color,rng,till:=1,n:=6,cover:=0.):
	var spin=rng.randf()*TAU
	var low=[]
	var high=[]
	for i in n:
		var a=spin+(i+rng.randf_range(-.28,.28))*TAU/n
		var v=Vector3(cos(a),0.,sin(a))
		low.append(c+Vector3(v.x*r.x,-r.y*.35,v.z*r.z)*rng.randf_range(.9,1.12))
		high.append(c+Vector3(v.x*r.x*.66,r.y*rng.randf_range(.45,.78),v.z*r.z*.66)*rng.randf_range(.92,1.08))
	var top=c+Vector3(rng.randf_range(-.2,.2)*r.x,r.y,rng.randf_range(-.2,.2)*r.z)
	var paint=func(shade_:float,up:float): return Shapes.shade(col,shade_).lerp(SNOW,cover*smoothstep(.45,.8,up))
	for i in n:
		var j=(i+1)%n
		var out=(low[i]+low[j])*.5-c
		var k=rng.randf_range(.86,1.12)
		var dark=paint.call(k*.60,0.)
		var mid=paint.call(k*1.04,.3)
		s.flat(low[i],low[j],high[i],out,dark,dark,mid,till)
		s.flat(low[j],high[j],high[i],out,dark,mid,mid,till)
		var lit=paint.call(k*1.20,1.)
		s.flat(high[i],high[j],top,Vector3.UP,mid.lerp(lit,.5),mid.lerp(lit,.5),lit,till)

# Blown sand (or snow) lying on hard ground. Rings that run in to a crest: the outermost lies on the ground and is a line one can see, a lip as
# high as a hand, the wind side is long, the lee steep. Soft inside, no facets, ripples across the wind.
static func dune(s:Sheaf,o:Vector3,long:float,wide:float,high:float,n:=54,ink=null):
	var own:Color=ink if ink!=null else shade_of_dune()
	var ph=o.x*1.7+o.z*2.3+long
	var steps=[[1.,0.,.74],[.965,.045,.90],[.90,.13,.98],[.81,.24,1.],[.72,.36,1.],[.62,.50,1.02],[.52,.64,1.04],[.41,.78,1.06],[.30,.90,1.09],[.17,.98,1.11],[.0,1.,1.11]]
	var at=func(a:float,q:Array)->Vector3:
		var k=1.+.13*sin(a*2.+ph)+.09*sin(a*3.-ph*.7)+.035*sin(a*7.+ph*2.)
		var v=Vector3(cos(a)*long*k*q[0]-(1.-q[0])*long*.26,0,sin(a)*wide*k*q[0])
		return o+v+Vector3.UP*(q[1]*high-(.03 if q[0]==1. else 0.)+(.030*sin(v.x*6.+1.6*sin(v.z*1.9)) if q[0]>.1 and q[0]<.95 and maxf(long,wide)>2.5 else 0.))
	var rings=[]
	for i in steps.size():
		var ring=[]
		for m in n:
			var a=m*TAU/n
			var p:Vector3=at.call(a,steps[i])
			var u:Vector3=at.call(a+.04,steps[i])-at.call(a-.04,steps[i])
			var w:Vector3=at.call(a,steps[mini(i+1,steps.size()-1)])-at.call(a,steps[maxi(i-1,0)])
			var up=Vector3.UP if i==steps.size()-1 else w.cross(u).normalized()
			if up.y<0.: up=-up
			ring.append(s.dot(p,up.lerp(Vector3.UP,.35).normalized(),Shapes.shade(own,steps[i][2]*(1.+(.09 if maxf(long,wide)>2.5 else .04)*sin((p.x-o.x)*6.+1.6*sin((p.z-o.z)*1.9))))))
		rings.append(ring)
	for i in rings.size()-1: for m in n:
		s.face(rings[i][m],rings[i][(m+1)%n],rings[i+1][m],Vector3.UP)
		if i<rings.size()-2: s.face(rings[i][(m+1)%n],rings[i+1][(m+1)%n],rings[i+1][m],Vector3.UP)
# The ground as it is seen from above is greyer and darker than its paint.
static func shade_of_dune()->Color:
	var c=of_ground("land")
	var g=c.get_luminance()
	return Shapes.shade(c.lerp(Color(g,g,g),.05),.87) if land()!="snow" else c

# ---------- boulders ----------
# A rough stone: a few large faces that lean inwards, no two alike, then the corners that stick out are knocked off.
static func rough(st:SurfaceTool,xf:Transform3D,r:Vector3,rng,col:Color,o:={},extra:=[],faces:=6,chips:=7):
	var planes:Array[Plane]=[Plane(Vector3.DOWN,r.y*.42)]
	var spin=rng.randf()*TAU
	for i in faces:
		var a=spin+(i+rng.randf_range(-.34,.34))*TAU/faces
		var n=Vector3(cos(a),rng.randf_range(.06,.42),sin(a)).normalized()
		var m=n/r
		planes.append(Plane(m.normalized(),rng.randf_range(.78,1.)/m.length()))
	for i in 3:
		var a=spin+i*TAU/3+rng.randf_range(-.5,.5)
		var n=Vector3(cos(a)*rng.randf_range(.25,.85),1.,sin(a)*rng.randf_range(.25,.85)).normalized()
		var m=n/r
		planes.append(Plane(m.normalized(),rng.randf_range(.70,.94)/m.length()))
	for q in extra: planes.append(q)
	var pts=Array(Geometry3D.compute_convex_mesh_points(planes)).filter(func(p): return p.y>-r.y*.3)
	pts.sort_custom(func(a,b): return (a/r).length()>(b/r).length())
	for i in mini(chips,pts.size()):
		var p:Vector3=pts[i]
		var n=(p/r/r+Vector3(rng.randfn(),rng.randfn()*.5,rng.randfn())*.22).normalized()
		planes.append(Plane(n,n.dot(p)-rng.randf_range(.05,.20)*minf(r.x,r.y)))
	var q={"dark":.48,"edge":.040,"gain":1.13,"spread":.12,"low":-r.y*.42}
	q.merge(o,true)
	Shapes.cut(st,planes,xf,col,rng,q)
# Weathered, a third of it in the ground, never alone: what broke off lies beside it. Radius about 1.
static func boulder(k:int)->Sheaf:
	var rng=dice(k)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var base=rock([.0,.35,.15,.5,.25][k])
	var moss=Shapes.ink("moss",Color("7f9a37")).lerp(base,.30)
	var bit=func(p:Vector3,r:Vector3,tilt:=Vector3.ZERO,extra:=[],green:=false,shade_:=1.,faces:=6):
		var o={}
		if green and land()!="sand": o.top=moss
		rough(st,Shapes.at(p,0.,tilt),r,rng,Shapes.shade(base,shade_),o,extra,faces)
	match k:
		0: # broad and low, one shoulder broken off
			bit.call(Vector3(-.08,.16,0),Vector3(1.10,.82,.90),Vector3(0,0,.10),[Plane(Vector3(.86,.42,.2).normalized(),.74)],true)
			bit.call(Vector3(1.02,.02,.30),Vector3(.44,.42,.40),Vector3(.1,0,-.35),[],false,1.06,5)
			bit.call(Vector3(-.80,.0,.70),Vector3(.30,.28,.28),Vector3(0,.4,0),[],false,.95,5)
		1: # split by frost: two halves that lean apart
			bit.call(Vector3(-.40,.18,0),Vector3(.80,1.02,.88),Vector3(0,0,.12),[Plane(Vector3(1,.03,.12).normalized(),.30)])
			bit.call(Vector3(.52,.08,.08),Vector3(.68,.80,.78),Vector3(0,0,-.22),[Plane(Vector3(-1,.03,-.08).normalized(),.24)],true,1.04)
			bit.call(Vector3(.10,-.02,.98),Vector3(.26,.24,.24),Vector3.ZERO,[],false,.95,5)
		2: # two beds, the upper worn back
			bit.call(Vector3(.05,.02,0),Vector3(1.22,.62,.96),Vector3(0,0,.08),[Plane(Vector3(.08,1,.03).normalized(),.40)],true,.95,7)
			bit.call(Vector3(-.22,.44,-.06),Vector3(.84,.66,.70),Vector3(0,.3,.10),[Plane(Vector3(.12,1,-.05).normalized(),.44)],false,1.05)
			bit.call(Vector3(1.0,.0,.66),Vector3(.30,.26,.28),Vector3.ZERO,[],false,1.,5)
		3: # high and leaning
			bit.call(Vector3(-.06,.28,0),Vector3(.80,1.30,.76),Vector3(.08,0,-.20),[Plane(Vector3(.72,.35,.6).normalized(),.56)],false,1.02,5)
			bit.call(Vector3(.66,.06,.40),Vector3(.52,.52,.48),Vector3(0,.5,.1),[],true,.96,5)
			bit.call(Vector3(-.66,.0,.52),Vector3(.34,.30,.30),Vector3.ZERO,[],false,1.05,5)
		4: # a family of three
			bit.call(Vector3(-.42,.14,-.12),Vector3(.82,.80,.74),Vector3(0,0,.06),[],true)
			bit.call(Vector3(.58,.08,.18),Vector3(.60,.58,.56),Vector3(0,.7,-.1),[],false,1.05,5)
			bit.call(Vector3(-.02,.02,.80),Vector3(.38,.32,.34),Vector3(0,.2,0),[],true,.95,5)
	s.take(st)
	# moss climbs in cushions from the shaded side, snow lies on top as a cap
	var caps=[[[-.55,.30,.62,.42,.14,.30],[.70,.18,.52,.26,.10,.20]],[[-.08,.16,.66,.34,.13,.24],[.92,.34,.40,.28,.10,.26]],[[-.75,.34,.56,.40,.12,.28],[.42,.38,.36,.34,.09,.26]],[[.20,.22,.66,.34,.13,.24],[-.52,.34,.42,.28,.12,.22]],[[.06,.24,.48,.36,.12,.26],[-.90,.26,.36,.28,.12,.24]]][k]
	if land()=="green":
		for q in caps: Flora.pad(s,Vector3(q[0],q[1]-.10,q[2]),Vector3(q[3],q[4]*1.3,q[5]),.30,Flora.bushes(),.20,rng,{"contrast":.13,"long":.85,"under":.6})
	if white(): whiten(s,.92)
	return s
# Snow on what looks up; on a flat thing it lies in patches.
static func whiten(s:Sheaf,much:float):
	for i in s.points.size():
		var c:Color=s.colors[i]
		var p:Vector3=s.points[i]
		if much<.9 and sin(p.x*2.9+p.z*1.7)+sin(p.z*3.7-p.x*1.3)<-.25: continue
		s.colors[i]=c.lerp(Shapes.shade(SNOW,clampf(.74+c.get_luminance()*.5,.72,1.)),smoothstep(.45,.80,s.normals[i].y)*much)

# ---------- fallen from above ----------
# What a cliff sheds: a fan, the coarse at the wall (-z), the fine running out.
static func scree(k:int)->Sheaf:
	var rng=dice(20+k)
	var s=Sheaf.new()
	for i in 15:
		var far=sqrt(rng.randf())
		var p=Vector3(rng.randfn()*.42*(1.+far*.6),0.,lerpf(-.35,1.05,far))
		var r=lerpf(.26,.07,far)*rng.randf_range(.7,1.25)
		lump(s,p+Vector3.UP*r*.12,Vector3(r*rng.randf_range(.9,1.3),r*rng.randf_range(.6,.95),r),Shapes.shade(rock(rng.randf()*.6),rng.randf_range(.86,1.08)),rng,2 if r>.17 else (1 if i%2 else 0),6 if r>.15 else 5,.8 if white() else 0.)
	return s
# Leaves or needles in a loose patch.
static func litter(k:int)->Sheaf:
	var rng=dice(30+k)
	var s=Sheaf.new()
	var inks=FALLEN[land()].map(func(q): return Color(q))
	for i in 30:
		var a=rng.randf()*TAU
		var p=Vector3(cos(a),0,sin(a))*sqrt(rng.randf())*rng.randf_range(.7,1.05)
		p.y=rng.randf_range(.02,.05)
		var v=Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)
		var long=rng.randf_range(.07,.12)
		var wide=long*.55
		var side=v.cross(Vector3.UP)
		var c=Shapes.shade(inks[rng.randi()%inks.size()],rng.randf_range(.82,1.12))
		var curl=Vector3.UP*rng.randf_range(.01,.045)
		s.flat(p-v*long,p+side*wide,p+v*long+curl,Vector3.UP,Shapes.shade(c,.85),c,Shapes.shade(c,1.1),1 if i%2 else 0)
		s.flat(p-v*long,p-side*wide,p+v*long+curl,Vector3.UP,Shapes.shade(c,.72),Shapes.shade(c,.86),Shapes.shade(c,.95),1 if i%2 else 0)
	for i in 3:
		var p=Vector3(rng.randf_range(-.6,.6),.03,rng.randf_range(-.6,.6))
		var v=Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(.18,.34)
		Flora.limb(s,[p-v,p+v*.1+Vector3.UP*.03,p+v],[.022,.02,.008],3,rng,Flora.bark(),0,1.)
	return s

# ---------- wood ----------
static func ring_face(s:Sheaf,c:Vector3,axis:Vector3,r:float,rng,till:=1):
	var x=axis.cross(Vector3.UP if absf(axis.y)<.8 else Vector3.RIGHT).normalized()
	var z=x.cross(axis)
	var pale=Color("c9a26c") if land()!="ash" else Color("7d6552")
	var spin=rng.randf()*TAU
	for i in 8:
		var a=spin+i*TAU/8
		var b=spin+(i+1)*TAU/8
		var pa=c+(x*cos(a)+z*sin(a))*r
		var pb=c+(x*cos(b)+z*sin(b))*r
		s.flat(c+axis*.01,pa,pb,axis,pale,Shapes.shade(pale,.72),Shapes.shade(pale,.72),till)
# A trunk that has lain here for years. Along x, about 2.6 m.
static func log(k:int)->Sheaf:
	var rng=dice(40+k)
	var s=Sheaf.new()
	var bark=Flora.bark().lerp(Color("8d8078"),[.12,.35,.2][k])
	var r=[.20,.17,.15][k]
	var a=Vector3(-1.3,r*.72,rng.randf_range(-.1,.1))
	var b=Vector3(1.15,r*.60,rng.randf_range(-.1,.1))
	var mid=a.lerp(b,.5)+Vector3(0,.02,rng.randf_range(-.08,.08))
	Flora.limb(s,[a,a.lerp(mid,.5),mid,b],[r*1.05,r,r*.95,r*.80],7,rng,bark,2,.72)
	ring_face(s,a,Vector3.LEFT,r*.98,rng)
	ring_face(s,b,Vector3.RIGHT,r*.76,rng)
	for q in [[.35,.75],[-.45,-.9]]:
		var p=mid+Vector3(q[0],r*.5,0)
		Flora.limb(s,[p,p+Vector3(.10,.10,q[1]*.30)],[.055,.035],4,rng,bark,1,1.)
	if land()=="green": Flora.pad(s,mid+Vector3(-.35,r*.86,0),Vector3(.48,.07,r*.8),.3,Flora.bushes(),.20,rng,{"contrast":.14,"long":.8,"under":.4})
	if white(): whiten(s,.80)
	return s
# Sawn off, with the chips round it.
static func sawn(k:int)->Sheaf:
	var rng=dice(50+k)
	var s=Sheaf.new()
	var r=[.30,.24][k]
	var h=[.26,.20][k]
	Flora.limb(s,[Vector3.DOWN*.1,Vector3.UP*h*.4,Vector3.UP*h],[r*1.35,r*1.05,r],8,rng,null,2,.75)
	Flora.roots(s,5,r*2.3,r*.42,rng)
	ring_face(s,Vector3.UP*h,Vector3.UP,r,rng,2)
	for i in 14:
		var a=rng.randf()*TAU
		var p=Vector3(cos(a),0,sin(a))*rng.randf_range(r*1.6,r*3.4)+Vector3.UP*.03
		var v=Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(.04,.08)
		var w=v.cross(Vector3.UP)*.6
		var c=Shapes.shade(Color("d0ab74"),rng.randf_range(.75,1.05))
		s.flat(p-v,p+w,p+v+Vector3.UP*.02,Vector3.UP,c,c,Shapes.shade(c,1.1),0)
	if white(): whiten(s,.8)
	return s
static func planks(k:int)->Sheaf:
	var rng=dice(60+k)
	var s=Sheaf.new()
	var st=Shapes.begin()
	for i in 4:
		var c=Shapes.shade(Color("a5835a") if land()!="ash" else Color("6d5a4e"),rng.randf_range(.78,1.05))
		var tilt=Vector3(0,0,rng.randf_range(-.04,.04))
		Shapes.brick(st,Shapes.at(Vector3(rng.randf_range(-.2,.2),.02+(.07 if i==3 else 0.),(i-1.2)*.27),rng.randf_range(-.16,.16)+(.7 if i==3 else 0.),tilt),Vector3(rng.randf_range(1.2,1.7),.06,.20),.015,c,rng,{"dark":.8,"edge":.012,"gain":1.1,"spread":.08})
	s.take(st)
	if white(): whiten(s,.55)
	return s

# ---------- left by people ----------
static func fire(_k:int)->Sheaf:
	var rng=dice(70)
	var s=Sheaf.new()
	for i in 10:
		var a=i*TAU/10+rng.randf_range(-.1,.1)
		var r=rng.randf_range(.11,.17)
		lump(s,Vector3(cos(a)*.58,.03,sin(a)*.58),Vector3(r,r*.95,r),Shapes.shade(rock(.3),.62 if i%3 else .85),rng,2,6)
	for i in 4:
		var a=i*TAU/4+.4
		var v=Vector3(cos(a),0,sin(a))
		Flora.limb(s,[v*.46+Vector3.UP*.04,v*.06+Vector3.UP*.17],[.060,.045],5,rng,Color("2b2422"),1,1.)
	for i in 8: lump(s,Vector3(rng.randf_range(-.28,.28),.0,rng.randf_range(-.28,.28)),Vector3.ONE*rng.randf_range(.05,.09),Color("9a938e") if i%2 else Color("26211f"),rng,0,5)
	return s
# The rim thrown up by a shell or a spade, and the dark floor inside it. open: a gap on the side of +x, where one goes in.
static func pit(s:Sheaf,r:Vector2,high:float,col:Color,rng,gap:=0.):
	var n=26
	var floor_=[]
	var inner=[]
	var crest=[]
	var outer=[]
	var mids=[]
	var ph=rng.randf()*TAU
	for i in n:
		var a=i*TAU/n
		var v=Vector3(cos(a)*r.x,0,sin(a)*r.y)
		var wild=1.+.09*sin(a*2.+ph)+.06*sin(a*5.+ph*2.)+rng.randf_range(-.03,.03)      # a rim, not a star
		var low=1.-gap*(1.-smoothstep(.25,.75,absf(wrapf(a,-PI,PI))))
		floor_.append(v*.52+Vector3.UP*.02)
		inner.append(v*.92*lerpf(1.,wild,.4)+Vector3.UP*(.03+high*.22*low))
		crest.append(v*1.22*wild+Vector3.UP*high*rng.randf_range(.66,1.2)*low)
		outer.append(v*(1.60*wild+rng.randf_range(-.03,.08))+Vector3.DOWN*.02)
		mids.append(crest[i].lerp(outer[i],rng.randf_range(.35,.62))+Vector3.UP*rng.randf_range(-.03,.05))
	for i in n:
		var j=(i+1)%n
		var out:Vector3=(inner[i]+inner[j]).normalized()
		var k=rng.randf_range(.86,1.1)
		var black=Shapes.shade(col,.80)      # shallow: whoever sees it knows that a tank drives through
		var deep=Shapes.shade(col,.84*k)
		var top=Shapes.shade(col,1.10*k)
		var skirt=Shapes.shade(col,.84*k)
		s.flat(Vector3.UP*.015,floor_[i],floor_[j],Vector3.UP,black,black,black)
		s.flat(floor_[i],floor_[j],inner[i],Vector3.UP-out*.5,black,black,deep)
		s.flat(floor_[j],inner[j],inner[i],Vector3.UP-out*.5,black,deep,deep)
		s.flat(inner[i],inner[j],crest[i],Vector3.UP-out,deep,deep,top)
		s.flat(inner[j],crest[j],crest[i],Vector3.UP-out,deep,top,top)
		s.flat(crest[i],crest[j],mids[i],out+Vector3.UP,top,top,skirt)
		s.flat(crest[j],mids[j],mids[i],out+Vector3.UP,top,skirt,skirt)
		var low_=Shapes.shade(col,rng.randf_range(.78,1.0))
		s.flat(mids[i],mids[j],outer[i],out+Vector3.UP,low_,low_,low_)
		s.flat(mids[j],outer[j],outer[i],out+Vector3.UP,low_,low_,low_)
static func thrown(s:Sheaf,r:float,far_:float,many:int,col:Color,rng):
	for i in many:
		var a=rng.randf()*TAU
		var far=lerpf(r,far_,pow(rng.randf(),1.6))
		var q=lerpf(.24,.07,(far-r)/(far_-r))*rng.randf_range(.7,1.25)
		lump(s,Vector3(cos(a)*far,q*.2,sin(a)*far),Vector3(q*1.2,q*.8,q),Shapes.shade(col if i%4 else rock(.4),rng.randf_range(.72,1.08)),rng,2 if q>.16 else (1 if q>.1 else 0),5)
static func crater(k:int)->Sheaf:
	var rng=dice(80+k)
	var s=Sheaf.new()
	pit(s,Vector2(1.,1.),.24,soil(),rng)
	thrown(s,1.5,3.3,30,soil(),rng)
	if white(): whiten(s,.35)
	return s
# A working somebody gave up: a long cut with planks down into it, blue slivers in the wall.
static func dug(k:int)->Sheaf:
	var rng=dice(86+k)
	var s=Sheaf.new()
	var col=soil().lerp(rock(.2),.06)
	pit(s,Vector2(2.1,1.25),.13,col,rng,1.)
	# the step of the spade: a second, lower bench at the far end
	for i in 7:
		var a=PI+(i-3)*.30
		lump(s,Vector3(cos(a)*1.55,.0,sin(a)*.95),Vector3(.34,.12,.26)*rng.randf_range(.8,1.2),Shapes.shade(col,rng.randf_range(.74,.92)),rng,2,7)
	thrown(s,1.9,3.4,20,col,rng)
	for i in 9:
		var a=rng.randf_range(.9,TAU-.9)
		shard(s,Vector3(cos(a)*1.75,.08,sin(a)*1.05),rng.randf_range(.18,.34),rng)
	var st=Shapes.begin()
	for i in 3: Shapes.brick(st,Shapes.at(Vector3(1.75,.03,(i-1)*.27),rng.randf_range(-.05,.05),Vector3(0,0,.03)),Vector3(1.75,.06,.22),.015,Shapes.shade(Color("a5835a"),rng.randf_range(.8,1.05)),rng,{"dark":.8,"edge":.012,"gain":1.1,"spread":.08})
	s.take(st)
	# the frame of the winch has fallen over
	for q in [[Vector3(-1.9,.10,-1.2),Vector3(-.2,.34,-1.45)],[Vector3(-1.7,.10,-1.75),Vector3(-.2,.34,-1.45)],[Vector3(-1.25,.20,-1.28),Vector3(-1.15,.22,-1.62)]]: Flora.limb(s,[q[0],q[0].lerp(q[1],.5),q[1]],[.075,.07,.065],5,rng,Color("8d6a45"),2,1.)
	if white(): whiten(s,.35)
	return s
static func spoil(k:int)->Sheaf:
	var rng=dice(90+k)
	var s=Sheaf.new()
	var col=soil().lerp(rock(.2),.35)
	for q in [[0.,0.,1.30,.36],[.95,.40,.85,.27],[-.90,.36,.75,.23],[.15,.70,.66,.20]]: lump(s,Vector3(q[0],0.,q[1]),Vector3(q[2],q[3],q[2]*.78),Shapes.shade(col,rng.randf_range(.84,1.)),rng,2,9)
	thrown(s,1.1,2.1,18,rock(.25),rng)
	for i in 8:
		var a=rng.randf()*TAU
		var far=rng.randf_range(.2,1.5)
		shard(s,Vector3(cos(a)*far,.08+.34*maxf(0.,1.-far),sin(a)*far*.8),rng.randf_range(.16,.34),rng)
	if white(): whiten(s,.5)
	return s
static func shard(s:Sheaf,p:Vector3,long:float,rng):
	var v=Vector3(rng.randf_range(-.8,.8),rng.randf_range(.5,1.),rng.randf_range(-.8,.8)).normalized()
	var x=v.cross(Vector3.RIGHT if absf(v.x)<.8 else Vector3.UP).normalized()*long*.26
	var z=x.cross(v)
	for i in 4:
		var q=[x,z,-x,-z]
		var c=[Color("4aa9ee"),Color("7fd0ff"),Color("2f86d6"),Color("5cbcf7")][i]
		s.flat(p+q[i],p+q[(i+1)%4],p+v*long,q[i]+q[(i+1)%4],Shapes.shade(c,.8),Shapes.shade(c,.8),Color("c8efff"),1)
		s.flat(p+q[i],p+q[(i+1)%4],p-v*long*.3,q[i]+q[(i+1)%4],c,c,Shapes.shade(c,.6),0)
# Stones of a wall that was begun and has fallen apart: each a thing by itself, so the floor of a base takes them one by one.
static func block(k:int)->Sheaf:
	var rng=dice(100+k)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var pale=(Color("a89a83") if land()!="ash" else Color("7d736b")).lerp(rock(.2),.18)
	var size=[Vector3(.95,.24,.42),Vector3(.70,.18,.44),Vector3(.55,.20,.40),Vector3(1.15,.14,.42)][k]
	Shapes.block(st,Shapes.at(Vector3(0,-.05,0),0.,Vector3(rng.randf_range(-.08,.08),0,rng.randf_range(-.10,.10))),size+Vector3(0,.05,0),.075,Shapes.shade(pale,rng.randf_range(.80,.98)),rng,{"dark":.46,"edge":.024,"gain":1.10,"spread":.10})
	s.take(st)
	for i in 5: lump(s,Vector3(rng.randf_range(-.7,.7),0.,rng.randf_range(-.5,.5)),Vector3.ONE*rng.randf_range(.04,.10),Shapes.shade(pale,rng.randf_range(.58,.88)),rng,0,5)
	if k==0: Flora.limb(s,[Vector3(.30,.16,.04),Vector3(.42,.33,.02)],[.020,.016],3,rng,Color("9a4f2b"),0,1.)
	if land()=="green" and k!=2: Flora.pad(s,Vector3(-.18,size.y*.55,.16),Vector3(.24,.07,.15),.3,Flora.bushes(),.16,rng,{"contrast":.13,"long":.8,"under":.4})
	if white(): whiten(s,.92)
	return s
static func sand(k:int)->Sheaf:
	var rng=dice(108+k)
	var s=Sheaf.new()
	for q in [[0.,0.,.80,.20],[.62,.30,.46,.13]]: lump(s,Vector3(q[0],0,q[1]),Vector3(q[2],q[3],q[2]*.8),Color("b8975f"),rng,2,10)
	if white(): whiten(s,.8)
	return s
# What a tank presses into the ground in a metre and a half: two bands, the lugs hardly darker than the band. Along x.
# k 0..3 on earth, 4..7 on grass, sand or snow that nobody drives over every day.
static func tread(k:int)->Sheaf:
	var rng=dice(160+k)
	var s=Sheaf.new()
	var ink=Shapes.shade(of_ground("road"),.91) if k<4 else Shapes.shade(of_ground("land"),.92)
	for side in [-.86,.86]:
		var w=.21
		var edge=[]
		for i in 8: edge.append([rng.randf_range(-.05,.12),rng.randf_range(-.12,.05)])      # torn, never wider than the track
		for i in 7:
			var x=-.77+i*.22
			var a=Vector3(x,.018,side-w+edge[i][0])
			var b=Vector3(x+.22,.018,side-w+edge[i+1][0])
			var c=Vector3(x,.018,side+w+edge[i][1])
			var d=Vector3(x+.22,.018,side+w+edge[i+1][1])
			var k1=rng.randf_range(.95,1.05)
			if rng.randf()<.30: continue      # the wind and the rain have taken it
			var band=Shapes.shade(ink,k1)
			if rng.randf()>.35:      # elsewhere only the lugs are left
				s.flat(a,b,d,Vector3.UP,band,band,band,2)
				s.flat(a,d,c,Vector3.UP,band,band,band,2)
			var lug=Shapes.shade(ink,k1*rng.randf_range(.86,.94))
			var m=Vector3(x+.07,.024,side)
			for q in [[a.lerp(b,.20),a.lerp(b,.62)],[c.lerp(d,.20),c.lerp(d,.62)]]:
				var up=Vector3.UP*.006
				s.flat(q[0]+up,q[1]+up,m+Vector3(.12,0,0),Vector3.UP,lug,lug,lug,0)
				s.flat(q[0]+up,m+Vector3(.12,0,0),m,Vector3.UP,lug,lug,lug,0)
	return s
# Old paint on the ground, a metre of it, scuffed.
static func stripe(k:int)->Sheaf:
	var rng=dice(170+k)
	var s=Sheaf.new()
	var ink=[Color("c9bd94"),Color("b9803a")][k%2]
	if land()=="snow": ink=ink.lerp(Color("8f8a86"),.25)
	for i in 6:
		for j in 2:
			if rng.randf()<.26: continue
			var x=-.60+i*.205
			var z=-.14+j*.15
			var q=[]
			for v in [[0.,0.],[.19,0.],[.19,.135],[0.,.135]]: q.append(Vector3(x+v[0]+rng.randf_range(-.025,.025),.022,z+v[1]+rng.randf_range(-.02,.02)))
			var c=Shapes.shade(ink,rng.randf_range(.72,1.02))
			s.flat(q[0],q[1],q[2],Vector3.UP,c,c,c,1)
			s.flat(q[0],q[2],q[3],Vector3.UP,c,c,c,1)
	return s
# A puddle that has frozen: a pale rim, blue inside, cracks from where a track broke it.
static func ice(k:int)->Sheaf:
	var rng=dice(180+k)
	var s=Sheaf.new()
	var n=16
	var hub=Vector3(rng.randf_range(-.4,.4),.024,rng.randf_range(-.25,.25))
	var ring=[]
	for i in n:
		var a=i*TAU/n
		ring.append(Vector3(cos(a)*1.55,0,sin(a)*.95)*(1.+.16*sin(a*3.+k)+rng.randf_range(-.07,.07))+Vector3.UP*.022)
	for i in n:
		var j=(i+1)%n
		var c=Shapes.shade(Color("7d97b8"),rng.randf_range(.84,1.10))
		var a:Vector3=hub.lerp(ring[i],.86)
		var b:Vector3=hub.lerp(ring[j],.86)
		s.flat(hub,a,b,Vector3.UP,Shapes.shade(c,.80),c,c,2)
		var rim=Color("c6d2e0")
		s.flat(a,b,ring[j],Vector3.UP,rim,rim,rim,2)
		s.flat(a,ring[j],ring[i],Vector3.UP,rim,rim,rim,2)
	for i in 7:
		var a=rng.randf()*TAU
		var p=hub+Vector3.UP*.004
		for step in 3:
			var q=p+Vector3(cos(a)*1.2,0,sin(a)*.75)*rng.randf_range(.18,.34)
			var side=(q-p).cross(Vector3.UP).normalized()*.018
			s.flat(p-side,p+side,q,Vector3.UP,Color("dfe8f2"),Color("dfe8f2"),Color("dfe8f2"),1)
			p=q
			a+=rng.randf_range(-.7,.7)
	return s
# Gravel the water has washed: flat stones of three colours, wet ones darker.
static func pebbles(k:int)->Sheaf:
	var rng=dice(190+k)
	var s=Sheaf.new()
	var inks=[rock(0.),rock(.8),Color("6f6a63"),Color("8a7f70"),Color("59565a")]
	for i in 17:
		var a=rng.randf()*TAU
		var far=sqrt(rng.randf())
		var r=rng.randf_range(.07,.20)*(1.2-far*.4)
		lump(s,Vector3(cos(a)*far*1.05,-.01,sin(a)*far*.55),Vector3(r*1.25,r*.42,r),Shapes.shade(inks[rng.randi()%inks.size()],rng.randf_range(.74,1.08)),rng,2 if r>.15 else (1 if i%2 else 0),6,.55 if white() and i%3==0 else 0.)
	return s
static func peg(_k:int)->Sheaf:
	var rng=dice(110)
	var s=Sheaf.new()
	Flora.limb(s,[Vector3.DOWN*.1,Vector3(.03,.30,.02)],[.060,.052],4,rng,Color("b08c5c"),2,1.)
	Flora.limb(s,[Vector3(.03,.29,.02),Vector3(.04,.44,.025)],[.058,.052],4,rng,Color("e0592a"),2,1.)
	return s
# A length of track that was thrown away, and a road wheel.
static func links(k:int)->Sheaf:
	var rng=dice(120+k)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var steel=Color("4d4a4c").lerp(Color("7a4a30"),.25)
	var yaw=0.
	var p=Vector3(-1.05,0,0)
	for i in 11:
		var c=Shapes.shade(steel,rng.randf_range(.8,1.15))
		Shapes.brick(st,Shapes.at(p+Vector3.UP*.01,yaw,Vector3(0,0,rng.randf_range(-.05,.05))),Vector3(.165,.07,.52),.014,c,rng,{"dark":.75,"edge":.012,"gain":1.25,"spread":.06})
		Shapes.brick(st,Shapes.at(p+Vector3.UP*.07,yaw),Vector3(.05,.05,.40),.01,Shapes.shade(c,1.18),rng,{"dark":.85,"edge":.01,"gain":1.2,"spread":.04})
		yaw+=rng.randf_range(-.02,.17)*(1. if k==0 else -1.)
		p+=Vector3.RIGHT.rotated(Vector3.UP,yaw)*.20
	s.take(st)
	wheel(s,Vector3(.35,.05,-.85),.36,rng)
	for i in 6: lump(s,Vector3(rng.randf_range(-1.2,1.2),0.,rng.randf_range(-1.,1.)),Vector3(.09,.04,.07)*rng.randf_range(.6,1.3),Shapes.shade(steel,rng.randf_range(.7,1.2)),rng,0,5)
	if white(): whiten(s,.6)
	return s
static func wheel(s:Sheaf,c:Vector3,r:float,rng):
	var tyre=Color("35322f")
	var disc=Color("6f6a62").lerp(Color("7a4a30"),.3)
	var tilt=Basis.from_euler(Vector3(.10,rng.randf()*TAU,.08))
	var n=12
	for i in n:
		var a=i*TAU/n
		var b=(i+1)*TAU/n
		var at=func(k:float,h:float,q:float): return c+tilt*Vector3(cos(q)*r*k,h,sin(q)*r*k)
		var out=tilt*Vector3(cos(a),0,sin(a))
		for e in [[1.,0.,1.,.11,tyre,.7,out],[1.,.11,.74,.12,tyre,1.2,Vector3.UP],[.74,.12,.66,.05,disc,.55,Vector3.UP],[.66,.05,.24,.07,disc,1.,Vector3.UP],[.24,.07,.18,.13,disc,1.2,out],[.18,.13,.0,.13,disc,1.3,Vector3.UP]]:
			var col=Shapes.shade(e[4],e[5]*(1.+.06*sin(i*2.1)))
			s.flat(at.call(e[0],e[1],a),at.call(e[0],e[1],b),at.call(e[2],e[3],a),e[6],col,col,col,1)
			if e[2]>0.: s.flat(at.call(e[0],e[1],b),at.call(e[2],e[3],b),at.call(e[2],e[3],a),e[6],col,col,col,1)
# What is left of a machine after a year: the tub of the hull, burnt and rusted, wheels sunk beside it. About 4.2 x 2.6 m, low.
static func hulk(_k:int)->Sheaf:
	var rng=dice(126)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var rust=Color("7d4a2e")
	var burnt=Color("3b3533")
	var o={"dark":.55,"edge":.020,"gain":1.22,"spread":.09}
	var beam=func(p:Vector3,size:Vector3,yaw:float,tilt:Vector3,k:float): Shapes.brick(st,Shapes.at(p,yaw,tilt),size,.025,Shapes.shade(burnt.lerp(rust,k),rng.randf_range(.88,1.12)),rng,o)
	beam.call(Vector3(-.1,-.02,0),Vector3(3.3,.12,1.46),0.,Vector3(.02,0,.015),.35)
	beam.call(Vector3(-.2,0,-.86),Vector3(3.5,.34,.20),0.,Vector3(.03,0,.01),.75)
	beam.call(Vector3(-.5,0,.86),Vector3(2.7,.30,.20),.03,Vector3(-.05,0,0),.65)
	beam.call(Vector3(-1.86,.0,0),Vector3(.18,.30,1.6),0.,Vector3(0,0,.10),.55)
	beam.call(Vector3(1.72,-.02,-.10),Vector3(.72,.20,1.5),.04,Vector3(0,0,-.24),.85)
	for x in [-1.0,-.25,.55]: beam.call(Vector3(x,.06,0),Vector3(.12,.12,1.5),rng.randf_range(-.05,.05),Vector3.ZERO,.5)
	beam.call(Vector3(-.55,.06,.10),Vector3(.72,.24,.58),.2,Vector3(.05,0,.05),.15)      # the engine block
	# the cab: three walls, the glass long gone, half a roof
	beam.call(Vector3(1.18,.10,-.70),Vector3(1.05,.52,.09),0.,Vector3(.04,0,0),.80)
	beam.call(Vector3(1.18,.10,.70),Vector3(1.05,.52,.09),0.,Vector3(-.06,0,0),.70)
	beam.call(Vector3(.62,.10,0),Vector3(.09,.60,1.42),0.,Vector3(0,0,.05),.60)
	beam.call(Vector3(.92,.62,-.12),Vector3(.78,.06,1.30),.05,Vector3(.03,0,-.10),.90)
	s.take(st)
	for q in [[-1.3,-1.22],[-.45,-1.20],[.42,-1.24],[1.25,-1.18],[-1.15,1.22],[-.25,1.26],[.95,1.42]]: wheel(s,Vector3(q[0],-.02,q[1]),.34,rng)
	for i in 14: lump(s,Vector3(rng.randf_range(-2.4,2.4),0.,rng.randf_range(-1.8,1.9)),Vector3(.10,.05,.08)*rng.randf_range(.6,1.5),Shapes.shade(burnt.lerp(rust,rng.randf()),rng.randf_range(.7,1.1)),rng,0,5)
	if white(): whiten(s,.42)
	return s
# The same after a heavy tank: the frame broken in the middle, the cab folded flat, wheels forced outwards, bare bright metal in the folds.
static func hulk_flat()->Sheaf:
	var rng=dice(127)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var rust=Color("7d4a2e")
	var burnt=Color("3b3533")
	var bare=Color("c9c4ba")
	var o={"dark":.60,"edge":.022,"gain":1.25,"spread":.10}
	var beam=func(p:Vector3,size:Vector3,yaw:float,tilt:Vector3,k:float): Shapes.brick(st,Shapes.at(p,yaw,tilt),size,.02,Shapes.shade(burnt.lerp(rust,k),rng.randf_range(.88,1.12)),rng,o)
	beam.call(Vector3(-1.00,-.02,.10),Vector3(1.75,.09,1.60),.16,Vector3(.02,0,-.06),.35)
	beam.call(Vector3(.80,-.02,-.12),Vector3(1.70,.09,1.50),-.20,Vector3(-.03,0,.07),.45)
	beam.call(Vector3(-1.05,.0,-1.02),Vector3(1.9,.14,.22),.34,Vector3(.25,0,0),.80)
	beam.call(Vector3(.72,.0,-1.12),Vector3(1.8,.13,.22),-.30,Vector3(-.2,0,.05),.72)
	beam.call(Vector3(-1.15,.0,1.10),Vector3(1.6,.13,.20),-.12,Vector3(-.3,0,0),.70)
	beam.call(Vector3(.62,.02,.98),Vector3(1.7,.12,.20),-.52,Vector3(.2,0,.08),.62)
	beam.call(Vector3(-2.05,.0,.25),Vector3(.18,.14,1.5),.35,Vector3(0,0,.3),.55)
	beam.call(Vector3(-.50,.03,.15),Vector3(.86,.12,.72),.5,Vector3(.10,0,-.08),.12)
	s.take(st)
	# the cab: four sheets pressed one over another, each bent along a bright fold
	for q in [[Vector3(1.35,.10,.62),.62,1.05,.50],[Vector3(1.55,.13,-.55),-.30,1.15,.56],[Vector3(1.05,.17,.05),.18,.95,1.10],[Vector3(2.15,.07,.10),-.85,.80,.72]]:
		var turn=Basis(Vector3.UP,q[1])
		var ink=Shapes.shade(burnt.lerp(rust,.85),rng.randf_range(.92,1.18))
		var x:float=q[2]*.5
		var z:float=q[3]*.5
		var up=rng.randf_range(.10,.17)
		var v=func(a:float,b:float,h:float): return q[0]+turn*Vector3(a+.05*sin(b*9.),h,b)
		for side in [-1.,1.]:
			var low=Shapes.shade(ink,.72)
			for f in [[v.call(side*x,-z,0.),v.call(side*x,z,.02),v.call(side*.03,-z,up)],[v.call(side*x,z,.02),v.call(side*.03,z,up*.8),v.call(side*.03,-z,up)]]: s.flat(f[0],f[1],f[2],Vector3(side*.4,1,0),low,ink,ink)
			s.flat(v.call(side*x,z,.02),v.call(side*x,z,-.08),v.call(side*.03,z,up*.8),turn*Vector3.BACK,Shapes.shade(ink,.45),Shapes.shade(ink,.4),Shapes.shade(ink,.55))
		s.flat(v.call(-.035,-z,up),v.call(.035,-z,up),v.call(-.02,z,up*.8),Vector3.UP,bare,bare,Shapes.shade(bare,.8))
		s.flat(v.call(.035,-z,up),v.call(.02,z,up*.8),v.call(-.02,z,up*.8),Vector3.UP,bare,Shapes.shade(bare,.8),Shapes.shade(bare,.8))
	# where the tracks went over: scratches down to the metal
	for z in [-.62,.62]: for i in 9:
		var p=Vector3(-1.7+i*.36+rng.randf_range(-.08,.08),.115+.01*(i%2),z+rng.randf_range(-.12,.12))
		s.flat(p,p+Vector3(rng.randf_range(.16,.34),0,.02),p+Vector3(.05,.004,.05),Vector3.UP,bare,Shapes.shade(bare,.75),Shapes.shade(bare,.9),1)
	for q in [[-1.75,-2.02],[-.62,-1.78],[.55,-2.15],[1.95,-1.72],[-1.45,1.96],[.05,2.12],[1.55,2.02]]: wheel(s,Vector3(q[0],-.06,q[1]),.35,rng)
	for i in 26: lump(s,Vector3(rng.randf_range(-2.6,2.7),0.,rng.randf_range(-2.1,2.1)),Vector3(.11,.04,.08)*rng.randf_range(.6,1.6),Shapes.shade(burnt.lerp(rust,rng.randf()),rng.randf_range(.7,1.1)),rng,0,5)
	return s
# Ready shapes on trial, see props.gd.
static func wall(k:int)->Sheaf: return load("res://rts/dressing/props.gd").thing("wall",k)
static func column(k:int)->Sheaf: return load("res://rts/dressing/props.gd").thing("column",k)
static func grave(k:int)->Sheaf: return load("res://rts/dressing/props.gd").thing("grave",k)
static func cross(k:int)->Sheaf: return load("res://rts/dressing/props.gd").thing("cross",k)
static func tent(k:int)->Sheaf: return load("res://rts/dressing/props.gd").thing("tent",k)
static func barrel(k:int)->Sheaf: return load("res://rts/dressing/props.gd").thing("barrel",k)
static func sign(k:int)->Sheaf: return load("res://rts/dressing/props.gd").thing("sign",k)
static func plate(k:int)->Sheaf:
	var rng=dice(130+k)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var c=[Color("6d7466"),Color("7b7168")][k]
	Shapes.brick(st,Shapes.at(Vector3(0,.02,0),0.,Vector3(.04,0,.10)),Vector3(1.05,.06,.72),.02,c,rng,{"dark":.7,"edge":.016,"gain":1.2,"spread":.05})
	Shapes.brick(st,Shapes.at(Vector3(.62,.09,.05),.1,Vector3(0,0,.34)),Vector3(.42,.06,.66),.02,Shapes.shade(c,.9),rng,{"dark":.7,"edge":.016,"gain":1.2,"spread":.05})
	s.take(st)
	for i in 5: lump(s,Vector3(-.38+i*.19,.085+i*.018,.28),Vector3(.028,.022,.028),Shapes.shade(c,1.3),rng,0,5)
	if white(): whiten(s,.6)
	return s
# A can and a box somebody forgot, lying low.
static func stores(_k:int)->Sheaf:
	var rng=dice(140)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var green=Color("5f6b45")
	Shapes.brick(st,Shapes.at(Vector3(0,0,0),.3),Vector3(.78,.30,.46),.03,green,rng,{"dark":.6,"edge":.02,"gain":1.18,"spread":.05})
	Shapes.brick(st,Shapes.at(Vector3(0,.13,0),.3),Vector3(.80,.045,.48),.01,Shapes.shade(green,.7),rng,{"dark":.9,"edge":.01,"gain":1.1,"spread":.03})
	Shapes.brick(st,Shapes.at(Vector3(.10,.02,.66),-.5),Vector3(.52,.17,.36),.04,Color("8b3b2a"),rng,{"dark":.65,"edge":.02,"gain":1.2,"spread":.05})
	s.take(st)
	Flora.limb(s,[Vector3(.36,.10,.86),Vector3(.44,.10,.92)],[.045,.04],6,rng,Color("3a3636"),1,1.)
	if white(): whiten(s,.8)
	return s
# Snow or sand the wind has heaped against something: long, one side steep.
static func k_of(k:float)->float: return k*1.7
static func drift(k:int)->Sheaf:
	var rng=dice(150+k)
	var s=Sheaf.new()
	var c=Color("b9c2cf") if white() else (shade_of_dune() if land()=="sand" else Color("b28d5a"))
	# smooth: a heap of loose stuff has no edges, only a sharp crest
	var n=18
	var crest=Vector3(.12,.24,-.10)
	for ring in [[1.,0.,.62,.11],[.62,.11,.28,.20],[.28,.20,0.,.24]]:
		for i in n:
			var at=func(k:float,h:float,j:int):
				var a=j*TAU/n
				var wild=1.+.13*sin(a*3.+k_of(k)*2.)+.08*sin(a*5.+1.)
				return Vector3(cos(a)*1.45*k*wild,h if k>0. else crest.y,sin(a)*.56*k*wild)+Vector3(crest.x,0,crest.z)*(1.-k)
			var q=[at.call(ring[0],ring[1]-.03,i),at.call(ring[0],ring[1]-.03,i+1),at.call(ring[2],ring[3],i),at.call(ring[2],ring[3],i+1)]
			var ids=[]
			for p in q: ids.append(s.dot(p,Vector3(p.x*.35,1.,p.z*1.5).normalized(),Shapes.shade(c,lerpf(.90,1.05,p.y/.24)),Vector2.ZERO))
			s.face(ids[0],ids[1],ids[2],Vector3.UP)
			if ring[2]>0.: s.face(ids[1],ids[3],ids[2],Vector3.UP)
	return s
static func silt(k:int)->Sheaf: return load("res://rts/dressing/props.gd").silt(k)
