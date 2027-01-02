extends RefCounted
# The models of rts/dressing/landmarks.gd that need no parts of their own there: one big thing for each map. Origin on the ground, +x is
# the side to be looked at. build(kind) -> [mesh, glowing mesh, stone], null where there is none; what turns or nods is a kind of its own, see MOVES there.
const Models=preload("res://rts/dressing/models.gd")
const Flora=preload("res://rts/flora/flora.gd")
const Sheaf=preload("res://rts/flora/sheaf.gd")
const Biomes=preload("res://rts/biomes.gd")
const RUST=Color("8a4a30")
const IRON=Color("4a4644")
const WOOD=Color("7f6040")
const PLASTER=Color("cfc3a8")
const RED=Color("a63c2b")
const OCHRE=Color("a3853f")       # paint that has stood in the sun
const BRICK=Color("84443a")
var s=Sheaf.new()
var hot=Sheaf.new()
var st=Shapes.begin()
var rk=Shapes.begin()          # stone: drawn with the material of the cliffs
var to_rock=false
var rng=RandomNumberGenerator.new()
static func build(kind:String)->Array:
	var m=load("res://rts/dressing/marks.gd").new()
	m.rng.seed=30700+kind.hash()%9973
	m.call(kind)
	m.s.take(m.st)
	if not kind in LIVING: Models.still(m.s)
	var stones:ArrayMesh=m.rk.commit()
	return [m.s.mesh() if m.s.points.size() else null,m.hot.mesh() if m.hot.points.size() else null,stones if stones and stones.get_surface_count() else null]
static func has(kind:String)->bool: return kind in KINDS
const LIVING=["old_tree"]      # a tree that lives: it sways as the wood round it does
const KINDS=["bare_rock","monument","stone_arch","mill","mill_wheel","stump","tower","armillary","windmill","sails","keep","old_tree","henge","head","noria","noria_wheel","pumpjack","beam","galleon","arcade","hoodoos","radar","dish","plane","station","cablecar","cable_end","observatory","cabin","cairn","totem","obsidian","forge","meteor","volcano"]

# ---------- hands ----------
func land()->String: return Flora.land
func stone(k:=1.)->Color: return Shapes.shade(Color(Biomes.table()[land()].get("rock",{}).get("rock","8d8a86")),k)
func snowy()->bool: return land()=="snow"
func box(p:Vector3,size:Vector3,c:Color,yaw:=0.,lean:=Vector3.ZERO,bevel:=.05):
	Shapes.brick(rk if to_rock else st,Shapes.at(p,yaw,lean),size,minf(bevel,size[size.min_axis_index()]*.3),Shapes.shade(c,rng.randf_range(.93,1.06)),rng,{"dark":.64,"edge":.035,"gain":1.13,"spread":.07})
func hewn(p:Vector3,size:Vector3,c:Color,yaw:=0.,lean:=Vector3.ZERO,bevel:=.05):
	var was=to_rock
	to_rock=true
	box(p,size,c,yaw,lean,bevel)
	to_rock=was
func rock(p:Vector3,r:Vector3,c:Color,n:=18,lean:=Vector3.ZERO,rough:=.07):
	Shapes.blob(rk,Shapes.at(p,0.,lean),r,n,rough,c,rng,{"dark":.66,"edge":.03,"gain":1.10,"spread":.08})
func ball(p:Vector3,r:Vector3,c:Color,n:=18,lean:=Vector3.ZERO,rough:=.07):
	Shapes.blob(st,Shapes.at(p,0.,lean),r,n,rough,c,rng,{"dark":.58,"edge":.04,"gain":1.12,"spread":.08})
func pole(path:Array,radii:Array,c:Color,n:=6): Flora.limb(s,path,radii,n,rng,c,2,1.)
func rod(a:Vector3,b:Vector3,r:float,c:Color,n:=4): pole([a,b],[r,r],c,n)
# One long drift: steep to the thing it leans on, its outline is a clear line on the ground, as a dune ends on hard earth.
func drift(o:Vector3,long:float,wide:float,high:float): Models.dune(s,o,long,wide,high)
# Blown sand: the colour of the ground, soft, no brush.
func heap(p:Vector3,r:Vector3,own=null):
	var n=14
	var ph=rng.randf()*TAU
	var ink:Color=own if own!=null else Shapes.shade(Models.of_ground("land"),.97)
	var rings=[]
	for q in [[1.45,-.10],[1.0,.34],[.55,.78],[.12,1.]]:
		var ring=[]
		for i in n:
			var a=i*TAU/n
			var k=q[0]*(1.+.12*sin(a*2.+ph)+.07*sin(a*3.+ph*2.))
			var v=Vector3(cos(a)*r.x*k,q[1]*r.y,sin(a)*r.z*k)
			# round, not faceted: the light runs over it as over the ground
			ring.append(s.dot(p+v,(Vector3(cos(a),0,sin(a))*.45*(1.-q[1])+Vector3.UP).normalized(),Shapes.shade(ink,.94+.08*q[1])))
		rings.append(ring)
	for k in 3: for i in n:
		var o=Vector3(cos((i+.5)*TAU/n),1.,sin((i+.5)*TAU/n))
		s.face(rings[k][i],rings[k][(i+1)%n],rings[k+1][i],o)
		s.face(rings[k][(i+1)%n],rings[k+1][(i+1)%n],rings[k+1][i],o)
	for i in range(1,n-1): s.face(rings[3][0],rings[3][i],rings[3][i+1],Vector3.UP)
# A bank of blown snow, round and without facets: what a fall has thrown up, what the wind has laid.
func bank(p:Vector3,r:Vector3,c:=Color("d3e0ee")): heap(p,r,c)
func snow(p:Vector3,r:Vector3):
	if not snowy(): return
	var from=s.points.size()
	Models.lump(s,p,r,Color("dbe6f0"),rng,2,11)
	for i in range(from,s.points.size()): s.uvs[i]=Vector2.ZERO          # snow has no brush marks
var smooth=false          # metal and rock without the brush
func plain(a:Vector3,b:Vector3,c:Vector3,out:Vector3,ca:Color,cb:Color,cc:Color):
	var n=(c-a).cross(b-a)
	if n.length_squared()<1e-12: return
	n=n.normalized()
	if n.dot(out)<0.: n=-n
	if to_rock:
		Shapes.tri(rk,a,b,c,out,ca,cb,cc)
		return
	s.face(s.dot(a,n,ca),s.dot(b,n,cb),s.dot(c,n,cc),out)
func disc(p:Vector3,axis:Vector3,r:float,wide:float,c:Color,n:=14): hoop(p,axis,r,wide,r*.999,c,n)
func tube(path:Array,radii:Array,c:Color,n:=14):
	for i in path.size()-1:
		var axis:Vector3=(path[i+1]-path[i]).normalized()
		var y=(Vector3.UP-axis*axis.y).normalized() if absf(axis.y)<.9 else Vector3.BACK
		var z=axis.cross(y)
		for j in n:
			var a=y*cos(j*TAU/n)+z*sin(j*TAU/n)
			var b=y*cos((j+1)*TAU/n)+z*sin((j+1)*TAU/n)
			var k=.80+.24*clampf((a+b).y*.5,-1.,1.)
			var ink=Shapes.shade(c,k)
			for q in [[path[i]+a*radii[i],path[i]+b*radii[i],path[i+1]+a*radii[i+1]],[path[i]+b*radii[i],path[i+1]+b*radii[i+1],path[i+1]+a*radii[i+1]]]: plain(q[0],q[1],q[2],a+b,ink,ink,ink)
# A crack that glows, thinner and thinner, never straight.
func crack(from:Vector3,way:Vector3,wide:float,parts:=4):
	var p=from
	var side=way.cross(Vector3.UP).normalized()
	for i in parts:
		var q=p+way.rotated(Vector3.UP,rng.randf_range(-.75,.75))/parts
		var w1=wide*(1.-(i+1.)/parts)
		glow(p-side*wide*(1.-float(i)/parts),p+side*wide*(1.-float(i)/parts),q-side*w1,Vector3.UP)
		if w1>.01: glow(p+side*wide*(1.-float(i)/parts),q+side*w1,q-side*w1,Vector3.UP)
		p=q
func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3,low:Color,high:Color):
	if smooth:
		plain(a,b,c,out,low,low,high)
		plain(b,d,c,out,low,high,high)
		return
	s.flat(a,b,c,out,low,low,high)
	s.flat(b,d,c,out,low,high,high)
# Many-sided drum, open or with a lid; r0 below, r1 above.
func drum(p:Vector3,r0:float,r1:float,h:float,n:int,c:Color,lid:=true,top=null):
	for i in n:
		var a=Vector3(cos(i*TAU/n),0,sin(i*TAU/n))
		var b=Vector3(cos((i+1)*TAU/n),0,sin((i+1)*TAU/n))
		var k=rng.randf_range(.90,1.07)
		quad(p+a*r0,p+b*r0,p+a*r1+Vector3.UP*h,p+b*r1+Vector3.UP*h,a+b+Vector3.UP*(r0-r1)/maxf(h,.01),Shapes.shade(c,.66*k),Shapes.shade(c,k))
		if lid and r1>.02:
			var t:Color=top if top!=null else Shapes.shade(c,1.1)
			s.flat(p+a*r1+Vector3.UP*h,p+b*r1+Vector3.UP*h,p+Vector3.UP*h,Vector3.UP,t,t,Shapes.shade(t,.92))
# Flat ring round an axis, a hoop of metal.
func hoop(p:Vector3,axis:Vector3,r:float,wide:float,thick:float,c:Color,n:=24):
	var x=axis.cross(Vector3.UP if absf(axis.y)<.8 else Vector3.RIGHT).normalized()
	var z=x.cross(axis).normalized()
	for i in n:
		var a=x*cos(i*TAU/n)+z*sin(i*TAU/n)
		var b=x*cos((i+1)*TAU/n)+z*sin((i+1)*TAU/n)
		var k=Shapes.shade(c,.86+.2*absf(sin(i*1.3)))
		for side in [-1.,1.]: quad(p+a*r+axis*wide*side*.5,p+b*r+axis*wide*side*.5,p+a*(r-thick)+axis*wide*side*.5,p+b*(r-thick)+axis*wide*side*.5,axis*side,k,k)
		quad(p+a*r-axis*wide*.5,p+b*r-axis*wide*.5,p+a*r+axis*wide*.5,p+b*r+axis*wide*.5,a,k,Shapes.shade(k,1.08))
		quad(p+a*(r-thick)-axis*wide*.5,p+b*(r-thick)-axis*wide*.5,p+a*(r-thick)+axis*wide*.5,p+b*(r-thick)+axis*wide*.5,-a,Shapes.shade(k,.6),Shapes.shade(k,.6))
# Roof with two slopes, the ridge along x.
func gable(p:Vector3,long:float,wide:float,high:float,c:Color,patch:=true):
	var lean=atan2(high,wide*.5)
	var slope=sqrt(high*high+wide*wide*.25)
	for z in [-1.,1.]:
		for i in 4:
			var d=(i+.5)/4.
			box(p+Vector3(rng.randf_range(-.05,.05),high*(1.-d)+.02*i,z*wide*.5*d),Vector3(long,.13,slope/4.+.10),c,0.,Vector3(lean*z,0,0),.03)
		if patch: snow(p+Vector3(rng.randf_range(-.3,.3),high*.62+.10,z*wide*.20),Vector3(long*.44,.24,wide*.20))
	for x in [-1.,1.]:
		var q=p+Vector3(x*long*.46,0,0)
		s.flat(q+Vector3(0,0,-wide*.44),q+Vector3(0,0,wide*.44),q+Vector3(0,high*.95,0),Vector3(x,0,0),Shapes.shade(WOOD,.72),Shapes.shade(WOOD,.72),WOOD)
# Snow over a whole roof: a hand thick, hanging over the eaves in a wavy lip, melted away round the chimney.
func blanket(p:Vector3,long:float,wide:float,high:float,warm:Vector2):
	var nx=20
	var nd=7
	var white=Color("dde8f2")
	for z in [-1.,1.]:
		var out=Vector3(0,wide*.5,high*z).normalized()
		var lip=[]
		for i in nx+1: lip.append(1.03+.045*sin(i*.9+z)+rng.randf_range(-.02,.03))
		var at=func(i:int,k:int,top:bool)->Vector3:
			var d=k/float(nd)*lip[i]
			var x=(i/float(nx)-.5)*long
			var near=Vector2(x,z*wide*.5*d).distance_to(warm)
			var thick=(.13+.17*smoothstep(0.,.35,d))*(1.+.18*sin(i*.7+k))*smoothstep(.72,1.5,near)
			return p+Vector3(x,high*(1.-d)+.16,z*wide*.5*d)+out*(thick if top else -.02)
		for i in nx: for k in nd:
			var mid:Vector3=(at.call(i,k,true)+at.call(i+1,k+1,true))*.5-p
			if Vector2(mid.x,mid.z).distance_to(warm)<.78: continue
			var ink=Shapes.shade(white,.94+.05*sin(i*1.3+k*.8))
			var q=[at.call(i,k,true),at.call(i+1,k,true),at.call(i,k+1,true),at.call(i+1,k+1,true)]
			plain(q[0],q[1],q[2],out,ink,ink,ink)
			plain(q[1],q[3],q[2],out,ink,ink,ink)
		# its cut edge over the eaves and at the gables
		for i in nx:
			var a:Vector3=at.call(i,nd,true)
			var b:Vector3=at.call(i+1,nd,true)
			var c:Vector3=at.call(i,nd,false)+Vector3.DOWN*.05
			var e:Vector3=at.call(i+1,nd,false)+Vector3.DOWN*.05
			var dim=Color("a9bdd4")
			plain(a,b,c,Vector3(0,-.1,z),Shapes.shade(white,.97),Shapes.shade(white,.97),dim)
			plain(b,e,c,Vector3(0,-.1,z),Shapes.shade(white,.97),dim,dim)
			if i%3==1: pole([c.lerp(e,.5)+Vector3.UP*.06,c.lerp(e,.5)+Vector3.DOWN*rng.randf_range(.18,.42)],[.045,.008],Color("cfe6ef"),4)
		for i in [0,nx]: for k in nd:
			var x=Vector3(-1. if i==0 else 1.,0,0)
			plain(at.call(i,k,true),at.call(i,k+1,true),at.call(i,k,false),x,white,white,Color("a9bdd4"))
			plain(at.call(i,k+1,true),at.call(i,k+1,false),at.call(i,k,false),x,white,Color("a9bdd4"),Color("a9bdd4"))
