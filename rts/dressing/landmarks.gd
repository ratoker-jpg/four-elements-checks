extends RefCounted
# One thing on every map that is nowhere else, large enough to steer by: "at the ferry", "by the ribs". Each stands where no machine
# can go (water, rocks, a ridge without a ramp), so the ground to drive by is not touched, and each twin of the map has its own.
#   PLACES: map -> [what, where (metres), the way it faces, size]. The place of the first twin; found by looking for ground nobody reaches.
const Models=preload("res://rts/dressing/models.gd")
const Flora=preload("res://rts/flora/flora.gd")
const Sheaf=preload("res://rts/flora/sheaf.gd")
# What moves: kind -> [the moving model, its bearing, axis, turns a second, how far it nods (0: goes round)]
const MOVES={
	"mill":["mill_wheel",Vector3(2.9,1.95,.2),Vector3.RIGHT,.05,0.],
	"windmill":["sails",Vector3(2.55,6.95,0),Vector3.RIGHT,.06,0.],
	"noria":["noria_wheel",Vector3(0,2.55,0),Vector3.BACK,.035,0.],
	"pumpjack":["beam",Vector3(.45,4.85,0),Vector3.BACK,.16,.16],
	"radar":["dish",Vector3(0,5.6,0),Vector3.UP,.07,0.],
}
# Where smoke or steam comes from, and how much of it.
const PLUMES={"cabin":[[Vector3(-1.4,6.0,-1.0),.45]],"forge":[[Vector3(-1.4,9.4,-.7),.75]],"volcano":[[Vector3(0,5.0,0),1.3]],"meteor":[[Vector3(-4.3,-.2,-1.2),.42],[Vector3(4.6,-.2,-2.2),.30]]}
const FELLED={"plane":[[Vector3(-8.3,.25,3.4),2.7,0],[Vector3(-6.3,.25,-2.0),-2.5,1]]}
# A second model that belongs to a kind and stands apart from it: [kind, where]
const APART={"cablecar":[["cable_end",Vector3(13.2,0,0)]]}
const PLACES={
	"fords":["ferry",Vector2(31,-35),Vector2(.68,-.73),1.15],
	"wasteland":["beast",Vector2(70,-36),Vector2(1,0),1.],
	"boiling":["geyser",Vector2(0,-60),Vector2(1,0),1.],
	"icering":["ice_arch",Vector2(0,-77),Vector2(1,0),1.12],
	# from here on marks.gd; the fifth and sixth: half its length and half its width, to find level ground for it
	"duel":["monument",Vector2(-66,36),Vector2(1,0),1.25,3.4,3.4],
	"canyon":["stone_arch",Vector2(-54,4),Vector2(1,0),1.05,7.,3.],
	"delta":["mill",Vector2(-70,50),Vector2(1,0),1.1,4.,3.5],
	"thicket":["stump",Vector2(117,35),Vector2(.87,.5),1.5,1.5,1.5,.5],
	"rift":["obsidian",Vector2(68,14),Vector2(1,0),1.4,4.5,4.5],
	"blackridge":["forge",Vector2(0,-32),Vector2(1,0),1.05,4.8,3.8],
	"sandring":["head",Vector2(-42,0),Vector2(.574,.819),1.4,4.2,4.2],
	"snowcrest":["radar",Vector2(54,-50),Vector2(1,0),1.15,4.,4.5,14.],
	"junction":["tower",Vector2(0,44),Vector2(1,0),1.,10.4,5.6,{"reach":12.,"strict":true}],
	"taiga":["plane",Vector2(0,-76),Vector2(1,0),1.15,7.,5.,{"reach":20.,"lean":Vector3(.05,0,-.035)}],
	"oasis":["noria",Vector2(24,-29),Vector2(.65,-.76),1.,6.,2.],
	"tundra":["station",Vector2(-70,64),Vector2(1,0),1.,3.6,3.6],
	"four":["armillary",Vector2(-2,32),Vector2(1,0),1.2,4.6,4.6],
	"crater":["meteor",Vector2(26,-56),Vector2(.80,-.60),1.2,5.,5.],
	"pass":["cablecar",Vector2(-105.8,-6.8),Vector2(0,1),1.05,3.6,3.6,{"reach":1.,"turn":true,"apart":24.}],
	"whiteridge":["observatory",Vector2(0,82),Vector2(1,0),1.1,4.5,4.],
	"vent":["volcano",Vector2(0,82),Vector2(1,0),1.1,6.,6.],
	"gullies":["pumpjack",Vector2(74,0),Vector2(1,0),1.35,4.5,4.,14.],
	"dryriver":["galleon",Vector2(-82,44),Vector2(1,0),1.05,7.5,4.],
	"threeroads":["windmill",Vector2(0,46),Vector2(1,0),1.15,3.6,3.6],
	"winterwood":["cabin",Vector2(0,56),Vector2(1,0),1.15,4.2,4.4,{"reach":26.,"strict":true}],
	"fourfords":["keep",Vector2(-44,-74),Vector2(1,0),1.1,4.8,4.2],
	"deepwood":["old_tree",Vector2(0,-78),Vector2(1,0),1.1,4.5,4.5],
	"summit":["cairn",Vector2(-74,108),Vector2(1,0),1.15,5.5,5.5],
	"arena":["arcade",Vector2(0,84),Vector2(1,0),1.,4.5,6.],
	"snowpine":["totem",Vector2(0,82),Vector2(1,0),1.05,3.6,4.],
	"ring":["henge",Vector2(66,-52),Vector2(1,0),1.1,5.6,5.6],
	"redridge":["hoodoos",Vector2(-2,74),Vector2(1,0),1.15,3.4,6.6,{"reach":16.,"strict":true}],
}
static var made={}
static var stood=[]          # what the last map got: [mesh, where], for the check that no machine drives through it
static func model(kind:String,k:=0)->ArrayMesh:
	var key=Flora.land+kind+str(k)
	if not made.has(key): made[key]=Models.still(load("res://rts/dressing/landmarks.gd").call(kind,k)).mesh()
	return made[key]
static func dice(k:int)->RandomNumberGenerator:
	var rng=RandomNumberGenerator.new()
	rng.seed=20600+k*151
	return rng

# d: dressing.gd, whose hands are used
static func lay(d,map_name:String):
	if not PLACES.has(map_name): return
	var q=PLACES[map_name]
	stood=[]
	if preload("res://rts/dressing/marks.gd").has(q[0]): put_mark(d,q)
	else: load("res://rts/dressing/landmarks.gd").call("put_"+q[0],d,q[1],q[2],q[3])
	var at=stood[0][1].origin if q[0]!="beast" else Vector3(q[1].x,0,q[1].y)
	d.told_.append([q[0],Vector2(at.x,at.z),q[2]])
	d.count.landmark=q[0]
	d.main.set_meta("landmark",q[0])
# One of marks.gd. All twins show their good side to the camera: they are not turned with the map.
static func put_mark(d,q:Array):
	var kind:String=q[0]
	var wet:bool=d.map.sample(d.map.wet,q[1])<.3 and d.map.height_at(q[1])<1.
	# wishes of a place: reach: how far it may move, strict: nothing at all before it, turn: turned with the map, lean
	var wish:Dictionary=q[6] if q.size()>6 and q[6] is Dictionary else {"reach":q[6]} if q.size()>6 else {}
	var p=settle(d,q[1],q[2],q[4]*q[3],q[5]*q[3],4. if wet and not wish.has("reach") else wish.get("reach",9.),wish.get("strict",false))
	var got=parts(kind)
	for t in twins(d,p,q[2],wish.get("apart",maxf(q[4],q[5])*q[3]*2.+5.)):
		var y=-.72 if wet else d.map.height_at(t[0])
		var way:Vector2=t[1] if wish.get("turn",false) else q[2]
		var turned=Basis(Vector3.UP,atan2(-way.y,way.x))*Basis.from_euler(wish.get("lean",Vector3.ZERO))
		var xf=Transform3D(turned.scaled(Vector3.ONE*q[3]),Vector3(t[0].x,y,t[0].y))
		var all=[[got,xf]]
		for a in APART.get(kind,[]): all.append([parts(a[0]),xf*Transform3D(Basis.IDENTITY,a[1])])
		for a in all: for i in 3:
			if a[0][i]==null: continue
			if i!=1: stood.append([a[0][i],a[1]])
			d.main.put(a[0][i],a[1],[d.main.leaf,heat(),d.main.solid][i],Color.WHITE)
		var node=Node3D.new()
		node.transform=xf
		extras(d.main,node,kind)
		if node.get_child_count() and d.main.scenery: d.main.scenery.add_child(node)
		else: node.free()
