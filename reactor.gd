extends "res://structure.gd"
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
const FIRES=78
const REACH=16.            # how far the wave of the blast is seen to run: rules.json, late.reactor.blast.radius
const SCRAPS=18
var phase="off"            # off, up, work, danger, blast, ruin
var heat=0.
var near=0.                # danger as it is told
var near_seen=0.
var fury=0.                # the last stretch before the blast: flames from the claws, sparks, the house shakes
var flow=0.                # time of the plasma: runs faster with the danger, never jumps
var since=0.               # seconds after the blast
var ball:MeshInstance3D
var arcs:MultiMesh
var arc_bed:MultiMeshInstance3D
var fires:MultiMesh
var ring:MeshInstance3D
var scar:MeshInstance3D
var scraps=[]
var core:OmniLight3D
var at:Vector3
var ends=[]
var all=[]
static var hot:ShaderMaterial
static var plasma:ShaderMaterial
static var sphere:SphereMesh
static var rags:QuadMesh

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
	fury=0.
	core.omni_range=7.
	if ring:
		ring.visible=false
		scar.visible=false
	if fires: fires.visible_instance_count=0
	animate()

func bed_of_fire():
	if fires: return
	fires=MultiMesh.new()
	fires.transform_format=MultiMesh.TRANSFORM_3D
	fires.use_custom_data=true
	if rags==null:
		rags=QuadMesh.new()
		rags.material=ShaderMaterial.new()
		rags.material.shader=preload("res://flame.gdshader")
		rags.material.set_shader_parameter("grain",preload("res://outpost.gd").grain())
	fires.mesh=rags
	fires.instance_count=FIRES
	fires.visible_instance_count=0
	var n=MultiMeshInstance3D.new()
	n.multimesh=fires
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb=AABB(Vector3(-20,-2,-20),Vector3(40,30,40))
	add_child(n)

func explode():
	if phase in ["blast","ruin"]: return
	if Overload.of(self): Overload.of(self).stop()
	phase="blast"
	since=0.
	near=0.
	bed_of_fire()
	if ring==null:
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
		# burnt ground round the ruin
		scar=MeshInstance3D.new()
		scar.mesh=PlaneMesh.new()
		scar.mesh.size=Vector2(19.,19.)
		scar.material_override=ShaderMaterial.new()
		scar.material_override.shader=preload("res://scar.gdshader")
		scar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scar.position.y=.09
		add_child(scar)
	for i in SCRAPS:
		var m=MeshInstance3D.new()
		m.mesh=Destroy.scrap(i)
		m.material_override=Destroy.metal(i,Color("d8d2c2"))
		m.scale=Vector3.ONE*(1.5+.35*(i%4))
		m.visible=false            # they come out of the fire
		add_child(m)
		var a=i*2.39996
		m.position=at+Vector3(cos(a),0,sin(a))*.9
		scraps.append([m,Vector3(cos(a)*(4.+1.25*(i%5)),6.6+1.4*(i%4),sin(a)*(4.+1.25*(i%5))),0])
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
	fury=smoothstep(.55,1.,near_seen) if phase=="danger" else 0.
	if phase in ["up","work","danger"] and (fury>0. or Overload.of(self)):
		var o=Overload.on(self,fury*.85)
		if o: o.smoke=.55         # its own smoke is dark, the houses round it only steam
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
	core.light_energy=(2.8*heat+3.6*near_seen*(.8+.2*beat_) if phase!="ruin" else .9*heat)
	core.omni_range=7.+6.*near_seen
	if phase=="blast":
		core.light_energy=20.
		core.omni_range=24.
	elif phase=="ruin":
		core.light_energy+=17.*exp(-(since-.16)*2.8)
		core.omni_range=lerpf(24.,8.,smoothstep(.2,1.6,since))
	core.position=at+Vector3(.9,.2,.9) if phase!="ruin" else Vector3(.3,1.2,.3)
	arc(whole and heat>.35,size)
	if phase in ["blast","ruin"]: burst()
	elif phase=="danger" and progress==1.: warn()
	elif fires: fires.visible_instance_count=0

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

# seed: which rags it has, the same as long as it lives; tall: a tongue of flame is higher than wide
func puff_(n:int,p:Vector3,size:float,c:Color,alpha:float,seed_:=0.,tall:=1.)->int:
	if n>=FIRES or alpha<=.003 or size<=.003: return n
	fires.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size*tall,1.+fposmod(seed_*.618,1.)*8.)),p))
	fires.set_instance_custom_data(n,Color(c.r,c.g,c.b,alpha))
	return n+1

