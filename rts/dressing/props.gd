extends RefCounted
# What people have built and left on the maps besides the scenes of dressing.gd: three to five places on each, every one where it has a
# reason to be. Gravestones, columns, the lean-to and the signpost are ready shapes (Kenney, CC0; assets/props_cc0, tools/props/take.py):
# only the shape is theirs, colour, brush, stone, moss and snow are ours. Walls and rubble are our own masonry.
# All of it can be driven over: it breaks under a tank (KINDS of crush.gd). Nothing stands on the landing of a beacon, by a deposit, near a
# headquarters or near the landmark of the map. RTS_PROPS=0 leaves it out.
const Models=preload("res://rts/dressing/models.gd")
const Sheaf=preload("res://rts/flora/sheaf.gd")
const NAMES={
	"wall":["","",""],          # our own masonry: whole, broken down in steps, a heap
	"column":["column-large","pillar-obelisk","column-large"],      # standing, obelisk, fallen and broken in two
	"grave":["gravestone-round","gravestone-bevel","gravestone-broken","gravestone-cross","gravestone-wide","gravestone-decorative"],
	"cross":["cross-wood"],"tent":["tent-canvas"],"barrel":["barrel"],"sign":["signpost"],
}
const STONE=["wall","column","grave"]
static var book={}
# Neighbours of one land have different sets. gate: before a bridge; graves: by dead trees or a bridge; grave: one, at the roadside;
# sign: where roads part; camp: a lean-to at the old fire; wall: of a yard along a road; temple: columns in the open; fallen: the same,
# thrown down; mile: an obelisk at the road.
const SETS={
	"duel":["gate","graves","sign","camp","wall"],"delta":["sign","grave","camp","graves"],"fords":["gate","wall","sign"],"thicket":["camp","graves","sign"],
	"junction":["sign","wall","grave","camp"],"four":["gate","graves","mile"],"threeroads":["sign","camp","wall"],"fourfords":["gate","graves","camp"],
	"deepwood":["graves","sign","mile"],"ring":["temple","grave","sign"],
	"canyon":["temple","mile","camp"],"wasteland":["grave","temple","sign"],"sandring":["mile","wall","camp"],"oasis":["temple","graves","camp"],
	"gullies":["sign","mile","wall"],"dryriver":["gate","grave","camp","mile"],"arena":["fallen","mile","wall"],"redridge":["graves","camp","temple"],
	"icering":["camp","grave","mile"],"snowcrest":["sign","graves","wall"],"taiga":["camp","sign","grave"],"tundra":["graves","camp","wall"],
	"pass":["mile","sign","camp"],"whiteridge":["wall","graves","sign"],"winterwood":["sign","grave","camp"],"summit":["mile","graves","camp"],"snowpine":["wall","camp","grave"],
	"rift":["fallen","graves","mile"],"blackridge":["wall","graves","sign"],"crater":["fallen","grave","mile"],"vent":["wall","fallen","grave"],"boiling":["gate","graves","fallen"],
}
static func wanted(main)->bool: return SETS.has(main.map_name) and OS.get_environment("RTS_PROPS")!="0"
# Of the land itself, yet told from the ground at the height of the game, and never louder than crystals and tanks (16, 25.12.2026):
# in the desert the sandstone of its own cliffs, a sixth lighter; on snow dark stone under a white cap; the Duel's grey is the approved one.
const TONES={"green":"9d968c","snow":"4d535f","ash":"9a9089"}
const Biomes=preload("res://rts/biomes.gd")
static func tone()->Color:
	if Models.land()=="sand": return Shapes.shade(Color(Biomes.table().sand.rock.rock),1.15)
	return Color(TONES[Models.land()])
# How much bigger than on the green maps: snow swallows small things.
static func big()->float: return {"snow":1.3,"sand":1.12}.get(Models.land(),1.)
static func ink_of(kind:String,seen:Array,k:int)->Color:
	if seen[2]>=seen[0]:                                                   # their bluish greys
		if kind=="barrel": return Color("5c5450")
		return Shapes.shade(tone(),[1.,.93,1.05,.97,1.08,.95][k%6]) if kind in STONE else Shapes.shade(tone(),.9)
	if kind in STONE: return Shapes.shade(tone(),.74)                      # their brick bands
	if Models.land()=="ash" and kind!="barrel": return Shapes.shade(Color("8a6c54"),[1.,.85,1.15][k%3])
	match kind:
		"tent": return Color("8a8262") if seen[1]>=150 else Color("6d5238")
		"barrel": return Color("75503c")
		"cross": return Color("6f5a45")
	return Shapes.shade(Color("86684a"),[1.,.9,1.08][k%3])
