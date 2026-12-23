extends Node3D
# The room: walls, roof, gate and what is seen through it, the range on the right, lamps. Everything is given in units of the
# hall, the node itself is scaled by M: a tank stands in it in its true size. solids: what a shell can meet.
const M=1./2.05
const Shapes_=preload("res://shapes.gd")
const LEFT=-11.
const RIGHT=12.6
const BACK=-13.
const GATE=4.45               # half of its width
const TALL=7.3
var coat:Color
var coated=[]                 # [material, kind], repainted with the side
var solids=[]
var gate=[]
var gate_solid
var lamps=[]                  # [light, power], they come on one after another
var haze:SpotLight3D
var moon:DirectionalLight3D
var sky:ShaderMaterial
var hour=18.
var stand=Node3D.new()        # the armour plate of the range
var table=Node3D.new()

# [from hour, low, mid, high, sun, sun height on the picture, size, stars, colour of the light, power, name]
const HOURS=[
	[4.5,Color("e8a07c"),Color("8f86b8"),Color("3f5c98"),Color("ffd9a8"),.72,18.,.15,Color("ffc79a"),.8,"утро"],
	[8.5,Color("cfe3f0"),Color("7fb2e2"),Color("2f6fc0"),Color("fff6e0"),.30,14.,0.,Color("f2f4ff"),1.15,"день"],
	[17.,Color("ff9a4a"),Color("b06a86"),Color("37427e"),Color("ffc070"),.68,15.,.1,Color("ffb466"),1.,"закат"],
	[21.,Color("26365e"),Color("141d42"),Color("070b1e"),Color("dfe9ff"),.36,26.,1.,Color("8fb0ff"),.62,"ночь"]]
static func time_of(h:float)->int:
	var out=3
	for i in 4: if h>=HOURS[i][0]: out=i
	return out

func metal(c:Color,rough:=.6,shine:=.55)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=rough
	m.metallic=shine
	return m
func shining(c:Color,power:float,side:=true)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=Color.BLACK
	m.emission_enabled=true
	m.emission=c
	m.emission_energy_multiplier=power
	if side: coated.append([m,"light"])
	return m
func wall_paint(c:Color,band:=-1.)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=preload("res://rts/ui/menu/wall.gdshader")
	m.set_shader_parameter("paint",c)
	m.set_shader_parameter("band",band)
	coated.append([m,"wall"])
	return m
func box(size:Vector3,at:Vector3,m:Material,bevel:=.1,parent:Node3D=null,yaw:=0.)->MeshInstance3D:
	var st=Shapes_.begin()
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(at)
	Shapes_.brick(st,Transform3D(Basis.IDENTITY,Vector3(0,-size.y*.5,0)),size,bevel,Color.WHITE,rng)
	var n=MeshInstance3D.new()
	n.mesh=st.commit()
	n.material_override=m
	n.position=at
	n.rotation.y=yaw
	(parent if parent else self).add_child(n)
	return n
func tube(a:Vector3,b:Vector3,r:float,m:Material,parent:Node3D=null)->MeshInstance3D:
	var c=CylinderMesh.new()
	c.top_radius=r
	c.bottom_radius=r
	c.height=a.distance_to(b)
	c.radial_segments=10
	c.rings=0
	var n=MeshInstance3D.new()
	n.mesh=c
	n.material_override=m
	var y=(b-a).normalized()
	var x=y.cross(Vector3.FORWARD if absf(y.z)<.9 else Vector3.RIGHT).normalized()
	n.transform=Transform3D(Basis(x,y,x.cross(y)),(a+b)*.5)
	(parent if parent else self).add_child(n)
	return n
# A cable that hangs between two points.
func cable(a:Vector3,b:Vector3,sag:float,r:float,m:Material):
	var was=a
	for i in 10:
		var t=(i+1)/10.
		var p=a.lerp(b,t)+Vector3.DOWN*sag*sin(PI*t)
		tube(was,p,r,m)
		was=p
