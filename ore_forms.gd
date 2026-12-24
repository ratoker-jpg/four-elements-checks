class_name OreForms
# Shapes of the ore classes, in units of a third of the diameter (the rock reaches about 1.6).
# A crystal: x, z, radius, height, lean x, lean z. Largest first: the last one is mined first.
const VARIANTS={"tiny":3,"small":3,"medium":3,"large":2,"huge":2,"endless":1}

static func gems(klass:String,v:int)->Array:
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(klass)%9973+v*101
	var out=[]
	match klass:
		"tiny":
			out=[[[-.12,0,.50,2.25,-.12,.05],[.52,.22,.34,1.35,.42,.2]],
				[[.15,-.05,.46,1.9,.22,-.05],[-.45,.10,.36,1.5,-.45,.1],[.2,.58,.25,.95,.15,.5]],
				[[0,.05,.58,1.75,.28,.1],[-.58,.2,.30,1.2,-.4,.25],[.55,.42,.22,.85,.5,.4]]][v]
		"small":
			out=[[[-.05,0,.54,2.45,-.08,0],[.62,.12,.36,1.6,.5,.1],[-.55,.38,.30,1.25,-.45,.4],[.22,.68,.24,.95,.2,.6]],
				[[-.42,0,.46,1.95,-.34,.0],[.40,-.05,.44,2.1,.3,-.05],[.0,.52,.32,1.35,.0,.5],[-.75,.48,.22,.85,-.6,.45],[.82,.40,.22,.9,.65,.4]],
				[[.1,-.1,.50,1.7,.5,-.1],[-.40,.05,.42,2.2,-.12,0],[.35,.55,.28,1.15,.4,.5],[-.45,.62,.24,.95,-.4,.6]]][v]
		"large":
			if v==0:     # two peaks
				out=[[-.40,-.10,.42,2.70,-.10,-.04],[.46,.02,.37,2.15,.20,.02]]
				ring(out,rng,7,.80,.26,1.35,.40)
				ring(out,rng,5,1.10,.16,.75,.75)
			else:        # a long crest
				for q in [[0.,2.6],[.46,2.15],[-.46,2.25],[.90,1.45],[-.90,1.35]]: out.append([q[0],-.12+.10*sin(q[0]*5.),.20+.085*q[1],q[1],q[0]*.42,-.04])
				for q in [[-.66,1.05],[-.22,1.3],[.26,1.2],[.70,.95],[.02,.7]]: out.append([q[0],.50+.12*cos(q[0]*4.),.14+.08*q[1],q[1],q[0]*.4,.48])
		"huge":
			if v==0:     # three druses grown together
				for c in [[-.10,-.42,2.75,.40],[-.66,.36,1.85,.31],[.66,.22,2.15,.34]]:
					out.append([c[0],c[1],c[3],c[2],c[0]*.18,c[1]*.12])
					for i in 4:
						var a=i*TAU/4.+c[0]*3.+rng.randf_range(-.2,.2)
						out.append([c[0]+cos(a)*c[3]*1.12,c[1]+sin(a)*c[3]*1.12,c[3]*rng.randf_range(.46,.62),c[2]*rng.randf_range(.38,.58),cos(a)*.42,sin(a)*.42])
				out.append([.02,.80,.16,.8,.0,.6])
			else:        # a crown
				out=[[0,-.04,.46,2.7,.06,-.02]]
				ring(out,rng,6,.62,.28,1.85,.26)
				ring(out,rng,9,1.02,.17,1.0,.60)
		"endless":       # the accepted one with a wider skirt
			out=preload("res://deposit.gd").SETS[0].duplicate(true)
			for i in out.size(): out[i][3]*=1.10 if i==0 else .86
			for q in [[-.62,.62,.21,1.0,-.45,.45],[.30,.88,.20,.9,.15,.5],[.95,-.05,.22,1.05,.6,0.],[-.92,.20,.20,.95,-.6,.15]]: out.append(q)
	out.sort_custom(func(a,b): return a[3]>b[3])
	for q in out:
		# crystals behind stand closer to upright: the rock is taller there
		if .5-.6*sin(atan2(q[1],q[0])+.5)>.15 and Vector2(q[0],q[1]).length()>.4:
			q[0]*=.86
			q[1]*=.86
			q[4]*=.5
			q[5]*=.5
	return out