# A length of wall, 2.3 m: squared stones in courses, every other course shifted by half a stone, the top torn off, some have dropped out.
# Six quads a stone and no more: a wall is many of them.
static func masonry(k:int)->Sheaf:
	var rng=Models.dice(760+k*19)
	var s=Sheaf.new()
	var tone_=Shapes.shade(tone(),1.04)
	var rows=5
	for r in rows:
		var y=-.12+r*.30
		var x=-1.15-(.28 if r%2 else 0.)
		while x<1.15:
			var long=rng.randf_range(.40,.62)
			var a=maxf(x,-1.17)
			var b=minf(x+long,1.17)
			x+=long+.018
			if b-a<.12: continue
			var u=(a+b)*.5/1.15
			# how high the wall still stands here
			var top=(4.6+.7*sin(u*3.1+1.)) if k==0 else lerpf(4.7,.6,smoothstep(-.7,.9,u+.12*sin(u*9.)))
			if r+.35>top or (r>1 and rng.randf()<.07): continue
			var z=.30+rng.randf_range(-.03,.03)
			var turn=rng.randf_range(-.05,.05)*(1.+1.4*float(r+1.4>top))
			var o=Vector3((a+b)*.5,y,rng.randf_range(-.03,.03))
			var half=Vector3((b-a)*.5,.29,z)
			var c=[]
			for i in 8:
				var v=Vector3((1. if i&1 else -1.)*half.x*rng.randf_range(.93,1.),(half.y if i&2 else 0.)*rng.randf_range(.95,1.02),(1. if i&4 else -1.)*half.z*rng.randf_range(.92,1.))
				c.append(o+v.rotated(Vector3.UP,turn))
			var ink=Shapes.shade(tone_,rng.randf_range(.78,1.10)*lerpf(.70,1.,minf(1.,(r+.5)/2.)))
			for f in [[1,3,5,7,Vector3.RIGHT],[0,2,4,6,Vector3.LEFT],[2,3,6,7,Vector3.UP],[4,5,6,7,Vector3.BACK],[0,1,2,3,Vector3.FORWARD]]:
				var light=Shapes.shade(ink,1.10 if f[4]==Vector3.UP else 1.)
				var low=Shapes.shade(ink,.86)
				s.flat(c[f[0]],c[f[1]],c[f[2]],f[4],low,low,light)
				s.flat(c[f[1]],c[f[3]],c[f[2]],f[4],low,light,light)
	# stones that have dropped at its foot
	for i in 5:
		var o=Vector3(rng.randf_range(-1.1,1.1),-.05,(1. if i%2 else -1.)*rng.randf_range(.45,.85))
		Models.lump(s,o,Vector3(.20,.13,.16)*rng.randf_range(.7,1.3),Shapes.shade(tone_,rng.randf_range(.7,1.)),rng,1,5)
	return s
