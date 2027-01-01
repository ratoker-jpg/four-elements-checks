extends "res://rts/tiered.gd"
# Weapons workshop. On every tier it is the painted house (assets/workshop_t3_fine.*): at work the gun turns slowly on its rollers,
# the crane swings over it and leads a shoe with brushes to and fro along the gun, small sparks fly; idle the gun lies still, the
# shoe is lifted. order_done() - the rules may send one bright pass of light. RTS_NEW_WORKSHOP=0 brings back the older house,
# where a ring with brushes runs along the gun.
const SPIN=1.25            # rad/s
const PASS=5.2             # seconds from one end to the other
const SPARKS=20
const SWING=6.4            # seconds of the crane from one end to the other
const LIVE=["Gun","Crane","Shoe"]
var turn=0.
var way=0.                 # of the ring, in passes
var pace=0.
var shine=9.
var sparks:MultiMesh
var bay:OmniLight3D
var porch:OmniLight3D
var crown=0.               # the bar of health hangs above this, metres
var brush:OmniLight3D
var at:Vector3
var reach:float
var radius:float

# The gun and the crane are not in the far model: they work in sight of any height.
func keeps_moving(_part:String)->bool: return young()
func swung(box:AABB)->AABB: return box.merge(AABB(Vector3(-.8,.9,-1.3),Vector3(3.8,3.1,5.3))) if young() else box

func spot(p:Array)->Vector3: return Vector3(p[0],p[1],p[2])

func setup_effects():
	at=spot(plan.gun)
	if young():
		# this house is the same on all tiers: the one of the scene is not needed any more
		for k in spares: spares[k].node.queue_free()
		spares.clear()
		spare={}
		radius=plan.radius
		bay=beam(spot(plan.lamps.bay),4.2)
		bay.omni_attenuation=.8
		porch=beam(spot(plan.lamps.porch),3.4)
		for l in [bay,porch]:
			l.distance_fade_enabled=true
			l.distance_fade_begin=160.
			l.distance_fade_shadow=60.
		bay.shadow_enabled=true         # without it the light comes through the walls
		crown=common.end.y+CROWN
	else:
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
	way+=go/(SWING if young() else PASS)
	shine+=dt
	super.advance(dt)

# The ring slows down at the ends.
func ring_at()->float: return -cos(way*PI)*reach

# The crane by the phase of its swing, radians round its column; slow at the ends.
func swing_at()->float:
	var a:Array=plan.crane.turn
	return deg_to_rad(lerpf(a[0],a[1],.5-.5*cos(way*PI)))

func painted():
	var on:float=smoothstep(0.,1.,maxf(level,blaze()))
	var flash:=exp(-pow((shine-.45)/.22,2.))
	var glow:=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())+.35*flash*on
	for k in LIVE: moving[k].set_instance_shader_parameter("glow",glow)
	for l in [bay,porch]:
		l.visible=on>0.
		l.light_color=coat(color_index).lerp(Color.WHITE,.35)
	bay.light_energy=on*(1.5+1.5*flash)
	porch.light_energy=on*(.8+.8*flash)
	var bite:=0.
	var shoe:=spot(plan.crane.shoe)
	if progress==1.:
		var a:=swing_at()
		shoe.z-=float(plan.crane.arm)*sin(a)
		shoe.y+=float(plan.crane.lift)*(1.-smoothstep(0.,1.,pace))
		moving.Gun.transform=Transform3D(Basis(Vector3.BACK,turn),at)
		moving.Crane.transform=Transform3D(Basis(Vector3.UP,-a),spot(plan.crane.at))
		moving.Shoe.transform=Transform3D(Basis(),shoe)
		for k in LIVE: seat(moving[k])
		bite=pace*on
	brush.visible=bite>0.
	brush.position=Vector3(at.x+.5,at.y+.55,shoe.z)
	brush.light_energy=1.6*bite*(.8+.2*sin(clock*17.))
	for i in SPARKS:
		var life=.34+.05*(i%4)
		var t=fposmod(clock+i*.0813,life)
		var run=int((clock+i*.0813)/life)
		var a=sin(run*12.9898+i*78.233)
		var c=sin(run*39.346+i*11.135)
		if bite<=0.:
			sparks.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.0001),at))
			continue
		# from under both edges of the brushes, the way the skin of the gun runs
		var ang=.15+.75*a
		var out=Vector3(sin(ang),cos(ang),0)
		var u=out*(.9+.7*absf(c))+Vector3(0,0,1.1*c+(.5 if i%2 else -.5))+Vector3(cos(ang),-sin(ang),0)*1.3
		var speed=u+Vector3.DOWN*9.*t
		var p=Vector3(at.x,at.y,shoe.z+(.14 if i%2 else -.14))+out*radius+u*t+Vector3.DOWN*4.5*t*t
		var fade=1.-t/life
		var z=speed.normalized()
		var side=Vector3.UP.cross(z)
		side=side.normalized() if side.length()>.05 else Vector3.RIGHT
		sparks.set_instance_transform(i,Transform3D(Basis(side,z.cross(side),z).scaled_local(Vector3(1.3,1.3,.09+.06*speed.length())*bite*sqrt(fade)),p))
		sparks.set_instance_color(i,Color(2.4,1.35,.36).lerp(Color(1.3,.30,.04),t/life))

func animate():
	if young():
		painted()
		return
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
	if young():
		# the shoe stays between the frame of the bay and the muzzle, and its rod inside the sleeve on the end of the arm
		var end:Vector3=moving.Crane.transform*Vector3(-float(plan.crane.arm),0,0)
		var shoe:Vector3=moving.Shoe.position
		assert(shoe.z>1.7 and shoe.z<2.99 and absf(end.x-shoe.x)<.09 and absf(end.z-shoe.z)<.002)
		return
	var x:float=moving.Ring.position.x
	assert(absf(x)<=reach+.001)
	var box:AABB=moving.Ring.get_aabb()
	assert(x+box.end.x<1.55 and x+box.position.x>-1.55)      # between the stands
