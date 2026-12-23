extends "res://rts/raise/tools/tool.gd"
# The printing portal of the builder: the frame lies folded on its back, two masts lift it, it slides open over the
# site and a thin carriage with the emitters runs in it. The geometry moves in portal.gdshaderinc, here are the numbers.
const PATH="res://rts/raise/tools/"
const EYE=1.51             # height of the emitters of the carriage in the road pose
const HOME=1.39            # and its place along the machine
const FAR=1.63             # the far bar in the road pose
const NEAR=-.16            # the masts and the near bar
const SIDE=.85             # the rails
const GAP=.42              # from the layer to the emitters
const TOP=6.4              # what the sections allow
const OUT=8.75
const WIDE=3.3
const ASIDE=1.7
const TIME=1.7             # seconds to unfold when nobody waits
const SQUAT=.10
static var enamel:ShaderMaterial
static var flow:ShaderMaterial
var node:MeshInstance3D
var veil=[]                # near, far, left, right
var u=0.                   # 0 folded .. 1 open
var lift=0.
var reach=0.
var wide=0.
var aside=0.
var run=0.                 # of the carriage
var fuel=1.
var bright=0.
var patch=false
var yards
var hue=Color.WHITE

func equip(of):
	super.equip(of)
	node=rig.parts.Portal
	if not enamel:
		enamel=ShaderMaterial.new()
		enamel.shader=load(PATH+"portal.gdshader")
		enamel.set_shader_parameter("atlas",preload("res://assets/builder.png"))
		flow=ShaderMaterial.new()
		flow.shader=load(PATH+"portal_flow.gdshader")
	for i in node.mesh.get_surface_count():
		node.set_surface_override_material(i,flow if node.mesh.surface_get_material(i).resource_name=="flow" else enamel)
	apply()

func tint(c:Color):
	hue=c
	for v in veil: v.material_override.set_shader_parameter("hue",c)

func stage(a:float,b:float)->float: return smoothstep(a,b,u)

# One number opens the whole: legs, masts, sideways, out over the site.
func apply():
	var legs=stage(0.,.22)
	var up=stage(.14,.62)
	var open=stage(.34,.76)
	var out=stage(.48,1.)
	rig.squat=SQUAT*legs
	node.set_instance_shader_parameter("pose",Vector4(lift*up,wide*open,reach*out,clampf(run,-1.3,reach+FAR-HOME-.17)*out))
	node.set_instance_shader_parameter("state",Vector4(legs,bright,fuel,aside*open))
	# the box for culling grows with it
	node.custom_aabb=AABB() if u==0. else AABB(Vector3(-5.8,-.3,-2.2),Vector3(11.6,9.,13.))

func take(work):
	yards=work
	patch=not work.makes
	var c:Vector3=rig.global_transform.affine_inverse()*work.site.origin
	if patch:
		wide=0.
		aside=0.
		reach=clampf(work.far-FAR+.35,0.,OUT)
	else:
		wide=3.2
		aside=clampf(c.x,-ASIDE,ASIDE)
		reach=clampf(c.z+4.15-FAR,0.,OUT)

func follow(head:Dictionary,dt:float,_work):
	var at:Vector3=rig.global_transform.affine_inverse()*head.at
	lift=clampf(at.y+GAP-EYE,.45,TOP)
	run=at.z-HOME
	var goal=1.-head.away if head.away>0. else head.ready
	u=move_toward(u,goal,dt/TIME)
	bright=move_toward(bright,1. if head.on and u>.97 else .25*u,dt*4.)
	fuel=clampf(1.-head.q*.94,.05,1.) if not patch else maxf(.35,fuel-dt*.03)
	apply()
	curtain(head)

func demo(t:float,dt:float):
	lift=2.
	reach=8.6
	wide=3.2
	run=4.4+3.4*sin(t*1.3)
	u=move_toward(u,1.,dt/TIME)
	bright=move_toward(bright,u,dt*3.)
	apply()

func ready()->bool: return u>.97
func eye()->float: return (rig.global_transform*Vector3(0,EYE+lift*stage(.14,.62),0)).y

# Light from the rim of the frame down to the layer: the site stands in a box of light while it is printed.
func curtain(head:Dictionary):
	var on=not patch and u>.97 and head.away==0. and head.q>0.
	if on and veil.is_empty():
		for i in 4:
			var n=MeshInstance3D.new()
			n.mesh=BoxMesh.new()
			n.material_override=ShaderMaterial.new()
			n.material_override.shader=load(PATH+"veil.gdshader")
			n.material_override.set_shader_parameter("hue",hue)
			n.material_override.set_shader_parameter("power",.16)
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rig.add_child(n)
			veil.append(n)
	for v in veil: v.visible=on
	if not on: return
	var high=EYE+lift
	var low=(rig.global_transform.affine_inverse()*(head.at+Vector3.DOWN*head.thick)).y
	var from=reach+FAR-8.2
	var to=reach+FAR
	var tall=high-low
	for i in 4:
		var flat=i<2
		var long=(SIDE+wide)*2. if flat else to-from
		veil[i].transform=Transform3D(Basis.from_scale(Vector3(long,tall,.012) if flat else Vector3(.012,tall,long)),
			Vector3(aside,(high+low)*.5,from if i==0 else to) if flat else Vector3(aside+(SIDE+wide)*(-1. if i==2 else 1.),(high+low)*.5,(from+to)*.5))
		veil[i].material_override.set_shader_parameter("size",long)

func rest(dt:float):
	if u==0. and fuel==1.: return
	u=move_toward(u,0.,dt/TIME)
	fuel=move_toward(fuel,1.,dt*.12)
	bright=move_toward(bright,0.,dt*3.)
	run=lerpf(run,0.,1.-exp(-dt*4.))
	for v in veil: v.hide()
	apply()

func snap():
	u=0.
	bright=0.
	run=0.
	for v in veil: v.hide()
	apply()

func drop(): yards=null

func fault()->String:
	if not yards: return ""
	if lift>TOP-.001: return "masts too short"
	if u<.97: return ""
	var m=rig.global_transform
	var w=SIDE+wide
	for i in 21:
		var k=i/20.
		var z=lerpf(NEAR,FAR+reach,k)
		for p in [Vector3(aside-w,0,z),Vector3(aside+w,0,z),Vector3(aside+lerpf(-w,w,k),0,HOME+run),Vector3(aside+lerpf(-w,w,k),0,FAR+reach)]:
			p.y=EYE+lift
			var q=m*p
			if yards.top(q)>q.y+.02: return "frame inside the building"
	return ""