static func thing(kind:String,k:int)->Sheaf:
	if kind=="wall": return masonry(k) if k<2 else rubble("wall",2)
	if book.is_empty(): book=JSON.parse_string(FileAccess.get_file_as_string("res://rts/dressing/props.json"))
	var q=book[NAMES[kind][k]]
	var rng=Models.dice(700+k*13+kind.length())
	var s=Sheaf.new()
	var high=0.
	for i in range(1,q.p.size(),3): high=maxf(high,q.p[i])
	var down=kind=="column" and k==2
	var white=Models.land()=="snow" and not kind in STONE          # stone gets its cap of snow from the material of the cliffs
	for t in q.k.size():
		var v=[]
		for c in 3: v.append(Vector3(q.p[t*9+c*3],q.p[t*9+c*3+1],q.p[t*9+c*3+2]))
		if down:
			# it lies in the grass in two pieces, the upper one has rolled a little
			var far=(v[0].y+v[1].y+v[2].y)/3.>high*.55
			for c in 3:
				var w:Vector3=v[c].rotated(Vector3.BACK,-PI*.5-(.03 if far else -.02))+Vector3(-high*.5,.40,0)
				v[c]=w.rotated(Vector3.UP,.24)+Vector3(.35,-.03,.30) if far else w
		# their triangles go round the other way than ours: the side they show is known by the order
		var out:Vector3=(v[1]-v[0]).cross(v[2]-v[0])
		var base=ink_of(kind,q.c[int(q.k[t])],int(q.k[t]))
		var n=out.normalized()
		if white and n.y>.45: base=Color("d5e1ec")
		var ink0:Color=base
		var inks=[]
		for c in 3:
			var shade_=lerpf(.62,1.,smoothstep(-.05,.45,v[c].y/maxf(high,.6)*1.6))          # dark and damp at the foot
			if Models.land()=="sand" and kind in STONE: base=ink0.lerp(Models.shade_of_dune(),.75*(1.-smoothstep(.10,.55,v[c].y)))      # sand sticks to the foot
			shade_*=(1.17 if q.e[t*3+c] else .95)+.06*sin(v[c].x*7.+v[c].y*5.+v[c].z*6.)      # worn edges are lighter
			inks.append(Shapes.shade(base,shade_*(1.+.05*n.y)))
		s.flat(v[0],v[1],v[2],out,inks[0],inks[1],inks[2])
	if kind in ["grave","column"] and Models.land()=="snow":
		# the wind has laid snow against its foot, on one side
		for i in 3: Models.lump(s,Vector3(-.28-.20*i if not down else -1.2+i*1.1,-.06,.16*(i-1)-(.1 if not down else .5)),Vector3(.48,.20-.04*i,.40),Models.of_ground("land"),rng,1,9)
	if kind in ["grave","column","cross"] and Models.land()=="snow": cap(s,kind,down)
	if kind in ["grave","column","wall"] and Models.land()=="green":
		for i in (3 if kind=="grave" else 5):
			var a=rng.randf()*TAU
			var r=.30 if kind=="grave" else .55
			Models.lump(s,Vector3(cos(a)*r,.02,sin(a)*r*(.6 if kind!="column" else 1.)),Vector3(.20,.10,.15)*rng.randf_range(.7,1.4),Color("5f7a35"),rng,1,6)
	return s

# Snow lies on whatever looks up: a cushion over the top, a little wider than the stone, and on a fallen one along its back.
static func cap(s:Sheaf,kind:String,down:bool):
	var white=Color("e4ecf4")
	var top=-1e9
	for p in s.points: top=maxf(top,p.y)
	var a=Vector3(1e9,0,1e9)
	var b=-a
	for p in s.points: if p.y>top-(.10 if not down else .45):
		a=Vector3(minf(a.x,p.x),0,minf(a.z,p.z))
		b=Vector3(maxf(b.x,p.x),0,maxf(b.z,p.z))
	var half=(b-a)*.5+Vector3(.05,0,.05)
	var o=(a+b)*.5
	o.y=top-.05
	var high=.17 if kind!="cross" else .10
	var n=12
	var rings=[]
	for q in [[1.,-.05,.80],[1.06,.25,.94],[.80,.80,1.],[.0,1.,1.]]:
		var ring=[]
		for i in n:
			var t=i*TAU/n
			# a rounded box, not an oval: it has to cover the corners
			var v=Vector3(signf(cos(t))*pow(absf(cos(t)),.45),0,signf(sin(t))*pow(absf(sin(t)),.45))
			ring.append(s.dot(o+Vector3(v.x*half.x*q[0],q[1]*high,v.z*half.z*q[0]),(v*(1.-q[1])*.7+Vector3.UP*(.35+q[1])).normalized(),Shapes.shade(white,q[2])))
		rings.append(ring)
	for k in 3: for i in n:
		var out=Vector3(cos((i+.5)*TAU/n),1.,sin((i+.5)*TAU/n))
		s.face(rings[k][i],rings[k][(i+1)%n],rings[k+1][i],out)
		if k<2: s.face(rings[k][(i+1)%n],rings[k+1][(i+1)%n],rings[k+1][i],out)