func isle(r:float,n:=11):
	for i in n:
		var a=i*TAU/n+rng.randf_range(-.2,.2)
		var k=rng.randf_range(.7,1.2)
		rock(Vector3(cos(a)*r*.80,-.25,sin(a)*r*.80),Vector3(r*.30,.75*k,r*.26),stone(rng.randf_range(.84,1.06)),11,Vector3(rng.randf_range(-.2,.2),0,rng.randf_range(-.2,.2)),.14)
	drum(Vector3(0,-1.,0),r*.86,r*.78,1.15,11,stone(.86),true,Models.of_ground("land"))
func glow(a:Vector3,b:Vector3,c:Vector3,out:Vector3,k:=1.):
	hot.flat(a,b,c,out,Color(1.,.62*k,.16*k),Color(1.,.42*k,.08*k),Color(1.,.80*k,.34*k))
func window(p:Vector3,size:Vector2,out:Vector3):
	var x=out.cross(Vector3.UP).normalized()*size.x*.5
	var y=Vector3.UP*size.y*.5
	for t in [[p-x-y,p+x-y,p-x+y],[p+x-y,p+x+y,p-x+y]]: hot.flat(t[0],t[1],t[2],out,Color("ffb648"),Color("ff9a34"),Color("ffd98a"))
	rod(p-y+out*.02,p+y+out*.02,.035,Shapes.shade(WOOD,.5))
	rod(p-x+out*.02,p+x+out*.02,.035,Shapes.shade(WOOD,.5))
func lattice(foot:float,top:float,h:float,floors:int,c:Color,r:=.075):
	for x in [-1.,1.]: for z in [-1.,1.]: rod(Vector3(x*foot,0,z*foot),Vector3(x*top,h,z*top),r*1.5,c)
	for f in floors:
		var a=lerpf(foot,top,float(f)/floors)
		var b=lerpf(foot,top,float(f+1)/floors)
		var y0=h*f/floors
		var y1=h*(f+1)/floors
		for q in 4:
			var turn=Basis(Vector3.UP,q*PI*.5)
			rod(turn*Vector3(-a,y0,a),turn*Vector3(b,y1,b),r,c)
			rod(turn*Vector3(a,y0,a),turn*Vector3(-b,y1,b),r,c)
			rod(turn*Vector3(-b,y1,b),turn*Vector3(b,y1,b),r,c)
func rag(a:Vector3,b:Vector3,drop:float,c:Color,parts:=4):
	for i in parts:
		var p=a.lerp(b,float(i)/parts)
		var q=a.lerp(b,float(i+1)/parts)
		var d0=Vector3(0,-drop*rng.randf_range(.6,1.1),.10*sin(i*2.))
		var d1=Vector3(0,-drop*rng.randf_range(.6,1.1),.10*sin(i*2.+2.))
		for face in [-1.,1.]: quad(p+d0,q+d1,p,q,(b-a).cross(Vector3.UP).normalized()*face,Shapes.shade(c,.72),c)

# Cloth on a pole: it streams away from it in waves, thins out and ends in strips.
func banner(o:Vector3,way:Vector3,long:float,drop:float,c:Color):
	way=way.normalized()
	var side=way.cross(Vector3.UP).normalized()
	var n=12
	var m=5
	var at=func(i:int,k:int)->Vector3:
		var u=i/float(n)
		return o+way*u*long+side*(.26*u*sin(u*8.5+k*.35))+Vector3.DOWN*(k/float(m)*drop*lerpf(1.,.72,u)+.34*u*u+.07*sin(u*9.)*u)
	for i in n: for k in m:
		if i>=n-1-[0,3,1,4,2][k] and i>n-5+[1,0,2,0,1][k]: continue
		if (i==6 and k==2) or (i==4 and k==4): continue           # holes
		var a:Vector3=at.call(i,k)
		var b:Vector3=at.call(i+1,k)
		var d:Vector3=at.call(i,k+1)
		var e:Vector3=at.call(i+1,k+1)
		var shine=.86+.22*cos(i/float(n)*8.5+k*.35)
		var ink=Shapes.shade(c,shine)
		if k==2: ink=ink.lerp(Color("b59a5a"),.45)                    # a stripe that was gold
		for face in [-1.,1.]:
			plain(a,b,d,side*face,ink,ink,Shapes.shade(ink,.92))
			plain(b,e,d,side*face,ink,Shapes.shade(ink,.92),Shapes.shade(ink,.92))

# ---------- built ----------
func monument():
	isle(3.7)
	var c=Color("c3bbac")          # another stone than the banks: pale, brought from far
	box(Vector3(0,-.1,0),Vector3(5.0,.75,4.2),Color("a59d90"),0.,Vector3.ZERO,.12)
	box(Vector3(0,.65,0),Vector3(4.2,.45,3.4),c,0.,Vector3.ZERO,.10)
	box(Vector3(0,1.10,0),Vector3(3.3,1.75,2.4),c,0.,Vector3.ZERO,.12)
	box(Vector3(0,2.85,0),Vector3(3.7,.30,2.8),Color("d2cabb"),0.,Vector3.ZERO,.08)
	box(Vector3(0,1.55,1.18),Vector3(1.7,.85,.10),Color("a87a3a"),0.,Vector3.ZERO,.03)
	# the first tank of all, in weathered bronze, its gun to the sky
	var b=Color("5f8f86")
	var warm=Color("b8834a")
	for z in [-1.06,1.06]:
		box(Vector3(0,3.15,z),Vector3(4.3,.98,.72),Shapes.shade(b,.72),0.,Vector3.ZERO,.34)
		for i in 5: disc(Vector3(-1.55+i*.78,3.58,z*1.37),Vector3.BACK,.36,.12,Shapes.shade(b,.98),10)
		box(Vector3(0,4.12,z),Vector3(4.5,.12,.86),b,0.,Vector3.ZERO,.03)
	box(Vector3(.05,3.55,0),Vector3(3.9,.90,1.50),b,0.,Vector3.ZERO,.20)
	box(Vector3(1.75,3.75,0),Vector3(.9,.62,1.45),Shapes.shade(b,1.1),0.,Vector3(0,0,-.45),.08)
	drum(Vector3(-.35,4.42,0),1.12,.92,.92,9,Shapes.shade(b,1.08))
	drum(Vector3(-.75,5.34,.25),.40,.36,.26,8,b)
	pole([Vector3(.45,4.88,0),Vector3(2.2,5.55,0),Vector3(3.8,6.16,0)],[.26,.19,.17],b,9)
	pole([Vector3(3.65,6.10,0),Vector3(4.25,6.33,0)],[.29,.29],Shapes.shade(b,.8),9)
	# where hands and weather have rubbed it the bronze shows through
	for z in [-1.06,1.06]:
		box(Vector3(0,4.215,z*1.36),Vector3(4.55,.07,.10),warm,0.,Vector3.ZERO,.02)
		box(Vector3(0,3.13,z*1.33),Vector3(3.6,.08,.08),warm,0.,Vector3.ZERO,.02)
		for i in 5: disc(Vector3(-1.55+i*.78,3.58,z*1.43),Vector3.BACK,.14,.06,warm,8)
	for x in [-2.22,2.22]: box(Vector3(x,4.13,0),Vector3(.08,.14,2.95),warm,0.,Vector3.ZERO,.02)
	hoop(Vector3(-.35,5.30,0),Vector3.UP,.97,.10,.10,warm,18)
	hoop(Vector3(-.35,4.48,0),Vector3.UP,1.15,.08,.08,warm,18)
	hoop(Vector3(-.75,5.58,.25),Vector3.UP,.40,.07,.07,warm,12)
	tube([Vector3(4.05,6.25,0),Vector3(4.30,6.35,0)],[.325,.325],warm,10)
	for q in [[.6,.0,1.34],[.2,-.4,1.34]]: Models.lump(s,Vector3(q[0],3.0+q[1],q[2]),Vector3(.3,.12,.2),Color("6b8a3a"),rng,1,6)
	for q in [[1.6,2.0,1.5],[-1.9,.9,1.6],[-1.2,3.15,-1.1],[2.0,.6,-1.4]]: Models.lump(s,Vector3(q[0],q[1]-.75,q[2]),Vector3(.55,.18,.40),Color("6b8a3a"),rng,2,7)
func mill():
	isle(3.4,9)
	for x in [-1.8,1.8]: for z in [-1.4,1.4]: pole([Vector3(x,-1.2,z),Vector3(x,1.2,z)],[.20,.18],Shapes.shade(WOOD,.7),7)
	for i in 9: box(Vector3(-2.3+i*.575,1.15,0),Vector3(.54,.14,4.0),WOOD,0.,Vector3.ZERO,.02)
	hewn(Vector3(0,1.28,-.1),Vector3(3.7,1.0,2.9),stone(1.04),0.,Vector3.ZERO,.10)
	box(Vector3(0,2.25,-.1),Vector3(3.6,1.65,2.8),PLASTER,0.,Vector3.ZERO,.05)
	for x in [-1.75,0.,1.75]: for z in [-1.52,1.32]: box(Vector3(x,2.25,z),Vector3(.20,1.68,.12),Shapes.shade(WOOD,.62),0.,Vector3.ZERO,.02)
	for z in [-1.52,1.32]: box(Vector3(0,3.78,z),Vector3(3.8,.18,.14),Shapes.shade(WOOD,.62),0.,Vector3.ZERO,.02)
	gable(Vector3(0,3.88,-.1),4.6,3.9,2.1,Color("a5553a"))
	hewn(Vector3(-1.1,4.6,-.75),Vector3(.62,1.9,.62),stone(.9))
	window(Vector3(.85,3.0,1.37),Vector2(.62,.72),Vector3.BACK)
	window(Vector3(1.86,3.0,-.2),Vector2(.62,.72),Vector3.RIGHT)
	box(Vector3(-.8,1.3,1.38),Vector3(.95,1.75,.10),Shapes.shade(WOOD,.8),0.,Vector3.ZERO,.02)
	rod(Vector3(1.6,1.95,.2),Vector3(3.3,1.95,.2),.14,IRON,8)
	for q in [Vector3(2.0,1.28,1.6),Vector3(1.45,1.28,1.75)]: drum(q,.30,.28,.72,9,WOOD)
	rod(Vector3(-2.2,1.3,1.8),Vector3(-2.2,2.4,1.8),.05,WOOD)
	rag(Vector3(-2.2,2.3,1.8),Vector3(-.4,2.3,1.95),.7,Color("b9b08c"),6)          # nets hung out to dry
func mill_wheel(): wheel(2.35,.95,12,WOOD)
func noria_wheel(): wheel(3.5,.80,16,Color("8a6440"))
# Turns about z.
func wheel(r:float,wide:float,n:int,c:Color):
	for z in [-1.,1.]:
		hoop(Vector3(0,0,z*wide*.5),Vector3.BACK,r*.94,.10,.20,c,n*2)
		for i in n/2: rod(Vector3(cos(i*TAU/n),sin(i*TAU/n),0)*r*.9+Vector3(0,0,z*wide*.5),-Vector3(cos(i*TAU/n),sin(i*TAU/n),0)*r*.9+Vector3(0,0,z*wide*.5),.075,Shapes.shade(c,.85))
	pole([Vector3(0,0,-wide*.7),Vector3(0,0,wide*.7)],[.24,.24],IRON,8)
	for i in n:
		var a=i*TAU/n
		var v=Vector3(cos(a),sin(a),0)
		box(v*r*.90-v.rotated(Vector3.BACK,PI*.5)*.04,Vector3(r*.22,.07,wide),Shapes.shade(c,rng.randf_range(.8,1.1)),0.,Vector3(0,0,a),.01)