# A model of marks.gd with all that belongs to it, standing in `node`.
static func show(main,node:Node3D,kind:String):
	var got=parts(kind)
	for i in 3:
		if got[i]==null: continue
		var n=MeshInstance3D.new()
		n.mesh=got[i]
		n.material_override=[main.leaf,heat(),main.solid][i]
		if i==1: n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(n)
	for a in APART.get(kind,[]):
		var other=Node3D.new()
		other.position=a[1]
		node.add_child(other)
		show(main,other,a[0])
	extras(main,node,kind)
static func parts(kind:String)->Array:
	var key=Flora.land+"mark"+kind
	if not made.has(key): made[key]=preload("res://rts/dressing/marks.gd").build(kind)
	return made[key]
static func extras(main,node:Node3D,kind:String):
	if MOVES.has(kind):
		var q=MOVES[kind]
		var n=Turning.new()
		n.mesh=parts(q[0])[0]
		n.material_override=main.leaf
		n.position=q[1]
		n.axis=q[2]
		n.pace=q[3]*TAU
		n.nod=q[4]
		if kind=="mill": n.rest=Basis(Vector3.UP,PI*.5)
		node.add_child(n)
	for puff in PLUMES.get(kind,[]):
		var plume=Plume.new()
		plume.position=puff[0]
		plume.scale=Vector3.ONE*puff[1]
		plume.dark=kind in ["forge","volcano"]
		node.add_child(plume)
	# whole trees that have been felled: the plants of the map itself, laid down
	for q in FELLED.get(kind,[]):
		var n=MeshInstance3D.new()
		n.mesh=felled(q[2])
		n.material_override=main.leaf
		n.transform=Transform3D((Basis(Vector3.UP,q[1])*Basis(Vector3.BACK,-1.42)).scaled(Vector3.ONE*.82),q[0])
		node.add_child(n)
# A spruce of the map that lies cut down: the same tree, but no wind moves a log.
static func felled(k:int)->ArrayMesh:
	var key=Flora.land+"felled"+str(k)
	if not made.has(key): made[key]=Models.still(Flora.sheaf("spruce",k)).mesh()
	return made[key]
static var hot:StandardMaterial3D
static func heat()->StandardMaterial3D:
	if hot==null:
		hot=StandardMaterial3D.new()
		hot.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		hot.vertex_color_use_as_albedo=true
		hot.vertex_color_is_srgb=true
		hot.cull_mode=BaseMaterial3D.CULL_DISABLED
	return hot
class Turning extends MeshInstance3D:
	var axis=Vector3.UP
	var pace=1.
	var nod=0.
	var rest=Basis.IDENTITY
	var clock=randf()*30.
	func _process(dt:float):
		clock+=dt*pace
		basis=Basis(axis,clock if nod==0. else sin(clock)*nod)*rest
# Where it will stand, for whoever wants to keep away from it.
static func where(d,map_name:String)->Vector2:
	if not PLACES.has(map_name): return Vector2.INF
	var q=PLACES[map_name]
	if not preload("res://rts/dressing/marks.gd").has(q[0]): return q[1]
	var wish:Dictionary=q[6] if q.size()>6 and q[6] is Dictionary else {"reach":q[6]} if q.size()>6 else {}
	var wet:bool=d.map.sample(d.map.wet,q[1])<.3 and d.map.height_at(q[1])<1.
	return settle(d,q[1],q[2],q[4]*q[3],q[5]*q[3],4. if wet and not wish.has("reach") else wish.get("reach",9.),wish.get("strict",false))
# Twins without those that fall together: a thing on the axis of the map stands there once.
static func twins(d,p:Vector2,dir:Vector2,apart:=1.5)->Array:
	var out=[]
	for m in d.map.sym:
		var at:Vector2=m*p
		if out.any(func(o): return o[0].distance_to(at)<apart): continue
		out.append([at,(m*dir).normalized(),m])
	return out
static func stand(d,mesh:ArrayMesh,p:Vector2,dir:Vector2,size:float,y:float,lean:=Vector3.ZERO,skin=null):
	var turned=Basis(Vector3.UP,atan2(-dir.y,dir.x))*Basis.from_euler(lean)
	var xf=Transform3D(turned.scaled(Vector3.ONE*size),Vector3(p.x,y,p.y))
	stood.append([mesh,xf])
	d.main.put(mesh,xf,skin if skin else d.main.leaf,Color.WHITE)

# The spot nearest to p where a thing of this half length and half width stands on level ground nobody drives on.
static func settle(d,p:Vector2,dir:Vector2,long:float,wide:float,reach:=9.,strict:=false)->Vector2:
	var best=p
	var worst=1e9
	# nothing in the footprint, and nothing tall between it and the camera, which looks from +x +z
	var trees=[]
	for t in d.map.trees: if Vector2(t[0],t[1]).distance_to(p)<reach+long+14.: trees.append(Vector2(t[0],t[1]))
	var stones=[]
	if strict: for q in d.map.data.stones: if q[2]>.9 and d.map.pt(q).distance_to(p)<reach+long+8.: stones.append([d.map.pt(q),q[2]])
	var tall_grass=[]
	for g in d.map.data.get("groups",[]): if g.kind=="grass": for q in d.map.images(d.map.pt(g.at)): tall_grass.append([q,float(g.radius)*4.])
	for x in range(-int(reach),int(reach)+1): for z in range(-int(reach),int(reach)+1):
		var q=p+Vector2(x,z)
		if q.distance_to(p)>reach: continue
		var y=d.map.height_at(q)
		var bad=q.distance_to(p)*.12
		if absf(y-d.map.height_at(p))>.8: continue          # it stays on its ridge or in its water
		for t in trees:
			var v:Vector2=t-q
			var near=v.dot(Vector2(.707,.707))
			var side=absf(v.dot(Vector2(.707,-.707)))
			if v.length()<maxf(long,wide)+.8: bad+=2.5
			elif near>0. and near<maxf(long,wide)+9. and side<long: bad+=2.2 if strict else .9
		for t in stones: if t[0].distance_to(q)<maxf(long,wide)+t[1]: bad+=3.
		for g in tall_grass: bad+=maxf(0.,g[1]+wide-g[0].distance_to(q))*.6
		# its twin must not stand in it: either one on the axis of the map or two well apart
		for q2 in d.map.images(q):
			var gap=q2.distance_to(q)
			if gap>1.2 and gap<maxf(long,wide)*2.+6.: bad+=8.
		for a in 24:
			var v=(dir*cos(a*TAU/12.)*long+dir.orthogonal()*sin(a*TAU/12.)*wide)*(1. if a<12 else .55)
			bad+=minf(2.,absf(d.map.height_at(q+v)-y))*2.
			if d.map.solid[d.map.nearest(q+v)]>1: bad+=1.5      # a tree, a house, crystals
		if bad<worst:
			worst=bad
			best=q
	return best