# The blast is near: a dark column over the ball, embers, and at the end flames from the claws. All of it grows, nothing blinks.
func warn():
	bed_of_fire()
	var n=0
	for i in 16:
		var q=fposmod(clock/(3.2+.3*(i%3))+i*.618,1.)
		var a=i*2.4
		var p=at+Vector3(cos(a)*.35+1.5*q*q,.7+5.2*q,sin(a)*.35-.5*q*q)
		n=puff_(n,p,.7+2.7*sqrt(q),Color(.42,.15,.05).lerp(Color(.075,.07,.07),smoothstep(0.,.30,q)),.88*near_seen*smoothstep(0.,.12,q)*(1.-q*q),i+floorf(clock/(3.2+.3*(i%3))+i*.618)*3.)
	for k in ends.size():
		for i in 4:
			var q=fposmod(clock/.62+i*.25+k*.37,1.)
			var tip:Vector3=ends[k]
			var out=(tip-at).normalized()
			var p=tip+out*(.15+.8*q)+Vector3.UP*(1.9*q)+Vector3(sin(clock*5.+i+k),0,cos(clock*4.3+i*2.+k))*.07
			n=puff_(n,p,(1.15*(1.-.45*q)+.1)*(.5+.5*fury),Color(4.4,2.0,.30).lerp(Color(1.7,.24,.02),q),fury*(1.-q*q),i+k*5.+floorf(clock/.62+i*.25+k*.37)*2.,1.75)
	for i in 18:
		var life=1.1+.17*(i%5)
		var q=fposmod(clock/life+i*.317,1.)
		var run=int(clock/life+i*.317)
		var a=sin(run*12.9898+i*4.1)*PI
		var u=Vector3(cos(a)*(1.1+.3*(i%4)),3.6+.7*(i%3),sin(a)*(1.1+.3*(i%4)))
		var t=q*life
		n=puff_(n,at+u*t+Vector3.DOWN*2.6*t*t,.17*(1.-.6*q),Color(4.,2.2,.6).lerp(Color(1.6,.25,.02),q),near_seen*(1.-q*q),i)
	fires.visible_instance_count=n

func burst():
	var n=0
	# the ball of fire opens, black smoke climbs after it, dust runs along the ground
	for i in 24:
		var life=1.0+.13*(i%4)
		var age=(since-.02*(i%8))/life
		if age<0. or age>=1.: continue
		var a=i*2.39996
		var p=Vector3(0,1.6,0)+Vector3(cos(a),0,sin(a))*(.3+1.15*(i%5))*(1.-pow(1.-age,2.5))*1.5+Vector3.UP*(.8+.7*(i%4))*2.1*sqrt(age)
		n=puff_(n,p,6.0-1.0*age,Color(5.,2.3,.40).lerp(Color(1.9,.42,.04),minf(1.,age*1.5)),1.-smoothstep(.34,1.,age),i*1.7)
	for i in 20:
		var life=3.0+.45*(i%5)
		var age=(since-.12-.06*(i%10))/life
		if age<0. or age>=1.: continue
		var a=i*2.39996
		var cap=float(i%4)/3.                     # some of it stays a stem, some spreads into a cap
		var p=Vector3(cos(a),0,sin(a))*(.6+(1.3+3.3*cap)*sqrt(age))+Vector3.UP*(1.6+(3.6+6.2*cap)*(1.-pow(1.-age,2.)))
		n=puff_(n,p,3.0+5.2*sqrt(age),Color(1.5,.38,.05).lerp(Color(.13,.115,.105),smoothstep(0.,.16,age)).lerp(Color(.30,.28,.26),age),.9*(1.-age*age),i*2.3+.4)
	var run_=1.-pow(1.-minf(1.,since/1.5),3.)
	if since<2.1: for i in 26:
		var a=(i+.35*sin(i*5.7))/26.*TAU
		var far=2.+(REACH-3.)*run_*(.86+.14*absf(sin(i*3.3)))
		n=puff_(n,Vector3(cos(a)*far,.5+.5*run_,sin(a)*far),1.2+2.0*run_,Color(.62,.44,.27).lerp(Color(.42,.38,.33),run_),.55*(1.-smoothstep(.5,2.1,since)),i*1.3)
	# the ruin smokes and throws a last ember while it cools
	if since>1.6:
		var left=clampf(heat,0.,1.)
		for i in 12:
			var q=fposmod(since/3.8+i*.37,1.)
			var a=i*2.4
			n=puff_(n,Vector3(cos(a)*1.4+1.3*q*q,.5+5.2*q,sin(a)*1.4),.9+2.5*q,Color(.30,.13,.06).lerp(Color(.17,.155,.15),smoothstep(0.,.3,q)),.62*(1.-q)*smoothstep(0.,.12,q)*smoothstep(0.,.4,left),i+floorf(since/3.8+i*.37)*3.)
		for i in 6:
			var q=fposmod(since/.95+i*.31,1.)
			var a=i*2.1+1.
			n=puff_(n,Vector3(cos(a)*1.5,.35+1.3*q,sin(a)*1.5),(1.1*(1.-.45*q)+.1)*left,Color(4.1,1.6,.20).lerp(Color(1.6,.20,.02),q),(1.-q*q)*smoothstep(.12,.5,left),i+floorf(since/.95+i*.31)*2.,1.6)
	fires.visible_instance_count=n
	var k=1.-pow(1.-minf(1.,since/.95),3.)
	ring.visible=since<.95
	ring.position.y=.35
	ring.scale=Vector3(1.,.22,1.)*(1.+(REACH-1.)*k)
	ring.material_override.albedo_color=Color(1.5,1.15,.65,.85*(1.-since/.95))
	scar.visible=since>.1
	scar.material_override.set_shader_parameter("ember",exp(-since*.45))
	scar.material_override.set_shader_parameter("force",smoothstep(.1,.5,since))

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
			if q[2]==3: q[0].rotation=Vector3(PI*.5 if q[0].mesh==Destroy.scrap(3) else 0.,q[0].rotation.y,0)      # a pipe lies, it does not stand

func validate_motion():
	assert(heat>=0. and heat<1.5)
	assert(moving.Ruin.visible==(phase=="ruin"))
	if phase!="ruin": assert(ball.scale.x<1.32 or phase=="blast")