# Sand against what stands in the wind: 0 by a grave, 1 by a column, 2 along a wall or a fallen column.
static func silt(k:int)->Sheaf:
	var s=Sheaf.new()
	var q=[[.85,.55,.20],[1.45,.95,.36],[1.9,.80,.34]][k]
	Models.dune(s,Vector3.ZERO,q[0],q[1],q[2],18)
	return s
const WIND=Vector2(.93,-.37)

# ---------- where ----------
var d
var map
var mark=Vector2.INF           # the landmark
var bases=[]
var got=[]                     # [place, radius] of what stands already
static func lay(hands):
	var me=load("res://rts/dressing/props.gd").new()
	me.d=hands
	me.map=hands.map
	me.mark=preload("res://rts/dressing/landmarks.gd").where(hands,hands.main.map_name)
	for b in hands.map.data.buildings: if b.type=="hq": me.bases.append(hands.map.pt(b.at))
	for what in SETS[hands.main.map_name]:
		me.kind_=what
		me.call(what)
func put(kind:String,k:int,p:Vector2,size:float,dir:Vector2)->bool:
	if not map.inside(p,2.) or map.solid[map.nearest(p)]!=0 or map.near_ore(p,1.) or map.sample(map.wet,p)<.6 or map.bridge_at(p,.3) or d.pads.any(func(q): return q[0].distance_to(p)<10.): return false
	d.place(Models.model(kind,k),p,size,dir,0.,false,d.main.solid if kind in STONE else d.main.leaf)
	d.count[kind]=d.count.get(kind,0)+1
	if Models.land()=="sand" and kind in STONE:
		var long=kind=="wall" or k==2 and kind=="column"
		if kind=="grave": d.place(Models.model("silt",0),p-WIND*.35*size,size,WIND)
		elif long: d.place(Models.model("silt",2),p+dir.orthogonal()*(.55 if dir.orthogonal().dot(WIND)<0. else -.55)*size,size*(.7 if kind=="wall" and k==2 else 1.),dir)
		else: d.place(Models.model("silt",1),p-WIND*.45*size,size,WIND)
	return true
# No room for what was asked: something this map has not got yet.
func other():
	for k in ["grave","mile","wall","sign"]:
		if k in tried or k in SETS[d.main.map_name]: continue
		tried.append(k)
		kind_=k
		call(k)
		return
var tried=[]
func tell(title:String,p:Vector2,dir:Vector2,r:=9.):
	d.told_.append(["p_"+title,p,dir])
	for q in map.images(p): got.append([q,r])
	d.keep(p,r*.6)
# The Duel stands as the owner has seen and approved it (25.12.2026): the place, and where it looks for the rest of its rules.
const SET_PLACES={"duel":{"graves":Vector2(-43,50),"wall":Vector2(38,-57),"sign":Vector2(-57,-17)}}
var kind_=""                   # what is being placed
# Far enough from what matters on the map and from the other places.
func clear(p:Vector2,r:float)->bool:
	if not map.inside(p,r+4.): return false
	for q in map.images(p):
		if mark!=Vector2.INF and q.distance_to(mark)<30.: return false
		for b in bases: if q.distance_to(b)<26.: return false
		for g in got: if q.distance_to(g[0])<g[1]+r+12.: return false
		if q!=p and q.distance_to(p)>.5 and q.distance_to(p)<r*2.+16.: return false          # its own twin
	return not d.pads.any(func(q): return q[0].distance_to(p)<r+11.) and not map.near_ore(p,r+1.5)
# Level, dry and empty: nothing solid, no scene, no high grass. Half the length along dir, half the width across.
func vacant(p:Vector2,dir:Vector2,long:float,wide:float,road:=1.2)->bool:
	if d.off_road(p)<wide+road: return false
	for g in map.data.get("groups",[]): if g.kind=="grass": for q in map.images(map.pt(g.at)): if q.distance_to(p)<float(g.radius)*4.+long*.6: return false
	for q in d.kept: if q[0].distance_to(p)<q[1]+wide: return false
	var h=map.height_at(p)
	for x in range(-3,4): for z in range(-2,3):
		var q=p+dir*(x/3.*long)+dir.orthogonal()*(z/2.*wide)
		if not map.inside(q,3.) or map.solid[map.nearest(q)]!=0 or map.near_ore(q,1.6) or map.sample(map.wet,q)<1.2 or absf(map.height_at(q)-h)>.16: return false
	return true
