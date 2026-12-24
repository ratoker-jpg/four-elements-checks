extends Node3D
const BURN_SECONDS=9.0      # it burns, then it goes down; nobody ever had to go round it any longer than before
const QUICK=1.3            # the explosion itself: after it the fire belongs to vfx/touch.gd
const UP=Vector3.UP
var unit
var stage
var water
var radius
var time=0.
var frames=0
var light=OmniLight3D.new()
static var dusk:=0.        # 0 by day .. 1 by night, set by the match
var cloud=MultiMesh.new()
var count=0
var debris=[]
var paints=[]
var unit_top=1.8
var charred={}         # skin texture -> burnt material
var part
var socket
var side
var jump
var landing=-.065
var cargo=0
var body=StaticBody3D.new()
var ring=MeshInstance3D.new()
var ground
var rest
var rng=RandomNumberGenerator.new()

static func begin(u):
	if u.has_meta("wreck"): return
	var fx=preload("res://destroy.gd").new()
	u.get_parent().add_child(fx)
	u.set_meta("wreck",true)
	fx.start(u)

func start(u):
	unit=u
	add_to_group("blast27")
	stage=u.get_parent()
	rest=u.transform
	position=u.position
	ground=Vector2(position.x,position.z)
	stage.map.wrecks[u.get_instance_id()]=ground
	water=stage.map.height_at(ground)<LandMap.WATER and not stage.map.bridge_at(ground)
	var mass=u.h.mass if u is Tank else u.mass+u.payload()*1450.
	radius=pow(mass/3000.,.42)
	side=rng.randf_range(.43,.75)*[-1,1][rng.randi()%2]
	jump=rng.randf_range(.9,1.65)
	if u is Tank: part=u.turret
	else:
		u.rig.set_process(false)
		if u.payload()>0.:
			cargo=u.rig.load_level
			u.rig.set_load(0)
		part=u.rig.parts.get("Turntable")
	if part:
		socket=part.transform
		if not u is Tank:
			side=3.1
			part.rotate_z(1.48)
			part.global_position+=rest.basis.x*side
			landing=-INF
			for mesh in part.find_children("*","MeshInstance3D",true,false):
				var bounds=mesh.global_transform*mesh.get_aabb()
				var center=bounds.get_center()
				landing=maxf(landing,stage.map.height_at(Vector2(center.x,center.z))-bounds.position.y)
			part.transform=socket
	# its own drawing only: a shield, a flash at the barrel and the like hang on it for a moment, live by themselves and go
	# before the fire is out
	for m in u.find_children("*","MeshInstance3D",true,false):
		if m in u.meshes if u is Tank else m.name!="Shield": paints.append([m,m.material_override,burnt(m)])
	add_child(body)
	body.add_to_group("wrecks")
	var box=CollisionShape3D.new()
	box.shape=BoxShape3D.new()
	box.shape.size=Vector3(u.width*2.,u.height,u.length_z*2.) if u is Tank else Vector3(2.*u.arm+u.width,1.55,2.*u.reach)
	body.basis=u.basis
	box.position.y=box.shape.size.y*.5
	body.add_child(box)
	light.position.y=2.2
	light.omni_range=9.*radius
	light.light_color=Color("acdfff" if water else "ff8027")
	add_child(light)
	var batch=MultiMeshInstance3D.new()
	cloud.transform_format=MultiMesh.TRANSFORM_3D
	cloud.use_custom_data=true
	cloud.mesh=QuadMesh.new()
	cloud.mesh.material=ShaderMaterial.new()
	cloud.mesh.material.shader=preload("res://blast.gdshader")
	cloud.instance_count=112
	batch.multimesh=cloud
	batch.cast_shadow=0
	add_child(batch)
	ring.mesh=TorusMesh.new()
	ring.mesh.inner_radius=.96
	ring.mesh.outer_radius=1.
	ring.mesh.rings=48
	ring.mesh.ring_segments=5
	ring.material_override=StandardMaterial3D.new()
	ring.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.cast_shadow=0
	ring.basis=u.basis
	ring.position.y=maxf(.19,LandMap.WATER-position.y+.08)
	add_child(ring)
	for i in rng.randi_range(4,8)+int(cargo*.16):
		var gem=i<int(cargo*.16)
		var m=MeshInstance3D.new()
		if gem:
			m.mesh=PrismMesh.new()
			m.mesh.size=Vector3(.17,.43,.16)
			var mat=StandardMaterial3D.new()
			mat.albedo_color=Color("49edff")
			mat.emission_enabled=true
			mat.emission=Color("21c5ff")
			m.material_override=mat
		else:
			m.mesh=scrap(i+rng.randi()%2)
			m.material_override=metal(i,Tank.COLORS[u.faction_color] if u is Tank else Color("d8d2c2"))
			m.set_meta("size",rng.randf_range(.8,1.25)*radius)
			m.rotation=Vector3(rng.randf()*TAU,rng.randf()*TAU,0)
		add_child(m)
		m.position.y=1.1
		debris.append([m,Vector3(rng.randf_range(2.,6.),rng.randf_range(4.,10.),0).rotated(UP,i*2.4),0])
	draw()

