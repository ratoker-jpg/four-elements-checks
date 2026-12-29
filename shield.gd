extends "res://rts/tiered.gd"
# Shield generator. At work the petals open and the core shines; give() - a shield has gone to somebody: the core flares softly.
# The shield round a tank is rts/shield.gd.
const OPEN=.52             # radians
const SWING=2.4            # seconds to open
var open=0.
var gave=9.
var petals=[]
var core:OmniLight3D
var at:Vector3
static var glass:ShaderMaterial

func setup_effects():
	at=Vector3(plan.core[0],plan.core[1],plan.core[2])
	if glass==null:
		glass=ShaderMaterial.new()
		glass.shader=preload("res://dome.gdshader")
	for i in 8:
		var n=moving["Petal%d"%i]
		n.mesh=moving.Petal0.mesh
		petals.append([n,n.transform])
	moving.Bubble.material_override=glass
	moving.Bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moving.Bubble.set_instance_shader_parameter("made",1.)
	core=beam(at+Vector3(0,.9,0),5.)
	core.light_color=Color(.20,.72,1.)

func give(): gave=0.

func advance(dt:float):
	open=move_toward(open,float(active),dt/SWING)
	gave+=dt
	super.advance(dt)

func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var wide=smoothstep(0.,1.,open)
	var flare=exp(-pow((gave-.25)/.28,2.))
	for i in 8:
		# they do not move as one: a wave goes round
		var k=smoothstep(0.,1.,clampf(open*1.35-.05*absf(i-4.),0.,1.))
		var sway=.018*sin(clock*1.1+i*.78)*wide
		petals[i][0].transform=petals[i][1]*Transform3D(Basis(Vector3.RIGHT,OPEN*k+sway+.06*flare),Vector3.ZERO)
	var b=moving.Bubble
	var size=float(plan.radius)*(1.+.02*sin(clock*1.6)*wide+.07*flare)
	b.transform=Transform3D(Basis(Vector3.UP,clock*.12).scaled(Vector3.ONE*size),at+Vector3.UP*(.22*wide))
	b.set_instance_shader_parameter("power",clampf(on*(.6+.7*wide)+.4*flare*on,0.,1.4))
	b.set_instance_shader_parameter("sweep",clock*.9)
	b.set_instance_shader_parameter("look_a",Vector4(.3,1.,.3,(1.15*wide+.8*flare)*on))
	core.visible=on>0.
	core.light_energy=on*(.5+2.6*wide+2.6*flare)

func validate_motion():
	for q in petals:
		for p in q[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v:Vector3=q[0].transform*p
			assert(maxf(absf(v.x),absf(v.z))<4.05 and v.y>.9)