func tower():
	var c=Color("7a5b45")
	for x in [-1.,1.]: for z in [-1.,1.]:
		rod(Vector3(x*2.1,0,z*2.1),Vector3(x*1.45,5.2,z*1.45),.17,c,6)
		hewn(Vector3(x*2.1,-.2,z*2.1),Vector3(.8,.5,.8),stone(1.0))
	for q in 4:
		var t=Basis(Vector3.UP,q*PI*.5)
		for f in [[0.35,2.6,2.05,1.78],[2.6,5.0,1.78,1.47]]:
			rod(t*Vector3(-f[2],f[0],f[2]),t*Vector3(f[3],f[1],f[3]),.065,Shapes.shade(c,.8))
			rod(t*Vector3(f[2],f[0],f[2]),t*Vector3(-f[3],f[1],f[3]),.065,Shapes.shade(c,.8))
		rod(t*Vector3(-1.78,2.6,1.78),t*Vector3(1.78,2.6,1.78),.09,c)
	drum(Vector3(0,5.1,0),2.35,2.35,.22,14,Shapes.shade(c,.8))
	drum(Vector3(0,5.3,0),2.0,2.05,2.7,14,Color("94614a"))
	for y in [5.5,6.6,7.7]: hoop(Vector3(0,y,0),Vector3.UP,2.13,.14,.10,IRON,14)
	drum(Vector3(0,8.0,0),2.35,.12,1.35,14,Color("5e6a63"))
	rod(Vector3(0,9.2,0),Vector3(0,10.1,0),.05,IRON)
	rod(Vector3(0,5.1,0),Vector3(0,0,0),.20,IRON,7)
	pole([Vector3(1.9,5.5,.4),Vector3(3.1,5.4,.5),Vector3(3.5,4.4,.5)],[.16,.15,.15],IRON,7)
	for i in 14: rod(Vector3(-2.12,.3+i*.36,-.25),Vector3(-2.12,.3+i*.36,.25),.035,IRON,3)
	# what is left of the line: a bank of gravel with twenty metres of rails, torn up at one end, and a wagon that never left
	var z0=4.3
	var gravel=Color("7f7362")
	for i in 24:
		var x0=-10.4+i*.87
		var x1=x0+.87
		var e0=smoothstep(0.,2.2,minf(x0+10.4,10.5-x0))
		var e1=smoothstep(0.,2.2,minf(x1+10.4,10.5-x1))
		for side in [-1.,1.]:
			var a=Vector3(x0,.30*e0,z0+side*1.25)
			var b=Vector3(x1,.30*e1,z0+side*1.25)
			var c0=Vector3(x0,-.06,z0+side*(2.05+.30*sin(x0*1.7+side*2.)+.18*sin(x0*4.1))*lerpf(.75,1.,e0))
			var d0=Vector3(x1,-.06,z0+side*(2.05+.30*sin(x1*1.7+side*2.)+.18*sin(x1*4.1))*lerpf(.75,1.,e1))
			var ink=Shapes.shade(gravel,rng.randf_range(.86,1.1))
			plain(a,b,c0,Vector3(0,1,side*.4),ink,ink,Shapes.shade(ink,.8))
			plain(b,d0,c0,Vector3(0,1,side*.4),ink,Shapes.shade(ink,.8),Shapes.shade(ink,.8))
			plain(a,b,Vector3(x0,.31*e0,z0),Vector3.UP,ink,ink,Shapes.shade(ink,1.08))
			plain(b,Vector3(x1,.31*e1,z0),Vector3(x0,.31*e0,z0),Vector3.UP,ink,ink,ink)
		if i in [3,4,15]: continue                                          # sleepers somebody has carried off
		box(Vector3((x0+x1)*.5,.22*minf(e0,e1),z0),Vector3(.28,.16,2.2),Shapes.shade(WOOD,rng.randf_range(.55,.80)),rng.randf_range(-.08,.08),Vector3.ZERO,.02)
	for i in 40: Models.lump(s,Vector3(rng.randf_range(-9.5,9.5),.24,z0+rng.randf_range(-1.5,1.5)),Vector3(.13,.09,.11)*rng.randf_range(.7,1.5),Shapes.shade(gravel,rng.randf_range(.7,1.2)),rng,0,5)
	for side in [-.62,.62]:
		box(Vector3(1.2,.36,z0+side),Vector3(16.6,.13,.11),RUST,0.,Vector3.ZERO,.02)
		pole([Vector3(-7.1,.43,z0+side),Vector3(-8.4,.52,z0+side*1.05),Vector3(-9.5,.95,z0+side*1.5),Vector3(-10.1,1.55,z0+side*2.1)],[.075,.075,.07,.06],RUST,4)
	var w=Vector3(6.4,.30,z0)
	for x in [-1.3,1.3]: for z in [-.62,.62]: disc(w+Vector3(x,.52,z),Vector3.BACK,.42,.14,IRON,12)
	box(w+Vector3(0,.72,0),Vector3(4.2,.22,1.9),IRON)
	for i in 8: if i!=5: box(w+Vector3(-1.84+i*.525,.94,.90),Vector3(.50,1.35,.09),RED.lerp(RUST,rng.randf_range(.3,.8)),0.,Vector3.ZERO,.02)
	for i in 8: box(w+Vector3(-1.84+i*.525,.94,-.90),Vector3(.50,1.35,.09),RED.lerp(RUST,rng.randf_range(.3,.8)),0.,Vector3.ZERO,.02)
	for x in [-2.05,2.05]: box(w+Vector3(x,.94,0),Vector3(.09,1.35,1.8),RED.lerp(RUST,.5),0.,Vector3.ZERO,.02)
	for i in 7: ball(w+Vector3(rng.randf_range(-1.5,1.5),1.25,rng.randf_range(-.5,.5)),Vector3(.5,.45,.4),Color("35333a"),10,Vector3.ZERO,.14)
	# the tank drips: a puddle in worn earth, high grass round it
	for q in [[2.05,Color("5d4c36"),.03],[1.45,Color("3a4f4e"),.045],[.85,Color("4c6866"),.05]]:
		var ph=rng.randf()*TAU
		var o=Vector3(.5,q[2],-.2)
		var edge=func(i:int): return o+Vector3(cos(i*TAU/18.)*1.25,0,sin(i*TAU/18.)*.90)*q[0]*(1.+.20*sin(i*TAU/9.+ph)+.13*sin(i*TAU/6.+ph))
		for i in 18: plain(edge.call(i),edge.call((i+1)%18),o,Vector3.UP,q[1],q[1],Shapes.shade(q[1],1.08))
	for i in 60:
		var a=rng.randf()*TAU
		var r=rng.randf_range(2.5,3.6)
		var o=Vector3(.5+cos(a)*r*1.1,-.02,-.2+sin(a)*r*.85)
		if o.z>z0-2.1: continue
		for k in 3:
			var v=Vector3(rng.randf_range(-.25,.25),rng.randf_range(.45,.95),rng.randf_range(-.25,.25))
			var side=Vector3(.045,0,.02)
			for face in [-1.,1.]: s.flat(o-side,o+side,o+v,Vector3(0,.3,face),Color("4d6b26"),Color("4d6b26"),Color("9ab04a"),1)
func armillary():
	isle(4.0)
	hewn(Vector3(0,-.1,0),Vector3(4.6,.7,4.6),stone(.95),.4,Vector3.ZERO,.2)
	drum(Vector3(0,.55,0),1.7,1.5,.5,8,stone(1.05))
	drum(Vector3(0,1.05,0),.75,.55,1.5,8,stone(1.))
	drum(Vector3(0,2.5,0),.95,1.05,.28,8,stone(1.1))
	var gold=Color("c08a3e")
	var c=Vector3(0,5.6,0)
	hoop(c,Vector3.UP,2.9,.36,.13,Color("7e9a80"),32)
	hoop(c,Vector3(.42,.9,.1).normalized(),2.55,.22,.12,gold,32)
	hoop(c,Vector3.BACK,2.75,.26,.13,gold,32)
	hoop(c,Vector3(1,.12,.25).normalized(),2.40,.22,.12,Color("a8733a"),32)
	rod(c+Vector3(-1.2,-2.5,0),c+Vector3(1.2,2.5,0),.07,gold,6)
	ball(c,Vector3(.95,.95,.95),Color("8c6a44"),30,Vector3.ZERO,.03)
	hoop(c,Vector3(.42,.9,.1).normalized(),1.06,.16,.14,Color("7e9a80"),18)
	for i in 4: rod(Vector3(cos(i*TAU/4.+.4)*.9,2.7,sin(i*TAU/4.+.4)*.9),c+Vector3(cos(i*TAU/4.+.4)*2.1,-2.0,sin(i*TAU/4.+.4)*2.1),.12,gold,6)
	# four stones look to the four sides
	for i in 4: hewn(Vector3(cos(i*TAU/4.+.4),0,sin(i*TAU/4.+.4))*2.75+Vector3.UP*.1,Vector3(.7,1.7,.7),stone(1.08),-i*TAU/4.-.4,Vector3.ZERO,.14)
func windmill():
	drum(Vector3(0,-.4,0),2.55,2.35,1.6,10,stone(1.02))
	drum(Vector3(0,1.2,0),2.2,1.45,5.2,10,PLASTER)
	for i in 14:
		var a=rng.randf()*TAU
		var y=rng.randf_range(1.6,5.4)
		var r=lerpf(2.2,1.45,(y-1.2)/5.2)*.985
		hewn(Vector3(cos(a)*r,y,sin(a)*r),Vector3(.10,.30,.62),stone(1.),-a,Vector3.ZERO,.03)       # the plaster has come off
	drum(Vector3(0,6.35,0),1.75,1.7,.22,10,Shapes.shade(WOOD,.7))
	drum(Vector3(0,6.55,0),1.62,.15,1.75,10,Color("9a4f38"))
	box(Vector3(2.0,-.1,.35),Vector3(.5,2.0,1.1),Shapes.shade(WOOD,.75))
	window(Vector3(1.78,3.6,.0),Vector2(.55,.72),Vector3(1,.1,0))
	window(Vector3(.2,4.9,1.70),Vector2(.45,.6),Vector3(0,.1,1))
	rod(Vector3(1.0,6.75,0),Vector3(2.55,6.95,0),.17,IRON,8)
	for i in 3: drum(Vector3(2.4+.2*i,-.05,-1.4-.65*i),.36,.33,.85,9,WOOD)
	for i in 5: ball(Vector3(1.8+rng.randf()*.7,.15,1.7+i*.42),Vector3(.42,.28,.30),Color("c9b27c"),12)
# About x, in the plane yz.
func sails():
	pole([Vector3(-.25,0,0),Vector3(.35,0,0)],[.30,.24],IRON,8)
	for i in 4:
		var t=Basis(Vector3.RIGHT,i*PI*.5)
		rod(Vector3.ZERO,t*Vector3(.05,4.7,0),.10,Shapes.shade(WOOD,.8),5)
		for k in 9: rod(t*Vector3(.05,1.0+k*.45,-.05),t*Vector3(.05,1.0+k*.45,1.15),.035,Shapes.shade(WOOD,.9),3)
		rod(t*Vector3(.05,1.0,1.15),t*Vector3(.05,4.6,1.15),.05,WOOD,3)
		for k in 6:
			if (i==2 and k in [1,2]) or (i==0 and k==4): continue
			for face in [-1.,1.]: quad(t*Vector3(.09,1.05+k*.6,.05),t*Vector3(.09,1.05+k*.6,1.12),t*Vector3(.09,1.62+k*.6,.05),t*Vector3(.09,1.62+k*.6,1.12),Vector3(face,0,0),Color("cfc4a4"),Color("e2d9bd"))
func keep():
	var n=16
	for i in n:
		var a=i*TAU/n
		var high=[7,7,7,6,6,5,3,2,1,1,2,4,5,6,7,7][i]
		for y in high:
			var r=3.0-.04*y
			if y in [2,3] and i==1: continue
			hewn(Vector3(cos(a+.05*(y%2))*r,-.3+y*.95,sin(a+.05*(y%2))*r),Vector3(.95,.93,1.20),stone(rng.randf_range(.86,1.12)),-a-.05*(y%2),Vector3(rng.randf_range(-.02,.02),0,rng.randf_range(-.02,.02)),.07)
		if high==7 and i%2==0: hewn(Vector3(cos(a)*2.85,6.35,sin(a)*2.85),Vector3(1.05,.85,1.0),stone(1.08),-a,Vector3.ZERO,.08)
	drum(Vector3(0,-.2,0),2.6,2.6,.35,12,Shapes.shade(Models.of_ground("soil"),.6))
	for i in 5: rod(Vector3(-2.4,3.7,-1.4+i*.55),Vector3(rng.randf_range(-.4,1.6),3.7,-1.4+i*.55),.13,Shapes.shade(WOOD,.7),6)          # what is left of a floor
	for i in 13:
		var a=PI+rng.randf_range(-.75,.75)
		var d=rng.randf_range(3.4,5.0)
		hewn(Vector3(cos(a)*d,-.1,sin(a)*d),Vector3(.95,.7,.8)*rng.randf_range(.5,1.),stone(rng.randf_range(.85,1.1)),rng.randf()*TAU,Vector3(rng.randf_range(-.4,.4),0,rng.randf_range(-.4,.4)),.08)
	rod(Vector3(2.7,6.3,0),Vector3(2.77,10.3,0),.08,Shapes.shade(WOOD,.8),5)
	banner(Vector3(2.77,10.1,0),Vector3(-.75,0,.66),2.5,1.35,Color("83362d"))
	for i in 9:
		var a=rng.randf_range(-.9,1.4)
		Models.lump(s,Vector3(cos(a)*3.45,rng.randf_range(.2,3.),sin(a)*3.45),Vector3(.30,.55,.30),Color("55752f"),rng,2,7)
func henge():
	to_rock=true
	for i in 9:
		var a=i*TAU/9.
		var fallen=i in [4]
		var r=4.3
		var p=Vector3(cos(a)*r,-.3,sin(a)*r)
		if fallen: hewn(Vector3(cos(a)*(r+.6),.0,sin(a)*(r+.6)),Vector3(3.4,.85,1.0),stone(.95),-a+.3,Vector3(.05,0,.08),.14)
		else: hewn(p,Vector3(.85,3.5+.35*sin(i*2.1),1.25),stone(rng.randf_range(.9,1.1)),-a,Vector3(rng.randf_range(-.04,.04),0,rng.randf_range(-.05,.05)),.16)
		if i in [0,1,6,7]:
			var b=a+TAU/18.
			hewn(Vector3(cos(b)*r*.95,3.55,sin(b)*r*.95),Vector3(.95,.65,3.4),stone(1.08),-b,Vector3(rng.randf_range(-.03,.03),0,0),.14)
	drum(Vector3(0,-.1,0),1.5,1.35,.55,9,stone(1.08))
	drum(Vector3(0,.45,0),.8,.7,.55,7,stone(.95))
	for i in 12:
		var a=rng.randf()*TAU
		Models.lump(s,Vector3(cos(a)*4.3,rng.randf_range(0.,.4),sin(a)*4.3),Vector3(.65,.25,.65),Color("5f7f36"),rng,2,7)
	for i in 8:
		var t=i*TAU/8.
		var v=Vector3(cos(t),0,sin(t))
		glow(Vector3(0,1.03,0)+v*.10,Vector3(0,1.03,0)+v*.55,Vector3(0,1.03,0)+v.rotated(Vector3.UP,.25)*.35,Vector3.UP)