# Nothing tall between it and the camera, which looks down at 35 degrees from this side (YAW and PITCH of main.gd): trees, crystals,
# boulders, the brink of a cliff.
const CAMERA=Vector2(.574,.819)
func seen(p:Vector2,wide:float)->bool:
	var h=map.height_at(p)
	for i in range(1,11): if map.inside(p+CAMERA*i,1.) and map.height_at(p+CAMERA*i)-h>i*.70+.3: return false
	var side=CAMERA.orthogonal()
	for q in map.trees:
		var v=Vector2(q[0],q[1])-p
		var near=v.dot(CAMERA)
		if near>-.8 and near<10. and absf(v.dot(side))<wide+2.6: return false          # a crown is wide
	for q in map.ores:
		var v:Vector2=q.at-p
		var near=v.dot(CAMERA)
		if near>-.8 and near<18. and absf(v.dot(side))<wide+4.5: return false
	for q in map.stones:
		if q[3]<.9: continue
		var v=Vector2(q[0],q[2])-p
		var near=v.dot(CAMERA)
		if near>-.8 and near<q[3]*2.+1.5 and absf(v.dot(side))<wide+q[3]: return false
	return true
const ACROSS=Vector2(.707,-.707)          # from left to right on the screen
# The best of many places: how good a place is, is told by `worth`, the dear questions are asked only of the better ones.
func best(list:Array,long:float,wide:float,road:=1.2)->Array:
	var fixed=SET_PLACES.get(d.main.map_name,{}).get(kind_)
	if fixed!=null:
		list.sort_custom(func(a,b): return a[0].distance_squared_to(fixed)<b[0].distance_squared_to(fixed))
		for q in list.slice(0,60): if vacant(q[0],q[1],long*.8,wide*.8,minf(road,.3)): return q
	list.sort_custom(func(a,b): return a[2]>b[2])
	var dim=[]
	for q in list.slice(0,900):
		if not (clear(q[0],maxf(long,wide)) and vacant(q[0],q[1],long,wide,road) and seen(q[0],minf(long,5.))): continue
		if map.images(q[0]).all(func(o): return lit(o)) and not lost(q[0]): return q
		if dim.is_empty(): dim=q          # in the shade: only if there is no other
	return dim
# A dark stone on snow is not seen before a dark cliff.
func lost(p:Vector2)->bool:
	if Models.land()!="snow" or kind_!="mile": return false
	for i in range(1,10): if map.inside(p-CAMERA*i,1.) and map.height_at(p-CAMERA*i)-map.height_at(p)>.8: return true
	return false
# Not in the shadow of a cliff or a tree: main.gd turns the sun by -50, -24 degrees.
const SUN=Vector2(-.407,.913)
func lit(p:Vector2)->bool:
	var h=map.height_at(p)
	for i in range(1,13): if map.inside(p+SUN*i,1.) and map.height_at(p+SUN*i)-h>i*1.19+.4: return false
	for q in map.trees:
		var v=Vector2(q[0],q[1])-p
		var near=v.dot(SUN)
		if near>-1. and near<6. and absf(v.dot(SUN.orthogonal()))<2.: return false
	return true
func roadside(off:float,across:float)->Array:
	var out=[]
	for r in map.roads: for i in range(2,r.line.size()-2,2):
		var a:Vector2=r.line[i]
		var along:Vector2=(r.line[i+2]-r.line[i-2]).normalized()
		if absf(along.dot(ACROSS))<across: continue
		for side in [-1.,1.]: for k in [0.,2.,4.]:
			var p=a+along.orthogonal()*side*(off+k)
			out.append([p,along,absf(along.dot(ACROSS))*30.-p.length()*.12-k,along.orthogonal()*side])
	return out
# Where one road runs into another.
func forks()->Array:
	var out=[]
	for r in map.roads: for e in [r.line[0],r.line[r.line.size()-1]]:
		for o in map.roads:
			if o==r: continue
			for i in range(3,o.line.size()-3): if o.line[i].distance_to(e)<2.6 and not out.any(func(q): return q.distance_to(e)<8.):
				out.append(e)
				break
	return out
