extends Node3D
# Druse in a bed of dark rock: 5..9 large crystals, nothing scattered around.
# set_amount(0..1): the small ones go first, the main one shrinks last, the rock stands.
# After the last crystal the rock crumbles into the ground (CRUMBLE s), then `depleted` is sent and the node is gone.
# endless: the deposit never shrinks and never disappears.
signal crumbling(progress:float)
signal depleted
const CRUMBLE=1.9
@export var endless:=false
var dying:=-1.        # seconds since the last crystal, below 0 while there is ore
var rock:MeshInstance3D
var puffs=[]
@export_range(2.5,12.) var diameter=3.0
var variant=0
## tiny, small, medium, large, huge, endless: size and stock come from ore_classes.json. Empty: the old way, by `diameter`.
@export var klass:=""
var stock:=0.         # raw material when full, below 0 without end
static var table:Dictionary
static var looks={}   # class and variant -> [rock, all crystals in one mesh, single crystals]
static func classes()->Dictionary:
	if table.is_empty(): table=JSON.parse_string(FileAccess.get_file_as_string("res://ore_classes.json"))
	return table
func of_class(title:String):
	klass=title
	diameter=classes()[title].diameter
	stock=classes()[title].stock
	endless=stock<0.
var remaining=3
var gems=[]
var glow
static var gem_mesh:ArrayMesh
static var broken_mesh:ArrayMesh

# Lumps on the conveyor of the separator.
static func prism(broken=false):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts=[]
	for j in 6:
		var a=j*TAU/6
		var p=Vector3(cos(a),0,sin(a))
		var y=1.77+.135*cos(a+.6)
		pts.append([p*.94,p*.99+Vector3.UP*y])
	for j in 6:
		var a=pts[j]
		var b=pts[(j+1)%6]
		var tone=[.08,.54,.23,.9,.42,.76][j]
		var bottom=Color("2b8fcf").lerp(Color("93eeff"),tone)
		var upper=Color("66bbf3").lerp(Color("edffff"),tone)
		for v in [a[0],b[0],a[1],b[0],b[1],a[1]]:
			st.set_uv(Vector2(float(v==b[0] or v==b[1]),0))
			st.set_color(bottom if v.y==0 else upper)
			st.add_vertex(v)
		var peak=Vector3(.17,1.81 if broken else 2.4,-.14)
		for v in [a[1],b[1],peak]:
			st.set_uv(Vector2(.5,1))
			st.set_color(Color("99d6ff").lerp(Color("faffff"),tone) if v!=peak else Color.WHITE)
			st.add_vertex(v)
		for v in [b[0],a[0],Vector3.ZERO]:
			st.set_color(bottom)
			st.add_vertex(v)
	st.generate_normals()
	var mesh=st.commit()
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://ore.gdshader")
	mesh.surface_set_material(0,mat)
	return mesh

static func crystal(parent,i,broken=false):
	if not gem_mesh:gem_mesh=prism()
	if broken and not broken_mesh:broken_mesh=prism(true)
	var n=MeshInstance3D.new()
	n.mesh=broken_mesh if broken else gem_mesh
	parent.add_child(n)
	n.rotation.y=2.4*i
	return n

# x, z, radius, height, lean x, lean z. The first one is the main crystal.
const SETS=[
	[[0,-.06,.56,2.75,.12,-.04],[-.60,.10,.40,1.95,-.40,.06],[.60,-.10,.38,1.85,.42,-.10],[-.22,-.58,.36,2.05,-.16,-.30],[.36,.50,.30,1.62,.30,.50],[-.34,.56,.25,1.34,-.30,.52],[.92,.34,.23,1.25,.70,.30],[-.95,-.34,.24,1.2,-.62,-.18]],
	[[.12,0,.54,2.5,.30,-.06],[-.50,-.16,.42,2.1,-.14,-.12],[.36,.52,.28,1.5,.30,.44],[-.46,.50,.25,1.3,-.34,.42],[.86,-.22,.28,1.3,.62,-.2]],
	[[0,0,.60,2.6,-.06,-.06],[-.66,.16,.38,1.55,-.52,.12],[.66,.12,.39,1.75,.48,.08],[.05,-.60,.34,1.9,.06,-.36],[.10,.62,.28,1.5,.08,.46],[-.60,-.50,.28,1.4,-.46,-.32],[.60,-.48,.27,1.35,.46,-.36]]]