# Metres. at: turned and moved, size: whole.
func solid(name_:String,at:Transform3D,size:Vector3)->Dictionary:
	var s={"name":name_,"at":Transform3D(at.basis.orthonormalized(),at.origin*M),"box":AABB(-size*M*.5,size*M)}
	solids.append(s)
	return s
func wall_solid(name_:String,centre:Vector3,size:Vector3): solid(name_,Transform3D(Basis.IDENTITY,centre),size)

func build(c:Color,the_hour:float):
	coat=c
	hour=the_hour
	scale=Vector3.ONE*M
	var ground=MeshInstance3D.new()
	var plane=PlaneMesh.new()
	plane.size=Vector2(44,46)
	ground.mesh=plane
	ground.position.z=4.
	var fm=ShaderMaterial.new()
	fm.shader=preload("res://rts/ui/menu/floor.gdshader")
	coated.append([fm,"wall"])
	ground.material_override=fm
	add_child(ground)
	wall_solid("floor",Vector3(0,-1.,-20.),Vector3(300,2.,300))
	var grey=wall_paint(Color("77889a"),2.9)
	var beam=metal(Color("313a43"),.5,.7)
	var pale=metal(Color("b3b8b5"),.5,.25)
	var dark=metal(Color("1d2329"),.45,.7)
	# ---------- the back wall and the gate in it
	for q in [[LEFT-.4,-5.6],[5.6,RIGHT+.4]]: box(Vector3(q[1]-q[0],11.2,.8),Vector3((q[0]+q[1])*.5,5.6,BACK),grey,.05)
	for x in [-10.6,-7.9,7.9,10.2,12.4]: box(Vector3(.42,11.4,1.2),Vector3(x,5.7,-12.6),beam)
	for s in [-1.,1.]:
		box(Vector3(1.4,8.2,1.9),Vector3(s*5.0,4.1,-12.6),pale,.3)
		box(Vector3(.16,6.6,.12),Vector3(s*4.35,3.6,-11.62),shining(coat.lightened(.2),3.),.03)
		wall_solid("wall",Vector3(s*8.9,5.6,BACK),Vector3(6.6,11.2,.8))
		wall_solid("wall",Vector3(s*5.0,4.1,-12.6),Vector3(1.4,8.2,1.9))
	box(Vector3(11.4,3.3,1.7),Vector3(0,8.9,-12.7),dark,.3)
	wall_solid("wall",Vector3(0,9.4,-12.7),Vector3(11.4,4.4,1.7))
	for i in 5:
		var plank=box(Vector3(8.9,1.44,.35),Vector3(0,.74+i*1.46,BACK),metal(Color("6b767f") if i%2 else Color("5c666f"),.45,.7),.06)
		gate.append(plank)
		box(Vector3(7.2,.10,.06),Vector3(0,-.42,.2),metal(Color("d9a92c"),.6,.1),.02,plank)
	gate_solid=solid("gate",Transform3D(Basis.IDENTITY,Vector3(0,TALL*.5,BACK)),Vector3(8.9,TALL,.35))
	outside()
	# ---------- side walls
	for s in [-1.,1.]:
		var x=LEFT if s<0. else RIGHT
		# no coloured band on the left: the words of the menu stand before that wall
		box(Vector3(.8,11.2,34.),Vector3(x+s*.4,5.6,4.),wall_paint(Color("77889a"),2.9 if s>0. else -1.),.05)
		wall_solid("wall",Vector3(x+s*.4,5.6,4.),Vector3(.8,11.2,34.))
		for i in 7: box(Vector3(.9,11.3,.42),Vector3(x-s*.1,5.65,-9.6+i*5.4),beam)
		# pipes and cables above
		tube(Vector3(x-s*.45,8.9,-12.4),Vector3(x-s*.45,8.9,18.),.16,pale)
		tube(Vector3(x-s*.40,8.45,-12.4),Vector3(x-s*.40,8.45,18.),.10,metal(Color("b5772f"),.45,.6))
		for i in 5: cable(Vector3(x-s*.55,9.6,-9.6+i*5.4),Vector3(x-s*.55,9.6,-4.2+i*5.4),.55,.045,dark)
	wall_solid("wall",Vector3(0,5.6,21.),Vector3(26,11.2,.8))
	# ---------- the roof: trusses, lamps
	box(Vector3(25.,.5,35.),Vector3(.8,11.2,4.),dark,.05)
	wall_solid("roof",Vector3(.8,11.2,4.),Vector3(25.,.5,35.))
	for i in 6:
		var z=-9.6+i*5.4
		box(Vector3(24.,.32,.34),Vector3(.8,10.6,z),beam,.05)
		box(Vector3(24.,.24,.26),Vector3(.8,9.5,z),beam,.05)
		for k in 9: tube(Vector3(-10.+k*2.6,9.5 if k%2 else 10.6,z),Vector3(-7.4+k*2.6,10.6 if k%2 else 9.5,z),.07,beam)
		for s in [-1.,1.]: box(Vector3(2.4,.14,.5),Vector3(s*4.4,9.30,z),shining(Color("fff0d4"),3.2 if i in [0,1,2] else 1.4,false),.04)
	# ---------- things of those who work here
	var crate=metal(Color("66755a"),.75,.1)
	var stripe=metal(coat.darkened(.2),.55,.2)
	coated.append([stripe,"paint"])
	for q in [[Vector3(6.6,.7,-10.6),1.4,.15],[Vector3(8.2,.6,-10.9),1.2,-.2],[Vector3(6.9,1.95,-10.7),1.1,.5],[Vector3(-7.2,.75,-10.7),1.5,.2],[Vector3(-8.9,.6,-10.9),1.2,-.3],[Vector3(-7.6,2.0,-10.8),1.,.6]]:
		var n=box(Vector3(q[1]*1.25,q[1],q[1]),q[0],crate,.08,null,q[2])
		box(Vector3(q[1]*1.29,q[1]*.16,q[1]*1.04),Vector3(0,q[1]*.16,0),stripe,.03,n)
		solid("crate",Transform3D(Basis(Vector3.UP,q[2]),q[0]),Vector3(q[1]*1.25,q[1],q[1]))
	range_()
	turntable()
	light()
	dress(coat)