# What the ground tells: soot on ash, snow trodden down to the earth on snow.
func soot(p:Vector2,r:float):
	if d.main.biome=="ash": d.brush(p,r,func(far,_at): return Color(0,.20*(1.-smoothstep(r*.3,r,far)),0,.55*(1.-smoothstep(r*.2,r,far))))
	if d.main.biome=="snow": d.brush(p,r,func(far,at): return Color(0,(.60+.16*sin(at.x*1.7+at.y*.9)*sin(at.y*1.3))*(1.-smoothstep(r*.45,r,far)),0,0))
func grass(p:Vector2,r:float,n:int): if d.main.biome in ["green","snow"]: d.tufts(p,r,n,.8)

# ---------- what ----------
# What is left of a gate before a bridge.
func gate():
	var ends=[]
	for b in map.bridges: for side in [-1.,1.]:
		var e:Vector2=b.at+b.dir*side*(b.long*.5+3.2)
		if d.pads.any(func(q): return q[0].distance_to(e)<b.half+16.) or bases.any(func(q): return q.distance_to(e)<24.) or map.near_ore(e,5.): continue
		if got.any(func(q): return q[0].distance_to(e)<q[1]+16.): continue
		ends.append([e,b,side,(mark.distance_to(e) if mark!=Vector2.INF else 60.)*.0-e.length()*.1])
	if ends.is_empty(): return other()
	ends.sort_custom(func(a,b): return a[3]>b[3])
	var q0=ends[0]
	var b=q0[1]
	var out:Vector2=(q0[0]-b.at).normalized()
	var n=0
	for q in [[1.,0.,1],[-1.,0.,0],[1.,4.2,0],[-1.,4.4,2]]:
		for wide in [1.7,2.4,3.2]:
			if put("column",q[2],q0[0]+b.side*q[0]*(b.half+wide+(1.2 if q[2]==2 else 0.))+out*q[1],1.,out.rotated(.03*q[0]+(1.1 if q[2]==2 else 0.))):
				n+=1
				break
	if n: tell("gate",q0[0]+out*1.5,out)
# A few stones in two rows, facing one way.
func graves():
	var list=[]
	for b in map.bridges: for side in [-1.,1.]: for i in 16:
		var p=b.at+b.dir*side*(b.long*.5+9.)+Vector2.from_angle(i*TAU/16.)*6.
		list.append([p,Vector2(-.6,.8),40.-p.length()*.1,0])
	for g in map.data.get("groups",[]): if g.kind in ["dead","grove","pines"]: for i in 20:
		var c=map.pt(g.at)
		for k in [5.,8.,11.]:
			var p=c+Vector2.from_angle(i*TAU/20.)*(float(g.radius)*4.*.8+k)
			list.append([p,Vector2(-.6,.8),(30. if g.kind=="dead" else 18.)-p.length()*.08-k*.5,0])
	# by a road, where every wood stands in the shadow of a cliff
	for q in roadside(8.,.0): list.append([q[0],Vector2(-.6,.8),4.-q[0].length()*.05,0])
	var own=SET_PLACES.get(d.main.map_name,{}).get("graves")
	if own!=null: for i in 25: list.append([own+Vector2(i%5-2,i/5-2),Vector2(-.6,.8),0.,0])
	var q=best(list,4.2,3.2)
	if q.is_empty(): return other()
	var face=Vector2(.80,.60)
	var side=face.orthogonal()
	var kinds=[0,3,1,5,4,0,2] if hash(d.main.map_name)%2 else [1,5,4,2,0,3,1]
	var n=0
	for row in 2: for i in 4:
		if row==1 and i==3: continue
		var p:Vector2=q[0]+side*((i-1.5)*1.75+row*.6)*lerpf(1.,big(),.8)+face*(row*2.3-1.1)*lerpf(1.,big(),.8)+Vector2(.12*sin(n*3.),.12*cos(n*5.))
		if n==5: put("cross",0,p,1.25*big() if d.main.map_name!="duel" else 1.,face.rotated(PI*.5+.12))
		else: put("grave",kinds[n],p,(1.18*big() if d.main.map_name!="duel" else .92)+.08*sin(n*2.),face.rotated(PI*.5+.07*sin(n*4.)))
		d.brush(p+face*.9,1.1,func(far,_at): return Color(0,.45*(1.-smoothstep(.4,1.1,far)),0,0))
		grass(p,.45,2)
		n+=1
	soot(q[0],5.)
	tell("graves",q[0],face,5.)
