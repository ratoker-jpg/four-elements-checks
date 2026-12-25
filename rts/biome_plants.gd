extends RefCounted
# Plants of the other countries, cut the same way as shapes.gd: flat facets, a lighter edge, a darker foot.

# The same mesh with other colours: `into` stands where `from` was, light and shade stay.
static func toned(mesh:ArrayMesh,from:Color,into:Color)->ArrayMesh:
	return each(mesh,func(_p,_n,c):
		# bark and flowers keep their own colour when the leaf is what changes
		var near=1.-smoothstep(.16,.34,hue_gap(c,from))
		return c.lerp(Color(c.r*into.r/from.r,c.g*into.g/from.g,c.b*into.b/from.b),near))
static func hue_gap(a:Color,b:Color)->float:
	var x=Vector3(a.r,a.g,a.b).normalized()
	return x.distance_to(Vector3(b.r,b.g,b.b).normalized())
static func each(mesh:ArrayMesh,ink:Callable)->ArrayMesh:
	var a=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var c:PackedColorArray=a[Mesh.ARRAY_COLOR]
	for i in p.size(): c[i]=ink.call(p[i],n[i],c[i])
	a[Mesh.ARRAY_COLOR]=c
	var out=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return out

# Snow lies on whatever looks up. leaf: colour of the needles below it.
static func snowed(mesh:ArrayMesh,much:float,leaf=null)->ArrayMesh:
	var white=Color("e3ebf3")
	return each(mesh,func(p,n,c):
		var light=c.get_luminance()
		var low=c
		if leaf!=null and c.g>c.b*1.15: low=c.lerp(Shapes.shade(leaf,light/maxf(.05,leaf.get_luminance())),.75)
		var lies=smoothstep(.22,.52,n.y+.10*sin(p.x*7.+p.z*5.))*much
		# facets keep a part of their own light, so the shape is still read under the snow
		return low.lerp(Shapes.shade(white,clampf(.74+light*.5,.72,1.)),lies))

