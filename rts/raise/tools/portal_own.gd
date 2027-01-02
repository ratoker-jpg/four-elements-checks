extends "res://rts/raise/tools/tool.gd"
# The printing portal of our own builder (builder_own.gd, brief 281). One number u opens the whole: the legs swing to the sides and only then
# go down and take the hull's weight, the masts lift the frame, the cross bars run out, then the rails over the site with the carriage.
# Sizes: the passport of the model and the check of its stroke (D:/Temp/rts/220/check/stroitel_boxes2).
const PATH="res://rts/raise/tools/"
const EYE=1.61             # height of the emitters of the carriage in the road pose
const HOME=1.445           # and its place along the machine
const FAR=1.73             # the far bar in the road pose
const NEAR=-.35            # the masts and the near bar
const SIDE=.99             # the rails
const GAP=.42              # from the layer to the emitters
const TOP=6.4              # what the sections of the masts allow
const OUT=10.29
const WIDE=3.16
const ASIDE=1.6            # the front bar takes wide and aside together: 4.76 at most
const TIME=2.6             # seconds to unfold when nobody waits
const FOLD=1.6             # and to fold: it must be done while the last tenth of the house is printed
const SQUAT=.10
const AWAY=1.6             # so many times faster it folds when the machine is already driving off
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
var veil=[]                # near, far, left, right

func tint(c:Color):
	hue=c
	for v in veil: v.material_override.set_shader_parameter("hue",c)

static func part(a:float,b:float,x:float)->float: return smoothstep(a,b,x)

# The pose of the machine at u: the order of the passport (the leg goes down only when swung aside and its heel turned; the rails go out last).
func pose_at(at:float)->Dictionary:
	var legs:=clampf(at/.36,0.,1.)
	var down:=part(.6,1.,legs)
	var up:=part(.22,.64,at)
	var open:=part(.38,.78,at)
	var out:=part(.58,1.,at)
	return {"yaw":105.*part(0.,.6,legs),"twist":90.*part(.2,.6,legs),"tilt":35.*down,"squat":SQUAT*down,
		"lift":lift*up,"wide":wide*open,"aside":aside*open,"out":reach*out,"run":clampf(run,-1.,reach+FAR-HOME-.17)*out}

func apply(): rig.set_pose(pose_at(u))

func take(work):
	yards=work
	patch=not work.makes
	var c:Vector3=rig.global_transform.affine_inverse()*work.site.origin
	if patch:
		wide=0.
		aside=0.
		reach=clampf(work.far-FAR+.35,0.,OUT)
	else:
		wide=WIDE
		aside=clampf(c.x,-ASIDE,ASIDE)
		reach=clampf(c.z+4.15-FAR,0.,OUT)

func follow(head:Dictionary,dt:float,_work):
	var at:Vector3=rig.global_transform.affine_inverse()*head.at
	lift=clampf(at.y+GAP-(EYE-SQUAT),.45,TOP)
	run=at.z-HOME
	var goal=1.-head.away if head.away>0. else head.ready
	u=move_toward(u,goal,dt/(TIME if goal>u else FOLD))
	bright=move_toward(bright,1. if head.on and u>.97 else .25*u,dt*4.)
	fuel=clampf(1.-head.q*.94,.05,1.) if not patch else maxf(.35,fuel-dt*.03)
	apply()
	curtain(head)

func demo(t:float,dt:float):
	lift=2.
	reach=8.6
	wide=WIDE
	aside=0.
	run=4.4+3.4*sin(t*1.3)
	u=move_toward(u,1.,dt/TIME)
	bright=move_toward(bright,u,dt*3.)
	apply()

func ready()->bool: return u>.97
func high()->float:
	var p:=pose_at(u)
	return EYE+p.lift-p.squat
func eye()->float: return (rig.global_transform*Vector3(0,high(),0)).y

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
	var top:=high()
	var low=(rig.global_transform.affine_inverse()*(head.at+Vector3.DOWN*head.thick)).y
	var from=reach+FAR-8.2
	var to=reach+FAR
	var tall=top-low
	for i in 4:
		var flat=i<2
		var long=(SIDE+wide)*2. if flat else to-from
		veil[i].transform=Transform3D(Basis.from_scale(Vector3(long,tall,.012) if flat else Vector3(.012,tall,long)),
			Vector3(aside,(top+low)*.5,from if i==0 else to) if flat else Vector3(aside+(SIDE+wide)*(-1. if i==2 else 1.),(top+low)*.5,(from+to)*.5))
		veil[i].material_override.set_shader_parameter("size",long)

func rest(dt:float):
	if u==0. and fuel==1.: return
	u=move_toward(u,0.,dt/FOLD*(AWAY if rig.speed!=Vector2.ZERO else 1.))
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
			p.y=EYE+lift-SQUAT
			var q=m*p
			if yards.top(q)>q.y+.02: return "frame inside the building"
	return ""