static var grown:=false        # crystals of rts/nature/crystals.gd in place of the plain ones
func seat(q,i)->Array:
	# behind, where the rock is tall, crystals stand closer to upright and do not pierce it
	if i>0 and .5-.6*sin(atan2(q[1],q[0])+.5)>.15:
		q=q.duplicate()
		q[0]*=.82
		q[1]*=.82
		q[4]*=.4
		q[5]*=.4
	if endless and diameter>=10.:
		q=q.duplicate()
		q[3]*=1.28 if i==0 else .86
	return q
func grow(q,i):
	q=seat(q,i)
	var st=Shapes.begin()
	crystal_body(st,Vector3(q[4],1,q[5]),q[2],q[3],i*1.3+variant,i*3.+variant)
	var n=MeshInstance3D.new()
	n.mesh=st.commit()
	n.material_override=gem_material()
	n.position=Vector3(q[0],.16,q[1])
	add_child(n)
	gems.append(n)
# Uneven hexagon, waisted at the foot, with a long off-centre point.
static func crystal_body(st,dir,r,height,spin,id):
	if grown:
		preload("res://rts/nature/crystals.gd").body(st,dir,r,height,spin,id)
		return
	var up=dir.normalized()
	var x=up.cross(Vector3.FORWARD).normalized()
	var z=x.cross(up)
	var low=[]
	var top=[]
	var tones=[.10,.80,.34,1.,.22,.58]
	var slant=id*2.3
	for i in 6:
		var a=spin+(i+.26*sin(i*2.6+id))*TAU/6.
		var side=(x*cos(a)+z*sin(a))*r*(1.+.10*sin(i*3.1+id))
		low.append(side*.74)
		top.append(side+up*(height-r*(1.35+.42*cos(a-slant))))
	var tip=up*height+(x*cos(slant)+z*sin(slant))*r*.34
	for i in 6:
		var j=(i+1)%6
		var h0=top[i].dot(up)/height
		var h1=top[j].dot(up)/height
		Druse.facet(st,[low[i],top[i],top[j],low[j]],tones[(i+int(id))%6]*.85,[0.,h0,h1,0.],id)
		Druse.facet(st,[top[i],tip,top[j]],minf(1.,tones[(i+int(id)+2)%6]*.75+.22),[h0,1.,h1],id)
static var stone_skin:ShaderMaterial
static var shared_gem:ShaderMaterial
static func gem_material():
	if not shared_gem:
		shared_gem=ShaderMaterial.new()
		shared_gem.shader=preload("res://crystal.gdshader")
	return shared_gem

func bed():
	var rng=RandomNumberGenerator.new()
	rng.seed=60+variant*7
	var st=Shapes.begin()
	var dark=Color("4d4951")
	var moss=Shapes.ink("moss",Color("5f7330"))
	# every stone knows when and how deep it goes
	var fate=func(height:float,out:Vector3):
		st.set_uv(Vector2(rng.randf_range(0.,.46),height+.5))
		st.set_uv2(Vector2(out.x,out.z)*rng.randf_range(-.12,.05))
	# floor of the nest, then a broken ring that is higher behind
	for i in 7:
		var a=i*TAU/7+rng.randf()*.4
		var p=Vector3(cos(a),0,sin(a))*(.62 if i else 0.)
		fate.call(.4,p)
		Shapes.block(st,Shapes.at(p+Vector3.DOWN*.12,rng.randf()*TAU,Vector3(rng.randf_range(-.1,.1),0,rng.randf_range(-.1,.1))),Vector3(1.0,.30+.1*rng.randf(),1.0),.1,Shapes.shade(dark,.72),rng,{"dark":.6,"edge":.03})
	var n=9+variant%3
	for i in n:
		var a=i*TAU/n+rng.randf_range(-.12,.12)
		var rear=clampf(.5-.6*sin(a+.5),0.,1.)
		var r=rng.randf_range(1.12,1.28)
		var tall=rng.randf_range(.30,.5)+.75*rear
		var opt={"low":0.,"dark":.55,"edge":.035,"gain":1.2,"spread":.13}
		if i%3==0: opt.top=moss
		fate.call(tall+.2,Vector3(cos(a),0,sin(a)))
		Shapes.block(st,Shapes.at(Vector3(cos(a)*r,-.12,sin(a)*r),-a,Vector3(0,0,rng.randf_range(.02,.2))),Vector3(rng.randf_range(.62,.86),tall+.2,rng.randf_range(.72,1.02)),.16,dark.lerp(Color("5f5857"),rng.randf()),rng,opt)
	for i in n:
		if rng.randf()<.35: continue
		var a=(i+.5)*TAU/n+rng.randf_range(-.1,.1)
		var r=rng.randf_range(1.5,1.68)
		var opt={"low":0.,"dark":.55,"edge":.03,"gain":1.2}
		if i%4==1: opt.top=moss
		fate.call(.42,Vector3(cos(a),0,sin(a)))
		Shapes.block(st,Shapes.at(Vector3(cos(a)*r,-.1,sin(a)*r),-a+rng.randf_range(-.4,.4)),Vector3(rng.randf_range(.34,.5),rng.randf_range(.26,.42),rng.randf_range(.4,.62)),.1,dark.lerp(Color("5f5857"),rng.randf()),rng,opt)
	var node=MeshInstance3D.new()
	node.mesh=st.commit()
	if not stone_skin:
		stone_skin=ShaderMaterial.new()
		stone_skin.shader=preload("res://bed.gdshader")
	node.material_override=stone_skin
	add_child(node)
	rock=node