# ---------- the Fords: a ferry that did not get across ----------
static func put_ferry(d,p:Vector2,dir:Vector2,size:float):
	for t in twins(d,p,dir):
		stand(d,model("ferry"),t[0],t[1],size,-1.45,Vector3(.20,0,.19))
		stand(d,model("foam"),t[0],t[1],size,-.965)
		var side=t[1].orthogonal()
		for i in 5:
			var q:Vector2=t[0]+t[1]*d.lot.randf_range(-8.,7.)+side*(2.6+d.lot.randf_range(0.,1.4))*(1. if i%2 else -1.)
			if d.map.sample(d.map.wet,q)<.2: stand(d,model("drifting",i%3),q,Vector2.from_angle(d.lot.randf()*TAU),1.,-1.02)
# White water round the hull: broad and torn where the stream strikes the side, a thin line in the lee, two tails astern.
static func foam(_k:int)->Sheaf:
	var rng=dice(9)
	var s=Sheaf.new()
	var line=[[-4.9,1.7],[-4.0,1.95],[-3.0,2.05],[-2.0,2.10],[-1.0,2.10],[0.,2.10],[1.0,2.05],[2.0,2.0],[3.0,1.85],[3.9,1.5],[4.6,1.0]]
	for side in [-1.,1.]:
		for i in line.size()-1:
			var a=Vector3(line[i][0],0,line[i][1]*side)
			var b=Vector3(line[i+1][0],0,line[i+1][1]*side)
			var o=Vector3(.25,0,side)
			var strong=side>0.
			if not strong and rng.randf()<.45: continue
			for k in 2:
				var u=a.lerp(b,k*.5)
				var v=a.lerp(b,k*.5+.5)
				var w=rng.randf_range(.22,.50) if strong else rng.randf_range(.08,.22)
				plain(s,u,v,u.lerp(v,rng.randf())+o*w,Vector3.UP,Color("f2faf8"),Color("f2faf8"),Color("bfe2ee"))
				if strong and rng.randf()<.5: plain(s,u+o*(w+.15),u+o*(w+.28)+Vector3(.35,0,0),u+o*(w+.20)+Vector3(.15,0,.12*side),Vector3.UP,Color("e6f5f6"),Color("e6f5f6"),Color("e6f5f6"))
		# long thin threads astern, as the river draws its own
		for i in 4:
			var x=-4.7-i*1.15+rng.randf_range(-.2,.2)
			var z=side*(1.45+i*.20+rng.randf_range(-.1,.1))
			var a=Vector3(x,0,z)
			var b=Vector3(x-rng.randf_range(1.3,2.0),0,z+side*.22)
			var m=a.lerp(b,.4)
			for w in [-.055,.055]: plain(s,a,b,m+Vector3(0,0,w),Vector3.UP,Color("d6eef4"),Color("a9d6e6"),Color("d6eef4"))
	return s
# Hull of iron plates, 11 m; the bow is up, the stern under water. Along x, the bow at +x.
static func ferry(_k:int)->Sheaf:
	var rng=dice(1)
	var s=Sheaf.new()
	var rust=Color("8a4a30")
	var paint=Color("b8b2a2")
	var red=Color("7b2f26")
	var stations=[[-5.6,1.45],[-4.6,1.85],[-2.6,2.0],[-.4,2.0],[1.8,1.95],[3.6,1.60],[4.9,.95],[5.7,.18]]
	var row=func(i:int,side:float,h:float,k:float)->Vector3:
		var q=stations[i]
		return Vector3(q[0]+h*.10*(1. if i>5 else 0.),h+.34*pow(maxf(0.,q[0])/5.7,2.),side*q[1]*k)
	for i in stations.size()-1:
		for side in [-1.,1.]:
			var out=Vector3(0,.1,side)
			# three strakes: red below, rust that has run down, old white above
			for b in [[0.,.72,.62,.92,red],[.62,.92,.84,.96,Color("2c2a22")],[.84,.96,1.30,1.0,paint],[1.30,1.0,1.62,1.02,rust]]:
				if b[4]==paint and i==2 and side>0.: continue       # torn open here
				var c=Shapes.shade(b[4].lerp(rust,rng.randf_range(.05,.55)),rng.randf_range(.84,1.10))
				var a0=row.call(i,side,b[0],b[1])
				var a1=row.call(i+1,side,b[0],b[1])
				var b0=row.call(i,side,b[2],b[3])
				var b1=row.call(i+1,side,b[2],b[3])
				var low=Shapes.shade(c,.70)
				s.flat(a0,a1,b0,out,low,low,c)
				s.flat(a1,b1,b0,out,low,c,c)
			# the wall inside above the deck
			var w0=row.call(i,side,1.62,1.02)
			var w1=row.call(i+1,side,1.62,1.02)
			var d0=row.call(i,side,1.18,.94)
			var d1=row.call(i+1,side,1.18,.94)
			var dark=Shapes.shade(rust,.62)
			s.flat(w0,w1,d0,-out,Shapes.shade(rust,.95),Shapes.shade(rust,.95),dark)
			s.flat(w1,d1,d0,-out,Shapes.shade(rust,.95),dark,dark)
		var hold=Color("241c18")
		var h0=row.call(i,1.,1.02,.92)
		var h1=row.call(i+1,1.,1.02,.92)
		var g0=Vector3(h0.x,h0.y,-h0.z)
		var g1=Vector3(h1.x,h1.y,-h1.z)
		s.flat(g0,g1,h0,Vector3.UP,hold,hold,hold)
		s.flat(g1,h1,h0,Vector3.UP,hold,hold,hold)
		# the deck, a plank missing here and there
		for n in 7:
			if rng.randf()<.16: continue
			var u=lerpf(-1.,1.,n/7.)+.012
			var v=lerpf(-1.,1.,(n+1)/7.)-.012
			var c=Shapes.shade(Color("8c7354"),rng.randf_range(.72,1.08))
			var mid=func(j:int,k:float): return Vector3(row.call(j,1.,1.18,.94).x,row.call(j,1.,1.18,.94).y,k*stations[j][1]*.94)
			s.flat(mid.call(i,u),mid.call(i+1,u),mid.call(i,v),Vector3.UP,c,c,c)
			s.flat(mid.call(i+1,u),mid.call(i+1,v),mid.call(i,v),Vector3.UP,c,c,c)
	# stern
	var e=[row.call(0,-1.,0.,.72),row.call(0,1.,0.,.72),row.call(0,-1.,1.62,1.02),row.call(0,1.,1.62,1.02)]
	s.flat(e[0],e[1],e[2],Vector3.LEFT,Shapes.shade(red,.7),Shapes.shade(red,.7),rust)
	s.flat(e[1],e[3],e[2],Vector3.LEFT,Shapes.shade(red,.7),rust,rust)
	var st=Shapes.begin()
	var o={"dark":.62,"edge":.03,"gain":1.14,"spread":.07}
	# frames of the hull seen through the hole
	for x in [-2.2,-1.5,-.8]: Shapes.brick(st,Shapes.at(Vector3(x,.70,1.78),0.,Vector3(.16,0,0)),Vector3(.12,.72,.14),.02,Shapes.shade(rust,.70),rng,o)
	# wheelhouse, its roof slipped off
	Shapes.brick(st,Shapes.at(Vector3(-2.6,1.18,0)),Vector3(2.1,1.45,2.3),.06,paint.lerp(rust,.18),rng,o)
	for i in 5:
		if i==3: continue                                    # one sheet is gone, another has slid
		var at=Vector3(-3.35+i*.52,2.66,.10+(.42 if i==1 else 0.))
		Shapes.brick(st,Shapes.at(at,.02*(i-2),Vector3(.07+(.12 if i==1 else 0.),0,rng.randf_range(-.05,.05))),Vector3(.50,.09,2.75),.025,Color("6f7f74").lerp(rust,rng.randf_range(.05,.45)),rng,o)
	for z in [-1.0,1.0]: Shapes.brick(st,Shapes.at(Vector3(-2.35,2.55,z)),Vector3(2.5,.08,.10),.02,Shapes.shade(rust,.6),rng,o)
	Shapes.brick(st,Shapes.at(Vector3(-2.6,1.30,0)),Vector3(1.8,1.35,2.0),.02,Color("1d1a19"),rng,{"dark":.9,"edge":.0,"gain":1.,"spread":.02})
	for q in [[-1.53,1.9,-.55],[-1.53,1.9,.55]]: Shapes.brick(st,Shapes.at(Vector3(q[0],q[1],q[2])),Vector3(.06,.52,.72),.01,Color("20262b"),rng,{"dark":.9,"edge":.02,"gain":1.6,"spread":.02})
	for z in [-1.17,1.17]: Shapes.brick(st,Shapes.at(Vector3(-2.7,1.9,z)),Vector3(1.0,.50,.06),.01,Color("20262b"),rng,{"dark":.9,"edge":.02,"gain":1.6,"spread":.02})
	# the ramp for carts at the bow hangs by one chain
	Shapes.brick(st,Shapes.at(Vector3(5.25,1.55,0),.12,Vector3(.10,0,.72)),Vector3(1.9,.12,1.9),.03,rust.lerp(paint,.25),rng,o)
	Shapes.brick(st,Shapes.at(Vector3(1.1,1.2,-.7),.35),Vector3(.95,.70,.75),.04,Color("8d6d45"),rng,o)
	Shapes.brick(st,Shapes.at(Vector3(2.3,1.24,.65),-.6,Vector3(.0,0,.12)),Vector3(.80,.55,.70),.04,Color("7a6a48"),rng,o)
	s.take(st)
	for z in [-1.,1.]: paddle(s,Vector3(-.35,1.15,z*2.42),1.55,.72,rng,paint,rust,z>0.)
	Flora.limb(s,[Vector3(-3.7,1.2,.0),Vector3(-3.78,4.1,.05)],[.33,.30],10,rng,Color("3b3432"),2,1.)      # the funnel
	Flora.limb(s,[Vector3(-3.755,3.45,.035),Vector3(-3.77,3.80,.045)],[.345,.335],10,rng,Color("b5402c"),1,1.)
	Flora.limb(s,[Vector3(.35,1.15,0),Vector3(.55,3.4,.12),Vector3(1.05,5.4,.35)],[.11,.09,.055],6,rng,Color("7a6248"),2,1.)
	Flora.limb(s,[Vector3(.88,4.7,-.75),Vector3(.86,4.8,1.15)],[.045,.04],5,rng,Color("7a6248"),1,1.)
	for q in [[Vector3(1.0,5.2,.33),Vector3(5.4,1.95,.1)],[Vector3(1.0,5.2,.33),Vector3(-1.7,2.8,-.9)]]: Flora.limb(s,[q[0],q[0].lerp(q[1],.5)+Vector3.DOWN*.32,q[1]],[.022,.022,.022],3,rng,Color("3a3430"),0,1.)
	# what is left of the flag
	var f=Color("c2452e")
	for i in 3: s.flat(Vector3(1.0-.0*i,5.15-i*.24,.35),Vector3(1.0,4.92-i*.24,.35),Vector3(.10+i*.18,4.95-i*.30,.62+.10*sin(i*2.)),Vector3(0,.3,1),f,Shapes.shade(f,.75),Shapes.shade(f,1.1),1)
	# weed hangs from the wheel and foam stands where the current strikes the side
	for i in 12:
		var a=rng.randf_range(PI*.9,PI*2.1)
		var p=Vector3(-.35,1.15,2.42)+Vector3(cos(a)*1.45,sin(a)*1.45,rng.randf_range(-.3,.3))
		for face in [-1.,1.]: s.flat(p+Vector3(-.07,0,0),p+Vector3(.07,0,0),p+Vector3(rng.randf_range(-.1,.1),-rng.randf_range(.3,.7),.04),Vector3(0,.2,face),Color("5f7a35"),Color("6d8a3c"),Color("36491f"),1)
	# weed on the water line
	for i in 10: Models.lump(s,Vector3(rng.randf_range(-5.,3.2),.62+rng.randf_range(-.08,.10),(1.86 if i%2 else -1.86)),Vector3(.34,.12,.14),Color("5f7a35"),rng,1,6)
	return s