# The armour plate that is shot at: stands across the right corner and looks at the tank.
func range_():
	add_child(stand)
	stand.position=Vector3(9.3,0,-6.6)
	stand.rotation.y=atan2(-.80,.60)
	var plate=wall_paint(Color("7d868c"))
	plate.set_shader_parameter("panel",Vector2(1.9,1.75))
	box(Vector3(7.2,5.3,.42),Vector3(0,3.0,0),plate,.08,stand)
	solid("range",Transform3D(stand.basis,stand.position+Vector3(0,3.0,0)),Vector3(7.2,5.3,.42))
	var steel=metal(Color("39424a"),.45,.75)
	for x in [-3.2,3.2]:
		box(Vector3(.36,6.,.5),Vector3(x,3.0,-.42),steel,.06,stand)
		tube(Vector3(x,4.6,-.5),Vector3(x,.1,-2.6),.13,steel,stand)
	box(Vector3(7.6,.3,1.2),Vector3(0,.15,-.2),steel,.06,stand)
	# rings of the target, painted on
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="shader_type spatial;render_mode blend_mix,depth_draw_never;uniform vec3 coat:source_color=vec3(.4,.8,.3);float h(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}float n(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}void fragment(){vec2 p=(UV-.5)*2.;float r=length(p);float w=fwidth(r)+.004;float a=0.;for(int i=0;i<3;i++){float k=.30+float(i)*.29;a=max(a,smoothstep(.045+w,.045,abs(r-k)));}float dot_=smoothstep(.12+w,.12,r);float cross_=max(smoothstep(.008+w,.008,abs(p.x)),smoothstep(.008+w,.008,abs(p.y)))*step(.12,r)*step(r,.95);float worn=smoothstep(.34,.52,n(UV*26.)*.6+n(UV*70.)*.4);ALBEDO=mix(vec3(.86,.86,.82),coat*.8,dot_);ALPHA=max(max(a,dot_),cross_*.7)*worn*.9;ROUGHNESS=.6;}"
	coated.append([m,"wall"])
	var q=QuadMesh.new()
	q.size=Vector2(4.4,4.4)
	var n=MeshInstance3D.new()
	n.mesh=q
	n.material_override=m
	n.position=Vector3(0,3.05,.222)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(n)
	for x in [-2.6,0.,2.6]: box(Vector3(1.3,.12,.35),Vector3(x,5.95,.55),shining(Color("ffe2b0"),2.6,false),.03,stand)
	box(Vector3(7.0,.07,.06),Vector3(0,.42,.42),shining(coat,1.6),.02,stand)

