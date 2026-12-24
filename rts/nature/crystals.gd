extends RefCounted
# Ore as it grows: a prism with worn edges and an uneven point, a corner or two knocked off, daughters along its sides and small ones
# round the foot. Sizes, leans and places are those of deposit.gd and ore_forms.gd: the same stock, the same silhouette from afar.
# COLOR.r facet tone, COLOR.g 1 on a fresh break, .5 on a worn edge; UV.x metres to the facet edge, UV2.x height along the crystal, UV2.y number.
static func rnd(id:float,k:float)->float: return fposmod(sin(id*12.9898+k*78.233)*43758.5453,1.)

# One convex body out of planes given round its own axis. foot: where it stands, ref: [foot, up, height] for UV2.x.
static func cut(st:SurfaceTool,planes:Array,foot:Vector3,frame:Basis,up:Vector3,height:float,id:float):
	var typed:Array[Plane]=[]
	for q in planes: typed.append(q[0])
	var pts=[]
	for p in Geometry3D.compute_convex_mesh_points(typed):
		if not pts.any(func(o): return o.distance_squared_to(p)<4e-6): pts.append(p)
	if pts.size()<4: return
	for q in planes:
		var pl:Plane=q[0]
		if q[1]<0.: continue
		var face=pts.filter(func(p): return absf(pl.distance_to(p))<.002)
		if face.size()<3: continue
		var mid=Vector3.ZERO
		for p in face: mid+=p/face.size()
		var ax=(face[0]-mid).normalized()
		var ay=pl.normal.cross(ax)
		face.sort_custom(func(a,b): return atan2((a-mid).dot(ay),(a-mid).dot(ax))<atan2((b-mid).dot(ay),(b-mid).dot(ax)))
		var n=(frame*pl.normal).normalized()
		var at=face.map(func(p): return foot+frame*p)
		var h=face.map(func(p): return clampf(p.y/height,0.,1.))
		var c=foot+frame*mid
		var hc=clampf(mid.y/height,0.,1.)
		for i in at.size():
			var j=(i+1)%at.size()
			var e=(at[j]-at[i]).normalized()
			var d=((c-at[i])-e*(c-at[i]).dot(e)).length()
			for v in [[c,d,hc],[at[j],0.,h[j]],[at[i],0.,h[i]]]:
				st.set_normal(n)
				st.set_color(Color(q[1],q[2],0.))
				st.set_uv(Vector2(v[1],0.))
				st.set_uv2(Vector2(v[2],id))
				st.add_vertex(v[0])

static func prism(st,foot:Vector3,up:Vector3,r:float,height:float,spin:float,id:float,fine:bool):
	up=up.normalized()
	var x=up.cross(Vector3.FORWARD if absf(up.z)<.9 else Vector3.RIGHT).normalized()
	var frame=Basis(x,up,x.cross(up))
	var tones=[.10,.80,.34,1.,.22,.58]
	var turn=int(id*3.)
	var planes=[[Plane(Vector3.DOWN,.10),-1.,0.]]
	var side=[]
	for i in 6:
		# wide and narrow sides take turns, all lean in a little towards the point
		var a=spin+(i+.20*(rnd(id,i)-.5))*TAU/6.
		var far=r*(.80 if i%2 else .92)*(.92+.14*rnd(id,i+9.))
		var n=Vector3(cos(a),.05+.05*rnd(id,i+20.),sin(a)).normalized()
		side.append([n,far])
		planes.append([Plane(n,far),tones[(i+turn)%6]*.85,0.])
	if fine:
		for i in 6:          # worn edges
			var q=side[i]
			var w=side[(i+1)%6]
			var n=(q[0]+w[0]).normalized()
			var corner=(q[1]+w[1])*.5/maxf(.2,n.dot(q[0]))
			planes.append([Plane(n,corner-r*(.030+.045*rnd(id,i+31.))),.92,.5])
	var slant=id*2.3
	var peak=Vector3(cos(slant)*r*.26,height,sin(slant)*r*.26)
	for i in range(0,6,1 if fine else 2):              # the point: two or three of its faces large, the others slivers
		var a=spin+i*TAU/6.
		var steep=lerpf(.50,.95,rnd(id,i+40.))
		var n=Vector3(cos(a),steep,sin(a)).normalized()
		planes.append([Plane(n,n.dot(peak)+r*(.0 if i%2==turn%2 else .10*rnd(id,i+44.))),minf(1.,tones[(i+turn+2)%6]*.70+.28),0.])
	if fine:
		for k in 2:          # knocked off: a shoulder, and a bite out of an edge lower down
			if rnd(id,k+60.)<.30: continue
			var a=spin+(floorf(rnd(id,k+61.)*6.)+.5)*TAU/6.
			var level=height-r*(1.0+.5*rnd(id,k+63.)) if k==0 else height*(.35+.25*rnd(id,k+64.))
			var n=Vector3(cos(a),.75 if k==0 else .30,sin(a)).normalized()
			if k==0: planes.append([Plane(n,n.dot(Vector3(cos(a)*r*.86,level,sin(a)*r*.86))),.96,1.])
	cut(st,planes,foot,frame,up,height,id)

static func body(st,dir:Vector3,r:float,height:float,spin:float,id:float):
	var up=dir.normalized()
	prism(st,Vector3.ZERO,up,r,height,spin,id,true)
	var x=up.cross(Vector3.FORWARD).normalized()
	var z=x.cross(up)
	# daughters grow along the side of a large one, lower and nearly of its direction
	var many=2 if r>.42 else (1 if r>.24 else 0)
	for k in many:
		var a=spin+(k*2.+1.+rnd(id,70.+k))*TAU/5.
		var out=x*cos(a)+z*sin(a)
		prism(st,out*r*.62,up+out*(.10+.10*rnd(id,72.+k)),r*(.50+.14*rnd(id,74.+k)),height*(.42+.26*rnd(id,76.+k)),spin+.5+k,id+1.7+k,true)
	# a crust of small ones round the foot
	var small=2 if r<.24 else 5
	for k in small:
		var a=spin+(k+rnd(id,80.+k)*.7)*TAU/small
		var out=x*cos(a)+z*sin(a)
		var size=.055+.050*rnd(id,90.+k)
		prism(st,out*(r*.92+size*.4)+Vector3.UP*(-.02),Vector3.UP*.9+out*(.55+.7*rnd(id,96.+k)),size,size*(2.4+2.2*rnd(id,102.+k)),a,id+5.+k*.7,false)