# A wheel of boards on iron rims under a round box; the boards of the far side are broken.
static func paddle(s:Sheaf,c:Vector3,r:float,wide:float,rng,paint:Color,rust:Color,torn:bool):
	var n=10
	for side in [-1.,1.]:
		var z=Vector3(0,0,side*wide*.5)
		for i in 20:
			var a=i*TAU/20.
			var b=(i+1)*TAU/20.
			var v=Vector3(cos(a),sin(a),0)
			var w=Vector3(cos(b),sin(b),0)
			var ink=Shapes.shade(rust,.80+.15*sin(i*1.7))
			s.flat(c+z+v*r*.86,c+z+w*r*.86,c+z+v*r*.94,Vector3(0,0,side),ink,ink,ink)
			s.flat(c+z+w*r*.86,c+z+w*r*.94,c+z+v*r*.94,Vector3(0,0,side),ink,ink,ink)
		for i in n:
			var v=Vector3(cos(i*TAU/n),sin(i*TAU/n),0)
			var t=Vector3(-v.y,v.x,0)*.045
			var ink=Shapes.shade(rust,.62)
			s.flat(c+z-t,c+z+t,c+z+v*r*.9,Vector3(0,0,side),ink,ink,Shapes.shade(rust,.9))
	for i in n:
		if torn and i in [2,3,7]: continue
		var v=Vector3(cos(i*TAU/n),sin(i*TAU/n),0)
		var h=Vector3(0,0,wide*.56)
		var wood=Shapes.shade(Color("9b3a28") if i%5 else paint,rng.randf_range(.78,1.05))
		var t=Vector3(-v.y,v.x,0)
		for face in [-1.,1.]:
			var m=t*.03*face
			s.flat(c+v*r*.66-h+m,c+v*r*.66+h+m,c+v*r-h+m,t*face,Shapes.shade(wood,.7),Shapes.shade(wood,.7),wood)
			s.flat(c+v*r*.66+h+m,c+v*r+h+m,c+v*r-h+m,t*face,Shapes.shade(wood,.7),wood,wood)
	# the box over it, a third of its sheets lost
	for i in 7:
		if torn and i in [1,2]: continue
		var a=PI*(i+.03)/7.
		var b=PI*(i+.97)/7.
		var v=Vector3(cos(a),sin(a),0)*r*1.10
		var w=Vector3(cos(b),sin(b),0)*r*1.10
		var h=Vector3(0,0,wide*.62)
		var ink=paint.lerp(rust,rng.randf_range(.08,.5))
		s.flat(c+v-h,c+v+h,c+w-h,v+w,Shapes.shade(ink,.86),Shapes.shade(ink,.86),ink)
		s.flat(c+v+h,c+w+h,c+w-h,v+w,Shapes.shade(ink,.86),ink,ink)
static func drifting(k:int)->Sheaf:
	var rng=dice(6+k)
	var s=Sheaf.new()
	var st=Shapes.begin()
	if k<2: Shapes.brick(st,Shapes.at(Vector3.ZERO,0.,Vector3(rng.randf_range(-.2,.2),0,rng.randf_range(-.2,.2))),Vector3(.75,.45,.62) if k==0 else Vector3(1.7,.10,.26),.03,Color("93784f"),rng,{"dark":.6,"edge":.03,"gain":1.15,"spread":.08})
	else: Flora.limb(s,[Vector3(-.42,0,0),Vector3(.42,.05,0)],[.30,.30],9,rng,Color("7c5133"),2,1.)
	s.take(st)
	return s

