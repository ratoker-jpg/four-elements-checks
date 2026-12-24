extends "res://structure.gd"
# The headquarters. With RTS_NEW_HQ=1 the new house (assets/hq_fine.*, prototypes/p20_buildings/b): its gate, generator and lamps
# shine in the colour of the side, the lamp of the antenna beats while it works, the service door behind opens now and then.
const ROUND=17.              # seconds from one opening of the door to the next
const WIDE=deg_to_rad(104.)
var porch=OmniLight3D.new()
var stove:OmniLight3D        # of the generator
var door_rest:Transform3D
var door=0.                  # 0 shut .. 1 open

func setup_effects():
	porch.light_specular=0.
	add_child(porch)
	if plan.get("new",false):
		porch.position=Vector3(-.07,1.75,3.95)
		porch.omni_range=3.3
		stove=beam(Vector3(-6.3,1.7,-1.1),3.4)
		door_rest=moving.Door.transform
		return
	porch.position=Vector3(4.44,1.52,4.44)
	porch.light_color=Color(.14,.83,1.)
	porch.omni_range=2.86

# Heavy steel on two hinges: it starts slowly, swings a little past and settles; it falls shut and gives one small knock.
static func swing(t:float)->float:
	if t<2.: return 0.
	if t<5.:
		var a=t-2.
		return smoothstep(0.,1.15,a)+.045*sin((a-1.)*7.)*exp(-(a-1.)*2.6)*smoothstep(.95,1.1,a)
	if t<7.4: return 1.
	var b=(t-7.4)/1.05
	if b<1.: return 1.-b*b*(1.6-.6*b)
	return maxf(0.,.028*sin((b-1.)*9.)*exp(-(b-1.)*5.))

func animate():
	porch.visible=level>0.
	if stove:
		var hue=coat(color_index)
		porch.light_color=hue
		stove.light_color=hue
		stove.visible=porch.visible
		var calm:float=(1.-.55*wound)*(.94+.09*sin(clock*2.))*level
		porch.light_energy=.85*calm
		stove.light_energy=(.42+.09*sin(clock*3.1))*calm
		if progress<1.: return
		moving.Radar.set_instance_shader_parameter("glow",(.16+1.05*pow(.5+.5*sin(clock*2.7),3.))*level)
		door=swing(fposmod(clock,ROUND)) if active else move_toward(door,0.,get_process_delta_time()*.9)
		moving.Door.transform=door_rest*Transform3D(Basis(Vector3.BACK,door*WIDE),Vector3.ZERO)
		return
	porch.light_energy=(.94+.09*sin(clock*2.))*level
	moving.Radar.set_instance_shader_parameter("glow",.64*smoothstep(0.,1.,level))
	if progress==1.: moving.Radar.rotation.y=-clock*.69

func validate_motion():
	assert(porch.visible==(level>0.))
	if progress<1.: return
	if stove:
		assert(door>=0. and door<1.06)
		return
	var n=moving.Radar
	for p in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var v=n.transform*p
		if v.y<=7.9:
			assert(Vector2(v.x,v.z).length()<.61 and v.y>=7.81)
		else: assert(Vector2(v.x,v.z).length()<1.08)