func head():
	# It leans back out of the sand and looks up at whoever looks down: from the height of the game it has to be a face, not a house.
	# So round, no straight roof; everything on it is a third bigger than a real face would have, and the eyes are real holes.
	var c=stone(1.16)
	var turned=Shapes.at(Vector3(.3,-.75,0),0.,Vector3(-.05,0,.55))
	var put=func(p:Vector3,size:Vector3,k:float,yaw:=0.,tilt:=0.,bevel:=.2,roll:=0.):
		Shapes.brick(rk,turned*Shapes.at(p,yaw,Vector3(roll,0,tilt)),size,bevel,Shapes.shade(c,k),rng,{"dark":.74,"edge":.05,"gain":1.12,"spread":.04})
	var round_=func(p:Vector3,r:Vector3,k:float,n:=22):
		Shapes.blob(rk,turned*Shapes.at(p),r,n,.04,Shapes.shade(c,k),rng,{"dark":.74,"edge":.04,"gain":1.10,"spread":.04})
	round_.call(Vector3(-1.55,3.0,0),Vector3(2.55,3.7,2.75),.90,34)                               # the skull
	round_.call(Vector3(-1.0,5.05,0),Vector3(2.55,1.65,2.85),.82,34)                              # a cap drawn down over the forehead
	put.call(Vector3(.85,4.36,0),Vector3(1.2,.85,4.0),.94,0.,-.08,.16)                           # its band
	put.call(Vector3(1.45,4.55,0),Vector3(.40,1.0,.80),1.12,0.,-.08,.14)                         # and the sign on it
	round_.call(Vector3(.60,.05,0),Vector3(1.35,1.10,1.70),1.02,30)                              # chin
	round_.call(Vector3(-.10,1.30,0),Vector3(1.35,1.65,2.50),.88,34)                             # the lower face
	for z in [-1.,1.]:
		put.call(Vector3(.98,2.62,z*1.16),Vector3(.30,1.30,1.70),.10,0.,0.,.04)              # the dark at the bottom of the eye
		round_.call(Vector3(1.05,2.92,z*1.16),Vector3(.42,.27,.50),1.16,24)                   # the eye in it
		put.call(Vector3(1.66,3.52,z*1.16),Vector3(1.30,.60,1.95),1.14,0.,-.12,.20,z*.20)     # brow: a ledge that throws the shadow, lower at the temple
		round_.call(Vector3(.75,2.55,z*2.20),Vector3(.95,1.15,.42),.95,24)             # temple
		round_.call(Vector3(.98,1.38,z*1.42),Vector3(.98,.70,.95),.98,26)                 # cheek
		put.call(Vector3(-.75,.95,z*2.75),Vector3(1.15,2.7,.70),.94,0.,0.,.26)               # a long ear
		put.call(Vector3(-.40,.75,z*3.00),Vector3(.80,.85,.60),1.08,0.,0.,.22)                # with a ring in it
	put.call(Vector3(1.80,2.30,0),Vector3(1.15,2.35,.74),1.26,0.,-.20,.20)                       # nose: narrow above
	put.call(Vector3(2.40,1.36,0),Vector3(1.15,.95,1.10),1.30,0.,-.10,.26)                      # and broad below
	for z in [-.70,.70]: round_.call(Vector3(2.15,1.42,z),Vector3(.55,.40,.42),1.22,18)
	put.call(Vector3(1.82,.62,0),Vector3(.85,.40,1.95),1.12,0.,.0,.18)                           # lips
	put.call(Vector3(1.74,.42,0),Vector3(.62,.24,2.05),.16,0.,0.,.03)
	put.call(Vector3(1.80,.02,0),Vector3(.85,.42,1.65),1.08,0.,.0,.18)
	# the sand has taken its chin and one shoulder of it
	drift(Vector3(1.9,0,2.7),1.9,3.5,.60)
	drift(Vector3(.7,0,-2.8),1.4,1.75,.42)
	for q in [[4.4,1.2,.8],[-3.6,3.4,1.0],[3.6,-3.0,.6]]: hewn(Vector3(q[0],-.1,q[1]),Vector3(1.2,.8,.9)*q[2],c,q[0],Vector3(.2,0,.3),.14)
func noria():
	to_rock=true
	var c=stone(1.12)
	for z in [-1.05,1.05]:
		box(Vector3(0,-1.2,z),Vector3(1.9,2.0,.75),c,0.,Vector3.ZERO,.12)
		box(Vector3(0,.8,z),Vector3(1.4,1.5,.70),c,0.,Vector3.ZERO,.10)
		box(Vector3(0,2.3,z),Vector3(.9,.55,.66),Shapes.shade(c,.95),0.,Vector3.ZERO,.08)
	# the channel it fills, on two arches, broken off
	for x in [-4.4,-7.0]:
		box(Vector3(x,-1.3,-.2),Vector3(1.0,5.4,1.5),c,0.,Vector3.ZERO,.10)
		box(Vector3(x,3.7,-.2),Vector3(1.5,.45,1.7),Shapes.shade(c,.94),0.,Vector3.ZERO,.08)
	for i in 5: box(Vector3(-3.4-i*1.02,4.15,-.2),Vector3(1.0,.55,1.7),Shapes.shade(c,1.04),0.,Vector3(0,0,-.02*i),.07)
	for z in [-.90,.50]: for i in 5: box(Vector3(-3.4-i*1.02,4.65,z),Vector3(1.0,.45,.30),Shapes.shade(c,.98),0.,Vector3(0,0,-.02*i),.06)
	s.flat(Vector3(-2.9,4.86,-.75),Vector3(-2.9,4.86,.35),Vector3(-7.9,4.86,-.75),Vector3.UP,Color("4fa6a8"),Color("4fa6a8"),Color("3c8a90"))
	s.flat(Vector3(-2.9,4.86,.35),Vector3(-7.9,4.86,.35),Vector3(-7.9,4.86,-.75),Vector3.UP,Color("4fa6a8"),Color("3c8a90"),Color("3c8a90"))
	for i in 5: box(Vector3(-8.6-rng.randf()*.8,-1.2,-1.6+i*.7),Vector3(.9,.7,.7),c,rng.randf()*3.,Vector3(.3,0,.2),.1)
func pumpjack():
	box(Vector3(0,-.2,0),Vector3(7.0,.55,2.6),Color("9a9284"),0.,Vector3.ZERO,.08)
	for z in [-.8,.8]: box(Vector3(-.2,.35,z),Vector3(6.4,.28,.26),RUST,0.,Vector3.ZERO,.03)
	for z in [-.75,.75]:
		rod(Vector3(-.55,.5,z),Vector3(.45,4.75,z*.35),.15,OCHRE,5)
		rod(Vector3(1.45,.5,z),Vector3(.45,4.75,z*.35),.15,OCHRE,5)
		rod(Vector3(-.1,2.4,z*.70),Vector3(1.0,2.4,z*.70),.09,OCHRE,5)
	pole([Vector3(.45,4.8,-.5),Vector3(.45,4.8,.5)],[.24,.24],IRON,8)
	box(Vector3(-2.2,.6,0),Vector3(1.5,1.1,1.2),Color("55625c"),0.,Vector3.ZERO,.12)
	for z in [-.86,.86]:
		hoop(Vector3(-2.2,1.55,z),Vector3.BACK,1.02,.18,.24,IRON,18)
		for i in 3: rod(Vector3(-2.2,1.55,z)+Vector3(cos(i*PI/3.),sin(i*PI/3.),0)*.9,Vector3(-2.2,1.55,z)-Vector3(cos(i*PI/3.),sin(i*PI/3.),0)*.9,.06,IRON,4)
	rod(Vector3(4.0,-.2,0),Vector3(4.0,1.3,0),.22,IRON,8)
	pole([Vector3(4.0,.7,0),Vector3(4.0,.7,1.6),Vector3(3.2,.35,3.0)],[.14,.14,.14],RUST,6)
	drum(Vector3(-1.0,-.1,3.6),1.35,1.35,1.9,14,Color("8f8064"))
	drum(Vector3(-1.0,1.8,3.6),1.35,.2,.35,14,Color("70654f"))
	for y in [.3,1.2]: hoop(Vector3(-1.0,y,3.6),Vector3.UP,1.40,.10,.08,RUST,14)
	# barrels where they were dropped: some stand, one has rolled away, one has leaked
	for q in [[1.3,3.3,BRICK],[2.25,3.05,Color("566469")],[1.85,4.15,BRICK]]: 
		drum(Vector3(q[0],-.05,q[1]),.33,.33,.95,10,q[2])
		for y in [.28,.62]: hoop(Vector3(q[0],y,q[1]),Vector3.UP,.355,.05,.05,RUST,10)
	tube([Vector3(3.4,.32,4.35),Vector3(4.2,.32,4.75)],[.33,.33],OCHRE,10)
	disc(Vector3(3.4,.32,4.35),Vector3(-.89,0,-.45),.33,.05,Shapes.shade(OCHRE,.7),10)
	# rust where the paint has gone, oil down the well and round it
	for z in [-.75,.75]: for k in 7:
		var u=rng.randf_range(.08,.9)
		var foot=Vector3(-.55 if k%2 else 1.45,.5,z).lerp(Vector3(.45,4.75,z*.35),u)
		box(foot+Vector3.DOWN*.12,Vector3(.32,rng.randf_range(.12,.34),.32),RUST.lerp(OCHRE,.15),0.,Vector3.ZERO,.03)
	var black=Color("171314")
	for k in 5: pole([Vector3(4.0,1.30,0)+Vector3(cos(k*1.3),0,sin(k*1.3))*.23,Vector3(4.0,rng.randf_range(.1,.7),0)+Vector3(cos(k*1.3),0,sin(k*1.3))*.25],[.05,.03],black,4)
	for q in [[4.0,.05,1.05,.80],[3.1,.75,.42,.28],[4.95,.75,.34,.26],[4.5,-1.05,.30,.40],[3.75,4.95,.40,.28]]:
		var ph=rng.randf()*TAU
		for layer in [[1.45,Color("6b5236"),.030],[1.,black,.040]]:
			var o=Vector3(q[0],layer[2],q[1])
			var f=func(m:int): return o+Vector3(cos(m*TAU/22.)*q[2],0,sin(m*TAU/22.)*q[3])*layer[0]*(1.+.16*sin(m*TAU/11.+ph)+.09*sin(m*TAU/22.*5.+ph))
			for i in 22: plain(f.call(i),f.call((i+1)%22),o,Vector3.UP,layer[1],layer[1],Shapes.shade(layer[1],1.15))
# Nods about z; its middle is the bearing.
func beam():
	box(Vector3(-.1,.05,0),Vector3(6.4,.50,.42),OCHRE,0.,Vector3.ZERO,.05)
	for k in 9: box(Vector3(-2.9+k*.72+rng.randf_range(-.15,.15),.03 if k%2 else .40,0),Vector3(rng.randf_range(.18,.5),.17,.44),RUST.lerp(OCHRE,.15),0.,Vector3.ZERO,.02)
	box(Vector3(3.25,-.75,0),Vector3(.62,2.0,.52),BRICK,0.,Vector3(0,0,-.12),.22)
	box(Vector3(3.55,.0,0),Vector3(.45,1.0,.50),BRICK,0.,Vector3(0,0,.30),.12)
	box(Vector3(-3.0,-.35,0),Vector3(.9,.9,.8),IRON,0.,Vector3.ZERO,.08)
	for z in [-.12,.12]: rod(Vector3(3.6,-.6,z),Vector3(3.6,-3.6,z),.03,IRON,3)
	for z in [-.5,.5]: rod(Vector3(-2.75,0,z),Vector3(-2.75,-3.0,z*1.6),.07,IRON,4)
func galleon():
	var turned=Basis.from_euler(Vector3(.42,0,.05))
	var up=Vector3(0,.1,0)
	var oak=Color("6e5138")
	var stations=[[-6.2,1.9,1.2],[-5.0,2.5,.7],[-3.4,2.75,.35],[-1.6,2.85,.2],[.2,2.8,.2],[2.0,2.55,.3],[3.7,2.0,.55],[5.2,1.1,1.1],[6.2,.25,1.9]]
	var at=func(i:int,a:float)->Vector3:
		# a: 0 keel .. 1 rail
		var q=stations[i]
		return turned*Vector3(q[0]+a*.12*maxf(0.,q[0]),q[2]+pow(a,1.5)*(3.1+.10*absf(q[0])),q[1]*sin(minf(1.,a*1.25)*PI*.5))+up
	for i in stations.size()-1:
		for side in [-1.,1.]:
			for k in 6:
				if side>0. and ((i in [3,4] and k>1) or (i==5 and k==3) or (i==2 and k==5)): continue
				if side<0. and i in [1,6] and k==5: continue
				var u=k/6.+.012
				var v=(k+1)/6.-.012
				var f=func(j,a): var p=turned.inverse()*(at.call(j,a)-up); p.z*=side; return turned*p+up
				var c=Shapes.shade(oak,rng.randf_range(.76,1.16))
				var out=turned*Vector3(0,-.3+.8*u,side)
				for face in [-1.,1.]: quad(f.call(i,u),f.call(i+1,u),f.call(i,v),f.call(i+1,v),out*face,Shapes.shade(c,.78 if face>0. else .45),Shapes.shade(c,1. if face>0. else .6))
	# frames
	for i in stations.size()-1: for side in [-1.,1.]:
		var path=[]
		for k in 6:
			var p=turned.inverse()*(at.call(i,k/5.*(1.06 if i%2 else .98))-up)
			p.z*=side*.97
			path.append(turned*p+up)
		pole(path,[.16,.16,.15,.14,.12,.10],Shapes.shade(oak,.72),5)
	pole(range(stations.size()).map(func(i): return at.call(i,0.)),stations.map(func(_q): return .20),Shapes.shade(oak,.6),6)
	# the deck that is left astern
	for i in 5: box(turned*Vector3(-5.6+i*.62,3.05,0)+up,Vector3(.58,.12,4.2),Shapes.shade(WOOD,rng.randf_range(.8,1.1)),0.,Vector3(.42,0,0),.02)
	var foot=turned*Vector3(-.8,.5,0)+up
	var top=turned*Vector3(-1.2,10.2,0)+up
	pole([foot,foot.lerp(top,.5),top],[.27,.22,.13],Shapes.shade(WOOD,.9),7)
	var yard=foot.lerp(top,.78)
	rod(yard+Vector3(-.5,.2,-2.6),yard+Vector3(.5,-.2,2.6),.10,WOOD,5)
	rag(yard+Vector3(-.5,.15,-2.5),yard+Vector3(.4,-.2,2.1),3.0,Color("cdbf9d"),7)
	var fore=turned*Vector3(3.0,.8,0)+up
	pole([fore,turned*Vector3(3.2,5.0,0)+up],[.22,.18],Shapes.shade(WOOD,.9),7)          # the other one is broken
	pole([turned*Vector3(3.4,4.9,.3)+up,turned*Vector3(5.6,.9,3.9)+up],[.17,.10],Shapes.shade(WOOD,.85),6)
	pole([at.call(7,.9),at.call(8,1.)+Vector3(2.4,.9,0)],[.17,.08],WOOD,6)
	for i in 8: heap(Vector3(-5.5+i*1.5,-.1,rng.randf_range(1.2,2.8)),Vector3(1.5,.50,1.1))
