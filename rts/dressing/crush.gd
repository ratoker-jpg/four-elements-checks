extends Node
# What a tank does to the things people have left: wood splits and is pressed into the ground, a rusted hull gives way under a heavy
# machine and only rocks under a light one. It stays so to the end of the match. Only a picture: no machine is slowed or turned, no
# shot is stopped, nothing here draws lots of the match.
#   Dressing.lay() makes one for a map and tells it what lies there; follow(sim) at the start of every match makes all whole again.
# As with bushes (rts/woods_view.gd) what is broken out of sight is shown when the place is seen: it must not tell where a foe drives.
const Models=preload("res://rts/dressing/models.gd")
const Props=preload("res://rts/dressing/props.gd")
# kind -> [how near the middle of a machine has to come besides half its width, does it take a heavy one]
const KINDS={"log":[.55,false],"planks":[.45,false],"stores":[.35,false],"peg":[.10,false],"fire":[.45,false],"sand":[.30,false],"drift":[.55,false],"hulk":[.75,true],
	"wall":[.30,false],"column":[.25,false],"grave":[.20,false],"cross":[.15,false],"tent":[.70,false],"barrel":[.15,false],"sign":[.10,false]}
const CHIPS={"log":["9a7348","c9a26c"],"planks":["a5835a","d0ab74"],"stores":["5f6b45","a5835a"],"peg":["b08c5c","e0592a"],"fire":["2b2422","6f6a66"],"sand":["c4a36a","b8975f"],"drift":["cfd8e4","eef3f8"],"hulk":["7d4a2e","3b3533"],"wall":["9d968c","6f6a62"],"column":["9d968c","6f6a62"],"grave":["9d968c","6f6a62"],"cross":["6f5a45","9a7b58"],"tent":["8a8262","6d5238"],"barrel":["75503c","5c5450"],"sign":["86684a","b08c62"]}
const CELL=4.
const GONE=Transform3D(Vector3(.0001,0,0),Vector3(0,.0001,0),Vector3(0,0,.0001),Vector3(0,-60,0))
var stage
var sim
var list=[]              # {at, kind, whole:MultiMesh, i, broken:MultiMesh, j, xf, state 0 whole 1 broken, late}
var cells={}
var rocking={}           # number -> seconds
var turn=0
var broken_total=0

# Everything of these kinds that stands in the batches given.
func take(main,nodes:Array):
	stage=main
	var known={}
	for kind in KINDS: for k in 6:
		var key=Models.land()+kind+str(k)
		if Models.made.has(key): known[Models.made[key]]=[kind,k]
	for n in nodes:
		if not n is MultiMeshInstance3D or not known.has(n.multimesh.mesh): continue
		var what=known[n.multimesh.mesh]
		var mm:MultiMesh=n.multimesh
		var other=MultiMesh.new()
		other.transform_format=MultiMesh.TRANSFORM_3D
		other.use_colors=true
		other.mesh=wreckage(what[0],what[1])
		other.instance_count=mm.instance_count
		var node=MultiMeshInstance3D.new()
		node.name=String(n.name)+"_broken"
		node.multimesh=other
		node.material_override=stage.leaf if what[0] in Props.STONE else n.material_override
		node.set_meta("skin","leaf")
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb=n.get_aabb().grow(1.)
		node.visible=false          # nothing of it is broken yet: the card need not go through what lies hidden
		n.get_parent().add_child(node)
		for i in mm.instance_count:
			var xf=mm.get_instance_transform(i)
			other.set_instance_transform(i,GONE)
			other.set_instance_color(i,mm.get_instance_color(i))
			var one={"at":Vector2(xf.origin.x,xf.origin.z),"kind":what[0],"whole":mm,"i":i,"node":node,"broken":other,"xf":xf,"state":0,"late":false}
			var c=Vector2i((one.at/CELL).floor())
			if not cells.has(c): cells[c]=[]
			cells[c].append(list.size())
			list.append(one)

func follow(match_):
	sim=match_
	for n in list.size(): if list[n].state or list[n].late or rocking.has(n): mend(list[n])
	rocking.clear()
	broken_total=0
func mend(q):
	q.state=0
	q.late=false
	q.whole.set_instance_transform(q.i,q.xf)
	q.broken.set_instance_transform(q.i,GONE)
	q.node.visible=false

func _process(dt:float):
	if sim==null or not is_instance_valid(sim) or list.is_empty(): return
	turn+=1
	var units:Array=sim.fleet.units
	for u in range(turn%3,units.size(),3):
		var m=units[u]
		if m.v.length_squared()<.2: continue
		var heavy=bool(m.get("heavy"))
		var c=Vector2i((m.p/CELL).floor())
		for x in range(c.x-1,c.x+2): for y in range(c.y-1,c.y+2):
			var here=cells.get(Vector2i(x,y))
			if here==null: continue
			for n in here:
				var q=list[n]
				if q.state or q.late: continue
				var rule=KINDS[q.kind]
				if m.p.distance_to(q.at)>m.half_w+rule[0]: continue
				if rule[1] and not heavy:
					if not rocking.has(n): rocking[n]=0.
				elif seen(q.at): smash(n,m.v,true)
				else: q.late=true
	if turn%20==0: for n in list.size(): if list[n].late and seen(list[n].at): smash(n,Vector2.ZERO,false)
	for n in rocking.keys():
		rocking[n]+=dt
		var t:float=rocking[n]
		var q=list[n]
		if t>1.1 or q.state:
			if not q.state: q.whole.set_instance_transform(q.i,q.xf)
			rocking.erase(n)
			continue
		var tilt=.045*sin(t*13.)*(1.-t/1.1)
		q.whole.set_instance_transform(q.i,Transform3D(q.xf.basis*Basis(Vector3.BACK,tilt)*Basis(Vector3.RIGHT,tilt*.6),q.xf.origin))