func turntable():
	add_child(table)
	var beam=metal(Color("313a43"),.5,.7)
	for q in [[4.9,.16,.08,beam],[4.65,.10,.21,metal(Color("b3b8b5"),.42,.4)],[4.3,.06,.27,metal(Color("333c44"),.35,.8)]]:
		var c=CylinderMesh.new()
		c.top_radius=q[0]-.08
		c.bottom_radius=q[0]
		c.height=q[1]
		c.radial_segments=72
		var n=MeshInstance3D.new()
		n.mesh=c
		n.material_override=q[3]
		n.position.y=q[2]
		table.add_child(n)
	var glow=TorusMesh.new()
	glow.inner_radius=4.68
	glow.outer_radius=4.75
	glow.rings=96
	var g=MeshInstance3D.new()
	g.mesh=glow
	g.material_override=shining(coat,3.)
	g.material_override.set_meta("ring",true)
	g.position.y=.19
	table.add_child(g)
	# marks that show how it turns
	var white=metal(Color("8d979d"),.5,.5)
	for i in 24:
		var a=TAU*i/24.
		var n=box(Vector3(.05,.02,.32 if i%6 else .62),Vector3(sin(a)*3.95,.305,cos(a)*3.95),white,.005,table)
		n.rotation.y=a
func flash(): ring_flash=1.
var ring_flash=0.

# ---------- the world outside
func outside():
	var n=MeshInstance3D.new()
	var q=QuadMesh.new()
	q.size=Vector2(90,34)
	n.mesh=q
	n.position=Vector3(0,11,-58)
	sky=ShaderMaterial.new()
	sky.shader=preload("res://rts/ui/menu/outside.gdshader")
	n.material_override=sky
	add_child(n)
	var land=MeshInstance3D.new()
	var plane=PlaneMesh.new()
	plane.size=Vector2(110,46)
	land.mesh=plane
	land.position=Vector3(0,-.03,-36.2)
	land.material_override=metal(Color("4f5a33"),.95,0.)
	add_child(land)
	var road=box(Vector3(7.,.04,44.),Vector3(0,-.005,-35.),metal(Color("6d5a40"),.95,0.),.01)
	road.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leaf=StandardMaterial3D.new()
	leaf.vertex_color_use_as_albedo=true
	leaf.vertex_color_is_srgb=true
	leaf.roughness=.9
	for i in 34:
		var t=MeshInstance3D.new()
		t.mesh=Shapes_.pine(i%4)
		t.material_override=leaf
		var s=-1. if i%2 else 1.
		t.position=Vector3(s*(4.6+fposmod(i*2.37,15.)),0,-19.-fposmod(i*4.7,34.))
		t.rotation.y=i*1.7
		t.scale=Vector3.ONE*(1.1+fposmod(i*.37,.8))
		add_child(t)

# ---------- light
func spot(at:Vector3,to:Vector3,c:Color,power:float,wide:float,reach:float,shadow:bool,fog:float)->SpotLight3D:
	var l=SpotLight3D.new()
	get_parent().add_child(l)
	l.position=at*M
	l.look_at(to*M,Vector3.UP if absf((to-at).normalized().y)<.98 else Vector3.RIGHT)
	l.light_color=c
	l.light_energy=power
	l.spot_angle=wide
	l.spot_range=reach*M
	l.spot_attenuation=.7
	l.shadow_enabled=shadow
	l.shadow_blur=1.6
	l.light_volumetric_fog_energy=fog
	lamps.append([l,power])
	return l