func arcade():
	to_rock=true
	var c=stone(1.12)
	var r=8.5
	var tiers=[[0.,7],[3.9,5],[7.0,3]]
	for t in tiers.size():
		var y:float=tiers[t][0]
		var many:int=tiers[t][1]
		var h=[3.0,2.3,1.6][t]
		for i in many+1:
			var a=-.62+i*.19
			var p=Vector3(r-cos(a)*r,y-.3*(1. if t==0 else 0.),sin(a)*r)
			box(p,Vector3(1.05,h+(.3 if t==0 else 0.),.62),Shapes.shade(c,rng.randf_range(.9,1.05)),a,Vector3.ZERO,.07)
			box(p+Vector3.UP*(h-.05+(.3 if t==0 else 0.)),Vector3(1.2,.22,.80),Shapes.shade(c,1.06),a,Vector3.ZERO,.05)
			if i==many: break
			# the arch: five wedges
			for k in 5:
				var b=a+.19*(k+.5)/5.
				var lift=sin((k+.5)/5.*PI)*.52
				var q=Vector3(r-cos(b)*r,y+h+.12+lift*.7,sin(b)*r)
				box(q,Vector3(1.0,.48,.42),Shapes.shade(c,rng.randf_range(.92,1.08)),b,Vector3(-cos((k+.5)/5.*PI)*.6,0,0),.05)
			var b=a+.095
			box(Vector3(r-cos(b)*r,y+h+.80,sin(b)*r),Vector3(1.15,.32,1.72),Shapes.shade(c,.96),b,Vector3.ZERO,.06)
	for i in 14:
		var a=rng.randf_range(.25,.95)
		var d=r+rng.randf_range(-1.6,1.4)
		box(Vector3(r-cos(a)*d,-.15,sin(a)*d),Vector3(1.1,.75,.8)*rng.randf_range(.5,1.1),Shapes.shade(c,rng.randf_range(.85,1.05)),rng.randf()*TAU,Vector3(rng.randf_range(-.4,.4),0,rng.randf_range(-.4,.4)),.09)
func radar():
	smooth=true
	box(Vector3(0,-.3,0),Vector3(5.6,.7,5.0),Color("9aa3aa"),0.,Vector3.ZERO,.12)
	lattice(1.7,1.05,4.6,3,Color("b8492f"),.07)
	box(Vector3(0,4.6,0),Vector3(3.0,.22,3.0),IRON)
	drum(Vector3(0,4.8,0),.75,.6,1.0,10,Color("c9ced2"))
	box(Vector3(-1.0,.4,3.9),Vector3(3.8,2.0,2.5),Color("cfd4d6"),0.,Vector3.ZERO,.10)
	box(Vector3(-1.0,1.05,3.9),Vector3(3.86,.36,2.56),Color("b8492f"),0.,Vector3.ZERO,.02)
	box(Vector3(-1.0,2.4,3.9),Vector3(4.1,.22,2.8),Color("7e878d"))
	snow(Vector3(-1.0,2.68,3.9),Vector3(2.1,.30,1.45))
	snow(Vector3(1.8,.45,-1.5),Vector3(1.0,.28,.9))
	window(Vector3(.93,1.65,3.9),Vector2(.8,.55),Vector3.RIGHT)
	window(Vector3(-1.6,1.65,5.18),Vector2(.8,.55),Vector3.BACK)
	rod(Vector3(-2.4,2.5,4.6),Vector3(-2.4,6.4,4.6),.05,IRON,4)
	pole([Vector3(0,4.9,.2),Vector3(-.4,2.6,1.9),Vector3(-.8,2.5,3.2)],[.06,.06,.06],Color("222222"),4)
# Turns about y; looks along +x and up.
func dish():
	smooth=true
	var up=Vector3(1,.62,0).normalized()
	var x=up.cross(Vector3.BACK).normalized()
	var z=x.cross(up)
	var c=Vector3(.2,1.5,0)
	var n=18
	for ring in 4:
		var r0=[0.,.95,1.95,2.8][ring]
		var r1=[.95,1.95,2.8,3.45][ring]
		for i in n:
			var a=x*cos(i*TAU/n)+z*sin(i*TAU/n)
			var b=x*cos((i+1)*TAU/n)+z*sin((i+1)*TAU/n)
			var q=func(v:Vector3,r:float): return c+v*r+up*r*r*.105
			var k=Color("e3e7ea") if ring<3 else Color("b8492f")
			k=Shapes.shade(k,.92+.08*sin(i*.9))
			quad(q.call(a,r0),q.call(b,r0),q.call(a,r1),q.call(b,r1),up,Shapes.shade(k,.84),k)
			quad(q.call(a,r0)-up*.07,q.call(b,r0)-up*.07,q.call(a,r1)-up*.07,q.call(b,r1)-up*.07,-up,Color("8b9399"),Color("9da5ab"))
	for i in 3:
		var v=x*cos(i*TAU/3.)+z*sin(i*TAU/3.)
		rod(c+v*3.0+up*.95,c+up*3.0,.05,IRON,4)
	ball(c+up*3.0,Vector3(.28,.28,.28),RED,12)
	rod(Vector3(0,-.2,0),c-up*.1,.30,Color("8b9399"),8)
	for z_ in [-1.,1.]: rod(Vector3(-.2,0,z_*.7),c+z*z_*1.6+up*.25,.09,Color("8b9399"),5)
func plane():
	var body=Color("c5cbcd")
	var seg=func(path:Array,radii:Array,c:Color): tube(path,radii,c)
	disc(Vector3(4.72,.75,0),Vector3.RIGHT,.45,.10,RED,12)
	disc(Vector3(-1.2,1.1,.1),Vector3.RIGHT,1.02,.10,Color("2b2f33"),14)
	disc(Vector3(-3.8,.86,.8),Vector3.RIGHT,.90,.10,Color("2b2f33"),14)
	seg.call([Vector3(4.7,.75,0),Vector3(4.1,.95,0),Vector3(2.4,1.10,0),Vector3(.2,1.15,.0),Vector3(-1.3,1.1,.1)],[.45,.95,1.15,1.15,1.08],body)
	seg.call([Vector3(2.1,1.11,0),Vector3(1.7,1.12,0)],[1.18,1.18],RED)
	for i in 9:
		var a=i*TAU/9.
		rod(Vector3(-1.3,1.1+sin(a),.1+cos(a)),Vector3(-1.75-rng.randf()*.4,1.1+sin(a)*1.02,.1+cos(a)*1.02),.05,IRON,3)
	seg.call([Vector3(-3.7,.85,.8),Vector3(-5.2,1.0,1.1),Vector3(-7.4,1.35,1.5)],[.95,.72,.25],body)
	seg.call([Vector3(-5.6,1.06,1.16),Vector3(-6.0,1.12,1.23)],[.66,.60],RED)
	box(Vector3(-6.9,1.2,1.4),Vector3(1.4,2.5,.16),RED,-.18,Vector3(0,0,.28),.05)
	box(Vector3(-6.8,1.3,1.4),Vector3(1.1,.13,3.8),body,-.18,Vector3(.12,0,0),.04)
	# the far wing is still on; the near one has snapped: the root stands up, the rest lies where it stopped
	box(Vector3(1.1,1.15,-3.5),Vector3(2.0,.24,5.2),body,.12,Vector3(.09,0,0),.08)
	box(Vector3(1.4,.62,-5.8),Vector3(1.9,.23,1.1),RED,.12,Vector3(.09,0,0),.06)
	box(Vector3(1.1,1.0,2.1),Vector3(2.0,.24,2.4),body,-.10,Vector3(-.20,0,0),.08)
	for k in 5: rod(Vector3(.3+k*.4,1.25,3.2),Vector3(.3+k*.4+rng.randf_range(-.1,.1),1.36,3.65+rng.randf()*.35),.05,IRON,3)
	box(Vector3(-3.4,.16,2.55),Vector3(1.7,.24,2.8),body,1.38,Vector3(-.05,0,.06),.08)
	box(Vector3(-1.62,.20,2.90),Vector3(1.6,.23,.85),RED,1.38,Vector3(-.05,0,.06),.06)
	tube([Vector3(2.7,1.15,-2.6),Vector3(.9,1.2,-2.4)],[.52,.40],IRON,10)
	disc(Vector3(2.7,1.15,-2.6),Vector3.RIGHT,.52,.06,Color("5d6266"),10)
	for i in 3: box(Vector3(2.78,1.15,-2.62),Vector3(.08,1.35,.22),Color("2b2b2e"),0.,Vector3(i*TAU/3.+.3,0,0),.02)
	box(Vector3(3.45,1.62,0),Vector3(1.0,.42,1.25),Color("26363f"),0.,Vector3(0,0,-.35),.12)
	for i in 4:
		for z in [-1.,1.]: box(Vector3(1.0-i*.62,1.28,z*1.10),Vector3(.30,.30,.10),Color("26363f"),0.,Vector3.ZERO,.05)
	snow(Vector3(.6,2.18,0),Vector3(1.8,.26,.62))
	snow(Vector3(1.1,1.62,-4.2),Vector3(.8,.18,1.7))
	snow(Vector3(-5.0,1.75,1.05),Vector3(1.1,.20,.40))
	# it has ploughed a trench down to the earth and pushed a wave of snow before its nose
	var dirt=Shapes.shade(Models.of_ground("soil"),.80)
	var trench=[[-11.5,2.7,.25],[-9.8,2.3,.75],[-7.6,1.7,1.05],[-5.2,1.1,1.25],[-3.0,.6,1.35],[-.8,.2,1.4],[1.6,0.,1.3]]
	for k in trench.size()-1:
		var a=trench[k]
		var b=trench[k+1]
		var pa=[Vector3(a[0],.05,a[1]-a[2]*rng.randf_range(.8,1.1)),Vector3(a[0],.05,a[1]+a[2]*rng.randf_range(.8,1.1))]
		var pb=[Vector3(b[0],.05,b[1]-b[2]),Vector3(b[0],.05,b[1]+b[2])]
		for f in [[pa[0],pa[1],pb[0]],[pa[1],pb[1],pb[0]]]: plain(f[0],f[1],f[2],Vector3.UP,Shapes.shade(dirt,rng.randf_range(.85,1.1)),dirt,Shapes.shade(dirt,.8))
		for side in [-1.,1.]:
			var m=Vector3((a[0]+b[0])*.5,-.08,(a[1]+b[1])*.5+side*((a[2]+b[2])*.5+.35))
			bank(m,Vector3(1.35,rng.randf_range(.38,.62),.55))
	bank(Vector3(5.1,-.10,-.3),Vector3(1.0,.85,1.7))
	bank(Vector3(4.6,-.10,1.3),Vector3(1.1,.55,.9))
	# trees it took with it: splintered butts
	for q in [[-9.2,4.2,1.5],[-7.0,-.9,1.1],[-10.4,.6,.8]]:
		var o=Vector3(q[0],-.1,q[1])
		pole([o,o+Vector3(.05,q[2],.03)],[.24,.19],Color("5b4433"),7)
		for k in 5:
			var v=Vector3(cos(k*TAU/5.),0,sin(k*TAU/5.))*.17
			s.flat(o+Vector3.UP*q[2]+v,o+Vector3.UP*q[2]+v.rotated(Vector3.UP,1.),o+Vector3.UP*(q[2]+rng.randf_range(.25,.65))+v*.7,v,Color("a07a52"),Color("a07a52"),Color("d8b98a"))