# 0 slender, 2 leaning pair, 3 broad, 5 tall
static func palm(k:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=300+k*19
	var st=Shapes.begin()
	var bark=Color("8d6a45")
	var green=Color("6f8a34").lerp(Color("86963a"),[.0,0.,.6,.3,0.,.8][k])
	var trunks=[[5.2,.9,0.]] if k!=2 else [[4.7,1.5,.4],[3.5,1.3,3.3]]
	if k==3: trunks=[[3.9,.4,1.]]
	if k==5: trunks=[[6.3,1.3,2.2]]
	for t in trunks:
		var tall:float=t[0]
		var way=Vector3(cos(t[2]),0,sin(t[2]))*t[1]
		var at=Vector3(0,-.12,0)
		var parts=6
		for i in parts:
			var q=(i+1.)/parts
			var to=way*q*q+Vector3.UP*tall*q
			Shapes.stem(st,at,to,lerpf(.30,.17,float(i)/parts)*(1.12 if i==0 else 1.),lerpf(.25,.13,q),Shapes.shade(bark,1.06 if i%2 else .92),rng,6)
			at=to
		var blades=9 if k!=3 else 11
		var long=[2.3,0.,2.,2.5,0.,2.1][k]
		for i in blades:
			var a=(i+rng.randf_range(-.2,.2))*TAU/blades
			frond(st,at,Vector3(cos(a),0,sin(a)),long*rng.randf_range(.88,1.1),[.62,.30,.48][i%3],Shapes.shade(green,rng.randf_range(.88,1.12)))
		for i in 4:
			var a=i*TAU/4+.4
			Shapes.blob(st,Shapes.at(at+Vector3(cos(a)*.2,-.17,sin(a)*.2)),Vector3(.13,.15,.13),8,.05,Color("7a5230"),rng,{})
	return st.commit()
# A leaf folded along its spine: up, over and down.
static func frond(st,root:Vector3,out:Vector3,long:float,lift:float,col:Color):
	var side=Vector3(-out.z,0,out.x)
	var spine=[]
	for i in 5:
		var t=i/4.
		spine.append(root+out*long*t*(1.-.12*t)+Vector3.UP*(lift*sin(t*PI*.75)*1.35-1.15*t*t*long*.42))
	var wide=[.10,.40,.46,.32,.02]
	for i in 4:
		for s in [-1.,1.]:
			var a=spine[i]
			var b=spine[i+1]
			var a2=a+side*s*wide[i]+Vector3.DOWN*wide[i]*.55
			var b2=b+side*s*wide[i+1]+Vector3.DOWN*wide[i+1]*.55
			# torn edge: every piece ends in its own tooth
			var tooth=b2+out*.14+side*s*.05
			var k=lerpf(.80,1.16,i/3.)*(1.04 if s>0. else .90)
			var up=Vector3.UP+side*s*.6
			for face in [up,-up]:
				var d=1. if face==up else .58
				Shapes.tri(st,a,b,a2,face,Shapes.shade(col,k*d*1.06),Shapes.shade(col,k*d*1.12),Shapes.shade(col,k*d*.86))
				Shapes.tri(st,b,tooth,a2,face,Shapes.shade(col,k*d*1.1),Shapes.shade(col,k*d*1.22),Shapes.shade(col,k*d*.86))

# 1 and 4 with arms, 7 a barrel with a pup
static func cactus(k:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=510+k*7
	var st=Shapes.begin()
	var green=Color("6c8a4a").lerp(Color("5f8455"),.3 if k==1 else .8)
	if k==7:
		barrel(st,Vector3.ZERO,.72,1.15,green,rng)
		barrel(st,Vector3(.85,0,.35),.42,.62,green,rng)
		return st.commit()
	var tall=3.9 if k==1 else 2.9
	column(st,Vector3(0,-.1,0),Vector3(0,tall,0),.36,green,rng)
	for q in ([[0.,1.5,1.35,.26],[2.9,1.95,1.1,.23]] if k==1 else [[1.2,1.05,1.05,.23]]):
		var out=Vector3(cos(q[0]),0,sin(q[0]))
		var elbow=out*.92+Vector3.UP*(q[1]+.12)
		column(st,out*.2+Vector3.UP*q[1],elbow,q[3],green,rng,false)
		column(st,elbow+Vector3.DOWN*.12,elbow+Vector3.UP*q[2],q[3],green,rng)
	return st.commit()
static func column(st,a:Vector3,b:Vector3,r:float,col:Color,rng,cap:=true):
	var axis=(b-a).normalized()
	var x=axis.cross(Vector3.FORWARD if absf(axis.z)<.8 else Vector3.RIGHT).normalized()
	var z=x.cross(axis)
	var n=8
	for i in n:
		var ribs=[]
		for j in 3:
			var t=(i+j*.5)*TAU/n
			ribs.append((x*cos(t)+z*sin(t))*r*(1. if j!=1 else .80))
		for j in 2:
			var c=Shapes.shade(col,(1.10 if j==0 else .90)*rng.randf_range(.97,1.03))
			Shapes.quad(st,b+ribs[j]*.94,b+ribs[j+1]*.94,a+ribs[j+1],a+ribs[j],ribs[j]+ribs[j+1],c,Shapes.shade(c,.74))
			if cap: Shapes.tri(st,b+axis*r*.55,b+ribs[j]*.94,b+ribs[j+1]*.94,axis+ribs[j]*.5,Shapes.shade(col,1.3),c,c)
static func barrel(st,p:Vector3,r:float,h:float,col:Color,rng):
	var n=9
	var rows=[[0.,.82],[.38,1.05],[.75,.86],[1.,.36]]
	for i in n:
		for j in 2:
			var a0=(i+j*.5)*TAU/n
			var a1=(i+j*.5+.5)*TAU/n
			var k0=1. if j==0 else .84
			var k1=.84 if j==0 else 1.
			for m in 3:
				var at=func(a,k,q): return p+Vector3(cos(a)*r*k*q[1],h*q[0]-.08,sin(a)*r*k*q[1])
				var c=Shapes.shade(col,(1.1 if j==0 else .88)*rng.randf_range(.97,1.03)*lerpf(.78,1.16,m/2.))
				var out=Vector3(cos(a0),.3+m*.4,sin(a0))
				Shapes.quad(st,at.call(a0,k0,rows[m+1]),at.call(a1,k1,rows[m+1]),at.call(a1,k1,rows[m]),at.call(a0,k0,rows[m]),out,c,Shapes.shade(c,.86))
			Shapes.tri(st,p+Vector3.UP*h*1.0,p+Vector3(cos(a0)*r*.36*k0,h-.08,sin(a0)*r*.36*k0),p+Vector3(cos(a1)*r*.36*k1,h-.08,sin(a1)*r*.36*k1),Vector3.UP,Color("e0c46a"),Shapes.shade(col,1.15),Shapes.shade(col,1.15))
static func agave(k:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=77+k
	var st=Shapes.begin()
	var col=Color("7f9a6a").lerp(Color("9a9a58"),.5 if k==9 else 0.)
	for ring in 2:
		var n=8-ring*3
		for i in n:
			var a=(i+ring*.5+rng.randf_range(-.12,.12))*TAU/n
			var out=Vector3(cos(a),0,sin(a))
			var side=Vector3(-out.z,0,out.x)*.15
			var knee=out*(.48-.2*ring)+Vector3.UP*(.26+.28*ring)
			var tip=out*(1.-.45*ring)*rng.randf_range(.9,1.15)+Vector3.UP*(.40+.52*ring)
			for s in [1.,-1.]:
				var face=(Vector3.UP-out*.4)*s
				var c=Shapes.shade(col,rng.randf_range(.9,1.1)*(1. if s>0. else .6))
				Shapes.quad(st,knee-side,knee+side,side*.7+out*.05,-side*.7+out*.05,face,c,Shapes.shade(c,.6))
				Shapes.tri(st,knee-side,knee+side,tip,face,c,c,Shapes.shade(c,1.3))
	return st.commit()

# Burnt trees: a pole with broken limbs (0..5), a forked trunk (6..9). A little ember in a few of the cracks.
static func snag(k:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=640+k*23
	var st=Shapes.begin()
	var coal=Color("3a3334").lerp(Color("4d4340"),(k%3)*.35)
	var tall=[5.4,3.2,6.6,5.8,3.9,6.1,4.2,3.6,4.8,3.9][k]
	var lean=Vector3(rng.randf_range(-.35,.35),0,rng.randf_range(-.35,.35))
	for i in 5:
		var a=i*TAU/5+rng.randf()*.4
		Shapes.stem(st,Vector3(cos(a),-.04,sin(a))*rng.randf_range(.55,.8),Vector3(0,.55,0),.07,.15,coal,rng,4)
	if k>=6:
		var split=lean*.3+Vector3.UP*tall*.34
		Shapes.stem(st,Vector3(0,-.12,0),split,.40,.28,coal,rng,7)
		for i in 3:
			var a=i*TAU/3+k
			var tip=split+Vector3(cos(a),0,sin(a))*rng.randf_range(.9,1.5)+Vector3.UP*tall*rng.randf_range(.42,.66)
			var elbow=split.lerp(tip,.5)+Vector3(cos(a),-.4,sin(a))*.28
			Shapes.stem(st,split+Vector3.DOWN*.1,elbow,.20,.13,coal,rng,5)
			Shapes.stem(st,elbow,tip,.13,.02,coal,rng,5)
			Shapes.stem(st,elbow,elbow+Vector3(cos(a+1.2)*.7,.6,sin(a+1.2)*.7),.08,.015,coal,rng,4)
	else:
		var top=lean+Vector3.UP*tall
		Shapes.stem(st,Vector3(0,-.12,0),top*.5,.17+.028*tall,.19,coal,rng,7)
		Shapes.stem(st,top*.5,top,.19,.05,coal,rng,6)
		var n=int(tall*1.9)
		for i in n:
			var q=lerpf(.26,.93,float(i)/n)
			var a=i*2.4+rng.randf_range(-.3,.3)
			var long=lerpf(1.25,.35,q)*rng.randf_range(.65,1.15)
			var root=lean*q+Vector3.UP*tall*q
			Shapes.stem(st,root,root+Vector3(cos(a)*long,-long*rng.randf_range(.05,.42),sin(a)*long),.075,.02,Shapes.shade(coal,1.12),rng,4)
	return st.commit()