# One, at the side of the road: somebody did not get there.
func grave():
	var q=best(roadside(3.4,.2),1.8,1.6,.3)
	if q.is_empty(): return other()
	var face=Vector2(.75,.66)
	put("cross",0,q[0],1.75*lerpf(1.,big(),.7),face.rotated(PI*.5+.1))
	put("grave",3,q[0]+face.orthogonal()*1.9*lerpf(1.,big(),.6)-face*.3,1.35*big(),face.rotated(PI*.5-.2))
	d.brush(q[0]+face*.8,1.3,func(far,_at): return Color(0,.5*(1.-smoothstep(.4,1.3,far)),0,0))
	for i in 3: d.lie("block",i,q[0]+face*1.1+face.orthogonal()*(i*.9-.2),.6,face.orthogonal().rotated(.2*i))      # a border of stones
	grass(q[0],.7,4)
	soot(q[0],3.)
	tell("grave",q[0],face,2.)
# Where roads part; its boards are turned to whoever looks from above.
func sign():
	var list=[]
	for j in forks(): for i in 24:
		var v=Vector2.from_angle(i*TAU/24.+.4)
		for r in [3.4,4.2]: list.append([j+v*r,ACROSS,20.-j.length()*.08-r+v.dot(Vector2(-.707,-.707))*2.,(-v)])
	var q=best(list,.7,.6,-.4)
	if q.is_empty(): return other()
	put("sign",0,q[0],2.05,ACROSS.rotated(.25))
	grass(q[0],.5,4)
	d.lie("scree",0,q[0]+Vector2(.3,.2),.5,Vector2(1,0))
	soot(q[0],2.4)
	tell("sign",q[0],q[3],1.5)
# The fire of an old camp was lived at: a lean-to with its back to the wind, water in barrels.
func camp():
	var list=[]
	for q in d.told_: if q[0]=="camp": for i in 32:
		var v=Vector2.from_angle(i*TAU/32.)
		# behind the fire as the camera sees it: its open side is seen
		list.append([q[1]+v*7.,v.orthogonal(),v.dot(Vector2(-.707,-.707))*10.,-v,q[1]])
	list.sort_custom(func(a,b): return a[2]>b[2])
	for q in list:
		if map.solid[map.nearest(q[0])]!=0 or map.near_ore(q[0],2.2) or absf(map.height_at(q[0])-map.height_at(q[4]))>.1 or not d.open(q[0],.9) or not seen(q[0],1.5): continue
		if mark!=Vector2.INF and map.images(q[0]).any(func(o): return o.distance_to(mark)<24.): continue
		var side:Vector2=q[3].orthogonal()
		if not put("tent",0,q[0],1.25,side): continue
		put("barrel",0,q[0]+side*2.5+q[3]*.5,1.,q[3])
		put("barrel",0,q[0]+side*3.1-q[3]*.2,.94,q[3].rotated(1.))
		tell("camp",q[4],q[3],4.)
		return
	other()          # no fire was left on this map, or no room by it
# The wall of a yard along the road: the house is gone, the wall fell where carts have cut the corner.
func wall():
	var q=best(roadside(6.5,.45),6.6,2.8)
	if q.is_empty(): return other()
	var c:Vector2=q[0]
	var along:Vector2=q[1]
	var away:Vector2=q[3]
	for i in 6:
		var k=[0,1,2,1,0,1][i]
		put("wall",k,c+along*(i*2.32-5.8)+away*(.10*sin(i*2.)+(.35 if k==2 else 0.)),[1.,1.,1.05,.97,1.,.9][i],along if i!=5 else along.rotated(.35))
	put("wall",1,c-along*6.8+away*1.5,.95,away)
	for e in [[.4,1.7,.75],[1.5,-1.5,.6],[-.6,2.6,.5]]: put("wall",2,c+along*e[0]+away*e[1],e[2],Vector2.from_angle(e[0]*3.))
	for i in 4: d.lie("block",i,c+along*(-3.6+i*1.15)+away*2.9,1.,along.rotated(.1*sin(i*3.)))
	for i in 7: grass(c+along*(i*2.-6.)+away*.5,.5,3)
	soot(c,6.)
	tell("wall",c,along,7.)