# The same drawing as on the living machine, one burnt material for each skin.
func burnt(m)->Material:
	var src=m.material_override if m.material_override else m.get_surface_override_material(0)
	var tex=null
	if src is ShaderMaterial:
		for k in ["paint","atlas"]: if tex==null: tex=src.get_shader_parameter(k)
	elif src is StandardMaterial3D: tex=src.albedo_texture
	if not ashes.has(tex):
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://ash.gdshader")
		if tex: mat.set_shader_parameter("paint",tex)
		ashes[tex]=mat
	return ashes[tex]
static var ashes={}

# Bits of a machine: plate, bent plate, wheel, pipe, splinter. Made once for all wrecks.
static var scraps=[]
static var metals=[]
static func scrap(i:int)->Mesh:
	if scraps.is_empty():
		var plate=BoxMesh.new()
		plate.size=Vector3(.62,.07,.46)
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in [[Vector3(-.2,.05,0),.5],[Vector3(.2,.05,0),-.5]]:
			var b=BoxMesh.new()
			b.size=Vector3(.46,.06,.34)
			st.append_from(b,0,Transform3D(Basis(Vector3.BACK,q[1]),q[0]))
		var wheel=CylinderMesh.new()
		wheel.top_radius=.25
		wheel.bottom_radius=.25
		wheel.height=.13
		wheel.radial_segments=12
		var pipe=CylinderMesh.new()
		pipe.top_radius=.055
		pipe.bottom_radius=.07
		pipe.height=.85
		pipe.radial_segments=7
		var splinter=PrismMesh.new()
		splinter.left_to_right=.2
		splinter.size=Vector3(.5,.42,.07)
		scraps=[plate,st.commit(),wheel,pipe,splinter]
	return scraps[i%scraps.size()]
static func metal(i:int,paint:Color)->Material:
	if metals.is_empty():
		for c in [Color("3d3835"),Color("57504a"),Color("8d8578")]:
			var mat=StandardMaterial3D.new()
			mat.albedo_color=c
			mat.roughness=.8
			metals.append(mat)
	if i%4!=3: return metals[i%4]
	if not ashes.has(paint):
		var mat=StandardMaterial3D.new()
		mat.albedo_color=paint.darkened(.35)
		ashes[paint]=mat
	return ashes[paint]

func puff(p,s,c,alpha,stretch=1.):
	if alpha<=0. or s<=0.: return
	cloud.set_instance_transform(count,Transform3D(Basis.from_scale(Vector3(s,s*stretch,1)),p))
	cloud.set_instance_custom_data(count,Color(c.r,c.g,c.b,alpha))
	count+=1