func station():
	isle(3.6)
	for x in [-1.9,1.9]: for z in [-1.25,1.25]:
		rod(Vector3(x*1.12,-.6,z*1.15),Vector3(x,1.7,z),.13,IRON,6)
		rod(Vector3(-x*.9,-.1,z*1.1),Vector3(x,1.6,z),.05,IRON,4)
	box(Vector3(0,1.6,0),Vector3(5.2,.22,3.6),IRON)
	box(Vector3(0,1.8,0),Vector3(4.6,2.05,2.9),RED,0.,Vector3.ZERO,.34)
	box(Vector3(0,2.55,0),Vector3(4.66,.30,2.96),Color("e4e6e4"),0.,Vector3.ZERO,.03)
	box(Vector3(0,3.82,0),Vector3(4.2,.20,2.5),Color("8a9298"))
	snow(Vector3(-.2,4.08,0),Vector3(2.2,.36,1.3))
	for x in [-1.4,0.,1.4]: window(Vector3(x,3.12,1.50),Vector2(.62,.55),Vector3.BACK)
	window(Vector3(2.35,2.95,0),Vector2(.75,1.2),Vector3.RIGHT)
	for i in 6: box(Vector3(2.75+i*.24,1.45-i*.28,0),Vector3(.30,.08,1.1),IRON)
	lattice(.0,.0,.1,1,IRON,.01)
	rod(Vector3(-1.7,3.9,-.7),Vector3(-1.7,8.6,-.7),.08,Color("b8492f"),5)
	for i in 4: rod(Vector3(-1.7,5.4+i*.8,-.7-(.9-i*.16)),Vector3(-1.7,5.4+i*.8,-.7+(.9-i*.16)),.035,IRON,3)
	for v in [Vector3(1.9,3.9,1.1),Vector3(1.9,3.9,-1.4),Vector3(-2.6,1.8,1.7)]: rod(Vector3(-1.7,7.9,-.7),v,.018,IRON,3)
	drum(Vector3(1.3,3.9,-.5),.42,.42,.75,10,Color("d8dcdc"))
	rag(Vector3(-1.7,8.5,-.7),Vector3(-.4,8.3,-.4),.75,Color("e0a030"),4)
	for i in 5: drum(Vector3(-2.4+.1*i,.1,1.9-.95*i),.32,.32,.9,9,[RED,Color("3f6b8a"),Color("c49a35"),RED,Color("3f6b8a")][i])
# Two masts at the two ends of the lake, a rope between them, the cabin stopped half way. The other mast is `cable_end`, 13 m along +x.
func cablecar():
	isle(3.2)
	box(Vector3(0,-.4,0),Vector3(4.0,.9,4.0),Color("9aa3aa"),0.,Vector3.ZERO,.15)
	lattice(1.6,.50,7.8,5,Color("7f8a92"),.07)
	box(Vector3(0,7.8,0),Vector3(1.6,.32,2.5),Color("b8492f"),0.,Vector3.ZERO,.08)
	for z in [-.9,.9]: disc(Vector3(.1,8.35,z),Vector3.BACK,.42,.16,IRON,14)
	snow(Vector3(-.2,8.12,0),Vector3(.6,.22,.55))
	for i in 18: rod(Vector3(1.50-i*.055,.5+i*.41,-.2),Vector3(1.50-i*.055,.5+i*.41,.2),.03,IRON,3)
	# the carrying rope and the pulling one
	for z in [-.9,.9]: rope(Vector3(.1,8.74,z),Vector3(13.1,6.62,z),.95)
	for z in [-.9,.9]: rope(Vector3(0,8.60,z),Vector3(-2.75,.95,z*.7),.12)
	# the winch it is pulled by
	box(Vector3(-2.75,.2,0),Vector3(.9,.55,2.3),IRON,0.,Vector3.ZERO,.05)
	pole([Vector3(-2.75,.98,-.85),Vector3(-2.75,.98,.85)],[.36,.36],Color("5d6266"),12)
	for z in [-.9,.9]: disc(Vector3(-2.75,.98,z),Vector3.BACK,.56,.08,Color("b8492f"),14)
	# the cabin, a little askew, on its rope
	var k=.46
	var at=Vector3(lerpf(.1,13.1,k),lerpf(8.74,6.62,k)-.95*4.*k*(1.-k),.9)
	disc(at+Vector3(-.28,.12,0),Vector3.BACK,.20,.12,IRON,10)
	disc(at+Vector3(.28,.08,0),Vector3.BACK,.20,.12,IRON,10)
	pole([at,at+Vector3(.02,-.7,.0),at+Vector3(.10,-1.35,-.05)],[.10,.09,.09],IRON,6)
	var o=at+Vector3(.12,-4.15,-.05)
	box(o,Vector3(2.7,2.5,1.9),RED,0.,Vector3(0,0,.07),.28)
	box(o+Vector3(-.06,1.15,0),Vector3(2.74,.72,1.94),Color("243640"),0.,Vector3(0,0,.07),.05)
	for x in [-1.3,-.45,.45,1.3]: box(o+Vector3(x-.06,1.12+x*.07,0),Vector3(.13,.78,1.98),RED,0.,Vector3(0,0,.07),.02)
	box(o+Vector3(-.15,2.45,0),Vector3(2.8,.16,2.0),Color("d8dcdc"),0.,Vector3(0,0,.07))
	snow(o+Vector3(-.15,2.70,0),Vector3(1.3,.26,.9))
	for i in 5: ball(o+Vector3(-1.1+i*.5,-.02,.9),Vector3(.05,.22+.1*(i%2),.05),Color("dcebf2"),7)
func cable_end():
	isle(2.9)
	box(Vector3(0,-.4,0),Vector3(3.4,.9,3.4),Color("9aa3aa"),0.,Vector3.ZERO,.15)
	lattice(1.35,.45,5.8,4,Color("7f8a92"),.07)
	box(Vector3(0,5.8,0),Vector3(1.4,.30,2.5),Color("b8492f"),0.,Vector3.ZERO,.08)
	for z in [-.9,.9]:
		disc(Vector3(.1,6.24,z),Vector3.BACK,.40,.16,IRON,14)
		rope(Vector3(.2,6.45,z),Vector3(2.5,.65,z*.7),.10)
	box(Vector3(2.5,.05,0),Vector3(.8,.75,2.1),Color("8f979d"),0.,Vector3.ZERO,.08)
	snow(Vector3(.1,6.12,0),Vector3(.5,.2,.5))
# A rope between two points that hangs by `sag` metres in the middle.
func rope(a:Vector3,b:Vector3,sag:float):
	var path=[]
	for i in 15:
		var k=i/14.
		path.append(a.lerp(b,k)+Vector3.DOWN*sag*4.*k*(1.-k))
	pole(path,path.map(func(_p): return .055),Color("26282b"),4)
func observatory():
	smooth=true
	var c=stone(1.12)
	drum(Vector3(0,-.4,0),3.7,3.6,.9,16,stone(.95))
	drum(Vector3(0,.5,0),3.1,3.0,3.0,16,Color("c9ccd0"))
	for i in 8:
		var a=i*TAU/8.+.2
		box(Vector3(cos(a)*3.08,.5,sin(a)*3.08),Vector3(.34,3.0,.50),c,-a,Vector3.ZERO,.05)
	drum(Vector3(0,3.5,0),3.35,3.35,.34,16,Color("7f8a92"))
	# the dome with its slit towards +x
	var n=20
	for i in n:
		if i==0 or i==n-1: continue
		for k in 6:
			var a=(i-.0)*TAU/n
			var b=(i+1)*TAU/n
			var p=func(t:float,h:float): return Vector3(cos(t)*cos(h)*3.05,3.84+sin(h)*3.0,sin(t)*cos(h)*3.05)
			var h0=k*PI*.5/6.
			var h1=(k+1)*PI*.5/6.
			var ink=Color("5f8f86").lerp(Color("a9b8ae"),rng.randf()*.35)
			var out=Vector3(cos((a+b)*.5)*cos(h0),sin(h0)+.1,sin((a+b)*.5)*cos(h0))
			quad(p.call(a,h0),p.call(b,h0),p.call(a,h1),p.call(b,h1),out,Shapes.shade(ink,.80+k*.03),Shapes.shade(ink,.86+k*.03))
	for z in [-1.,1.]:
		var path=[]
		for k in 7: path.append(Vector3(cos(k*PI/12.)*3.12*cos(TAU/n),3.84+sin(k*PI/12.)*3.08,z*sin(TAU/n)*3.05*cos(k*PI/12.)))
		pole(path,[.12,.12,.12,.12,.12,.12,.12],Color("7f8a92"),5)
	tube([Vector3(-1.2,4.2,0),Vector3(1.5,5.4,0),Vector3(3.9,6.5,0)],[.62,.56,.56],Color("d9dcda"))
	tube([Vector3(3.7,6.41,0),Vector3(4.25,6.66,0)],[.70,.70],Color("a87a3a"))
	disc(Vector3(4.18,6.63,0),Vector3(.91,.416,0),.66,.06,Color("2d4a5c"))
	for a in [1.1,-1.25,2.3]: window(Vector3(cos(a)*3.08,2.2,sin(a)*3.08),Vector2(.6,.95),Vector3(cos(a),0,sin(a)))
	box(Vector3(3.2,.0,1.35),Vector3(.8,2.3,1.3),Shapes.shade(WOOD,.8),-.35)
	for i in 4: box(Vector3(3.9+i*.32,.1-i*.18,1.6),Vector3(.5,.5,2.0),c,-.35)
	snow(Vector3(-1.4,5.9,-.9),Vector3(1.3,.35,1.1))
	snow(Vector3(-2.7,.55,2.3),Vector3(1.0,.30,.8))
func cabin():
	var c=Color("6f4e34")
	for y in 7:
		for z in [-1.75,1.75]: pole([Vector3(-2.75,.15+y*.36,z),Vector3(2.75,.15+y*.36,z)],[.20,.20],Shapes.shade(c,rng.randf_range(.85,1.12)),7)
		for x in [-2.35,2.35]: pole([Vector3(x,.32+y*.36,-2.15),Vector3(x,.32+y*.36,2.15)],[.20,.20],Shapes.shade(c,rng.randf_range(.85,1.12)),7)
	box(Vector3(0,.0,0),Vector3(4.5,2.6,3.3),Shapes.shade(c,.4))
	gable(Vector3(0,2.65,0),6.0,5.1,2.3,Color("574233"),false)
	blanket(Vector3(0,2.65,0),6.1,5.1,2.3,Vector2(-1.4,-1.0))
	hewn(Vector3(-1.4,1.0,-1.0),Vector3(.85,4.9,.85),stone(1.))
	box(Vector3(2.56,.05,-.7),Vector3(.12,1.9,.95),Color("8c5a34"),0.,Vector3.ZERO,.03)
	window(Vector3(2.60,1.45,.75),Vector2(.80,.75),Vector3.RIGHT)
	for x in [-1.1,1.1]: window(Vector3(x,1.45,2.0),Vector2(.80,.75),Vector3.BACK)
	for y in 4: for i in 6-y: pole([Vector3(-.4+i*.32+y*.16,.15+y*.27,-2.9),Vector3(-.4+i*.32+y*.16,.15+y*.27,-2.05)],[.15,.15],Color("8a6242"),6)
	box(Vector3(3.9,0,1.8),Vector3(.7,.55,.7),Color("7a5a3a"))
	rod(Vector3(3.95,.5,1.8),Vector3(4.25,1.15,1.8),.04,WOOD,4)
	for i in 3: box(Vector3(3.1+i*.4,-.05,-.7),Vector3(.38,.16-.04*i,1.2),WOOD)
	for z in [-3.,3.]: for i in 4: rod(Vector3(-2.6+i*1.75,0,z+.9*signf(z)),Vector3(-2.6+i*1.75,.95,z+.9*signf(z)),.07,WOOD,5)
	for z in [-3.9,3.9]: for y in [.45,.8]: rod(Vector3(-2.7,y,z),Vector3(2.8,y,z),.05,WOOD,4)
func cairn():
	for k in 5:
		var r=[3.0,2.35,1.75,1.15,.6][k]
		var y=[0.,.85,1.65,2.45,3.2][k]
		var n=[12,10,8,6,1][k]
		for i in n:
			var a=i*TAU/n+k*.4
			rock(Vector3(cos(a)*r*.74,y+.25,sin(a)*r*.74),Vector3(r*.34+.25,.55,.72)*rng.randf_range(.85,1.15),stone(rng.randf_range(.84,1.14)),12,Vector3(rng.randf_range(-.15,.15),0,rng.randf_range(-.15,.15)),.12)
	pole([Vector3(0,2.8,0),Vector3(.1,8.4,0)],[.13,.09],Shapes.shade(WOOD,.8),6)
	drum(Vector3(.1,8.35,0),.22,.05,.4,6,Color("c08a3e"))
	var flags=[Color("2f6fa8"),Color("e8e6dc"),Color("c23b2c"),Color("3f8a4c"),Color("e0a030")]
	for q in 5:
		var a=q*TAU/5.+.3
		var far=Vector3(cos(a)*5.0,.1,sin(a)*5.0)
		var top=Vector3(.1,8.1,0)
		var last=top
		hewn(far+Vector3.DOWN*.2,Vector3(.8,.6,.7),stone(1.),a)
		for i in 10:
			var t=(i+1)/10.
			var p=top.lerp(far+Vector3.UP*.3,t)+Vector3.DOWN*sin(t*PI)*1.1
			rod(last,p,.022,Color("4b4038"),3)
			if i<9: rag(last.lerp(p,.12),last.lerp(p,.88),.52,flags[(i+q)%5],2)
			last=p
	snow(Vector3(.1,3.85,.1),Vector3(.75,.28,.65))
	snow(Vector3(-1.4,2.3,.6),Vector3(.8,.25,.6))
	snow(Vector3(1.5,1.55,-1.),Vector3(.9,.25,.7))