# ---------- the Wasteland: the ribs of a beast ----------
# They grow out of the horseshoe of boulders and bend in over the crystals: a tank passes under them (3.6 m at the least).
static func put_beast(d,p:Vector2,_dir:Vector2,size:float):
	var round_=[]
	for q in d.map.data.stones:
		var at=d.map.pt(q)
		var far=at.distance_to(p)
		if q[2]>1.2 and far>9. and far<18.5:
			round_.append(at)
	round_.sort_custom(func(a,b): return angle(a-p)<angle(b-p))
	# the opening of the horseshoe is the widest gap
	var from=0
	var wide=0.
	for i in round_.size():
		var g=fposmod(angle(round_[i]-p)-angle(round_[i-1]-p),TAU)
		if g>wide:
			wide=g
			from=i
	# the skull lies on the last boulders of it, where the neck was
	var end:Vector2=round_[from]
	var look:Vector2=(end-round_[(from+3)%round_.size()]).normalized()
	var head:Vector2=end-look*3.4
	for t in twins(d,head,look.rotated(-.12)): stand(d,model("skull"),t[0],t[1],size*1.8,d.map.height_at(t[0])+1.55,Vector3(.10,0,-.20),d.main.solid)
	# the backbone runs over the boulders from the skull to the tail, ribs on both sides of it
	var line=[head]
	for k in range(0,round_.size()):
		var at:Vector2=round_[(from+k)%round_.size()]
		if at.distance_to(head)<3.6 or at.distance_to(line[-1])<1.7: continue
		line.append(at)
	var smooth=[]
	for k in line.size(): smooth.append((line[maxi(k-1,0)]+line[k]*2.+line[mini(k+1,line.size()-1)])/4.)
	var long=0.
	for k in smooth.size()-1: long+=smooth[k].distance_to(smooth[k+1])
	var pair=0
	var walked=0.
	var next_rib=1.6
	for k in smooth.size()-1:
		var a:Vector2=smooth[k]
		var b:Vector2=smooth[k+1]
		var steps=maxi(1,roundi(a.distance_to(b)/.92))
		for m in steps:
			var at=a.lerp(b,(m+.5)/steps)
			walked+=a.distance_to(b)/steps
			var u=walked/long
			var way=(b-a).normalized()
			var thick=lerpf(1.25,.42,pow(u,1.4))
			var high=lerpf(2.9,1.7,smoothstep(.35,.80,u))-2.3*smoothstep(.80,1.,u)+.22*sin(walked*.9)      # the tail goes into the ground
			for t in twins(d,at,way): stand(d,model("joint",k%2),t[0],t[1],size*thick,high,Vector3(d.lot.randf_range(-.08,.08),0,d.lot.randf_range(-.06,.06)),d.main.solid)
			if walked>next_rib and u<.66 and k<smooth.size()-1:
				# seven pairs; two of them have lost a rib, one is broken short
				next_rib+=lerpf(2.5,1.9,u)
				pair+=1
				for side in [-1.,1.]:
					if (pair==3 and side>0.) or (pair==6 and side<0.): continue
					var out=way.orthogonal()*side
					var grown:float=size*lerpf(1.28,.70,pow(u/.66,1.3))*(1. if pair>1 else .86)
					for t in twins(d,at+out*.15,out): stand(d,model("rib",2 if pair==5 and side>0. else pair%2),t[0],t[1],grown,high-.25,Vector3(d.lot.randf_range(-.09,.09),0,d.lot.randf_range(-.04,.04)),d.main.solid)
static func angle(v:Vector2)->float: return fposmod(v.angle(),TAU)
static func bone()->Color: return Color("dfcfa9") if Flora.land!="ash" else Color("9a8c82")
# From the backbone out towards +x, then up and in again: 1.9 m wide, 4 m high. Pairs of them read as a cage from above.
static func rib(k:int)->Sheaf:
	var rng=dice(20+k)
	var s=Sheaf.new()
	var path=[Vector3(-.1,0,0),Vector3(.55,.02,0),Vector3(1.20,.38,.04),Vector3(1.68,1.05,.08),Vector3(1.92,1.90,.10),Vector3(1.86,2.75,.06),Vector3(1.52,3.45,0),Vector3(1.0,3.95,-.05)]
	var radii=[.32,.31,.30,.28,.25,.21,.15,.05]
	if k==2:
		path=path.slice(0,5)
		radii=radii.slice(0,5)
	curved(s,path,radii,bone())
	if k==2: for i in 5:
		var v=Vector3(.5,cos(i*TAU/5.),sin(i*TAU/5.))*.24
		s.flat(path[-1],path[-1]+v,path[-1]+Vector3(v.x*.5,v.z,-v.y),v,Color("7d6546"),bone(),Color("a08a62"),1)
	return s
# A bone along a bent path: every ring stands square to it, so it stays round in the bend. Lighter above, never black below.
static func curved(s:Sheaf,path:Array,radii:Array,c:Color,n:=7):
	var rings=[]
	for i in path.size():
		var axis:Vector3=((path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]) as Vector3).normalized()
		var x=axis.cross(Vector3.BACK).normalized()
		var ring=[]
		for j in n: ring.append((x*cos(j*TAU/n)+Vector3.BACK*sin(j*TAU/n))*radii[i])
		rings.append(ring)
	for i in path.size()-1: for j in n:
		var a:Vector3=rings[i][j]
		var b:Vector3=rings[i][(j+1)%n]
		var out=(a+b).normalized()
		var ink=Shapes.shade(c,.90+.14*out.y)
		plain(s,path[i]+a,path[i]+b,path[i+1]+rings[i+1][j],out,ink,ink,ink)
		plain(s,path[i]+b,path[i+1]+rings[i+1][(j+1)%n],path[i+1]+rings[i+1][j],out,ink,ink,ink)
# One joint of the backbone, along x: a drum with a spike up and two wings.
static func joint(k:int)->Sheaf:
	var rng=dice(23+k)
	var s=Sheaf.new()
	var c=bone()
	Flora.limb(s,[Vector3(-.40,0,0),Vector3(0,.02,0),Vector3(.40,0,0)],[.44,.34,.42],8,rng,c,2,1.)
	Flora.limb(s,[Vector3(.02,.2,0),Vector3(-.10,.72,0),Vector3(-.32,1.12,0)],[.22,.15,.05],5,rng,Shapes.shade(c,1.08),2,1.)
	for z in [-1.,1.]: Flora.limb(s,[Vector3(0,.10,z*.2),Vector3(0,.16,z*.62),Vector3(-.06,.02,z*.95)],[.19,.13,.06],5,rng,Shapes.shade(c,.96),2,1.)
	return s
