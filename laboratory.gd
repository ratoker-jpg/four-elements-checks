extends "res://structure.gd"
# Laboratory. At work the instruments turn to the dome one after another, a slow light goes round inside, the lamp on the mast
# breathes in the colour of the section being studied. Idle or without energy everything goes dark.
# The rules name the section: set_section("guns"|"hulls"|"buildings"|"workers"), "" - nothing chosen, the lamp stays dark.
const SECTIONS={"guns":Color(.86,.95,1.),"hulls":Color(1.,.10,.06),"buildings":Color(1.,.24,.62),"workers":Color(1.,.73,.46)}      # white, red, pink, beige
const LOOK=6.              # seconds from one instrument to the next
const HOLD=11.             # how long one looks inside: turns, looks, turns back
const BREATH=4.4
const UP_ANGLE=.60         # resting: outwards and up
const IN_ANGLE=.05
const CROWN=Vector3(0,7.35,0)
const ORDER=[0,3,6,1,4,7,2,5]
var section="guns"
var hue=Color(.86,.95,1.)
var bright=1.              # of the section: 0 when none is chosen
var heads=[]               # [node, its place, direction outwards]
var halo:OmniLight3D
var seen=-1.               # the glass comes when the print has passed the top of it

func setup_effects():
	var glass=ShaderMaterial.new()
	glass.shader=preload("res://dome.gdshader")
	moving.Dome.material_override=glass
	moving.Dome.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # the core under the glass has the same one
	light_up(moving.Lamp)
	for i in 8:
		var n=moving["Head%d"%i]
		n.mesh=moving.Head0.mesh       # one mesh: they are drawn together
		heads.append([n,n.transform])
	halo=beam(CROWN,3.4)

# at_once: no glide, as the fog shows what was seen last.
func set_section(name:String,at_once:=false):
	section=name
	if not at_once: return
	bright=float(name in SECTIONS)
	hue=SECTIONS.get(name,hue)
	animate()

# How far the instrument i is turned to the dome: 0 outwards, 1 inside.
func gaze(i:int)->float:
	var t=fposmod(clock-ORDER[i]*LOOK,LOOK*8.)
	return smoothstep(0.,2.4,t)*(1.-smoothstep(HOLD-2.4,HOLD,t))

func advance(dt:float):
	var want=SECTIONS.get(section,hue)
	hue=hue.lerp(want,1.-exp(-dt*2.5))
	bright=move_toward(bright,float(section in SECTIONS),dt)
	super.advance(dt)

func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var dome=moving.Dome
	var looks=[Vector4.ZERO,Vector4.ZERO]
	var k=0
	for i in heads.size():
		var n=heads[i][0]
		var place:Transform3D=heads[i][1]
		var q=gaze(i)
		# the turn goes over the side, the tilt follows it
		n.transform=Transform3D(place.basis*Basis(Vector3.UP,PI*q)*Basis(Vector3.RIGHT,-lerpf(UP_ANGLE,IN_ANGLE,q)),place.origin)
		n.set_instance_shader_parameter("glow",(.88+.20*q)*on)
		if q>.5 and k<2:
			var out=Vector3(place.origin.x,0,place.origin.z).normalized()
			looks[k]=Vector4(out.x,.42,out.z,smoothstep(.62,1.,q)*on)
			k+=1
	dome.set_instance_shader_parameter("power",on)
	dome.set_instance_shader_parameter("sweep",clock*TAU/16.)
	dome.set_instance_shader_parameter("look_a",looks[0])
	dome.set_instance_shader_parameter("look_b",looks[1])
	if progress>=1. or not dome.visible: seen=-1.
	elif seen<0.: seen=progress
	dome.set_instance_shader_parameter("made",1. if seen<0. else clampf((progress-seen)/.05,0.,1.))
	var breath=.70+.30*sin(clock*TAU/BREATH)
	var lamp_on=smoothstep(0.,1.,maxf(level,blaze()))*bright*breath
	moving.Lamp.set_instance_shader_parameter("faction",hue)
	moving.Lamp.set_instance_shader_parameter("glow",lamp_on)
	halo.visible=lamp_on>0.
	halo.light_color=hue
	halo.light_energy=2.2*lamp_on

func validate_motion():
	for a in heads:
		var out=Vector3(a[1].origin.x,0,a[1].origin.z).normalized()
		for p in a[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var v:Vector3=a[0].transform*p
			# neither into the glass nor over the edge of the cell
			assert(Vector3(v.x,(v.y-1.97)/.98,v.z).length()>2.56)
			assert(maxf(absf(v.x),absf(v.z))<4.)
			assert(v.y>1.98)