func bulb(at:Vector3,c:Color,power:float,reach:float,fog:float,side:=false)->OmniLight3D:
	var l=OmniLight3D.new()
	get_parent().add_child(l)
	l.position=at*M
	l.light_color=c
	l.light_energy=power
	l.omni_range=reach*M
	l.light_volumetric_fog_energy=fog
	lamps.append([l,power])
	if side: coated.append([l,"lamp"])
	return l
func light():
	spot(Vector3(-4.6,9.2,4.6),Vector3(.2,.8,0),Color("fff4e2"),3.3,27.,19.,true,1.2)       # key
	spot(Vector3(5.4,9.2,-4.4),Vector3(0,1.,0),Color("8fc4ff"),4.6,25.,18.,true,1.3)        # edge from behind
	spot(Vector3(3.6,4.4,13.),Vector3(0,1.2,0),Color("bcd4e8"),.9,28.,24.,false,0.)         # a breath from the front
	spot(Vector3(0,10.,-6.4),Vector3(0,8.1,-11.6),Color("fff0d8"),1.6,42.,13.,false,.3)     # the name
	spot(Vector3(5.4,9.2,-2.6),Vector3(9.3,2.6,-6.6),Color("ffe7c4"),4.4,38.,15.,true,.8)   # the range
	for z in [-7.,.4]: spot(Vector3(-6.4,9.4,z),Vector3(-11.,3.6,z),Color("ffe9cf"),2.2,46.,13.,false,.6)   # the wall of trophies
	for s in [-1.,1.]: bulb(Vector3(s*4.9,3.,-10.6),coat,.72,7.,.6,true)
	bulb(Vector3(9.,7.6,3.),Color("ffdcae"),.55,14.,.2)
	haze=spot(Vector3(2.5,8.6,-27.),Vector3(0,.4,0.),Color("ffc27e"),0.,27.,46.,true,.8)     # the day behind the gate
	lamps.pop_back()
	moon=DirectionalLight3D.new()                                                          # the light the wood stands in
	get_parent().add_child(moon)
	moon.rotation_degrees=Vector3(-24,152,0)
	moon.light_cull_mask=1
	moon.shadow_enabled=true
	moon.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance=40.
	set_hour(hour)

func set_hour(h:float):
	hour=h
	var q=HOURS[time_of(h)]
	for i in 4: sky.set_shader_parameter(["low","mid","high","sun"][i],q[i+1])
	sky.set_shader_parameter("sun_at",Vector2(.532,q[5]))
	sky.set_shader_parameter("sun_size",q[6])
	sky.set_shader_parameter("stars",q[7])
	haze.light_color=q[8]
	haze.set_meta("power",q[9])
	moon.light_color=q[8]
	moon.light_energy=[.8,1.5,.9,.28][time_of(h)]

func dress(c:Color):
	coat=c
	for q in coated:
		match q[1]:
			"light": q[0].emission=c
			"wall": q[0].set_shader_parameter("coat",c)
			"paint": q[0].albedo_color=c.darkened(.2)
			"lamp": q[0].light_color=c

# up: how far the gate is open, on(i): how much the lamp i burns
func step(dt:float,up:float,on:Callable):
	for i in gate.size():
		var y=.74+i*1.46+up*TALL
		gate[i].position.y=y
		gate[i].visible=y<TALL+2.2                      # what has gone up lies behind the board with the name
	gate_solid.at.origin.y=(TALL*.5+up*TALL)*M
	haze.light_energy=9.*up*float(haze.get_meta("power"))
	haze.visible=up>.01
	for i in lamps.size(): lamps[i][0].light_energy=lamps[i][1]*on.call(i)
	ring_flash=maxf(0.,ring_flash-dt*3.)
	for q in coated: if q[1]=="light" and q[0].has_meta("ring"): q[0].emission_energy_multiplier=3.+9.*ring_flash*ring_flash