# About 3.4 m long, looking along +x, the lower jaw half in the sand.
static func skull(_k:int)->Sheaf:
	var rng=dice(26)
	var s=Sheaf.new()
	var st=Shapes.begin()
	var c=bone()
	var o={"dark":.56,"edge":.040,"gain":1.10,"spread":.07}
	Shapes.blob(st,Shapes.at(Vector3(-.75,1.05,0)),Vector3(1.15,.95,1.0),26,.07,c,rng,o)
	Shapes.blob(st,Shapes.at(Vector3(.75,.82,0),0.,Vector3(0,0,-.16)),Vector3(1.35,.52,.62),24,.07,Shapes.shade(c,1.03),rng,o)
	for z in [-1.,1.]:
		Shapes.blob(st,Shapes.at(Vector3(-.15,1.32,z*.66),0.,Vector3(z*.3,0,-.2)),Vector3(.55,.26,.26),16,.06,Shapes.shade(c,1.08),rng,o)      # brow
		Shapes.blob(st,Shapes.at(Vector3(-.55,.55,z*.86)),Vector3(.70,.20,.16),14,.06,Shapes.shade(c,.94),rng,o)                       # cheek
	Shapes.blob(st,Shapes.at(Vector3(.45,.12,0),0.,Vector3(0,0,.05)),Vector3(1.45,.22,.60),20,.07,Shapes.shade(c,.86),rng,o)
	s.take(st)
	for z in [-1.,1.]:
		# the socket goes in: a dark bowl with a raised rim
		var eye=Vector3(.02,1.06,z*.72)
		var out=Vector3(.42,.34,z).normalized()
		var ex=out.cross(Vector3.UP).normalized()
		var ey=ex.cross(out)
		for i in 10:
			var a:Vector3=(ex*cos(i*TAU/10.)*1.12+ey*sin(i*TAU/10.))
			var b:Vector3=(ex*cos((i+1)*TAU/10.)*1.12+ey*sin((i+1)*TAU/10.))
			var rim=Shapes.shade(c,1.10)
			for f in [[eye+a*.50+out*.02,eye+b*.50+out*.02,eye+a*.37+out*.17,rim],[eye+b*.50+out*.02,eye+b*.37+out*.17,eye+a*.37+out*.17,rim]]: plain(s,f[0],f[1],f[2],out+a*.5,f[3],f[3],f[3])
			plain(s,eye+a*.37+out*.17,eye+b*.37+out*.17,eye+out*.05,out,Color("4a3b2c"),Color("4a3b2c"),Color("120d0a"))
		Models.lump(s,Vector3(1.70,.98,z*.24),Vector3(.18,.14,.12),Color("33281f"),rng,1,6)
		# horns: thick at the root, ringed, thin and bent at the end
		var horn=[]
		var wide=[]
		for i in 15:
			var u=i/14.
			horn.append(Vector3(-1.0,1.55,z*.60).lerp(Vector3(-1.75,2.5,z*1.45),minf(1.,u*1.7))+Vector3(.95*pow(u,3.),1.25*u*u,z*.45*u))
			wide.append(lerpf(.42,.03,pow(u,.85))*(1.16 if i%2==0 and u<.75 else 1.))
		curved(s,horn,wide,Shapes.shade(c,.74),8)
		for i in 5: Flora.limb(s,[Vector3(.35+i*.33,.55-i*.02,z*(.50-i*.045)),Vector3(.38+i*.33,.16,z*(.52-i*.045))],[.075,.015],4,rng,Shapes.shade(c,1.12),1,1.)
	return s

# ---------- the Boiling River: a geyser that has built itself a tower ----------
static func put_geyser(d,p:Vector2,dir:Vector2,size:float):
	for t in twins(d,p,dir):
		stand(d,model("terraces"),t[0],t[1],size,-1.55)
		for i in 3:
			var v=Vector2.from_angle(.8+i*2.2)*(6.2+i*.5)
			if d.map.sample(d.map.wet,t[0]+v)<-.1: stand(d,model("terraces",1),t[0]+v,t[1],size*[.36,.28,.32][i],-1.35)
		var plume=Plume.new()
		var top:Vector3=Basis(Vector3.UP,atan2(-t[1].y,t[1].x))*Vector3(-1.9,4.8,-1.68)*size
		plume.position=Vector3(t[0].x,-1.55,t[0].y)+top
		if d.main.scenery: d.main.scenery.add_child(plume)
		else: plume.free()
# Basins that have grown side by side and into one another down one side of a crooked cone, each with a pale lip and hot water in it.
const BASINS=[[[-1.7,-1.5],1.15,0.,4.9],[[-1.2,-.3],1.55,0.,3.35],[[-2.6,-.6],1.25,0.,2.70],[[.3,-1.5],1.45,0.,2.55],[[.55,.55],1.60,0.,1.95],[[-1.4,1.3],1.45,0.,1.75],[[2.2,-.6],1.35,0.,1.45],[[-3.5,.9],1.15,0.,1.30],[[1.9,1.9],1.50,0.,1.05],[[-.1,2.7],1.45,0.,.95],[[3.6,.9],1.10,0.,.85],[[-2.3,2.7],1.05,0.,.80],[[1.2,3.7],.95,0.,.66]]
static func terraces(k:int)->Sheaf:
	var rng=dice(30+k)
	var s=Sheaf.new()
	var crust=[Color("8f4f30"),Color("b06c3a"),Color("c98e55"),Color("dcb685"),Color("ead9b8")]
	var pool=[Color("2b8580"),Color("37998f"),Color("4db0a2"),Color("74c9b8"),Color("a6e2d4")]
	var list=BASINS if k==0 else [[[0,0],1.7,0.,1.5],[[1.7,.9],1.2,0.,.95],[[-.6,1.6],1.0,0.,.75]]
	var n=16
	for q in list:
		var mid_=Vector3(q[0][0],0,q[0][1])*1.12
		var r:float=q[1]
		var y1:float=q[3]
		var rank=clampf(y1/3.6,0.,1.)*4.
		var c:Color=crust[int(rank)].lerp(crust[mini(int(rank)+1,4)],rank-int(rank))
		var lip_:Color=c.lerp(Color("f4ead6"),.55)
		var water:Color=pool[int(rank)].lerp(pool[mini(int(rank)+1,4)],rank-int(rank))
		var ph=rng.randf()*TAU
		var jag=[]
		var tall=[]
		for j in n:
			jag.append(rng.randf_range(-.07,.07))
			tall.append(rng.randf_range(-.09,.06))
		var cone=y1>4.5
		var washed=q[0][0]*.7+q[0][1]*.7>.9 and k==0          # towards the stream the lip has crumbled
		if washed: for j in n:
			var a=j*TAU/n
			if cos(a-.9)>.55: tall[j]-=rng.randf_range(.10,.30)*minf(1.,y1)
		var edge=func(j:int,grow:float,y:float,lipped:=false)->Vector3:
			var a=j*TAU/n
			var wild=1.+.13*sin(a*2.+ph)+.09*sin(a*3.+ph*1.7)+jag[j%n]
			return Vector3(cos(a)*r*wild*grow,y+(tall[j%n] if lipped else 0.),sin(a)*r*wild*grow)+mid_
		for j in n:
			var out=edge.call(j,1.,0.)-mid_
			var k1=rng.randf_range(.84,1.10)
			var wet=false
			var foot=1.42 if not cone else 2.0
			var ring=[edge.call(j,foot,-.1),edge.call(j+1,foot,-.1),edge.call(j,1.16,y1*.62),edge.call(j+1,1.16,y1*.62),edge.call(j,1.05,y1,true),edge.call(j+1,1.05,y1,true)]
			var low=Shapes.shade(crust[0].lerp(c,.35),.66*k1)
			var mid=Shapes.shade(c,.95*k1)
			var lip=Shapes.shade(lip_,k1)
			if wet:
				mid=mid.lerp(water,.42)
				lip=lip.lerp(pool[4],.40)
			for f in [[0,1,2,low,low,mid],[1,3,2,low,mid,mid],[2,3,4,mid,mid,lip],[3,5,4,mid,lip,lip]]: s.flat(ring[f[0]],ring[f[1]],ring[f[2]],out+Vector3.UP*.3,f[3],f[4],f[5])
			# water runs over in threads and leaves its ochre beside them
			if rng.randf()<(.62 if k==0 else .3):
				var u=rng.randf_range(.2,.7)
				var thread=func(a:Vector3,b:Vector3,v:float): return a.lerp(b,v)+(out.normalized()+Vector3.UP*.4)*.035
				var stain=crust[0].lerp(Color("c8691f"),.55)
				for f in [[.17,stain,.0],[.055,Color("d6f2ea"),.02]]:
					var up_=(out.normalized())*f[2]
					var wide:float=f[0]
					var a0=thread.call(ring[4],ring[5],u-wide)+up_
					var a1=thread.call(ring[4],ring[5],u+wide)+up_
					var b0=thread.call(ring[2],ring[3],u-wide*.8)+up_
					var b1=thread.call(ring[2],ring[3],u+wide*.8)+up_
					var c0=thread.call(ring[0],ring[1],u-wide*1.5)+up_
					var c1=thread.call(ring[0],ring[1],u+wide*1.5)+up_
					for h in [[a0,a1,b0],[a1,b1,b0],[b0,b1,c0],[b1,c1,c0]]: plain(s,h[0],h[1],h[2],out+Vector3.UP*.3,f[1],f[1],Shapes.shade(f[1],.86))
			var w0=edge.call(j,.84,y1-.13)
			var w1=edge.call(j+1,.84,y1-.13)
			var in_=Shapes.shade(c,.74)
			plain(s,ring[4],ring[5],w0,Vector3.UP,lip,lip,in_)
			plain(s,ring[5],w1,w0,Vector3.UP,lip,in_,in_)
			plain(s,w0,w1,mid_+Vector3.UP*(y1-.14),Vector3.UP,water.lerp(Color.WHITE,.22),water.lerp(Color.WHITE,.22),Shapes.shade(water,.74))
			if y1<1.1 and rng.randf()<.8: plain(s,edge.call(j,1.32,.60),edge.call(j+1,1.32,.60),edge.call(j,rng.randf_range(1.36,1.46),.60),Vector3.UP,Color("e8f4ee"),Color("e8f4ee"),Color("9fd4c6"))
	return s
