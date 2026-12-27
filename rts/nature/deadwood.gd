extends RefCounted
# Dry wood beside the new land (brief 106): trunks that twist, bark in long plates, broken limbs, roots that hold the ground.
# The same height and reach as the plain ones of rts/flora/flora.gd: they stand, burn and fall by the same numbers.
# UV2.x .25: bark, its grain runs along UV.y (rts/flora/flora.gdshader).
const Sheaf=preload("res://rts/flora/sheaf.gd")
const BARK=.25
static func dice(k:int)->RandomNumberGenerator:
	var rng=RandomNumberGenerator.new()
	rng.seed=10640+k*37
	return rng
# A round limb through the points. ridge: how deep the bark is folded, broken: ends in splinters.
static func limb(s:Sheaf,path:Array,radii:Array,n:int,col:Color,rng,till:=2,ridge:=.10,broken:=false,low:=1.):
	var spin=rng.randf()*TAU
	var rows=[]
	var gone=0.
	var x=Vector3.ZERO
	for i in path.size():
		var axis=(path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		if i==0: x=axis.cross(Vector3.FORWARD if absf(axis.z)<.8 else Vector3.RIGHT).normalized()
		else:
			x=(x-axis*x.dot(axis)).normalized()
			gone+=path[i].distance_to(path[i-1])
		var z=x.cross(axis)
		var row=[]
		for j in n+1:
			var a=spin+j*TAU/n+gone*.35
			var fold=1.+ridge*(1. if (j%n)%2 else -1.)*(.6+.4*sin(j%n*2.7+i))
			var out=x*cos(a)+z*sin(a)
			var p=path[i]+out*radii[i]*fold
			if broken and i==path.size()-1: p+=axis*radii[i]*(1.6 if (j%n)%2 else -.3)*rng.randf_range(.6,1.2)
			# valleys of the bark are dark, its backs are bleached; the foot is damp
			var k=(1.16 if (j%n)%2 else .78)*lerpf(low,1.,clampf(p.y/1.2,0.,1.))
			row.append(s.dot(p,out,Shapes.shade(col,k),Vector2(float(j)/n*maxf(.6,radii[0]*5.),gone)+Vector2(.3,.2),Vector2(BARK,0.)))
		rows.append(row)
	for i in path.size()-1:
		for j in n:
			var out:Vector3=s.normals[rows[i][j]]+s.normals[rows[i][j+1]]
			s.face(rows[i][j],rows[i][j+1],rows[i+1][j],out,till)
			s.face(rows[i][j+1],rows[i+1][j+1],rows[i+1][j],out,till)
	if broken:          # pale heart in the break
		var c=s.dot(path[-1]-(path[-1]-path[-2]).normalized()*radii[-1]*.4,(path[-1]-path[-2]).normalized(),Color("b08a5c"),Vector2(.3,.2),Vector2(BARK,0.))
		for j in n: s.face(rows[-1][j],rows[-1][j+1],c,path[-1]-path[-2],mini(till,1))
static func bent(a:Vector3,b:Vector3,n:int,wild:float,rng)->Array:
	var out=[]
	for i in n+1:
		var t=float(i)/n
		var off=Vector3(rng.randfn(),rng.randfn()*.5,rng.randfn())*wild*sin(t*PI)
		out.append(a.lerp(b,t)+off)
	return out
static func roots(s:Sheaf,many:int,reach:float,thick:float,col:Color,rng):
	var spin=rng.randf()*TAU
	for i in many:
		var a=spin+(i+rng.randf_range(-.25,.25))*TAU/many
		var v=Vector3(cos(a),0,sin(a))
		var side=Vector3(-v.z,0,v.x)*rng.randf_range(-.25,.25)*reach
		var r=reach*rng.randf_range(.75,1.25)
		limb(s,[Vector3.UP*thick*3.4+v*thick*.4,v*r*.30+Vector3.UP*thick*1.25,v*r*.66+side*.6+Vector3.UP*thick*.35,v*r+side+Vector3.DOWN*.10],[thick*.95,thick*.80,thick*.52,thick*.18],6,col,rng,1,.10,false,.78)
static var land="green"
static func bark()->Color: return Color({"snow":"84746a","ash":"3a302c"}.get(land,"9a7d67"))
static func tree()->Sheaf:
	var rng=dice(1)
	var s=Sheaf.new()
	var col=bark()
	var fork=Vector3(.10,1.75,0)
	limb(s,[Vector3.DOWN*.12,Vector3(-.03,.28,.02),Vector3(-.09,.72,.04),Vector3(-.02,1.22,-.03),fork],[.58,.42,.33,.29,.31],10,col,rng,2,.13,false,.66)
	roots(s,6,1.12,.20,col,rng)
	# five great limbs as before, two of them broken off
	for q in [[1.05,3.5,.2,.21,0],[-1.1,3.2,-.1,.22,1],[.15,4.2,-.35,.24,0],[.25,3.0,1.0,.15,0],[-.35,2.9,-1.0,.15,1]]:
		var tip=Vector3(q[0],q[1],q[2])
		if q[4]: tip=fork.lerp(tip,.80)
		var elbow=fork.lerp(tip,.45)+Vector3(q[0]*.24,-.16,q[2]*.24)
		var line=[fork+Vector3.DOWN*.22,fork.lerp(elbow,.55)+Vector3(0,.05,0),elbow,elbow.lerp(tip,.5)+Vector3(rng.randfn(),rng.randfn(),rng.randfn())*.07,tip]
		var r=q[3]
		limb(s,line,[r*1.05,r*.86,r*.68,r*.46,r*(.36 if q[4] else .10)],7,col,rng,2,.12,q[4]==1)
		for w in ([[.30,1.2,.62],[.62,-1.0,.50],[.80,.5,.34]] if not q[4] else [[.40,-1.1,.55]]):
			var from=elbow.lerp(tip,w[0])
			var out=((tip-elbow).normalized()*.75).rotated(Vector3.UP,w[1])*w[2]*1.25
			limb(s,[from,from+out*.45+Vector3.UP*.07,from+out*.80+Vector3.UP*.22,from+out+Vector3.UP*.46],[r*.40,r*.30,r*.18,.012],5,col,rng,1 if w[0]<.7 else 0,.08)
	return s
static func stump()->Sheaf:
	var rng=dice(2)
	var s=Sheaf.new()
	var col=bark()
	limb(s,[Vector3.DOWN*.12,Vector3.UP*.12,Vector3.UP*.30,Vector3(.02,.42,0)],[.52,.42,.37,.36],10,col,rng,2,.10,false,.72)
	roots(s,6,.95,.17,col,rng)
	# rings of the years
	var pale=Color("c39a63")
	for ring in 3:
		var a0=[0.,.13,.25][ring]
		var a1=[.13,.25,.355][ring]
		for i in 10:
			var a=i*TAU/10
			var b=(i+1)*TAU/10
			var c0=Shapes.shade(pale,[1.06,.90,1.0][ring])
			var c1=Shapes.shade(pale,[.86,1.02,.66][ring])
			var y=.435
			if ring: s.flat(Vector3(cos(a)*a0+.02,y,sin(a)*a0),Vector3(cos(b)*a0+.02,y,sin(b)*a0),Vector3(cos(a)*a1+.02,y,sin(a)*a1),Vector3.UP,c0,c0,c1,2)
			s.flat(Vector3(cos(b)*a0+.02,y,sin(b)*a0),Vector3(cos(b)*a1+.02,y,sin(b)*a1),Vector3(cos(a)*a1+.02,y,sin(a)*a1),Vector3.UP,c0,c1,c1,2)
	return s
static var made={}
# high: how tall the one it stands for was; it burns, falls and hides by that.
static func model(kind:String,country:="green",high:=0.)->ArrayMesh:
	var key=country+kind
	if not made.has(key):
		land=country
		var s=tree() if kind=="dead" else stump()
		var top=0.
		for p in s.points: top=maxf(top,p.y)
		if high>0.: s.shrink(high/top)
		if country!="green":          # snow lies on what looks up; the burnt ones are grey with ash there and black below
			var lies=Color("e6edf4") if country=="snow" else Color("8c8079")
			for i in s.points.size():
				var c:Color=s.colors[i]
				if country=="ash" and c.r>.5: c=Color("6a3b26")
				s.colors[i]=c.lerp(Shapes.shade(lies,clampf(.80+c.get_luminance()*.4,.7,1.)),smoothstep(.46,.78,s.normals[i].y)*(.96 if country=="snow" else .60))
		made[key]=s.mesh()
	return made[key]
