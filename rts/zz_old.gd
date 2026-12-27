extends RefCounted
# One repair drone (drones.gd). The guns treat it like a worker that flies; it is no unit of the side:
# it takes no orders and no energy. The model is assets/drone.glb (blender/build_drone.py): a flying tool box with two
# rotors, a beacon and an arm of two links that welds a point of the real wall. All drones share meshes and materials.
const Structure=preload("res://structure.gd")
const AMBER=Color(1.,.56,.05)
const BREATH=2.6
const DWELL=4.6            # seconds at one point of the wall
const SPARKS=18
var team=0
var seat=0
var kind="drone"
var at=Vector2.ZERO
var lift=2.6
var hp_left=1.
var full=1.                # of the same name as a building's: whoever shoots asks whether it is whole
var alive=true
var target=null          # the building it flies to
var mending=false
var body:Node3D
var hull:MeshInstance3D
var upper:MeshInstance3D
var lower:MeshInstance3D
var beacon:MeshInstance3D
var weld:MultiMeshInstance3D
var glare:OmniLight3D
var halo:MeshInstance3D
var clock=0.
var heading=0.
var lean=Vector2.ZERO
var last=Vector3.INF
var place=Vector3.INF     # where the body hangs, without the swaying
var point=Vector3.INF      # what the tip touches
var spot=-1
var goal={}                # the point of the wall, its way out
var heat=0.                # of the welding, 0..1
var fall=Vector3.ZERO      # shot down: its speed
var down=-1.               # seconds since it was shot
var landed=-1.
static var T={}
static var N={}
static func add(k,t):
	T[k]=T.get(k,0)+Time.get_ticks_usec()-t
	N[k]=N.get(k,0)+1
static var book={}
static var kit={}

func pos()->Vector2: return at
func combat()->bool: return false
func building()->bool: return false

static func load_kit():
	if kit: return
	book=JSON.parse_string(FileAccess.get_file_as_string("res://assets/drone.json"))
	var scene=load("res://assets/drone.glb").instantiate()
	for name in ["Merged","ArmA","ArmB","Beacon"]: kit[name]=scene.find_child(name).mesh
	scene.free()
	var paint=ShaderMaterial.new()
	paint.shader=preload("res://building.gdshader")
	paint.set_shader_parameter("atlas",load("res://assets/drone_paint.png"))
	paint.set_shader_parameter("occlusion",load("res://assets/drone_ao.png"))
	kit.paint=paint
	kit.lamp=ShaderMaterial.new()
	kit.lamp.shader=preload("res://lamp.gdshader")
	kit.disc=PlaneMesh.new()
	kit.disc.size=Vector2(1.06,1.06)
	kit.disc.material=ShaderMaterial.new()
	kit.disc.material.shader=preload("res://rts/rotor.gdshader")
	kit.spark=BoxMesh.new()
	kit.spark.size=Vector3(.035,.035,1.)
	kit.spark.material=StandardMaterial3D.new()
	kit.spark.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	kit.spark.material.vertex_color_use_as_albedo=true

	# the soft shine around the weld
	var ramp=GradientTexture2D.new()
	ramp.gradient=Gradient.new()
	ramp.gradient.offsets=PackedFloat32Array([0.,.16,.42,1.])
	ramp.gradient.colors=PackedColorArray([Color(1,1,1),Color(.55,.80,1.),Color(.08,.20,.34),Color(0,0,0)])
	ramp.fill=GradientTexture2D.FILL_RADIAL
	ramp.fill_from=Vector2(.5,.5)
	ramp.fill_to=Vector2(1.,.5)
	kit.halo=QuadMesh.new()
	kit.halo.material=StandardMaterial3D.new()
	kit.halo.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	kit.halo.material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	kit.halo.material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	kit.halo.material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	kit.halo.material.billboard_keep_scale=true
	kit.halo.material.albedo_texture=ramp

static func v(a)->Vector3: return Vector3(a[0],a[1],a[2])

func piece(mesh:Mesh,material:Material,at_:=Vector3.ZERO)->MeshInstance3D:
	var n=MeshInstance3D.new()
	n.mesh=mesh
	if material: n.material_override=material
	n.position=at_
	body.add_child(n)
	return n

# side: 0..3, the faction.
func build(side:int)->Node3D:
	load_kit()
	body=Node3D.new()
	var ink=Structure.coat(side)
	hull=piece(kit.Merged,kit.paint,Vector3(0,-book.lift,0))
	upper=piece(kit.ArmA,kit.paint)
	lower=piece(kit.ArmB,kit.paint)
	for n in [hull,upper,lower]:
		n.set_instance_shader_parameter("faction",ink)
		n.set_instance_shader_parameter("glow",.8)
	beacon=piece(kit.Beacon,kit.lamp,v(book.beacon))
	beacon.set_instance_shader_parameter("faction",AMBER)
	for m in book.motors: piece(kit.disc,null,v(m)).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clock=seat*1.3+team*.7
	reach(v(book.shoulder)+Vector3(.02,-.62,.50))
	return body