# A facet without the brush: water, ice.
static func plain(s:Sheaf,a:Vector3,b:Vector3,c:Vector3,out:Vector3,ca:Color,cb:Color,cc:Color,till:=2):
	var n=(c-a).cross(b-a)
	if n.length_squared()<1e-12: return
	n=n.normalized()
	if n.dot(out)<0.: n=-n
	s.face(s.dot(a,n,ca),s.dot(b,n,cb),s.dot(c,n,cc),out,till)
# The steam over it: puffs that rise, swell and fade; every ten seconds or so it blows higher.
class Plume extends Node3D:
	const PUFFS=14
	const LIFE=4.6
	static var skins={}
	var dark=false
	var list=[]
	var clock=0.
	var eye=VisibleOnScreenNotifier3D.new()
	func skin()->ShaderMaterial:
		if skins.has(dark): return skins[dark]
		var m=ShaderMaterial.new()
		m.shader=preload("res://rts/dressing/plume.gdshader")
		var noise=NoiseTexture2D.new()
		noise.width=128
		noise.height=128
		noise.seamless=true
		noise.noise=FastNoiseLite.new()
		noise.noise.frequency=.03
		m.set_shader_parameter("grain",noise)
		if dark:
			m.set_shader_parameter("low_ink",Vector3(.10,.09,.10))
			m.set_shader_parameter("high_ink",Vector3(.40,.36,.35))
			m.set_shader_parameter("most",.55)
		skins[dark]=m
		return m
	func _ready():
		var quad=QuadMesh.new()
		quad.size=Vector2(2,2)
		quad.material=skin()
		for i in PUFFS:
			var n=MeshInstance3D.new()
			n.mesh=quad
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.set_instance_shader_parameter("seed",i*1.37)
			add_child(n)
			list.append(n)
		eye.aabb=AABB(Vector3(-4,-1,-4),Vector3(8,14,8))
		add_child(eye)
		clock=randf()*10.
	func _process(dt:float):
		clock+=dt
		if not eye.is_on_screen(): return
		var blow=pow(maxf(0.,sin(clock*.42)),14.)*1.8      # a burst every quarter of a minute
		for i in PUFFS:
			var t=fposmod(clock/LIFE+float(i)/PUFFS,1.)
			var n:MeshInstance3D=list[i]
			var high=t*(6.4+5.*blow)
			n.position=Vector3(.9*t*t+.25*sin(i*2.1+clock*.7)*t,high,-.35*t*t)
			n.scale=Vector3.ONE*lerpf(.85,2.9+.8*blow,sqrt(t))
			n.set_instance_shader_parameter("fade",smoothstep(0.,.12,t)*(1.-smoothstep(.40,1.,t))*lerpf(3.4,1.7,t)*(1.+.4*blow))
			n.set_instance_shader_parameter("age",clock*.4+i)

# ---------- the Ice Ring: an arch the wind has cut ----------
static func put_ice_arch(d,p:Vector2,dir:Vector2,size:float):
	p=settle(d,p,dir,6.2*size,2.6*size)
	for t in twins(d,p,dir):
		var y=d.map.height_at(t[0])
		stand(d,model("ice_arch"),t[0],t[1],size,y-.4)
		stand(d,parts("bare_rock")[2],t[0],t[1],size,y-.02,Vector3.ZERO,d.main.solid)       # swept bare by the wind: the ice stands out against it, not against snow
		for i in 5:
			var a=i*TAU/5.+d.lot.randf_range(-.3,.3)
			var q:Vector2=t[0]+Vector2(cos(a)*7.2,sin(a)*3.6)
			if absf(d.map.height_at(q)-y)<.4: stand(d,model("shards",i%3),q,Vector2.from_angle(d.lot.randf()*TAU),size*d.lot.randf_range(.7,1.25),y-.3)