# Open ground, not at a road: two rows of columns, half of them down.
func field(long:float,wide:float)->Array:
	var list=[]
	for x in range(-14,15): for z in range(-14,15):
		var p=Vector2(x,z)*6.+Vector2(1.3,-.7)
		if p.length()<22.: continue
		list.append([p,ACROSS.rotated(.2),-absf(p.length()-46.)*.2-minf(8.,d.off_road(p))*.2,0])
	return best(list,long,wide,2.)
func temple(): columns([[0,0],[1,1],[2,0],[3,2],[4,0],[5,2],[6,1],[7,0]],"temple",[0,2,0,0,2,0,2,0])
func fallen(): columns([[0,0],[1,1],[2,0],[3,2],[4,0],[5,2],[6,1],[7,0]],"fallen",[2,2,0,2,-1,2,2,2])
func columns(_plan:Array,title:String,kinds:Array):
	var q=field(6.4,4.2)
	if q.is_empty(): return other()
	var along:Vector2=q[1]
	var side=along.orthogonal()
	for i in 8:
		if kinds[i]<0:
			put("wall",2,q[0]+along*((i%4)*3.6-5.4)+side*(2.7 if i>3 else -2.7),1.,along)
			continue
		put("column",kinds[i],q[0]+along*((i%4)*3.6-5.4)+side*(2.7 if i>3 else -2.7),[1.18,1.12,1.24,1.15][i%4],along.rotated(.05*sin(i*3.) if kinds[i]!=2 else sin(i*5.)*1.2))
	# the floor between them: our own cut stones, sunk
	for i in 7: d.lie("block",i%4,q[0]+along*(i*1.7-5.)+side*(1.1*sin(i*2.4)),.95,along.rotated(.12*sin(i*4.)))
	for i in 3: put("wall",2,q[0]+along*(i*3.2-3.)+side*(1.5-i*1.4),.6,Vector2.from_angle(i*2.))
	for i in 8: grass(q[0]+along*(i*1.6-5.6)+side*2.*sin(i*3.),.7,2)
	soot(q[0],8.)
	tell(title,q[0],along,7.)
# A stone at the road that counted the miles: people have piled others at its foot.
func mile():
	var q=best(roadside(3.6,.0),1.6,1.4,.4)
	if q.is_empty(): return other()
	put("column",1,q[0],1.38*big(),q[1])
	for i in 4: d.lie("block",i,q[0]+Vector2.from_angle(i*1.7+.5)*1.35,.7,Vector2.from_angle(i*2.3))
	put("wall",2,q[0]+q[1]*1.9,.55,q[1])
	grass(q[0],.8,4)
	soot(q[0],3.)
	tell("mile",q[0],q[1],2.)
# What a tank leaves of worked stone: lumps with fresh faces, none higher than a track climbs. No moss on them yet.
static func rubble(kind:String,k:int)->Sheaf:
	var rng=Models.dice(800+k*7+kind.length())
	var s=Sheaf.new()
	var st=Shapes.begin()
	var half={"wall":[1.2,.42],"column":[1.7,.5],"grave":[.65,.45]}[kind]
	if kind=="wall" and k==2: half=[.75,.6]
	for i in {"wall":15,"column":17,"grave":8}[kind]:
		var u=rng.randf_range(-1.,1.)
		var size=Vector3(rng.randf_range(.22,.52),rng.randf_range(.10,.24),rng.randf_range(.18,.38))*(1. if kind!="grave" else .72)
		Shapes.brick(st,Shapes.at(Vector3(u*half[0],-.03,rng.randf_range(-1.,1.)*half[1]),rng.randf()*TAU,Vector3(rng.randf_range(-.18,.18),0,rng.randf_range(-.18,.18))),size,.04,Shapes.shade(tone(),rng.randf_range(.80,1.16)),rng,{"dark":.66,"edge":.03,"gain":1.14,"spread":.12})
	s.take(st)
	for i in 22: Models.lump(s,Vector3(rng.randf_range(-1.15,1.15)*half[0],.0,rng.randf_range(-1.3,1.3)*half[1]),Vector3(.09,.05,.08)*rng.randf_range(.6,1.5),Shapes.shade(tone(),rng.randf_range(.70,1.10)),rng,0,5)
	return s