func totem():
	var paints=[Color("a63c2b"),Color("2f7480"),Color("d9a441"),Color("e4ded0")]
	for q in [[Vector3(0,0,0),8.2,.95],[Vector3(-.9,0,2.7),5.6,.78],[Vector3(-1.1,0,-2.6),6.3,.80]]:
		var p:Vector3=q[0]
		var h:float=q[1]
		var r:float=q[2]
		pole([p+Vector3.DOWN*.5,p+Vector3.UP*h],[r*1.05,r*.86],Color("8a6242"),10)
		var y=.5
		var k=0
		while y<h-1.2:
			var c:Color=paints[(k+int(h))%4]
			hoop(p+Vector3.UP*(y-.12),Vector3.UP,r*1.10,.16,.14,Shapes.shade(paints[(k+int(h)+2)%4],.95),10)
			# a face: brow, eyes, beak or mouth
			box(p+Vector3(r*.80,y+1.05,0),Vector3(.45,.26,r*1.75),c,0.,Vector3(0,0,-.15),.07)
			for z in [-1.,1.]:
				box(p+Vector3(r*.88,y+.70,z*r*.42),Vector3(.24,.30,.42),paints[3],0.,Vector3.ZERO,.06)
				box(p+Vector3(r*1.00,y+.76,z*r*.42),Vector3(.10,.17,.18),Color("231d1a"),0.,Vector3.ZERO,.02)
			if k%2==0: box(p+Vector3(r*1.18,y+.20,0),Vector3(1.0,.36,.42),c,0.,Vector3(0,0,-.35),.12)
			else:
				box(p+Vector3(r*.90,y+.12,0),Vector3(.32,.34,r*1.25),Color("231d1a"),0.,Vector3.ZERO,.05)
				for i in 5: box(p+Vector3(r*1.03,y+.28,(i-2)*r*.24),Vector3(.10,.16,.12),paints[3],0.,Vector3.ZERO,.02)
			if k==1 and h>7.: for z in [-1.,1.]: box(p+Vector3(0,y+.9,z*(r+1.25)),Vector3(.24,.95,2.6),paints[1],0.,Vector3(-z*.28,0,0),.08)
			y+=1.62
			k+=1
		box(p+Vector3(0,h,0),Vector3(r*2.1,.24,r*2.1),Color("6f4e34"))
		snow(p+Vector3(0,h+.34,0),Vector3(r*1.15,.42,r*1.15))
	for i in 7: rock(Vector3(2.6+.55*cos(i*TAU/7.),.05,.55*sin(i*TAU/7.)),Vector3(.26,.22,.26),stone(.9),9)
	for i in 5:
		var v=Vector3(cos(i*1.3),0,sin(i*1.3))*.28
		glow(Vector3(2.6,.08,0)+v,Vector3(2.6,.08,0)-v,Vector3(2.6,.75,0)+v*.2,Vector3(v.z,.2,-v.x))
func forge():
	var c=Color("6b4238")
	hewn(Vector3(0,-.3,0),Vector3(7.0,.6,5.0),stone(.92),0.,Vector3.ZERO,.12)
	box(Vector3(-.4,.2,0),Vector3(4.2,2.9,3.6),c,0.,Vector3.ZERO,.10)
	for y in [.9,1.9,2.8]: box(Vector3(-.4,y,0),Vector3(4.32,.18,3.72),Shapes.shade(c,.70),0.,Vector3.ZERO,.02)
	hewn(Vector3(-.4,3.1,0),Vector3(4.6,.34,4.0),stone(1.05))
	drum(Vector3(-1.4,3.4,-.7),.95,.70,5.6,10,c)
	for y in [4.6,6.4,8.2]: hoop(Vector3(-1.4,y,-.7),Vector3.UP,lerpf(1.02,.80,(y-3.4)/5.6),.20,.12,IRON,10)
	drum(Vector3(-1.4,9.0,-.7),.88,.88,.32,10,Color("2c2726"))
	drum(Vector3(.6,3.4,.7),.90,.80,2.0,10,c,false)                                   # the other stack has fallen
	for i in 7:
		var a=i*TAU/7.
		box(Vector3(.6+cos(a)*.75,5.3,.7+sin(a)*.75),Vector3(.30,rng.randf_range(.15,.8),.45),c,-a,Vector3.ZERO,.04)
	pole([Vector3(1.6,.9,3.4),Vector3(4.3,.7,3.9)],[.85,.75],c,10)
	# the mouth, still hot
	hewn(Vector3(1.66,.35,0),Vector3(.5,1.9,2.1),stone(.8),0.,Vector3.ZERO,.12)
	box(Vector3(1.80,.45,0),Vector3(.36,1.45,1.45),Color("1b1413"),0.,Vector3.ZERO,.06)
	for t in [[Vector3(2.0,.55,-.6),Vector3(2.0,.55,.6),Vector3(2.0,1.55,-.35)],[Vector3(2.0,.55,.6),Vector3(2.0,1.65,.40),Vector3(2.0,1.55,-.35)]]: glow(t[0],t[1],t[2],Vector3.RIGHT)
	for t in [[Vector3(2.0,.36,-.3),Vector3(2.0,.36,.3),Vector3(3.9,.33,.2)],[Vector3(2.0,.36,.3),Vector3(3.9,.33,.55),Vector3(3.9,.33,.2)]]: glow(t[0],t[1],t[2],Vector3.UP)
	box(Vector3(4.1,.25,.35),Vector3(1.0,.5,1.3),IRON,.1)
	glow(Vector3(3.75,.78,0),Vector3(3.75,.78,.75),Vector3(4.45,.78,.35),Vector3.UP)
	for z in [-2.1]:
		hoop(Vector3(2.4,1.35,z),Vector3.BACK,1.35,.30,.26,RUST,16)
		for i in 4: rod(Vector3(2.4,1.35,z)+Vector3(cos(i*PI/4.),sin(i*PI/4.),0)*1.2,Vector3(2.4,1.35,z)-Vector3(cos(i*PI/4.),sin(i*PI/4.),0)*1.2,.08,RUST,4)
		for i in 12: box(Vector3(2.4,1.35,z)+Vector3(cos(i*TAU/12.),sin(i*TAU/12.),0)*1.42-Vector3(0,.0,0),Vector3(.22,.22,.28),RUST,0.,Vector3(0,0,i*TAU/12.),.02)
	for i in 9: ball(Vector3(-3.2+rng.randf()*.9,.1,1.0+rng.randf()*1.6),Vector3(.5,.4,.45),Color("2a272b"),10,Vector3.ZERO,.15)

# ---------- grown and thrown up ----------
func bare_rock():
	for q in [[-4.9,.2,2.6],[4.5,0.,2.1],[-2.9,1.5,1.3],[-3.2,-1.6,1.4],[3.2,1.3,1.2],[2.9,-1.3,1.1],[-1.2,-1.0,1.5],[.9,.6,1.6],[-.6,1.6,1.1]]: rock(Vector3(q[0],-.05,q[1]),Vector3(q[2],.52,q[2]*.80),stone(.80),15,Vector3(rng.randf_range(-.12,.12),0,rng.randf_range(-.12,.12)),.13)
func stone_arch():
	var path=[Vector3(-5.6,-.8,.3),Vector3(-5.3,1.4,.2),Vector3(-5.0,3.4,0),Vector3(-4.2,5.2,-.1),Vector3(-2.2,6.4,.1),Vector3(.4,6.6,.3),Vector3(2.9,6.2,.2),Vector3(4.5,4.8,0),Vector3(4.9,3.0,-.1),Vector3(5.0,1.2,-.1),Vector3(5.4,-.8,0)]
	var radii=[3.3,2.2,1.55,1.75,1.45,1.15,1.35,1.70,1.35,1.75,2.9]
	rocky(path,radii,8)
	for i in 9:
		var a=rng.randf()*TAU
		rock(Vector3(cos(a)*4.6,.05,sin(a)*2.6),Vector3(.8,.6,.7)*rng.randf_range(.5,1.2),stone(rng.randf_range(.86,1.08)),11,Vector3.ZERO,.14)
# Layered rock along a path: the bands run level, whatever way the path goes.
func rocky(path:Array,radii:Array,n:int):
	to_rock=true
	var bands=[1.0,.80,1.12,.92,.72,1.18]
	var rings=[]
	for i in path.size():
		var axis:Vector3=((path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]) as Vector3).normalized()
		var x=axis.cross(Vector3.BACK if absf(axis.z)<.8 else Vector3.RIGHT).normalized()
		var z=x.cross(axis)
		var ring=[]
		for j in n: ring.append(path[i]+(x*cos(j*TAU/n)+z*sin(j*TAU/n))*radii[i]*rng.randf_range(.82,1.16))
		rings.append(ring)
	for i in path.size()-1: for j in n:
		var j2=(j+1)%n
		var mid=(path[i]+path[i+1])*.5
		for t in [[rings[i][j],rings[i][j2],rings[i+1][j]],[rings[i][j2],rings[i+1][j2],rings[i+1][j]]]:
			var out=(t[0]+t[1]+t[2])/3.-mid
			var shine=clampf(.90+.18*out.normalized().y-.10*out.normalized().x,.6,1.2)
			# the strata run level through the whole rock
			var level=((t[0]+t[1]+t[2])/3.).y
			var band:float=bands[posmod(int(floor(level*1.25+.35*sin(mid.x*.9))),6)]
			var inks=t.map(func(p): return stone(band*shine*(1.02+.05*sin(p.y*3.))))
			plain(t[0],t[1],t[2],out,inks[0],inks[1],inks[2])
	var cap=func(ring:Array,c:Vector3,out:Vector3):
		for j in n: plain(ring[j],ring[(j+1)%n],c,out,stone(1.),stone(1.),stone(1.1))
	cap.call(rings[-1],path[-1]+(path[-1]-path[-2])*.12,path[-1]-path[-2])
	to_rock=false
# Three stone mushrooms: the soft rock below is worn to a thin leg, the hard beds above lie on it as wide flat hats.
func hoodoos():
	for q in [[Vector3(0,0,-.4),7.9,.78,2.75],[Vector3(-.9,0,4.5),5.3,.62,2.15],[Vector3(.9,0,-4.9),3.5,.52,1.65]]:
		var p:Vector3=q[0]
		var h:float=q[1]
		var r:float=q[2]
		var w:float=q[3]
		var path=[]
		var radii=[]
		for i in 9:
			var t=i/8.
			path.append(p+Vector3(.16*sin(t*4.+h),-.5+t*(h+.5),.14*cos(t*5.+h)))
			radii.append(r*[2.25,1.45,1.05,.84,.76,.72,.80,1.02,1.5][i])
		rocky(path,radii,10)
		var top=p+Vector3(0,h,0)
		# beds: a dark soft one, a wide hard one that hangs over, another, and what is left of the last
		for b in [[-.02,.78,.20,.70],[.26,1.0,.26,1.10],[.58,.94,.17,.80],[.84,.80,.22,1.06],[1.12,.48,.18,.92]]:
			rock(top+Vector3(rng.randf_range(-.09,.09)*w,b[0]*(w/2.75)*1.15,rng.randf_range(-.07,.07)*w),Vector3(w*b[1],b[2]*(w/2.75)*1.35,w*b[1]*.88),stone(b[3]),26,Vector3(rng.randf_range(-.03,.03),rng.randf()*3.,rng.randf_range(-.03,.03)),.10)
	for i in 9:
		var a=rng.randf()*TAU
		rock(Vector3(cos(a)*2.4,-.05,sin(a)*5.4),Vector3(.42,.22,.36)*rng.randf_range(.5,1.1),stone(rng.randf_range(.86,1.06)),10,Vector3.ZERO,.14)
func bark_trunk(h:float,r:float,c:Color,top:float,spread:=1.):
	pole([Vector3(0,-.5,0),Vector3(0,.8,0),Vector3(.05,h*.55,0),Vector3(.1,h,.05)],[r*1.25,r,r*.86,r*top],c,13)
	for i in 9:
		var a=i*TAU/9.+rng.randf_range(-.15,.15)
		var v=Vector3(cos(a),0,sin(a))
		pole([v*r*.7+Vector3.UP*rng.randf_range(1.2,2.1),v*r*lerpf(1.12,1.35,spread)+Vector3.UP*.55,v*r*lerpf(1.25,rng.randf_range(1.9,2.5),spread)-Vector3.UP*.35],[r*.34,r*.27,r*.10],Shapes.shade(c,rng.randf_range(.85,1.08)),7)
func stump():
	var c=Color("6d5138")
	bark_trunk(4.2,2.5,c,.92,.12)
	var n=18
	for k in 6:
		var r0=2.32*(1.-k/6.)
		var r1=2.32*(1.-(k+1)/6.)
		for i in n:
			var a=Vector3(cos(i*TAU/n),0,sin(i*TAU/n))
			var b=Vector3(cos((i+1)*TAU/n),0,sin((i+1)*TAU/n))
			var o=Vector3(.1,4.24,.05)
			var ink=Color("c79b66") if k%2==0 else Color("a87b4c")
			quad(o+a*r0,o+b*r0,o+a*r1,o+b*r1,Vector3.UP,ink,Shapes.shade(ink,1.06))
	for i in 11:
		var a=i*TAU/11.
		var h=rng.randf_range(.3,1.7) if i<5 else rng.randf_range(.1,.4)
		var v=Vector3(cos(a),0,sin(a))
		var w=v.rotated(Vector3.UP,.5)
		for face in [-1.,1.]: s.flat(Vector3(.1,4.1,.05)+v*2.30,Vector3(.1,4.1,.05)+w*2.30,Vector3(.1,4.2+h,.05)+(v+w)*1.18,(v+w)*face,Shapes.shade(c,.8),Shapes.shade(c,.8),Color("c79b66"))
	# somebody lives in it
	box(Vector3(2.28,.25,.35),Vector3(.30,1.95,1.25),Color("4f3a28"),0.,Vector3(0,0,.05),.25)
	box(Vector3(2.38,.30,.35),Vector3(.26,1.70,.98),Color("9a5f34"),0.,Vector3(0,0,.05),.20)
	window(Vector3(2.12,3.0,-.65),Vector2(.6,.6),Vector3(1,0,-.25))
	window(Vector3(.75,2.4,2.18),Vector2(.6,.6),Vector3(.3,0,1))
	for q in [[2.0,1.2,-1.7],[.2,1.9,2.4],[-1.9,1.5,1.7],[1.3,3.2,1.9]]:
		ball(Vector3(q[0],q[1],q[2]),Vector3(.62,.16,.55),Color("c8793a"),12)
		ball(Vector3(q[0],q[1]-.12,q[2]),Vector3(.5,.10,.42),Color("ecd9ae"),10)
	for i in 14:
		var a=rng.randf()*TAU
		Models.lump(s,Vector3(cos(a)*2.3,rng.randf_range(.3,4.1),sin(a)*2.3),Vector3(.55,.35,.55),Color("5f8233"),rng,2,7)
	for i in 5: hewn(Vector3(3.0+i*.55,-.05,.4+.25*sin(i*2.)),Vector3(.48,.14,.7),stone(1.1),rng.randf())