func draw():
	count=0
	var t=time
	var heat=1.-smoothstep(BURN_SECONDS-.25,BURN_SECONDS+.55,t)
	var flash=frames<3 and t<.05
	light.light_energy=(16. if flash else 13.*exp(-t*5.)+heat*(1.-.75*smoothstep(1.,BURN_SECONDS,t))*(1.5+.30*sin(t*34.)+.2*sin(t*21.))*(1.+1.3*dusk)) if not water else 4.*exp(-t*8.)
	var k=1.-pow(1.-minf(1.,t/.44),3.)
	ring.scale=Vector3(1.,.28,1.)*(.45+3.45*k)*radius
	ring.material_override.albedo_color=Color(.95,.91,.79,.78*(1.-t/.44))
	ring.visible=t<.44
	if t<.58:
		for i in 16:
			var d=Vector3.RIGHT.rotated(UP,i*2.4)
			var p=d*(.25+i%5*.28)*k+UP*(1.+t*(2.+i%4))
			if water: p=d*k*(.54+i%3*.41)+UP*(.65+t*(12.+i%7-22.*t))
			var life=clampf(t/(.35+.045*(i%6)),0.,1.)
			var c=Color(4.5,1.58,.16).lerp(Color(1.32,.08,.008),minf(1.,life*1.2+i%3*.155))
			puff(p*radius,(1.25+k*1.3)*(1.-life*life)*radius,Color(.65,1.2,1.5) if water else c,1.,1.9 if water else 1.)
		for i in 36:
			var v=Vector3(5.+i%7,2.+i%11,0.).rotated(UP,i*2.4)
			puff(UP+v*t-UP*t*t*14.,.085,Color(.8,1.3,1.6) if water else Color(6.,2.,.13),1.-t/.58,1.8)
	var touch=stage.effects.touch if stage.get("effects") else null
	if touch:
		if t>=.35 and not water: smoulder(touch,t)
		if t>QUICK or not water: heat=0.
		if not burst and t>.06 and not water:
			burst=true
			touch.smoke(touch.many(9.*radius),rest.origin+UP*1.2,1.1*radius,4.2*radius,1.5*radius,2.3,Color(.060,.052,.046,.82),.35)
	for i in 24:
		if heat<=0.: break
		var age=fposmod(t-i*.053,1.272)
		if age>t-.22: continue
		var d=Vector3.RIGHT.rotated(UP,i*2.4+age)
		var p=d*(.39+i%4*.19)+Vector3(age*age,1.15+age*3.4,0)
		var c=Color(.024,.021,.022).lerp(Color(.19,.17,.16),age*.6)
		if water and i%3: c=Color(.74,.87,.93)
		puff(p,(1.05+age)*radius,c,heat*(1.-smoothstep(.7,1.27,age))*.92)
	if not water and heat>0.:
		for i in 21:
			var age=fposmod(t+i*.031,.56)/.56
			var p=Vector3(.28+i%5*.16,.82+age*(1.1+i%4*.34),0.).rotated(UP,i*2.4+age*.3)
			puff(p,(1.-age)*.83*radius,Color(3.9,1.23,.035).lerp(Color(1.26,.045,.004),sqrt(age)),heat*(1.-age*age),1.75)
	cloud.visible_instance_count=count

func _process(dt):
	# nothing left to burn: a wreck never outlives its machine
	if not is_instance_valid(unit) or unit.is_queued_for_deletion():
		queue_free()
		return
	time+=dt
	frames+=1
	var t=time
	var fade=smoothstep(BURN_SECONDS,BURN_SECONDS+1.,t)
	if t>=.105 and t-dt<.105:
		for m in paints: if is_instance_valid(m[0]): m[0].material_override=m[2]
	unit.position=rest.origin+UP*(maxf(0.,t*(4.4-t*12.))-(unit_top+.5)*fade*fade)
	if part:
		var k=smoothstep(0.,.72,t)
		part.transform=socket
		if unit is Tank: part.rotate_y(side*2.2*k)
		part.rotate_z((side*.39 if unit is Tank else 1.48)*k)
		part.global_position+=rest.basis.x*side*k+UP*(jump*maxf(0.,t*(.72-t)*7.)+landing*k)
	for b in debris:
		var m=b[0]
		m.scale=Vector3.ONE*m.get_meta("size",1.)*maxf(.001,1.-smoothstep(1.95,2.7,t))
		m.visible=t<2.7
		if b[2]>=3 or not m.visible: continue
		b[1].y-=dt*21.
		m.position+=b[1]*dt
		m.rotate_x(dt*9.)
		var h=stage.map.height_at(ground+Vector2(m.position.x,m.position.z))-position.y
		if m.position.y<h+.1 and b[1].y<0.:
			m.position.y=h+.1
			b[1]*=Vector3(.55,-.33,.55)
			b[2]+=1
			if b[2]==3: m.rotation=Vector3(0,m.rotation.y,0)
	draw()
	if t<BURN_SECONDS+1.: return
	stage.map.wrecks.erase(unit.get_instance_id())
	unit.hide()
	unit.transform=rest
	if part: part.transform=socket
	for m in paints: if is_instance_valid(m[0]): m[0].material_override=m[1]
	if not unit is Tank:
		if cargo: unit.rig.set_load(cargo)
		unit.rig.set_process(true)
	if not water: scorch()
	queue_free()

