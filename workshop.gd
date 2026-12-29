extends "res://rts/tiered.gd"
# Weapons workshop. At work the gun on the stands turns slowly and a ring with brushes runs along it to and fro with small
# sparks; idle the gun lies still and the bay is dark. order_done() - the rules may send one bright pass along the gun.
const SPIN=1.25            # rad/s
const PASS=5.2             # seconds from one end to the other
const SPARKS=20
var turn=0.
var way=0.                 # of the ring, in passes
var pace=0.
var shine=9.
var sparks:MultiMesh
var bay:OmniLight3D
var brush:OmniLight3D
var at:Vector3
var reach:float
var radius:float

func setup_effects():
	at=Vector3(plan.gun[0],plan.gun[1],plan.gun[2])
	reach=plan.ring.reach
	radius=plan.ring.radius
	bay=beam(at+Vector3(0,.95,-.15),3.6)
	bay.light_color=Color(.22,.78,1.)
	brush=beam(at,1.7)
	brush.light_color=Color(1.,.66,.30)
	var stick=BoxMesh.new()
	stick.size=Vector3(.045,.045,1.)
	stick.material=StandardMaterial3D.new()
	stick.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	stick.material.vertex_color_use_as_albedo=true
	sparks=MultiMesh.new()
	sparks.transform_format=MultiMesh.TRANSFORM_3D
	sparks.use_colors=true
	sparks.mesh=stick
	sparks.instance_count=SPARKS
	var n=MultiMeshInstance3D.new()
	n.multimesh=sparks
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb=AABB(Vector3(-4,0,-4),Vector3(8,4,8))
	add_child(n)

func order_done(): shine=0.

func advance(dt:float):
	pace=move_toward(pace,float(active),dt/1.2)
	var go=smoothstep(0.,1.,pace)*dt*tempo
	turn=wrapf(turn+SPIN*go,0.,TAU)
	way+=go/PASS
	shine+=dt
	super.advance(dt)

# The ring slows down at the ends.
func ring_at()->float: return -cos(way*PI)*reach

func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var x=ring_at()
	var flash=exp(-pow((shine-.45)/.22,2.))
	moving.Gun.transform=Transform3D(Basis(Vector3.RIGHT,turn),at)
	moving.Gun.set_instance_shader_parameter("glow",0.)
	moving.Ring.position=at+Vector3(x,0,0)
	moving.Ring.set_instance_shader_parameter("glow",(.75+.45*flash)*on)
	bay.visible=on>0.
	bay.light_energy=on*(3.2+2.6*flash)
	# brushes bite only while the ring runs
	var bite=pace*on*smoothstep(0.,.35,absf(sin(way*PI))) if progress==1. else 0.
	brush.visible=bite>0.
	brush.position=at+Vector3(x,.35,.45)
	brush.light_energy=1.5*bite*(.85+.15*sin(clock*17.))
	for i in SPARKS:
		var life=.34+.05*(i%4)
		var t=fposmod(clock+i*.0813,life)
		var run=int((clock+i*.0813)/life)
		var a=sin(run*12.9898+i*78.233)
		var c=sin(run*39.346+i*11.135)
		if bite<=0.:
			sparks.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.0001),at))
			continue
		# off the skin of the gun, the way it turns: over the top and towards the viewer
		var ang=.5+.6*a
		var out=Vector3(0,sin(ang),cos(ang))
		var u=out*(.5+.5*absf(c))+Vector3(.7*c,0,0)+Vector3(0,-cos(ang),sin(ang))*-1.3
		var speed=u+Vector3.DOWN*9.*t
		var p=at+Vector3(x+(.17 if i%2 else -.17),0,0)+out*radius+u*t+Vector3.DOWN*4.5*t*t
		var fade=1.-t/life
		var z=speed.normalized()
		var side=Vector3.UP.cross(z)
		side=side.normalized() if side.length()>.05 else Vector3.RIGHT
		sparks.set_instance_transform(i,Transform3D(Basis(side,z.cross(side),z).scaled_local(Vector3(1.,1.,.07+.05*speed.length())*bite*sqrt(fade)),p))
		sparks.set_instance_color(i,Color(2.4,1.35,.36).lerp(Color(1.3,.30,.04),t/life))

func validate_motion():
	var x:float=moving.Ring.position.x
	assert(absf(x)<=reach+.001)
	var box:AABB=moving.Ring.get_aabb()
	assert(x+box.end.x<1.55 and x+box.position.x>-1.55)      # between the stands