# While nothing is mined the crystals are one mesh, single ones appear with the first load taken.
var whole:MeshInstance3D
static func look(title:String,v:int)->Array:
	var key=title+str(v)
	if not looks.has(key):
		var all=Shapes.begin()
		var parts=[]
		var set_=OreForms.gems(title,v)
		for i in set_.size():
			var q=set_[i]
			var st=Shapes.begin()
			crystal_body(st,Vector3(q[4],1,q[5]),q[2],q[3],i*1.3+v,i*3.+v)
			var mesh=st.commit()
			var at=Vector3(q[0],.1 if title=="tiny" else .16,q[1])
			parts.append([mesh,at])
			all.append_from(mesh,0,Transform3D(Basis(),at))
		looks[key]=[OreForms.bed(title,v),all.commit(),parts]
	return looks[key]
func show_class():
	var v=variant%int(OreForms.VARIANTS[klass])
	if klass=="medium":
		bed()
		for i in SETS[v].size(): grow(SETS[v][i],i)
		for g in gems: g.visible=false
		whole=MeshInstance3D.new()
		var key="whole"+str(variant)
		if not looks.has(key):
			var all=Shapes.begin()
			for g in gems: all.append_from(g.mesh,0,g.transform)
			looks[key]=all.commit()
		whole.mesh=looks[key]
	else:
		var parts=look(klass,v)
		if not stone_skin:
			stone_skin=ShaderMaterial.new()
			stone_skin.shader=preload("res://bed.gdshader")
		rock=MeshInstance3D.new()
		rock.mesh=parts[0]
		rock.material_override=stone_skin
		add_child(rock)
		whole=MeshInstance3D.new()
		whole.mesh=parts[1]
	whole.material_override=gem_material()
	add_child(whole)
# The same deposit with crystals of the other kind (rts/nature): only the meshes change, what is mined stays mined.
func regrow():
	var v=variant%int(OreForms.VARIANTS[klass]) if klass else 0
	if klass!="medium":
		if klass=="": return
		var parts=look(klass,v)
		if whole: whole.mesh=parts[1]
		for i in gems.size(): gems[i].mesh=parts[2][i][0]
		return
	var key="gems"+str(variant)
	if not looks.has(key):
		var list=[]
		for i in SETS[v].size():
			var q=seat(SETS[v][i],i)
			var st=Shapes.begin()
			crystal_body(st,Vector3(q[4],1,q[5]),q[2],q[3],i*1.3+variant,i*3.+variant)
			list.append(st.commit())
		looks[key]=list
	for i in gems.size(): gems[i].mesh=looks[key][i]
	if whole==null: return
	key="whole"+str(variant)
	if not looks.has(key):
		var all=Shapes.begin()
		for g in gems: all.append_from(g.mesh,0,g.transform)
		looks[key]=all.commit()
	whole.mesh=looks[key]