static func ring(out,rng,n,r,thick,tall,lean):
	var turn=rng.randf()*TAU
	for i in n:
		var a=turn+(i+rng.randf_range(-.18,.18))*TAU/n
		var k=rng.randf_range(.82,1.18)
		out.append([cos(a)*r*rng.randf_range(.92,1.06),sin(a)*r*.94,thick*(.6+.4*k),tall*k,cos(a)*lean,sin(a)*lean])

# Rock: rings of [stones, radius, width, height in front, height behind]. Bigger deposits have more stones, not only bigger ones.
const BEDS={
	"small":[[6,1.16,.80,.22,.62]],
	"large":[[13,1.22,.56,.26,.78],[12,1.52,.40,.16,.36]],
	"huge":[[15,1.22,.48,.24,.74],[17,1.46,.38,.18,.50],[12,1.66,.26,.10,.20]],
	"endless":[[14,1.22,.58,.28,1.05],[14,1.54,.38,.16,.40]]}
static func bed(klass:String,v:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(klass)%7919+v*57
	var st=Shapes.begin()
	var dark=Color("4d4951")
	var grey=Color("5f5857")
	var moss=Shapes.ink("moss",Color("5f7330"))
	# every stone knows when and how deep it goes, see bed.gdshader
	var fate=func(height:float,out:Vector3):
		st.set_uv(Vector2(rng.randf_range(0.,.46),height+.5))
		st.set_uv2(Vector2(out.x,out.z)*rng.randf_range(-.12,.05))
	if klass=="tiny":
		for q in [[[-.85,-.35,1.15,.62],[.62,-.62,.85,.45]],[[.82,-.30,1.1,.7],[-.72,-.55,.8,.42],[-.6,.75,.55,.3]],[[-.2,-.95,1.3,.6],[.95,.0,.7,.4]]][v]:
			fate.call(q[3],Vector3(q[0],0,q[1]))
			Shapes.block(st,Shapes.at(Vector3(q[0],-.12,q[1]),rng.randf()*TAU,Vector3(0,0,rng.randf_range(-.12,.12))),Vector3(q[2],q[3]+.15,q[2]*.8),.18,dark.lerp(grey,rng.randf()),rng,{"low":0.,"dark":.55,"edge":.05,"gain":1.2,"spread":.13})
		return st.commit()
	# floor of the nest
	var wide=.62 if klass=="small" else .72
	var n=5 if klass=="small" else 9
	for i in n:
		var a=i*TAU/(n-1)
		var p=Vector3(cos(a),0,sin(a))*(wide if i<n-1 else 0.)
		fate.call(.4,p)
		Shapes.block(st,Shapes.at(p+Vector3.DOWN*.12,rng.randf()*TAU,Vector3(rng.randf_range(-.1,.1),0,rng.randf_range(-.1,.1))),Vector3(1.,.28+.1*rng.randf(),1.),.1,Shapes.shade(dark,.72),rng,{"dark":.6,"edge":.03})
	for q in BEDS[klass]:
		var inner=q==BEDS[klass][0]
		for i in q[0]:
			if not inner and rng.randf()<.22: continue
			# the small one is open in front, with a different gap in every variant
			if klass=="small" and i==[1,2,0][v]: continue
			var a=(i+(0. if inner else .5))*TAU/q[0]+rng.randf_range(-.1,.1)
			var rear=clampf(.5-.6*sin(a+.5),0.,1.)
			var r=q[1]*rng.randf_range(.95,1.05)
			var tall=lerpf(q[3],q[4],rear)*rng.randf_range(.8,1.2)
			var opt={"low":0.,"dark":.55,"edge":.03,"gain":1.2,"spread":.13}
			if rng.randf()<(.28 if inner else .34): opt.top=moss
			fate.call(tall+.2,Vector3(cos(a),0,sin(a)))
			Shapes.block(st,Shapes.at(Vector3(cos(a)*r,-.12,sin(a)*r),-a+rng.randf_range(-.2,.2),Vector3(0,0,rng.randf_range(.02,.18))),Vector3(q[2]*rng.randf_range(.85,1.15),tall+.16,q[2]*rng.randf_range(1.,1.3)),q[2]*.18,dark.lerp(grey,rng.randf()),rng,opt)
	return st.commit()
