extends "res://rts/tiered.gd"
# Overdrive reactor. The rules drive its life: ignite() - it comes up to speed; danger(0..1) - how near the blast is, the ball swells
# and its light quickens; explode() - flash, fire, and the ruin stays; the ruin cools by itself. reset() - whole and cold again.
# What it does to the houses around is rts/overload.gd.
signal exploded
const Drone=preload("res://rts/drone.gd")
const Overload=preload("res://rts/overload.gd")
const Destroy=preload("res://destroy.gd")
const RISE=4.              # seconds to full heat
const COOL=18.             # of the ruin
const ARCS=5
const LINKS=7              # pieces of one arc
const FIRES=46
const SCRAPS=18
var phase="off"            # off, up, work, danger, blast, ruin
var heat=0.
var near=0.                # danger as it is told
var near_seen=0.
var flow=0.                # time of the plasma: runs faster with the danger, never jumps
var since=0.               # seconds after the blast
var ball:MeshInstance3D
var arcs:MultiMesh
var arc_bed:MultiMeshInstance3D
var fires:MultiMesh
var ring:MeshInstance3D
var scraps=[]
var core:OmniLight3D
var at:Vector3
var ends=[]
var all=[]
static var hot:ShaderMaterial
static var plasma:ShaderMaterial
static var sphere:SphereMesh

static func v(q)->Vector3: return Vector3(q[0],q[1],q[2])

func setup_effects():
	working=true
	all=parts
	parts=all.filter(func(a): return a[2].name!="Ruin")
	moving.Ruin.visible=false
	at=v(plan.ball)
	ends=plan.clamps.map(func(q): return v(q))+plan.tips.map(func(q): return v(q))
	if hot==null:
		hot=ShaderMaterial.new()
		hot.shader=preload("res://hot.gdshader")
		plasma=ShaderMaterial.new()
		plasma.shader=preload("res://plasma.gdshader")
		sphere=SphereMesh.new()
		sphere.radius=1.
		sphere.height=2.
		sphere.radial_segments=24
		sphere.rings=12
	moving.Veins.material_override=hot
	moving.Veins.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball=MeshInstance3D.new()
	ball.mesh=sphere
	ball.material_override=plasma
	ball.position=at
	ball.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	var stick=BoxMesh.new()
	stick.size=Vector3(.05,.05,1.)
	stick.material=StandardMaterial3D.new()
	stick.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	stick.material.albedo_color=Color(2.2,1.45,.55)
	arcs=MultiMesh.new()
	arcs.transform_format=MultiMesh.TRANSFORM_3D
	arcs.mesh=stick
	arcs.instance_count=ARCS*LINKS
	arc_bed=MultiMeshInstance3D.new()
	arc_bed.multimesh=arcs
	arc_bed.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc_bed.custom_aabb=AABB(Vector3(-3,0,-3),Vector3(6,7,6))
	add_child(arc_bed)
	core=beam(at+Vector3(.9,.2,.9),7.)
	core.light_color=Color(1.,.50,.14)

func ignite():
	if phase=="off": phase="up"
func danger(q:float):
	near=clampf(q,0.,1.)
	if phase in ["up","work"] and near>0.: phase="danger"
	elif phase=="danger" and near<=0.: phase="work"

func reset():
	if Overload.of(self): Overload.of(self).stop()
	phase="off"
	heat=0.
	near=0.
	near_seen=0.
	since=0.
	parts=all.filter(func(a): return a[2].name!="Ruin")
	moving.Ruin.visible=false
	moving.Veins.visible=true
	merged.visible=progress==1.
	for q in scraps: q[0].queue_free()
	scraps.clear()
	if ring: ring.visible=false
	if fires: fires.visible_instance_count=0
	animate()