static var stain:ImageTexture
# Ash more than tar: on snow and sand a denser or a darker mark looks like a blot.
const CORE=Color(.125,.108,.098)
const EDGE=Color(.25,.21,.175)
const DENSE=.46
# Soot with a torn edge and bare spots: an even dark oval reads as a hole in the ground.
static func soot()->ImageTexture:
	var n=FastNoiseLite.new()
	n.seed=11
	n.frequency=.05
	var im=Image.create(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p=Vector2(x-31.5,y-31.5)/31.5
			var way=p.angle()
			var r=p.length()*(1.+.5*n.get_noise_2d(cos(way)*55.+99.,sin(way)*55.))+.30*n.get_noise_2d(x*4.,y*4.)
			var a=(1.-smoothstep(.12,.88,r))*(.62+.35*n.get_noise_2d(x*7.+300.,y*7.))*(1.-smoothstep(.86,1.,p.length()))
			im.set_pixel(x,y,CORE.lerp(EDGE,smoothstep(.05,.7,r))*Color(1,1,1,clampf(a*.72,0.,DENSE)))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func scorch(): if not marked: burn_mark(stage,rest,radius)
var marked:=false
var burst:=false
var owed:=0.
var last_t:=0.
# High flames at first, then tongues here and there, and long after them a thinning thread of smoke.
func smoulder(touch,t:float):
	var dt:=clampf(t-last_t,0.,.1)
	last_t=t
	if not marked and t>.5:
		marked=true
		touch.burnt(rest.origin,6.2*radius,90.)
	if touch.seen.is_valid() and not touch.seen.call(ground): return
	var hot:float=1.-smoothstep(1.2,BURN_SECONDS,t)
	owed+=dt*touch.near*lerpf(3.,25.,hot)
	if touch.under: touch.under.column(int(get_instance_id()%1000000007),unit.position+Vector3.UP,lerpf(3.2,6.2,hot),(1.1+1.0*hot)*radius,lerpf(.25,.95,hot))
	while owed>=1.:
		owed-=1.
		var p:Vector3=unit.position+rest.basis*Vector3(touch.rng.randf_range(-.8,.8),.85+touch.rng.randf()*.5,touch.rng.randf_range(-1.2,1.))*radius
		if touch.rng.randf()<.30+.42*hot: touch.flame(p,(.8+1.25*hot)*radius)
		else: touch.plume(p+Vector3.UP*.4,(.95+.95*hot)*radius,lerpf(.45,1.,hot),lerpf(3.2,6.2,hot))
		if touch.rng.randf()<.05: touch.ember(p,1.4)
static func burn_mark(stage:Node,rest:Transform3D,radius:float)->Decal:
	var mark=Decal.new()
	if stain==null: stain=soot()
	mark.texture_albedo=stain
	mark.size=Vector3(5.6*radius,1.8,5.6*radius)
	stage.add_child(mark)
	mark.transform=rest
	mark.rotate_object_local(Vector3.UP,fposmod(rest.origin.x*1.7+rest.origin.z*2.3,TAU))      # by the place, not by chance: a match stays repeatable
	var tween=mark.create_tween()
	tween.tween_property(mark,"modulate:a",0.,20.)
	tween.tween_callback(mark.queue_free)
	return mark