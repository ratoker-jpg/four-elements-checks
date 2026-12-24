class_name Druse
# A single mesh: hexagonal crystals fanning out of one rock bed. Origin on the floor, radius about 1.35.
# Every facet is a fan around its centre, UV.x holds the distance to the facet edge.
static var shared:ArrayMesh

static func facet(st,pts,tone,hs,id,rock=0.):
	var mid=Vector3.ZERO
	var mh=0.
	for i in pts.size():
		mid+=pts[i]/pts.size()
		mh+=hs[i]/pts.size()
	var n=(pts[1]-pts[0]).cross(pts[2]-pts[0]).normalized()
	for i in pts.size():
		var a=pts[i]
		var b=pts[(i+1)%pts.size()]
		var e=(b-a).normalized()
		var d=((mid-a)-e*(mid-a).dot(e)).length()
		var ha=hs[i]
		var hb=hs[(i+1)%pts.size()]
		for q in [[mid,d,mh],[b,0.,hb],[a,0.,ha]]:
			st.set_normal(-n if rock<0. else n)
			st.set_color(Color(tone,absf(rock),0.))
			st.set_uv(Vector2(q[1],0.))
			st.set_uv2(Vector2(q[2],id))
			st.add_vertex(q[0])

static func crystal(st,foot,dir,r,height,spin,id):
	var up=dir.normalized()
	var x=up.cross(Vector3.FORWARD if absf(up.z)<.9 else Vector3.RIGHT).normalized()
	var z=x.cross(up)
	var low=[]
	var top=[]
	var tones=[.15,.78,.42,.98,.30,.62]
	for i in 6:
		var a=spin+i*TAU/6.
		# not a perfect prism: alternating wide and narrow sides, a waist at the foot
		var k=1.+(.10 if i%2 else -.07)
		var side=(x*cos(a)+z*sin(a))*r*k
		low.append(foot+side*.80)
		top.append(foot+side+up*(height-r*(1.02+.28*cos(a+id))))
	var tip=foot+up*height+(x*cos(id*2.1)+z*sin(id*2.1))*r*.16
	for i in 6:
		var j=(i+1)%6
		var h0=(top[i]-foot).dot(up)/height
		var h1=(top[j]-foot).dot(up)/height
		facet(st,[low[i],top[i],top[j],low[j]],tones[(i+int(id))%6]*.80,[0.,h0,h1,0.],id)
		facet(st,[top[i],tip,top[j]],minf(1.,tones[(i+int(id)+2)%6]*.6+.42),[h0,1.,h1],id)

static func mesh()->ArrayMesh:
	if shared: return shared
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# bed: two uneven rings and a raised middle
	var rings=[]
	for q in [[1.42,0.,.07],[1.12,.17,.08],[.6,.34,.05]]:
		var ring=[]
		for i in 14:
			var a=i*TAU/14.
			ring.append(Vector3(cos(a),0,sin(a))*q[0]*(1.+q[2]*sin(i*4.7+q[0]*9.))+Vector3.UP*(q[1]*(1.+.28*sin(i*2.9+q[0]*5.)) if q[1]>0. else 0.))
		rings.append(ring)
	var fade=[1.,.55,.12]
	for k in 2:
		for i in 14:
			var j=(i+1)%14
			facet(st,[rings[k][i],rings[k+1][i],rings[k+1][j],rings[k][j]],fposmod(i*.37+k*.21,1.),[fade[k],fade[k+1],fade[k+1],fade[k]],0.,1.)
	for i in 14:
		facet(st,[rings[2][i],Vector3(0,.42,0),rings[2][(i+1)%14]],fposmod(i*.43,1.),[.12,0.,.12],0.,1.)
	# main crystal, a fan of middle ones, then small ones at the foot
	crystal(st,Vector3(0,.12,0),Vector3(.03,1,.02),.40,1.90,.2,0.)
	for q in [[0.35,.50,.265,1.42,.36],[1.50,.46,.225,1.10,.50],[2.62,.50,.275,1.36,.40],[3.78,.47,.225,1.02,.54],[4.75,.50,.255,1.28,.42],[5.65,.45,.20,.96,.56]]:
		var out=Vector3(cos(q[0]),0,sin(q[0]))
		crystal(st,out*(q[1]-.10)+Vector3.UP*.10,Vector3.UP+out*q[4],q[2],q[3],q[0]*1.7,q[0]*3.)
	for i in 13:
		var a=.1+i*TAU/13.+.16*sin(i*3.)
		var out=Vector3(cos(a),0,sin(a))
		crystal(st,out*(.72+.19*sin(i*5.))+Vector3.UP*.06,Vector3.UP+out*(.62+.2*sin(i*2.)),.145+.04*sin(i*4.),.56+.17*sin(i*7.),a,i+11.)
	shared=st.commit()
	return shared