func split():
	if whole==null: return
	whole.queue_free()
	whole=null
	if gems.is_empty():
		for q in look(klass,variant%int(OreForms.VARIANTS[klass]))[2]:
			var n=MeshInstance3D.new()
			n.mesh=q[0]
			n.material_override=gem_material()
			n.position=q[1]
			add_child(n)
			gems.append(n)

func _ready():
	scale=Vector3.ONE*diameter/3
	var point=Marker3D.new()
	point.name="MiningPoint"
	point.position.z=1.42+3.0/scale.z
	add_child(point)
	if klass:
		show_class()
		lamp()
		set_amount(1.)
		return
	bed()
	var set_=SETS[variant%SETS.size()]
	var count=set_.size() if diameter>3.6 else mini(5,set_.size())
	if diameter>5.: count=set_.size()
	for i in count: grow(set_[i],i)
	lamp()
	set_amount(1.)
func lamp():
	glow=OmniLight3D.new()
	glow.position=Vector3(0,.62,.25)
	glow.light_color=Color("3fb4ff")
	glow.omni_range=1.75*scale.x
	glow.light_specular=0.
	glow.visible=not klass in ["tiny","small"]
	add_child(glow)

func set_amount(amount:float):
	if dying>=0.: return
	amount=1. if endless else clampf(amount,0.,1.)
	remaining=int(ceil(amount*3-.001))
	if whole:
		if amount>=1.: return
		split()
	# order: smallest first
	var order=gems.duplicate()
	order.sort_custom(func(a,b): return gems.find(a)>gems.find(b))
	var n=order.size()
	var q=(1.-amount)*(n+1.5)
	for i in n:
		var span=1.5 if i<n-1 else 2.5
		var k=1.-clampf((q-i)/span,0.,1.)
		order[i].visible=k>.02
		order[i].scale=Vector3.ONE*maxf(.02,pow(k,.75))
	glow.light_energy=1.7*smoothstep(0.,.5,amount)
	if amount<=0.: crumble()

func crumble():
	dying=0.
	glow.visible=false
	for g in gems: g.visible=false
	var rng=RandomNumberGenerator.new()
	rng.seed=7+variant
	var quad=QuadMesh.new()
	quad.size=Vector2(2,2)
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://dust.gdshader")
	for i in 11:
		var n=MeshInstance3D.new()
		n.mesh=quad
		n.material_override=mat
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a=i*2.4+rng.randf()*.5
		var reach=rng.randf_range(.5,1.45)
		n.set_instance_shader_parameter("seed",i*1.7)
		n.set_instance_shader_parameter("floor_y",global_position.y)
		n.visible=false
		add_child(n)
		# node, start, life, place, size
		puffs.append([n,rng.randf_range(.1,.75),rng.randf_range(.85,1.15),Vector3(cos(a)*reach,.22,sin(a)*reach),rng.randf_range(.45,.75)])

func _process(dt:float):
	if dying<0.: return
	dying+=dt
	var q=clampf(dying/CRUMBLE,0.,1.)
	rock.set_instance_shader_parameter("sink",minf(1.,q*1.14))
	for f in puffs:
		var age=(dying-f[1])/minf(f[2],CRUMBLE-f[1])
		f[0].visible=age>0. and age<1.
		if not f[0].visible: continue
		f[0].set_instance_shader_parameter("age",age)
		f[0].position=f[3]*(1.+.22*age)+Vector3.UP*.55*age
		f[0].scale=Vector3.ONE*f[4]*(.7+.8*sqrt(age))
	crumbling.emit(q)
	if q>=1.:
		set_process(false)
		depleted.emit()
		hide()          # not freed: the next match on this map gets it back (rts/deposits.gd, restore)

# Takes up to `units` of raw material, returns what was really there.
func mine(units:float)->float:
	if endless: return units
	if dying>=0. or stock<=0.: return 0.
	var full=float(classes()[klass].stock) if klass else 400.
	var got=minf(units,stock)
	stock-=got
	set_amount(stock/full)
	return got
func set_remaining(n):
	set_amount(clampi(n,0,3)/3.)
func extract():
	if endless: return true
	if remaining==0:return false
	set_remaining(remaining-1)
	return true