func seen(p:Vector2)->bool:
	var v=sim.vision
	return v==null or v.lit(sim.player,p)>0

func smash(n:int,way:Vector2,fresh:bool):
	var q=list[n]
	q.state=1
	q.late=false
	broken_total+=1
	q.whole.set_instance_transform(q.i,GONE)
	q.broken.set_instance_transform(q.i,q.xf)
	q.node.visible=true
	var view=sim.woods.view if sim.woods else null
	if not fresh or view==null or not sim.on_screen(q.at): return
	# splinters fly as leaves do, in the colour of what broke
	var rng=view.rng
	var inks=CHIPS[q.kind].map(func(c): return Color(c))
	var go=way.normalized() if way!=Vector2.ZERO else Vector2.ZERO
	for i in (9 if q.kind=="peg" else 16):
		var a=rng.randf()*TAU
		var out=Vector2.from_angle(a)*rng.randf_range(.8,2.8)+go*rng.randf_range(.4,2.2)
		var slot=view.next_leaf
		view.leaf(q.xf.origin+Vector3(cos(a)*.6,rng.randf_range(.1,.4),sin(a)*.4),Vector3(out.x,rng.randf_range(1.2,3.4),out.y))
		view.leaves.multimesh.set_instance_color(slot,inks[i%2].lerp(inks[1],rng.randf()*.5))

# The same thing run over: cut into lengths that lie apart, pressed flat, with splinters between them.
static var flat_={}
static func wreckage(kind:String,k:int)->ArrayMesh:
	var key=Models.land()+kind+str(k)
	if flat_.has(key): return flat_[key]
	if kind=="hulk":
		var flat=Models.hulk_flat()
		for i in flat.uv2s.size(): flat.uv2s[i]=Vector2(-1.,0.)
		flat_[key]=Models.still(flat).mesh()
		return flat_[key]
	if kind in Props.STONE:
		flat_[key]=Models.still(Props.rubble(kind,k)).mesh()
		return flat_[key]
	var rng=Models.dice(300+k+kind.length()*7)
	var s=load("res://rts/dressing/models.gd").call(kind,k)
	var low:float={"hulk":.26,"sand":.35,"drift":.30,"peg":.20,"stores":.24,"fire":.55,"wall":.20,"column":.09,"grave":.18,"cross":.14,"tent":.14,"barrel":.24,"sign":.12}.get(kind,.34)
	var wide:float={"hulk":1.16,"sand":1.35,"drift":1.18,"fire":1.16}.get(kind,1.08)
	var part={"log":.62,"planks":.55,"stores":.32,"hulk":1.15,"wall":.55,"column":.45,"grave":.42,"cross":.5,"tent":.9,"barrel":.30,"sign":.45}.get(kind,9.)
	var moves={}
	for i in s.points.size():
		var p:Vector3=s.points[i]
		# a triangle keeps together: its corners stand one after another, so the first of the three decides
		var lead:Vector3=s.points[i-i%3] if s.uv2s[i].x<.5 else Vector3.ZERO      # moss shares its corners and stays in one piece
		var c=Vector2i(floori(lead.x/part),floori(lead.z/part) if kind in ["stores","hulk","wall","column","grave","cross","tent","barrel","sign"] else 0)
		if not moves.has(c): moves[c]=[rng.randf_range(-.34,.34)*(.62 if kind=="hulk" else 1.),Vector3(rng.randf_range(-.10,.10),0,rng.randf_range(-.20,.20)),rng.randf_range(.75,1.2)]
		var mid=Vector3((c.x+.5)*part,0,0) if part<9. else Vector3.ZERO
		var q=(p-mid).rotated(Vector3.UP,moves[c][0])+mid+moves[c][1]
		s.points[i]=Vector3(q.x*wide,maxf(.012,q.y*low*moves[c][2]),q.z*wide)
		s.colors[i]=Color(Shapes.shade(s.colors[i],.90),s.colors[i].a) if s.uv2s[i].x<.5 else s.colors[i]
	if kind in ["log","planks","stores","peg"]:
		var inks=CHIPS[kind].map(func(q): return Color(q))
		for i in 18:
			var p=Vector3(rng.randf_range(-1.2,1.2)*(.5 if kind in ["stores","peg"] else 1.),.03,rng.randf_range(-.5,.5))
			var v=Vector3.RIGHT.rotated(Vector3.UP,rng.randf_range(-.8,.8))*rng.randf_range(.07,.20)
			var w=v.cross(Vector3.UP).normalized()*rng.randf_range(.015,.035)
			var c=inks[i%2]
			s.flat(p-v,p+w,p+v+Vector3.UP*.03,Vector3.UP,c,c,Shapes.shade(c,1.1),1)
			s.flat(p-v,p-w,p+v+Vector3.UP*.03,Vector3.UP,Shapes.shade(c,.8),Shapes.shade(c,.8),c,1)
	if kind in Models.WIDE: for i in s.uv2s.size(): s.uv2s[i]=Vector2(-1.,0.)
	flat_[key]=Models.still(s).mesh()
	return flat_[key]