func old_tree():
	var c=Color("5d4632")
	bark_trunk(8.0,1.9,c,.62)
	var tips=[]
	for i in 8:
		var a=i*TAU/8.+rng.randf_range(-.2,.2)
		var v=Vector3(cos(a),0,sin(a))
		var y=rng.randf_range(5.2,7.8)
		var tip=v*rng.randf_range(3.8,5.4)+Vector3.UP*(y+rng.randf_range(1.8,3.2))
		pole([v*.9+Vector3.UP*y,v*2.4+Vector3.UP*(y+.7),tip],[.75,.46,.18],Shapes.shade(c,rng.randf_range(.9,1.1)),7)
		tips.append(tip)
	tips.append(Vector3(.3,10.6,.2))
	# half of the crown is dead wood, the other half still green
	for i in tips.size():
		if i in [2,3]:
			for k in 4: rod(tips[i],tips[i]+Vector3(rng.randf_range(-1.4,1.4),rng.randf_range(.4,1.6),rng.randf_range(-1.4,1.4)),.05,Shapes.shade(c,1.1),4)
			continue
		for k in 3:
			var c0:Vector3=tips[i]+Vector3([0.,1.25,-1.1][k],[.35,-.35,-.25][k],[0.,.8,1.0][k]).rotated(Vector3.UP,i*1.7)
			var r=[1.75,1.30,1.25][k]*rng.randf_range(.92,1.1)
			Flora.pad(s,c0,Vector3(r,r*.70,r*1.04),clampf((c0.y-6.)/6.,0.,1.),Flora.leaves(k+i),.80,rng,{"sweep":Vector3(-.75,0,.55)})
	box(Vector3(1.75,1.2,.2),Vector3(.7,2.4,1.1),Color("221a14"),0.,Vector3(0,0,.05),.32)          # the hollow
	for t in [[Vector3(2.14,2.6,-.12),Vector3(2.14,2.6,.08),Vector3(2.14,2.78,-.02)],[Vector3(2.14,2.6,.34),Vector3(2.14,2.6,.54),Vector3(2.14,2.78,.44)]]: glow(t[0],t[1],t[2],Vector3.RIGHT)          # eyes in the dark
	for i in 16:
		var a=rng.randf()*TAU
		Models.lump(s,Vector3(cos(a)*2.2,rng.randf_range(0.,.7),sin(a)*2.2),Vector3(.75,.35,.75),Color("56782f"),rng,2,7)
	var q:Vector3=tips[0]
	for z in [-.35,.35]: rod(q*.72+Vector3(0,2.2,z),Vector3(q.x*.72,2.0,q.z*.72+z),.03,Color("a08a62"),3)
	box(Vector3(q.x*.72,1.92,q.z*.72),Vector3(.5,.10,1.1),WOOD)
func obsidian():
	for i in 13:
		var a=i*2.39996
		var d=sqrt(i/13.)*3.6
		var root=Vector3(cos(a)*d,-.6,sin(a)*d)
		var tall=lerpf(8.6,2.0,d/3.6)*rng.randf_range(.8,1.1)
		var lean=Vector3(cos(a),0,sin(a))*tall*rng.randf_range(.12,.30)
		var r=lerpf(1.15,.5,d/3.6)
		var tip=root+lean+Vector3.UP*tall
		var n=5
		var spin=rng.randf()*TAU
		for j in n:
			var v=Vector3(cos(spin+j*TAU/n),0,sin(spin+j*TAU/n))*r
			var w=Vector3(cos(spin+(j+1)*TAU/n),0,sin(spin+(j+1)*TAU/n))*r
			var mid=root+lean*.62+Vector3.UP*tall*.62
			var out=v+w
			var shine=clampf(.55-.45*out.normalized().x+.25*out.normalized().z,0.,1.)
			var dark=Color("17141b").lerp(Color("5d5470"),shine)
			quad(root+v,root+w,mid+v*.72,mid+w*.72,out,Shapes.shade(dark,.7),dark)
			s.flat(mid+v*.72,mid+w*.72,tip,out+Vector3.UP,dark,dark,dark.lerp(Color("b9a9cf"),.55))
			# heat shows along some edges near the ground
			if (i+j)%3==0:
				var e=v.normalized()*(r*1.02)
				var side=v.cross(Vector3.UP).normalized()*.11
				glow(root+e+Vector3.UP*.5-side,root+e+Vector3.UP*.5+side,root+e*.93+lean*.35+Vector3.UP*tall*.36,v)
	for i in 9:
		var a=i*TAU/9.+rng.randf_range(-.2,.2)
		var v=Vector3(cos(a),0,sin(a))
		crack(v*2.0+Vector3.UP*.06,v*rng.randf_range(2.0,3.4),rng.randf_range(.16,.28))
# A stone from the sky, lying on its side and split: the glow is inside. It came along +x: a furrow behind, the earth thrown up before it.
func meteor():
	var c=Color("453d44")
	ball(Vector3(-1.35,.85,0),Vector3(2.7,2.05,2.35),c,30,Vector3(.10,.0,.42),.07)
	ball(Vector3(2.75,.40,.35),Vector3(1.75,1.60,1.85),Shapes.shade(c,1.06),22,Vector3(-.25,0,-.62),.08)
	ball(Vector3(1.55,-.15,-2.1),Vector3(.95,.75,.85),c,14,Vector3(.3,0,.2),.10)
	# the two faces of the break
	for q in [[Vector3(.60,1.05,.10),Vector3(.70,.66,.28).normalized(),1.62],[Vector3(1.62,.62,.35),Vector3(-.62,.74,.24).normalized(),1.34]]:
		var x:Vector3=(q[1] as Vector3).cross(Vector3.BACK).normalized()
		var z:Vector3=x.cross(q[1])
		var ring=[]
		for i in 13: ring.append(q[0]+(x*cos(i*TAU/13.)*.82+z*sin(i*TAU/13.)*1.16)*q[2]*rng.randf_range(.80,1.10))
		for i in 13: glow(ring[i],ring[(i+1)%13],q[0]+q[1]*.10,q[1],rng.randf_range(.70,1.05))
	for i in 9:
		var a=i*TAU/9.
		var b=(i+1)*TAU/9.
		glow(Vector3(1.05+cos(a)*.85,-.02,.25+sin(a)*1.9),Vector3(1.05+cos(b)*.85,-.02,.25+sin(b)*1.9),Vector3(1.05,.04,.25),Vector3.UP,1.05)
	# cracks run from the break over the back of the greater half and die out
	for q in [[.10,.9],[-.55,.75],[.75,.8],[1.45,.5],[-1.30,.55]]:
		var last=null
		var wide=.17
		for k in 6:
			var u=k/5.*q[1]
			var b=q[0]*(1.-.35*u)+[0.,.16,-.12,.18,-.10,.12][k]
			# along the ellipsoid from its open end to the far one
			var v=Vector3(cos(u*2.5+.45),sin(u*2.5+.45)*cos(b),sin(u*2.5+.45)*sin(b))
			var at=Vector3(-1.35,.85,0)+Basis.from_euler(Vector3(.10,0,.42))*Vector3(v.x*2.86,v.y*2.14,v.z*2.50)
			if last!=null:
				var out=at-Vector3(-1.35,.85,0)
				var side=out.cross(at-last).normalized()
				var next=wide*(.62 if k<5 else 0.)
				glow(last-side*wide,last+side*wide,at-side*next,out,.8)
				if next>0.: glow(last+side*wide,at+side*next,at-side*next,out,.8)
				wide=next
			last=at
	# the wall of earth it has pushed up: highest in front, open where it came from
	for i in 20:
		var a=i*TAU/20.+rng.randf_range(-.08,.08)
		var ahead=.5+.5*cos(a)
		if ahead<.12: continue
		ahead*=lerpf(1.,.30,clampf(sin(a),0.,1.))          # low on the side one looks from
		var r=4.1+.5*ahead+rng.randf_range(-.2,.2)
		rock(Vector3(cos(a)*r,-.55,sin(a)*r*.92),Vector3(.95,.55+1.05*ahead,.80)*rng.randf_range(.85,1.15),stone(rng.randf_range(.78,1.)),12,Vector3(rng.randf_range(-.2,.2),0,-.25*cos(a)),.14)
		if ahead>.35: heap(Vector3(cos(a)*(r-1.0),-.45,sin(a)*(r-1.0)*.92),Vector3(1.0,.55*ahead+.1,.9),Shapes.shade(Models.of_ground("soil"),.72))
	for side in [-1.,1.]: for i in 5: rock(Vector3(-3.6-i*.72,-.45,side*(1.9-i*.10)),Vector3(.62,.62-i*.09,.42),stone(rng.randf_range(.75,.95)),10,Vector3(side*.3,0,0),.14)
	for i in 7:
		var a=rng.randf_range(-.8,.8)
		var r=rng.randf_range(5.0,5.8)
		rock(Vector3(cos(a)*r,-.35,sin(a)*r),Vector3(.30,.24,.26)*rng.randf_range(.6,1.3),stone(.85),9,Vector3.ZERO,.14)
func volcano():
	to_rock=true
	smooth=true
	var n=18
	var c=stone(.92)
	var prof=[[5.4,-.4],[4.3,1.0],[3.2,2.7],[2.3,4.3],[1.75,5.5],[1.45,5.3],[1.1,4.6]]
	var wild=[]
	for i in n: wild.append([rng.randf_range(-.07,.07),rng.randf_range(-.3,.35)])
	var at=func(i:int,k:int)->Vector3:
		var a=(i%n)*TAU/n
		var r=prof[k][0]*(1.+wild[i%n][0]+.09*sin(a*3.+1.)*(1.-k*.1)+.05*sin(a*7.+k))
		return Vector3(cos(a)*r,prof[k][1]+(wild[i%n][1] if k>2 else 0.),sin(a)*r)
	for i in n: for k in prof.size()-1:
		var out=(at.call(i,k)+at.call(i+1,k))*(1. if k<4 else -1.)
		out.y=absf(out.x)*.5+.5
		var ink=Shapes.shade(c,rng.randf_range(.78,1.08)*(1. if k<4 else .5))
		if k<4 and (i in [2,8,14]):
			var bed=func(kk:int,u:float): return (at.call(i,kk) as Vector3).lerp(at.call(i+1,kk),clampf(.5+u+.24*sin(kk*2.1+i),.04,.96))*1.012
			var w0=[.50,.34,.30,.20,.34][k]
			var w1=[.50,.34,.30,.20,.34][k+1]
			glow(bed.call(k,-w0),bed.call(k,w0),bed.call(k+1,-w1),out,.72+.08*k)
			glow(bed.call(k,w0),bed.call(k+1,w1),bed.call(k+1,-w1),out,.72+.08*k)
		quad(at.call(i,k),at.call(i+1,k),at.call(i,k+1),at.call(i+1,k+1),out,Shapes.shade(ink,.82),ink)
	for i in n: glow(Vector3(cos(i*TAU/n)*1.15,4.75,sin(i*TAU/n)*1.15),Vector3(cos((i+1)*TAU/n)*1.15,4.75,sin((i+1)*TAU/n)*1.15),Vector3(0,4.85,0),Vector3.UP,1.1)
	for i in 12:
		var a=i*TAU/12.+rng.randf_range(-.2,.2)
		if [2.5,8.5,14.5].any(func(q): return absf(angle_difference(a,q*TAU/18.))<.34): continue
		rock(Vector3(cos(a)*5.0,-.1,sin(a)*5.0),Vector3(1.0,.65,.8)*rng.randf_range(.6,1.2),stone(rng.randf_range(.75,1.0)),11,Vector3.ZERO,.15)
	# at the foot each stream spreads into a tongue with a cold crust along its edge and feeds the cracks of the ground
	for q in [[2.5,2.9],[8.5,2.2],[14.5,2.5]]:
		var a:float=q[0]*TAU/18.
		var v=Vector3(cos(a),0,sin(a))
		var side=v.cross(Vector3.UP)
		var line=[]
		for k in 8:
			var u=k/7.
			var w=[.62,.90,1.30,1.65,1.80,1.60,1.10,.35][k]*rng.randf_range(.88,1.1)
			line.append([v*(4.75+u*q[1])+side*.28*sin(u*5.+a)+Vector3.UP*lerpf(.52,.09,smoothstep(0.,.30,u)),w])
		for k in 7:
			var l0:Vector3=line[k][0]
			var l1:Vector3=line[k+1][0]
			for f in [[l0-side*line[k][1],l0+side*line[k][1],l1-side*line[k+1][1]],[l0+side*line[k][1],l1+side*line[k+1][1],l1-side*line[k+1][1]]]: glow(f[0],f[1],f[2],Vector3.UP,lerpf(.80,.55,k/7.))
			for e in [-1.,1.]: for g in 2:
				var o=l0.lerp(l1,g*.5)+side*e*(lerpf(line[k][1],line[k+1][1],g*.5)+.04)
				rock(o+Vector3.DOWN*.06,Vector3(.30,.17,.24)*rng.randf_range(.8,1.35),stone(rng.randf_range(.45,.62)),9,Vector3.ZERO,.16)
		# skins that have cooled float on it
		for k in 3: rock(line[2+k][0]+side*rng.randf_range(-.4,.4),Vector3(.28,.07,.20)*rng.randf_range(.8,1.3),stone(.5),9,Vector3.ZERO,.18)
		var end:Vector3=line[7][0]
		end.y=.07
		for k in 3: crack(end-v*.4,v.rotated(Vector3.UP,(k-1)*.75)*rng.randf_range(1.0,1.9),rng.randf_range(.12,.2),3)