# Both links towards a point in the frame of the body, the elbow hangs out below.
func _reach(to:Vector3):
	var s=v(book.shoulder)
	var a:float=book.links[0]
	var b:float=book.links[1]
	var way=to-s
	var long=clampf(way.length(),.12,a+b-.01)
	way=way.normalized()
	var side=way.cross(Vector3.DOWN)
	side=side.normalized() if side.length()>.05 else Vector3.RIGHT
	var bend=side.cross(way).normalized()
	if bend.y>0.: bend=-bend
	var k=(a*a-b*b+long*long)/(2.*long)
	var elbow=s+way*k+bend*sqrt(maxf(0.,a*a-k*k))
	var tip=s+way*long
	upper.transform=Transform3D(along(elbow-s),s)
	lower.transform=Transform3D(along(tip-elbow),elbow)
static func along(d:Vector3)->Basis:
	d=d.normalized()
	var x=Vector3.UP.cross(d)
	x=x.normalized() if x.length()>.05 else Vector3.RIGHT
	return Basis(x,d.cross(x),d)

# The wall in front of the drone: the real one, by the faces of the model.
static func wall(b,from:Vector3,to:Vector3)->Dictionary:
	var n=b.body.get("merged")
	if n is MeshInstance3D and n.mesh:
		var back:Transform3D=n.global_transform.affine_inverse()
		var a=back*from
		var hit=n.mesh.generate_triangle_mesh().intersect_ray(a,(back*to-a).normalized())
		if hit and hit.position.distance_to(a)<(back*to).distance_to(a): return {"p":n.global_transform*hit.position}
	# no such mesh: the box of the building
	var d=from-to
	d.y=0.
	var k=b.half*.9/maxf(.01,maxf(absf(d.x),absf(d.z)))
	return {"p":Vector3(b.body.global_position.x+d.x*k,from.y,b.body.global_position.z+d.z*k)}

func _choose(b,ground:Vector3):
	var i=int(clock/DWELL)
	if i==spot and goal: return
	spot=i
	var c:Vector3=b.body.global_position
	var out=Vector3(at.x-c.x,0,at.y-c.z)
	if out.length()<.1: out=Vector3.BACK
	out=out.normalized()
	# more often on the flank that the camera sees, high on the wall
	var side=Vector3(-out.z,0,out.x)
	if side.x+side.z<0.: side=-side
	side*=[.5,1.3,.1,.9,-.4][i%5]
	var high=minf(lift-.45+[0.,.2,-.3,.3,-.1][i%5],b.tall*.75)
	var from=Vector3(at.x,ground.y+high,at.y)+side+out*2.
	goal={"p":wall(b,from,Vector3(c.x,ground.y+high,c.z)+side).p,"out":out}

# ground: under the drone. The body hangs where the arm reaches the wall, up to a metre or two nearer than the rules have it.
func _show(dt:float,ground:Vector3):
	clock+=dt
	var want=ground+Vector3.UP*lift
	var busy=mending and target!=null and target.body!=null
	if busy:
		choose(target,ground)
		want=Vector3(goal.p.x,want.y,goal.p.z)+goal.out*1.02
		want-=Vector3(goal.out.z,0,-goal.out.x)*-.26
	else:
		goal={}
		spot=-1
	if not place.is_finite(): place=want
	var was=place
	place=place.lerp(want,1.-exp(-dt*(5. if busy else 14.)))
	var speed=(place-was)/maxf(dt,.001)
	var flat=Vector2(speed.x,speed.z)
	var look=heading
	if busy: look=atan2(-goal.out.x,-goal.out.z)
	elif flat.length()>.4: look=atan2(flat.x,flat.y)
	heading=lerp_angle(heading,look,1.-exp(-dt*5.))
	# leans the way it flies
	var own=flat.rotated(heading)
	lean=lean.lerp(own.limit_length(9.)*.035,1.-exp(-dt*4.))
	body.position=place+Vector3(.03*sin(clock*1.7),.06*sin(clock*2.3),.03*cos(clock*1.3))
	body.basis=Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,lean.y)*Basis(Vector3.BACK,-lean.x)
	beacon.set_instance_shader_parameter("glow",.62+.38*sin(clock*TAU/BREATH))
	arm(dt,busy)

func _arm(dt:float,busy:bool):
	var back=body.transform.affine_inverse()
	var rest=v(book.shoulder)+Vector3(.02,-.62,.50)
	var to=back*goal.p if busy else rest
	var ready=busy and (place-goal.p).length()<2.0
	if not point.is_finite(): point=rest
	point=point.lerp(to if ready else rest,1.-exp(-dt*10.))
	reach(point)
	var touches=ready and point.distance_to(to)<.15
	heat=move_toward(heat,float(touches),dt*4.)
	if heat>0.: burn()
	elif weld and weld.visible:
		weld.visible=false
		glare.visible=false
		halo.visible=false

