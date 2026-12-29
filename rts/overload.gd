extends Node3D
# "Overdriven": any building beside the reactor. Joints, pipes and grilles glow, the house trembles a little, sparks and steam.
#   Overload.on(body, strength)   0..1, call it whenever the strength changes; 0 lets it cool down by itself
#   Overload.cool(body, seconds)  after the blast: glowing at once, then slowly dark, with smoke
const Drone=preload("res://rts/drone.gd")
const SPARKS=16
const PUFFS=5
static var covers={}       # paint of a building -> the glowing layer over it
static var stick:BoxMesh
static var mist:QuadMesh
var body:Node3D
var model:Node3D
var home:Vector3
var skins=[]
var want=0.
var level=0.
var pace=.6                # how fast the level follows, 1/s
var smoke=0.               # 0 steam, 1 after the blast
var clock=0.
var limit=1.               # the most it may glow: a heap of dark metal needs less
var box:AABB
var sparks:MultiMesh
var bed:MultiMeshInstance3D
var puffs=[]
var ember:OmniLight3D

static func of(house:Node3D):
	return house.get_node("Overload") if house.has_node("Overload") else null
static func on(house:Node3D,strength:float):
	var o=of(house)
	if o==null:
		if strength<=0.: return null
		o=load("res://rts/overload.gd").new()
		o.name="Overload"
		house.add_child(o)
		o.start(house)
	o.want=clampf(strength,0.,1.)
	o.pace=.6
	return o
static func cool(house:Node3D,seconds:float):
	var o=on(house,1.)
	o.level=1.
	o.want=0.
	o.pace=1./maxf(.1,seconds)
	o.smoke=1.
	return o

# The glowing layer over the painted meshes of the model, and the box they fill.
func cling():
	model=body.get_node("Model")
	home=model.position
	skins=[]
	var first=true
	for n in model.find_children("*","MeshInstance3D",true,false):
		var m=n.material_override
		if not (m is ShaderMaterial) or m.get_shader_parameter("atlas")==null or m.get_shader_parameter("occlusion")==null: continue
		if not n.visible: continue      # the pieces the whole house is made of lie hidden under it
		if not covers.has(m):
			var c=ShaderMaterial.new()
			c.shader=preload("res://overload.gdshader")
			for k in ["atlas","occlusion"]: c.set_shader_parameter(k,m.get_shader_parameter(k))
			covers[m]=c
		n.material_overlay=covers[m]
		skins.append(n)
		var b:AABB=n.transform*n.get_aabb()
		box=b if first else box.merge(b)
		first=false

# The house under it has changed its model (structure.gd, exchange): the old meshes have given their layer back.
func retake():
	model.position=home
	cling()

func start(house:Node3D):
	body=house
	cling()
	if stick==null:
		stick=BoxMesh.new()
		stick.size=Vector3(.045,.045,1.)
		stick.material=StandardMaterial3D.new()
		stick.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		stick.material.vertex_color_use_as_albedo=true
		mist=QuadMesh.new()
		mist.material=ShaderMaterial.new()
		mist.material.shader=preload("res://steam.gdshader")
		mist.material.set_shader_parameter("grain",preload("res://outpost.gd").grain())
	sparks=MultiMesh.new()
	sparks.transform_format=MultiMesh.TRANSFORM_3D
	sparks.use_colors=true
	sparks.mesh=stick
	sparks.instance_count=SPARKS
	bed=MultiMeshInstance3D.new()
	bed.multimesh=sparks
	bed.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bed.custom_aabb=AABB(Vector3(-7,-1,-7),Vector3(14,14,14))
	add_child(bed)
	for i in PUFFS:
		var p=MeshInstance3D.new()
		p.mesh=mist
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.set_instance_shader_parameter("seed",i*5.1+.7)
		add_child(p)
		puffs.append(p)
	ember=OmniLight3D.new()
	ember.light_color=Color(1.,.42,.10)
	ember.light_specular=0.
	ember.omni_range=maxf(box.size.x,box.size.z)*.8
	ember.position=Vector3(0,box.size.y*.45,0)+Vector3(1,0,1)*box.size.x*.42
	add_child(ember)

func _process(dt):
	if not is_instance_valid(body): return
	step(dt)

func step(dt:float):
	clock+=dt
	level=move_toward(level,want,dt*pace)
	if level<=0. and want<=0.:
		stop()
		return
	var h=smoothstep(0.,1.,level)
	for n in skins:
		if not is_instance_valid(n): continue
		n.set_instance_shader_parameter("strain",h*limit)
		n.set_instance_shader_parameter("flow",clock)
	var tremble=smoothstep(.25,1.,level)*(1.-smoke)
	model.position=home+Vector3(sin(clock*41.),.5*sin(clock*53.),cos(clock*37.))*.016*tremble
	ember.light_energy=1.5*h*limit
	var many=int(SPARKS*smoothstep(.3,1.,level)*(1.-.75*smoke))
	for i in SPARKS:
		if i>=many:
			sparks.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.0001),Vector3.ZERO))
			continue
		var life=.62+.07*(i%4)
		var t=clock+i*.317
		var run=int(t/life)
		var q=fposmod(t,life)
		# a burst from a place that stays for a second or two
		var place=int(clock/1.7+i/4)*7+i/4
		var a=sin(place*12.9898)*PI
		var top=.55+.35*absf(sin(place*4.1))
		var at=box.get_center()+Vector3(cos(a)*box.size.x*.44,(top-.5)*box.size.y,sin(a)*box.size.z*.44)
		var j=Vector2(sin(run*39.3+i*11.1),sin(run*17.7+i*5.3))
		var u=Vector3(cos(a)*1.3+j.x,1.9+.9*j.y,sin(a)*1.3+j.y)
		var speed=u+Vector3.DOWN*8.*q
		sparks.set_instance_transform(i,Transform3D(Drone.along(speed).scaled_local(Vector3(1.,1.,.06+.05*speed.length())*sqrt(1.-q/life)),at+u*q+Vector3.DOWN*4.*q*q))
		sparks.set_instance_color(i,Color(2.5,1.35,.35).lerp(Color(1.3,.28,.03),q/life))
	for i in PUFFS:
		var life=2.6+.4*(i%3)
		var q=fposmod(clock/life+i*.37,1.)
		var a=i*2.4
		var n=puffs[i]
		n.position=Vector3(cos(a)*box.size.x*.26+.6*q*q,box.end.y*.86+2.1*q,sin(a)*box.size.z*.26)
		n.scale=Vector3.ONE*(.9+1.9*sqrt(q))
		n.set_instance_shader_parameter("fade",smoothstep(0.,.2,q)*(1.-smoothstep(.35,1.,q))*smoothstep(.2,.8,level)*1.1)
		n.set_instance_shader_parameter("age",q)

func stop():
	model.position=home
	for n in skins: if is_instance_valid(n): n.material_overlay=null
	name="OverloadGone"
	queue_free()
