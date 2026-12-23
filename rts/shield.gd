extends MeshInstance3D
# The shield round a machine: a thin shell, a flash where it is hit, and it bursts. One draw for all shields of a match.
#   Shield.on(body, side, size)   body: a Tank or a worker, side 0..3; size: half width, height, half length in metres
#   shield.hit(point, left)       point of the shell in the world, left: what is left of the strength, 0..1
#   shield.pop()                  it bursts and removes itself
const Structure=preload("res://structure.gd")
const RISE=.7
const BURST=.62           # with the last sparks
const SHELL=.42           # the shell itself is gone by then
const BITS=16
static var shell:Mesh
static var film:ShaderMaterial
var age=0.
var hits=[Vector4(0,1,0,9.),Vector4(0,1,0,9.)]
var next=0
var worn=0.
var worn_seen=0.
var gone=-1.
var bits:MultiMesh

static func of(body:Node3D): return body.get_node("Shield") if body.has_node("Shield") else null
static func size_of(body)->Vector3:
	if body is Tank: return Vector3(body.width,body.height,body.length_z)      # its own numbers are halves
	return Vector3(body.arm+body.width*.5,1.9,body.reach) if "reach" in body else Vector3(1.4,1.6,1.8)

static func on(body:Node3D,side:int,size:=Vector3.ZERO):
	var old=of(body)
	if old: return old
	if shell==null:
		var scene=load("res://assets/shield.glb").instantiate()
		shell=scene.find_child("Bubble").mesh
		scene.free()
		film=ShaderMaterial.new()
		film.shader=preload("res://rts/shield.gdshader")
	if size==Vector3.ZERO: size=size_of(body)
	var s=load("res://rts/shield.gd").new()
	s.name="Shield"
	s.mesh=shell
	s.material_override=film
	s.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a shell that holds the corners of the machine, its middle a little above the ground
	s.scale=Vector3(size.x*1.48,size.y*1.85,size.z*1.42)
	s.position.y=size.y*.15
	body.add_child(s)
	var c:Color=Structure.coat(side)
	s.set_instance_shader_parameter("tint",c.lerp(Color(.25,.80,1.),.45))
	s.show_state()
	return s

func hit(point:Vector3,left:=1.):
	if gone>=0.: return
	var d=(global_transform.affine_inverse()*point).normalized()
	hits[next]=Vector4(d.x,d.y,d.z,0.)
	next=1-next
	worn=1.-clampf(left,0.,1.)
	if left<=0.: pop()

func pop():
	if gone>=0.: return
	gone=0.
	# splinters of the shell: they fly out of it and go dark
	bits=MultiMesh.new()
	bits.transform_format=MultiMesh.TRANSFORM_3D
	bits.use_custom_data=true
	bits.mesh=preload("res://rts/burn.gd").quad()
	bits.instance_count=BITS
	var n=MultiMeshInstance3D.new()
	n.multimesh=bits
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level=true
	n.custom_aabb=AABB(Vector3(-6,-2,-6),Vector3(12,10,12))
	add_child(n)
	n.global_transform=Transform3D(Basis.IDENTITY,global_position)
	fly()

func fly():
	var q=clampf(gone/BURST,0.,1.)
	var size:Vector3=scale
	for i in BITS:
		var a=i*2.39996
		var up=(i+.5)/BITS
		var out=Vector3(cos(a)*sqrt(1.-up*up),up,sin(a)*sqrt(1.-up*up))
		var p=(global_basis.orthonormalized()*(out*size))*(1.+.75*(1.-pow(1.-q,2.)))+Vector3.DOWN*1.6*q*q
		var s=(.13+.07*(i%3))*(1.-q)+.001
		bits.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(s,s,1.)),p))
		bits.set_instance_custom_data(i,Color(.75,1.9,2.3).lerp(Color(.05,.55,.95),q)*Color(1,1,1,0)+Color(0,0,0,1.-q*q))

func _process(dt): step(dt)

func step(dt:float):
	age+=dt
	for i in 2: hits[i].w=minf(9.,hits[i].w+dt)
	worn_seen=move_toward(worn_seen,worn,dt*1.5)
	if gone>=0.:
		gone+=dt
		if gone>=BURST:
			name="ShieldGone"
			queue_free()
			return
		fly()
	show_state()

func show_state():
	set_instance_shader_parameter("power",smoothstep(0.,1.,age/RISE)*(1.-.35*worn_seen))
	set_instance_shader_parameter("worn",worn_seen)
	set_instance_shader_parameter("hit_a",hits[0])
	set_instance_shader_parameter("hit_b",hits[1])
	set_instance_shader_parameter("form",clampf(age/RISE,0.,1.))
	set_instance_shader_parameter("burst",clampf(gone/SHELL,0.,1.) if gone>=0. else 0.)