func tip()->Vector3: return body.transform*(lower.transform*Vector3(0,0,book.links[1]))

# A small star at the tip, sparks that fall from it, a soft light on the wall.
func _burn():
	if weld==null:
		weld=MultiMeshInstance3D.new()
		weld.multimesh=MultiMesh.new()
		weld.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		weld.multimesh.use_colors=true
		weld.multimesh.mesh=kit.spark
		weld.multimesh.instance_count=SPARKS+3
		weld.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		weld.top_level=true
		weld.extra_cull_margin=3.
		body.add_child(weld)
		glare=OmniLight3D.new()
		glare.light_color=Color(.62,.84,1.)
		glare.light_specular=0.
		glare.omni_range=3.4
		glare.top_level=true
		body.add_child(glare)
		halo=piece(kit.halo,null)
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.top_level=true
	weld.visible=true
	glare.visible=true
	halo.visible=true
	var p=body.get_parent_node_3d().global_transform*tip() if body.get_parent_node_3d() else tip()
	weld.global_transform=Transform3D(Basis(),p)
	var out:Vector3=goal.out if goal else body.global_basis*Vector3.FORWARD
	glare.global_position=p+out*.35
	halo.global_transform=Transform3D(Basis.from_scale(Vector3.ONE*heat*(.95+.08*sin(clock*19.)+.05*sin(clock*31.))),p+out*.16+Vector3.UP*.06)
	glare.light_energy=heat*(2.4+.22*sin(clock*17.)+.16*sin(clock*29.))
	var mm=weld.multimesh
	for i in 3:
		var b=Basis(Vector3.UP,clock*2.+i*2.1)*Basis(Vector3.RIGHT,i*1.1)
		mm.set_instance_transform(i,Transform3D(b.scaled_local(Vector3(2.4,2.4,.46)*heat*(1.+.12*sin(clock*21.+i*2.))),Vector3.ZERO))
		mm.set_instance_color(i,Color(1.5,2.1,2.6))
	var side=Vector3(-out.z,0,out.x)
	for i in SPARKS:
		var life=.46+.07*(i%5)
		var t=fposmod(clock+i*.0913,life)
		var run=int((clock+i*.0913)/life)
		var a=sin(run*12.9898+i*78.233)
		var c=sin(run*39.346+i*11.135)
		var u=out*(1.2+.9*absf(a))+side*c*1.3+Vector3.UP*(.6+1.1*a)
		var speed=u+Vector3.DOWN*10.*t
		var q=u*t+Vector3.DOWN*5.*t*t
		var fade=1.-t/life
		mm.set_instance_transform(3+i,Transform3D(along(speed).scaled_local(Vector3(1.25,1.25,.06+.045*speed.length())*heat*sqrt(fade)),q))
		mm.set_instance_color(3+i,Color(2.4,1.25,.28).lerp(Color(1.3,.28,.03),t/life))

# Shot down: it turns over, falls, lies a little and is gone. False when nothing is left of it.
func tumble(dt:float,ground:float)->bool:
	if down<0.:
		down=0.
		fall=-Vector3(sin(heading),0,cos(heading))*1.8+Vector3.UP*1.4
		if weld: weld.visible=false
		if glare: glare.visible=false
		if halo: halo.visible=false
		for n in [hull,upper,lower]: n.set_instance_shader_parameter("glow",0.)
		beacon.set_instance_shader_parameter("glow",0.)
	down+=dt
	if landed<0.:
		fall.y-=15.*dt
		body.position+=fall*dt
		body.basis=Basis(Vector3.UP,2.6*dt)*body.basis*Basis(Vector3.BACK,2.9*dt)
		if body.position.y<ground+.34:
			body.position.y=ground+.34
			landed=0.
	else:
		landed+=dt
		if landed>3.: body.scale=Vector3.ONE*maxf(.01,1.-(landed-3.)/.7)
	return landed<3.7

func show(dt:float,ground:Vector3):
	var t=Time.get_ticks_usec()
	_show(dt,ground)
	add("show",t)

func choose(b,ground:Vector3):
	var t=Time.get_ticks_usec()
	_choose(b,ground)
	add("choose",t)

func arm(dt:float,busy:bool):
	var t=Time.get_ticks_usec()
	_arm(dt,busy)
	add("arm",t)

func burn():
	var t=Time.get_ticks_usec()
	_burn()
	add("burn",t)

func reach(to:Vector3):
	var t=Time.get_ticks_usec()
	_reach(to)
	add("reach",t)
