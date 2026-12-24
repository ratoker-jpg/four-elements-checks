extends "res://structure.gd"
var porch=OmniLight3D.new()

func setup_effects():
	porch.position=Vector3(4.44,1.52,4.44)
	porch.light_color=Color(.14,.83,1.)
	porch.omni_range=2.86
	porch.light_specular=0.
	add_child(porch)

func animate():
	porch.visible=level>0.
	porch.light_energy=(.94+.09*sin(clock*2.))*level
	moving.Radar.set_instance_shader_parameter("glow",.64*smoothstep(0.,1.,level))
	if progress==1.: moving.Radar.rotation.y=-clock*.69

func validate_motion():
	assert(porch.visible==(level>0.))
	if progress<1.: return
	var n=moving.Radar
	for p in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var v=n.transform*p
		if v.y<=7.9:
			assert(Vector2(v.x,v.z).length()<.61 and v.y>=7.81)
		else: assert(Vector2(v.x,v.z).length()<1.08)