# Paler and greener than crystals: blue and pointed means something to gather.
const ICE=[Color("0d5a70"),Color("4fa5b8"),Color("eafaf8")]
# Ten metres from foot to foot, seven high: one leg a pillar, the other worn thin; snow on its back, icicles under it.
static func ice_arch(_k:int)->Sheaf:
	var rng=dice(41)
	var s=Sheaf.new()
	var path=[Vector3(-4.7,-.6,.2),Vector3(-4.9,1.2,.1),Vector3(-4.5,3.0,-.1),Vector3(-3.5,4.7,-.1),Vector3(-2.0,5.9,.1),Vector3(-.2,6.35,.25),Vector3(1.6,5.95,.25),Vector3(3.0,4.8,.1),Vector3(3.9,3.2,-.1),Vector3(4.35,1.4,-.1),Vector3(4.5,-.6,0)]
	var radii=[3.0,2.25,1.75,1.45,1.10,.80,.74,.86,1.0,1.35,2.1]
	# Ice as the years have laid it: beds one over another, each a little further out or in than the next, chipped along their edges.
	var n=17
	var steps=44
	var at=[]
	var wide=[]
	var axis=[]
	for i in steps+1:
		var u=i/float(steps)*(path.size()-1)
		var k=mini(int(u),path.size()-2)
		var f=u-k
		var p0:Vector3=path[maxi(k-1,0)]
		var p3:Vector3=path[mini(k+2,path.size()-1)]
		at.append((path[k] as Vector3).cubic_interpolate(path[k+1],p0,p3,f))
		wide.append(lerpf(radii[k],radii[k+1],smoothstep(0.,1.,f)))
	for i in steps+1: axis.append((at[mini(i+1,steps)]-at[maxi(i-1,0)]).normalized())
	var bed=func(q:Vector3)->float: return q.y*1.55+.22*sin(q.x*1.1+.6)+.12*sin(q.x*2.9+q.z*2.)
	var rings=[]
	var nicks=[]
	for i in steps+1:
		var x:Vector3=(axis[i] as Vector3).cross(Vector3.BACK).normalized()
		var ring=[]
		var nick=[]
		for j in n:
			var a=j*TAU/n
			var v=x*cos(a)+Vector3.BACK*sin(a)
			var r:float=wide[i]*(1.+.09*sin(a*2.+i*.11)+.06*sin(a*3.-i*.19+1.)+.035*sin(a*7.+i*.6))
			var q:Vector3=at[i]+v*r
			var share=fposmod(bed.call(q),1.)
			r*=1.+.085*smoothstep(.0,.10,share)*(1.-smoothstep(.50,.62,share))      # hard beds stand out
			var chip=rng.randf()<.045
			if chip: r*=rng.randf_range(.84,.92)
			ring.append(at[i]+v*r)
			nick.append(chip)
		rings.append(ring)
		nicks.append(nick)
	var heart=Vector3(-.2,1.4,0)
	var tones=[.16,.46,.26,.60,.34,.52]
	var tint=func(i:int,j:int)->Color:
		var q:Vector3=rings[i][j%n]
		var out:Vector3=(q-at[i]).normalized()
		var b:float=bed.call(q)
		var share=fposmod(b,1.)
		var inner=clampf(out.dot((heart-q).normalized()),0.,1.)              # the under side: deep, hardly any light
		var here:float=tones[posmod(int(floor(b)),6)]
		var next:float=tones[posmod(int(floor(b))+1,6)]
		var lit=clampf(lerpf(here,next,smoothstep(.72,1.,share))+out.y*.16-out.x*.12-inner*.46,0.,1.)
		var c:Color=ICE[0].lerp(ICE[1],smoothstep(0.,.55,lit)).lerp(ICE[2],smoothstep(.62,1.10,lit))
		# the lip of a hard bed lets the light through
		c=c.lerp(Color("c4eef0"),smoothstep(.40,.52,share)*(1.-smoothstep(.58,.72,share))*.55*(1.-inner*.7))
		return c.lerp(ICE[2],.45) if nicks[i][j%n] else c
	for i in steps: for j in n:
		var j2=(j+1)%n
		var out:Vector3=(rings[i][j]+rings[i][j2]+rings[i+1][j]+rings[i+1][j2])/4.-(at[i]+at[i+1])*.5
		var c=[tint.call(i,j),tint.call(i,j2),tint.call(i+1,j),tint.call(i+1,j2)]
		# broken faces, two triangles each, but the colour runs with the beds from corner to corner
		var p=[rings[i][j],rings[i][j2],rings[i+1][j],rings[i+1][j2]]
		var shine=rng.randf_range(.90,1.08)
		for f in [[0,1,2],[1,3,2]]: plain(s,p[f[0]],p[f[1]],p[f[2]],out,Shapes.shade(c[f[0]],shine),Shapes.shade(c[f[1]],shine),Shapes.shade(c[f[2]],shine))
	# one cap of snow along the ridge, thick in the middle, its edge torn, blown a little over the lee side
	var rows=9
	var cap=[]
	for i in range(int(steps*.20),int(steps*.85)):
		var slope=1.-absf((axis[i] as Vector3).y)
		var most=smoothstep(.10,.55,slope)
		var side:Vector3=(axis[i] as Vector3).cross(Vector3.UP).normalized()
		var up:Vector3=side.cross(axis[i]).normalized()
		if up.y<0.: up=-up
		var row=[]
		var span=(.95+.16*sin(i*.8)+rng.randf_range(-.09,.09))*most
		for k in rows:
			var u=(k/float(rows-1)-.5)*2.
			var a=u*span+.10
			var lift=.34*most*sqrt(maxf(0.,1.-u*u))*(1.+.18*sin(i*.55))
			var v=(up*cos(a)+side*sin(a)).normalized()
			row.append([at[i]+v*(wide[i]*1.055+lift-(.12 if absf(u)>.98 else 0.)),(v+up*.5).normalized()])
		cap.append(row)
	for i in cap.size()-1: for k in rows-1:
		var q=[cap[i][k],cap[i+1][k],cap[i][k+1],cap[i+1][k+1]]
		var ids=q.map(func(e): return s.dot(e[0],e[1],Shapes.shade(Color("dde8f2"),.93+.07*e[1].y)))
		s.face(ids[0],ids[1],ids[2],q[0][1])
		s.face(ids[1],ids[3],ids[2],q[1][1])
	for i in 14:
		var t=rng.randf_range(2.6,7.6)
		var j=int(t)
		var p:Vector3=path[j].lerp(path[j+1],t-j)+Vector3(0,-radii[j]*.78,rng.randf_range(-.4,.4))
		var long=rng.randf_range(.5,1.9)
		glass(s,[p+Vector3.UP*.3,p+Vector3.DOWN*long*.4,p+Vector3.DOWN*long],[.20,.12,.012],5,rng,1)
	# what the sun has let through: a pool of blue light on the snow
	for ring in [[2.7,Color("9fd2e4"),.47],[1.6,Color("c9eef4"),.49]]: for i in 14:
		var a=i*TAU/14.
		var b=(i+1)*TAU/14.
		var o=Vector3(.4,ring[2],-2.2)
		plain(s,o+Vector3(cos(a)*ring[0]*1.25,0,sin(a)*ring[0]*.62),o+Vector3(cos(b)*ring[0]*1.25,0,sin(b)*ring[0]*.62),o,Vector3.UP,ring[1],ring[1],ring[1])
	# a piece has come down between the legs
	glass(s,[Vector3(.3,.1,1.3),Vector3(1.2,.55,1.5),Vector3(2.2,.35,1.2)],[.55,.72,.30],6,rng)
	glass(s,[Vector3(-1.2,.0,.9),Vector3(-1.0,.5,.8),Vector3(-.7,.8,.9)],[.50,.38,.10],5,rng)
	return s
# Blocks that have come off, blunt, half in the snow.
static func shards(k:int)->Sheaf:
	var rng=dice(44+k)
	var s=Sheaf.new()
	for i in 3:
		var p=Vector3(rng.randf_range(-1.1,1.1),0,rng.randf_range(-.8,.8))
		var v=Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(.5,.95)
		var r=rng.randf_range(.42,.80)*(1.2 if i==0 else .7)
		glass(s,[p-v*.5,p+v*.05+Vector3.UP*r*.4,p+v*.6+Vector3.UP*r*.2],[r*.8,r,r*.62],5,rng,1)
		plain(s,p+v*.6+Vector3.UP*r*.8,p+v*.7+Vector3(-v.z,r*.2,v.x).normalized()*r*.6,p+v*.7-Vector3(-v.z,r*.2,v.x).normalized()*r*.6,v,ICE[2],ICE[1],ICE[1],1)
	return s
# Faceted ice: deep blue below and inside, white where the light catches an edge.
static func glass(s:Sheaf,path:Array,radii:Array,n:int,rng,till:=2):
	var rings=[]
	for i in path.size():
		var axis:Vector3=((path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]) as Vector3).normalized()
		var x=axis.cross(Vector3.BACK if absf(axis.z)<.8 else Vector3.RIGHT).normalized()
		var z=x.cross(axis)
		var ring=[]
		for j in n: ring.append(path[i]+(x*cos(j*TAU/n)+z*sin(j*TAU/n))*radii[i]*rng.randf_range(.76,1.20))
		rings.append(ring)
	for i in path.size()-1:
		for j in n:
			var j2=(j+1)%n
			var out:Vector3=(rings[i][j]+rings[i][j2]+rings[i+1][j]+rings[i+1][j2])/4.-(path[i]+path[i+1])/2.
			for tri in [[rings[i][j],rings[i][j2],rings[i+1][j]],[rings[i][j2],rings[i+1][j2],rings[i+1][j]]]:
				var face:Vector3=(tri[1]-tri[0]).cross(tri[2]-tri[0]).normalized()
				if face.dot(out)<0.: face=-face
				var lit=clampf(.40+face.y*.52-face.x*.24+rng.randf_range(-.10,.10),0.,1.)
				var c:Color=ICE[0].lerp(ICE[1],smoothstep(0.,.5,lit)).lerp(ICE[2],smoothstep(.55,1.,lit))
				plain(s,tri[0],tri[1],tri[2],out,Shapes.shade(c,.90),c,Shapes.shade(c,1.08),till)