func explode():
	if phase in ["blast","ruin"]: return
	phase="blast"
	since=0.
	near=0.
	if fires==null:
		fires=MultiMesh.new()
		fires.transform_format=MultiMesh.TRANSFORM_3D
		fires.use_custom_data=true
		fires.mesh=preload("res://rts/burn.gd").quad()
		fires.instance_count=FIRES
		var n=MultiMeshInstance3D.new()
		n.multimesh=fires
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb=AABB(Vector3(-16,-2,-16),Vector3(32,26,32))
		add_child(n)
		ring=MeshInstance3D.new()
		ring.mesh=TorusMesh.new()
		ring.mesh.inner_radius=.93
		ring.mesh.outer_radius=1.
		ring.mesh.rings=56
		ring.mesh.ring_segments=5
		ring.material_override=StandardMaterial3D.new()
		ring.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
	for i in SCRAPS:
		var m=MeshInstance3D.new()
		m.mesh=Destroy.scrap(i)
		m.material_override=Destroy.metal(i,Color("d8d2c2"))
		m.scale=Vector3.ONE*(1.5+.35*(i%4))
		m.visible=false            # they come out of the fire
		add_child(m)
		var a=i*2.39996
		m.position=at+Vector3(cos(a),0,sin(a))*.9
		scraps.append([m,Vector3(cos(a)*(3.5+1.1*(i%5)),6.+1.3*(i%4),sin(a)*(3.5+1.1*(i%5))),0])
	exploded.emit()

func fall_apart():
	phase="ruin"
	parts=all.filter(func(a): return a[2].name=="Ruin")
	merged.visible=false
	moving.Veins.visible=false
	moving.Ruin.visible=true
	Overload.cool(self,COOL).limit=.52      # it glows and goes dark slowly

func set_build_progress(value:float):
	super.set_build_progress(value)
	if phase=="ruin": merged.visible=false

func advance(dt:float):
	var on=active or phase in ["blast","ruin"]
	near_seen=move_toward(near_seen,near,dt*.7)
	match phase:
		"up","work","danger":
			heat=move_toward(heat,(1.+.4*near_seen) if on else 0.,dt/RISE)
			if phase=="up" and heat>=1.: phase="work"
		"blast":
			since+=dt
			if since>.16: fall_apart()
		"ruin":
			since+=dt
			heat=move_toward(heat,0.,dt*1.4/COOL)
		_: heat=move_toward(heat,0.,dt/RISE)
	flow+=dt*(.5+.9*heat+1.6*near_seen)
	super.advance(dt)
	# lamps are of no use in a ruin
	if phase in ["blast","ruin"]: merged.set_instance_shader_parameter("glow",0.)
	debris(dt)

func animate():
	var whole=progress==1. and phase!="ruin"
	# a slow swell; near the blast it is stronger and a little quicker, but it stays soft
	var beat_=sin(flow*2.4)
	moving.Veins.set_instance_shader_parameter("heat",heat*(1.+.10*beat_*near_seen)+.9*blaze())
	moving.Veins.set_instance_shader_parameter("flow",flow)
	ball.visible=whole and heat>.01
	var size=float(plan.radius)*smoothstep(0.,.8,heat)*(1.+.03*beat_+.14*near_seen*(1.+.45*beat_))
	if phase=="blast": size*=1.+since*9.
	ball.scale=Vector3.ONE*maxf(.01,size)
	ball.set_instance_shader_parameter("heat",heat*(1.+.12*beat_*near_seen)+(1. if phase=="blast" else 0.))
	ball.set_instance_shader_parameter("flow",flow)
	core.visible=heat>.02
	core.light_energy=(2.6*heat+2.2*near_seen*(.8+.2*beat_) if phase!="ruin" else .9*heat)
	if phase=="blast": core.light_energy=16.
	elif phase=="ruin": core.light_energy+=14.*exp(-(since-.16)*4.)
	core.position=at+Vector3(.9,.2,.9) if phase!="ruin" else Vector3(.3,1.2,.3)
	arc(whole and heat>.35,size)
	if phase in ["blast","ruin"]: burst()

# Lightning that crawls: the points wander, nothing is switched on and off.
func arc(on:bool,size:float):
	arc_bed.visible=on
	if not on: return
	var power=smoothstep(.35,1.,heat)
	for k in ARCS:
		var to:Vector3=ends[(k*2+1)%ends.size()] if k<3 else ends[4+k%2]
		var dir=(to-at).normalized()
		var from=at+dir.rotated(Vector3.UP,.5*sin(flow*.9+k*2.))*size*.96
		var alive=smoothstep(.15,.55,.5+.5*sin(flow*.8+k*1.9))*power*(1.+.5*near_seen)
		var last=from
		var x=dir.cross(Vector3(.3,.9,.2)).normalized()
		var y=dir.cross(x)
		for j in LINKS:
			var t=(j+1.)/LINKS
			var wide=.20*sin(t*PI)*(1.+.8*near_seen)
			var p=from.lerp(to,t)+(x*sin(flow*5.+j*2.6+k*4.)+y*sin(flow*6.3+j*3.7+k))*wide*(1. if j<LINKS-1 else 0.)
			var d=p-last
			arcs.set_instance_transform(k*LINKS+j,Transform3D(Drone.along(d).scaled_local(Vector3(alive,alive,maxf(.0001,d.length())) if alive>.02 else Vector3.ONE*.0001),(p+last)*.5))
			last=p

func burst():
	var n=0
	for i in FIRES:
		var fire=i<22
		var start_=.02*(i%8) if fire else .10+.05*(i%12)
		var life=(.85+.12*(i%4)) if fire else 2.3+.35*(i%5)
		var age=(since-start_)/life
		if age<0. or age>=1.: continue
		var a=i*2.39996
		var out=Vector3(cos(a),0,sin(a))
		var far=(.15+.78*(i%5))*(1.-pow(1.-age,2.5))*(1.55 if fire else 1.9)
		var p=Vector3(0,1.5,0)+out*far+Vector3.UP*((.7+.5*(i%3))*2.*sqrt(age) if fire else .6+3.8*age+(i%3)*.6)
		var size=(3.3*(1.-age*age)+.4) if fire else 1.7+3.1*sqrt(age)
		var c=Color(4.6,1.9,.28).lerp(Color(1.4,.12,.01),age) if fire else Color(.16,.13,.11).lerp(Color(.33,.30,.27),age)
		fires.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size,1.)),p))
		fires.set_instance_custom_data(n,Color(c.r,c.g,c.b,(1.-age*age) if fire else .85*(1.-age)))
		n+=1
	# the ruin smokes while it cools
	if since>1.6:
		for i in 7:
			if n>=FIRES: break
			var q=fposmod(since/3.4+i*.37,1.)
			var a=i*2.4
			var s=.8+1.9*q
			fires.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(s,s,1.)),Vector3(cos(a)*1.3+.7*q,.5+3.6*q,sin(a)*1.3)))
			fires.set_instance_custom_data(n,Color(.20,.17,.15,.55*(1.-q)*smoothstep(0.,.15,q)*clampf(heat,0.,1.)))
			n+=1
	fires.visible_instance_count=n
	var k=1.-pow(1.-minf(1.,since/.75),3.)
	ring.visible=since<.75
	ring.position.y=.35
	ring.scale=Vector3(1.,.25,1.)*(1.+11.*k)
	ring.material_override.albedo_color=Color(1.,.80,.50,.75*(1.-since/.75))

func debris(dt:float):
	for q in scraps:
		q[0].visible=since>.14
		if q[2]>=3 or since<.10: continue
		q[1].y-=dt*19.
		q[0].position+=q[1]*dt
		q[0].rotate_x(dt*7.)
		if q[0].position.y<.15 and q[1].y<0.:
			q[0].position.y=.15
			q[1]*=Vector3(.45,-.28,.45)
			q[2]+=1
			if q[2]==3: q[0].rotation=Vector3(0,q[0].rotation.y,0)

func validate_motion():
	assert(heat>=0. and heat<1.5)
	assert(moving.Ruin.visible==(phase=="ruin"))
	if phase!="ruin": assert(ball.scale.x<1.32 or phase=="blast")
